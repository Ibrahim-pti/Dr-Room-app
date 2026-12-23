<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        if (Schema::hasTable('staff_leaves')) {
            Schema::table('staff_leaves', function (Blueprint $table) {
                if (!Schema::hasColumn('staff_leaves', 'leave_category')) {
                    $table->string('leave_category', 30)->default('regular')->after('leave_type');
                }
                if (!Schema::hasColumn('staff_leaves', 'start_time')) {
                    $table->string('start_time', 5)->nullable()->default('00:00')->after('leave_date');
                }
                if (!Schema::hasColumn('staff_leaves', 'end_time')) {
                    $table->string('end_time', 5)->nullable()->default('23:59')->after('end_date');
                }
                if (!Schema::hasColumn('staff_leaves', 'attachment_path')) {
                    $table->string('attachment_path')->nullable()->after('reason');
                }
                if (!Schema::hasColumn('staff_leaves', 'is_paid')) {
                    $table->boolean('is_paid')->default(true)->after('status');
                }
                if (!Schema::hasColumn('staff_leaves', 'deduction_amount')) {
                    $table->decimal('deduction_amount', 12, 2)->default(0)->after('is_paid');
                }
            });
        }

        if (Schema::hasTable('hr_payrolls')) {
            Schema::table('hr_payrolls', function (Blueprint $table) {
                if (!Schema::hasColumn('hr_payrolls', 'absence_days')) {
                    $table->unsignedSmallInteger('absence_days')->default(0)->after('advance_amount');
                }
                if (!Schema::hasColumn('hr_payrolls', 'absence_deduction')) {
                    $table->decimal('absence_deduction', 14, 2)->default(0)->after('absence_days');
                }
            });
        }
    }

    public function down(): void
    {
        if (Schema::hasTable('hr_payrolls')) {
            Schema::table('hr_payrolls', function (Blueprint $table) {
                foreach (['absence_deduction', 'absence_days'] as $col) {
                    if (Schema::hasColumn('hr_payrolls', $col)) {
                        $table->dropColumn($col);
                    }
                }
            });
        }

        if (Schema::hasTable('staff_leaves')) {
            Schema::table('staff_leaves', function (Blueprint $table) {
                foreach (['deduction_amount', 'is_paid', 'attachment_path', 'end_time', 'start_time', 'leave_category'] as $col) {
                    if (Schema::hasColumn('staff_leaves', $col)) {
                        $table->dropColumn($col);
                    }
                }
            });
        }
    }
};
