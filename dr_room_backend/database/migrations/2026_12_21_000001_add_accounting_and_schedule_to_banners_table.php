<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('banners', function (Blueprint $table) {
            if (!Schema::hasColumn('banners', 'ad_date')) {
                $table->date('ad_date')->nullable()->after('sort_order');
            }
            if (!Schema::hasColumn('banners', 'end_date')) {
                $table->date('end_date')->nullable()->after('ad_date');
            }
            if (!Schema::hasColumn('banners', 'price')) {
                $table->decimal('price', 12, 2)->default(0)->after('end_date');
            }
            if (!Schema::hasColumn('banners', 'payment_method')) {
                $table->string('payment_method', 50)->nullable()->default('cash')->after('price');
            }
            if (!Schema::hasColumn('banners', 'advertiser_name')) {
                $table->string('advertiser_name')->nullable()->after('payment_method');
            }
            if (!Schema::hasColumn('banners', 'notes')) {
                $table->text('notes')->nullable()->after('advertiser_name');
            }
            if (!Schema::hasColumn('banners', 'is_archived')) {
                $table->boolean('is_archived')->default(false)->after('is_active');
            }
            if (!Schema::hasColumn('banners', 'archived_at')) {
                $table->timestamp('archived_at')->nullable()->after('is_archived');
            }
            if (!Schema::hasColumn('banners', 'created_by')) {
                $table->foreignId('created_by')->nullable()->after('archived_at')->constrained('users')->nullOnDelete();
            }
        });
    }

    public function down(): void
    {
        Schema::table('banners', function (Blueprint $table) {
            if (Schema::hasColumn('banners', 'created_by')) {
                $table->dropConstrainedForeignId('created_by');
            }
            foreach (['archived_at', 'is_archived', 'notes', 'advertiser_name', 'payment_method', 'price', 'end_date', 'ad_date'] as $col) {
                if (Schema::hasColumn('banners', $col)) {
                    $table->dropColumn($col);
                }
            }
        });
    }
};
