<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('app_notifications', function (Blueprint $table) {
            if (!Schema::hasColumn('app_notifications', 'notification_date')) {
                $table->date('notification_date')->nullable()->index()->after('type');
            }
            if (!Schema::hasColumn('app_notifications', 'end_date')) {
                $table->date('end_date')->nullable()->index()->after('notification_date');
            }
            if (!Schema::hasColumn('app_notifications', 'is_archived')) {
                $table->boolean('is_archived')->default(false)->index()->after('is_read');
            }
            if (!Schema::hasColumn('app_notifications', 'archived_at')) {
                $table->timestamp('archived_at')->nullable()->after('is_archived');
            }
            if (!Schema::hasColumn('app_notifications', 'created_by')) {
                $table->foreignId('created_by')->nullable()->after('archived_at')->constrained('users')->nullOnDelete();
            }
        });
    }

    public function down(): void
    {
        Schema::table('app_notifications', function (Blueprint $table) {
            if (Schema::hasColumn('app_notifications', 'created_by')) {
                $table->dropConstrainedForeignId('created_by');
            }
            foreach (['archived_at', 'is_archived', 'end_date', 'notification_date'] as $col) {
                if (Schema::hasColumn('app_notifications', $col)) {
                    $table->dropColumn($col);
                }
            }
        });
    }
};
