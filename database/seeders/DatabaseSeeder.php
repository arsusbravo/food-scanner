<?php

namespace Database\Seeders;

use App\Models\User;
// use Illuminate\Database\Console\Seeds\WithoutModelEvents;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;
use RuntimeException;

class DatabaseSeeder extends Seeder
{
    /**
     * Seed the application's database.
     */
    public function run(): void
    {
        // Seeding is for local development only. It must never touch a
        // production database (real users, receipts and billing data).
        if (app()->isProduction()) {
            throw new RuntimeException('Refusing to run seeders in the production environment.');
        }

        User::firstOrCreate(
            ['email' => 'info@arsus.nl'],
            [
                'name' => 'Arsus',
                'password' => Hash::make('arsus@29'),
                'email_verified_at' => now(),
            ]
        );
    }
}
