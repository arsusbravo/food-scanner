# KitchenLog

Laravel 13 + Inertia 3 + Vue 3 + Tailwind 4. Waste logging, receipt scanning,
price tracking and dish descriptions for restaurants and caterers.

- PHP 8.3, Node 22 (`.nvmrc`), MySQL 8.4 in production.
- No queue worker and no scheduler are needed: nothing is queued or scheduled.
- User files (receipt images) live in `storage/app/private`. In production that is the Docker volume `storage`.

## Development

### Laravel Herd (default)

```bash
composer install && npm ci
cp .env.example .env && php artisan key:generate   # then set your DB and API keys
php artisan migrate
composer run dev          # php artisan serve + queue + logs + vite
php artisan test --compact
vendor/bin/pint --dirty
```

`public/build` is no longer in Git; the Docker image builds it. Run `npm run build` locally only if you want built assets without `npm run dev`.

### Docker (optional, does not touch Herd)

```bash
docker compose -f compose.dev.yaml up -d --build
docker compose -f compose.dev.yaml exec app composer install    # only if vendor/ is missing
docker compose -f compose.dev.yaml exec app php artisan migrate
# app: http://localhost:8480   Vite: http://localhost:5174   MySQL 8.4: localhost:33306
docker compose -f compose.dev.yaml down            # add -v to also drop the dev database
```

Runs under its own project name (`kitchenlog-dev`). Ports are configurable with `DEV_APP_PORT`, `DEV_VITE_PORT`, `DEV_DB_PORT`. While the Vite container runs it writes `public/hot` and removes it when stopped. If the container was ever killed hard, delete a leftover `public/hot` so Herd serves the built assets again.

## Production

Server: Ubuntu 24.04, Docker Compose, Traefik v3 (external network `proxy`, entrypoint `websecure`, resolver `le`) and the shared MySQL 8.4 (external network `db`, host `mysql`). The app has no published ports.

```bash
./add-site.sh kitchenlog arsusbravo/food-scanner kitchenlog.arsus.it   # first install (your script)
```

or by hand:

```bash
cd /srv/apps/kitchenlog
cp .env.production.example .env && chmod 600 .env   # fill it in, see the comments
docker compose up -d --build                        # build + start; pending migrations run on start
docker compose ps                                   # app should be "healthy"
docker compose logs -f app
docker compose exec app php artisan about
docker compose exec app php artisan migrate:status
```

Deploys: a push to `main` runs `.github/workflows/deploy.yml`, which SSHes to the server (secrets `DEPLOY_KEY` and `KNOWN_HOSTS`). The server then pulls and runs `docker compose up -d --build`. Sessions and cache are in the database, so a deploy does not log anyone out.

Rollback: check out the previous commit and run `docker compose up -d --build`. Migrations are **not** reverted automatically, so take a backup before deploying a change that alters tables:

```bash
docker exec mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysqldump -uroot --single-transaction --routines --events --default-character-set=utf8mb4 <DB_NAME>' > ~/kitchenlog-backup-$(date +%F).sql
```

Keep dumps out of the repository (`*.sql` is git-ignored and excluded from the image).

### Safety rails

- `migrate:fresh`, `migrate:refresh`, `migrate:reset` and `db:wipe` are blocked when `APP_ENV=production` (`DB::prohibitDestructiveCommands` in `AppServiceProvider`).
- `DatabaseSeeder` throws in production. Seeders never run on start-up.
- On start the container only runs `php artisan migrate --force` (pending migrations), `storage:link` and the Laravel caches.

## Moving the existing data to the new server

Do this once, in this order. Replace `<DB_NAME>` with the database from your `.env`.

1. **Old server: maintenance mode.** `php artisan down`. Nothing writes to the database from now on.
2. **Old server: dump.**
   ```bash
   mysqldump --single-transaction --routines --events --default-character-set=utf8mb4 -u <user> -p <old_db> > dump.sql
   ```
   Copy `dump.sql` to the new server (outside `/srv/apps/<SITE>`, never into the repo). Check it first:
   `grep -c "DROP TABLE IF EXISTS" dump.sql`, `grep -o "COLLATE=\?[a-z0-9_]*" dump.sql | sort | uniq -c`, `grep -c "0000-00-00" dump.sql`.
3. **New server: stop the app** so nothing runs migrations against a half-imported database: `cd /srv/apps/<SITE> && docker compose stop app`.
4. **New server: import.**
   ```bash
   docker exec -i mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot <DB_NAME>' < dump.sql
   ```
   A normal `mysqldump` includes `DROP TABLE IF EXISTS` before every `CREATE TABLE`, so the import replaces the tables. If the dump was made with `--skip-add-drop-table` (or has no `DROP TABLE IF EXISTS`), the target database **must be empty** first, otherwise the import stops with "table already exists".
5. **New server: start the app.** `docker compose up -d`. Only migrations newer than the dump's `migrations` table run. Check: `docker compose logs app | grep -i migrat`.
6. **Copy the uploaded files** from the old `storage/app/` into the volume, keeping the folder layout (receipt images are `private/receipts/...`):
   ```bash
   docker compose cp /path/to/old/storage/app/. app:/var/www/html/storage/app/
   docker compose exec -u root app chown -R www-data:www-data /var/www/html/storage/app
   ```
7. **Compare row counts** on old and new, for the main tables, and check they match:
   ```sql
   SELECT 'users', COUNT(*) FROM users UNION ALL SELECT 'companies', COUNT(*) FROM companies
   UNION ALL SELECT 'waste_entries', COUNT(*) FROM waste_entries UNION ALL SELECT 'receipts', COUNT(*) FROM receipts
   UNION ALL SELECT 'receipt_lines', COUNT(*) FROM receipt_lines UNION ALL SELECT 'receipt_images', COUNT(*) FROM receipt_images
   UNION ALL SELECT 'product_links', COUNT(*) FROM product_links UNION ALL SELECT 'subscriptions', COUNT(*) FROM subscriptions
   UNION ALL SELECT 'contact_messages', COUNT(*) FROM contact_messages UNION ALL SELECT 'user_exports', COUNT(*) FROM user_exports
   UNION ALL SELECT 'migrations', COUNT(*) FROM migrations;
   ```
   New server: `docker exec mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot <DB_NAME> -e "..."'`. Then log in and open a receipt with an image.

Afterwards: point DNS at the new server, take the old site out of maintenance mode only if you keep it, and register the Stripe webhook `https://<DOMAIN>/stripe/webhook` with its signing secret in `STRIPE_WEBHOOK_SECRET`.

### Things to know about the old database

- The app uses two `json` columns (`users.waste_prices`, `waste_entries.ai_raw_response`). From MySQL they stay `json`. From MariaDB they arrive as `longtext`; the app reads both the same way.
- A dump from MariaDB 11.4+ may use the collation `utf8mb4_uca1400_ai_ci`, which MySQL 8.4 does not know. Replace it with `utf8mb4_unicode_ci` in the dump before importing. Dumps with `utf8mb4_unicode_ci`/`utf8mb4_general_ci` import as they are.
- Rows with `0000-00-00` dates fail on MySQL 8.4 (strict `NO_ZERO_DATE`). The count from step 2 must be 0.

## Testing a copy of the site

Use a separate `SITE`/`DOMAIN` and database, and in `.env`: `MAIL_MAILER=log`, `TURNSTILE_ENABLED=false`, Stripe **test** keys (and no webhook), and leave `ANTHROPIC_API_KEY`/`OPENROUTER_API_KEY` empty so no AI call costs money. Nothing is scheduled or queued, so there is nothing else to switch off.
