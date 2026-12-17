<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('orders', function (Blueprint $table) {
            if (!Schema::hasColumn('orders', 'staff_reply')) {
                $table->text('staff_reply')->nullable()->after('estimated_ready_at');
            }
            if (!Schema::hasColumn('orders', 'staff_reply_at')) {
                $table->timestamp('staff_reply_at')->nullable()->after('staff_reply');
            }
            if (!Schema::hasColumn('orders', 'staff_reply_by')) {
                $table->foreignId('staff_reply_by')->nullable()->after('staff_reply_at')->constrained('users')->nullOnDelete();
            }
        });
    }

    public function down(): void
    {
        Schema::table('orders', function (Blueprint $table) {
            if (Schema::hasColumn('orders', 'staff_reply_by')) {
                $table->dropConstrainedForeignId('staff_reply_by');
            }
            if (Schema::hasColumn('orders', 'staff_reply_at')) {
                $table->dropColumn('staff_reply_at');
            }
            if (Schema::hasColumn('orders', 'staff_reply')) {
                $table->dropColumn('staff_reply');
            }
        });
    }
};
