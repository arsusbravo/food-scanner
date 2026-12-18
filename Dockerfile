# syntax=docker/dockerfile:1.7
#
# KitchenLog production image (Laravel 13 + Inertia 3 + Vue 3).
#
#   vendor  -> composer install (no dev packages)
#   assets  -> npm ci + vite build. The Wayfinder vite plugin runs
#              "php artisan wayfinder:generate" during the build, so this
#              stage needs PHP + the vendor directory as well as Node.
#   final   -> serversideup/php fpm-nginx, runs as www-data on port 8080.
#   dev     -> optional local-development image (see compose.dev.yaml). It sits
#              before the final stage so a plain "docker build ." is production.
#
# Keep NODE_VERSION in sync with .nvmrc, and PHP_VERSION with composer.json.

ARG PHP_VERSION=8.3
ARG NODE_VERSION=22

FROM node:${NODE_VERSION}-bookworm-slim AS node


# ---------------------------------------------------------------------------
# 1. PHP dependencies. Only composer.json/lock are copied first, so the
#    expensive "composer install" layer is reused until the lock file changes.
# ---------------------------------------------------------------------------
FROM composer:2 AS vendor
WORKDIR /app

COPY composer.json composer.lock ./
# Platform requirements are checked in the final image (see below), because the
# composer image does not carry the same PHP extensions as the runtime image.
RUN composer install \
        --no-dev --no-scripts --no-autoloader \
        --prefer-dist --no-interaction --no-progress \
        --ignore-platform-reqs

# Source is only needed to build the optimised class map. Composer scripts are
# skipped here; package discovery runs in the final stage.
COPY app ./app
COPY database ./database
RUN composer dump-autoload \
        --no-dev --no-scripts --optimize --classmap-authoritative


# ---------------------------------------------------------------------------
# 2. Front-end build (Node + PHP, because of the Wayfinder vite plugin).
# ---------------------------------------------------------------------------
FROM serversideup/php:${PHP_VERSION}-cli AS assets
USER root

COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

WORKDIR /app

# Node dependencies first (cached until package files change).
COPY package.json package-lock.json .npmrc ./
RUN npm ci --no-audit --no-fund

# The app code plus vendor/ is needed so "php artisan wayfinder:generate" can boot.
COPY --from=vendor /app/vendor ./vendor
COPY . .

# Dummy, non-secret values so artisan can boot during the build. This stage is
# discarded: only public/build is copied into the final image.
ENV APP_ENV=production \
    APP_KEY=base64:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA= \
    DB_CONNECTION=sqlite \
    DB_DATABASE=:memory: \
    CACHE_STORE=array \
    SESSION_DRIVER=array \
    LOG_CHANNEL=stderr

# storage/ is excluded from the build context; artisan expects these to exist.
RUN mkdir -p storage/framework/cache/data storage/framework/sessions storage/framework/views storage/logs bootstrap/cache

# resources/js/app.ts reads VITE_APP_NAME at build time.
ARG VITE_APP_NAME=KitchenLog
ENV VITE_APP_NAME=${VITE_APP_NAME}

RUN npm run build


# ---------------------------------------------------------------------------
# Local development image (compose.dev.yaml, target "dev"): PHP-FPM + nginx plus
# Node, so one image serves both the app and the Vite dev server (the Wayfinder
# plugin needs PHP inside the Vite container). Not used in production.
# ---------------------------------------------------------------------------
FROM serversideup/php:${PHP_VERSION}-fpm-nginx AS dev
USER root
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
    && install-php-extensions bcmath
WORKDIR /var/www/html
# Pre-create the node_modules mount point with the right owner, so the named
# volume that shadows the host's (macOS) node_modules is writable by www-data.
RUN mkdir -p node_modules && chown www-data:www-data node_modules
USER www-data


# ---------------------------------------------------------------------------
# 3. Runtime image.
# ---------------------------------------------------------------------------
FROM serversideup/php:${PHP_VERSION}-fpm-nginx AS production

# Extensions the code needs that the base image does not ship:
#   bcmath -> moneyphp/money (Laravel Cashier)
# Already in the base image and used: pdo_mysql, mbstring, dom, curl, zip
# (XlsxWriter), fileinfo, openssl, tokenizer, iconv, opcache.
USER root
RUN install-php-extensions bcmath
USER www-data

WORKDIR /var/www/html

# Libraries (rarely change) -> application code -> built assets (change most).
COPY --chown=www-data:www-data --from=vendor /app/vendor ./vendor

COPY --chown=www-data:www-data artisan composer.json ./
COPY --chown=www-data:www-data bootstrap ./bootstrap
COPY --chown=www-data:www-data config ./config
COPY --chown=www-data:www-data database ./database
COPY --chown=www-data:www-data lang ./lang
COPY --chown=www-data:www-data routes ./routes
COPY --chown=www-data:www-data app ./app
COPY --chown=www-data:www-data resources/views ./resources/views
COPY --chown=www-data:www-data public ./public

# Writable runtime directories. storage/app is mounted as a named volume in
# compose.yml, so it must exist here with the right owner for the volume to
# inherit it. storage/ is never copied from the build context (no local data).
RUN mkdir -p \
        storage/app/private storage/app/public \
        storage/framework/cache/data storage/framework/sessions storage/framework/views \
        storage/logs bootstrap/cache

# Fail the build early if the runtime lacks something composer.lock requires.
RUN php -r '$l=json_decode(file_get_contents("composer.lock"),true);$m=[];foreach($l["packages"] as $p){foreach(($p["require"]??[]) as $k=>$v){if(strpos($k,"ext-")===0&&!extension_loaded(substr($k,4))){$m[$k]=$p["name"];}}}if($m){fwrite(STDERR,"Missing PHP extensions: ".json_encode($m).PHP_EOL);exit(1);}echo "PHP extension check OK".PHP_EOL;'

RUN php artisan package:discover --ansi

COPY --chown=www-data:www-data --from=assets /app/public/build ./public/build

ENV PHP_OPCACHE_ENABLE=1

EXPOSE 8080
