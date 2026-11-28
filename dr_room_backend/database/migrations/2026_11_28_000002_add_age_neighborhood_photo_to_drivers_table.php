<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('drivers')) {
            return;
        }

        Schema::table('drivers', function (Blueprint $table) {
            if (!Schema::hasColumn('drivers', 'neighborhood')) {
                $table->string('neighborhood', 150)->nullable()->after('city');
            }
            if (!Schema::hasColumn('drivers', 'age')) {
                $table->unsignedInteger('age')->nullable()->after('gender');
            }
            if (!Schema::hasColumn('drivers', 'profile_photo_path')) {
                $table->string('profile_photo_path')->nullable()->after('has_private_car');
            }
        });
    }

    public function down(): void
    {
        if (!Schema::hasTable('drivers')) {
            return;
        }

        Schema::table('drivers', function (Blueprint $table) {
            foreach (['neighborhood', 'age', 'profile_photo_path'] as $col) {
                if (Schema::hasColumn('drivers', $col)) {
                    $table->dropColumn($col);
                }
            }
        });
    }
};
