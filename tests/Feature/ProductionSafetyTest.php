<?php

use App\Models\User;
use App\Providers\AppServiceProvider;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;

/**
 * Re-run the app's boot logic as if APP_ENV were the given environment, so the
 * production-only guards can be tested without a production server.
 */
function bootAs(string $environment): void
{
    app()->detectEnvironment(fn () => $environment);
    app()->getProvider(AppServiceProvider::class)->boot();
}

afterEach(function () {
    bootAs('testing');
});

it('serves the health check used by the container healthcheck', function () {
    $this->get('/up')->assertOk();
});

it('refuses to run seeders in production', function () {
    bootAs('production');

    // --force skips the built-in confirmation prompt, so only the seeder's own guard stops it.
    expect(fn () => Artisan::call('db:seed', ['--class' => DatabaseSeeder::class, '--force' => true]))
        ->toThrow(RuntimeException::class, 'production');

    expect(User::count())->toBe(0);
});

it('still seeds outside production', function () {
    $this->seed(DatabaseSeeder::class);

    expect(User::count())->toBe(1);
});

it('blocks destructive database commands in production and keeps the data', function (string $command) {
    $user = User::factory()->create();
    bootAs('production');

    $exitCode = Artisan::call($command, ['--force' => true]);

    expect($exitCode)->not->toBe(0)
        ->and(Artisan::output())->toContain('prohibited')
        ->and(User::whereKey($user->id)->exists())->toBeTrue()
        ->and(DB::getSchemaBuilder()->hasTable('users'))->toBeTrue();
})->with(['migrate:fresh', 'migrate:refresh', 'migrate:reset', 'db:wipe']);

it('uses https for generated URLs when the proxy forwards the protocol', function () {
    // Traefik terminates TLS and talks plain http to the container.
    $this->get('/app', ['X-Forwarded-Proto' => 'https', 'X-Forwarded-Host' => 'kitchenlog.arsus.it'])
        ->assertRedirect('https://kitchenlog.arsus.it/login');
});
