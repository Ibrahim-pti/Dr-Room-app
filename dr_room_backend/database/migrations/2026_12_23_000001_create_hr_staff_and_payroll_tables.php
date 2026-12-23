<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        if (!Schema::hasTable('hr_staff_members')) {
            Schema::create('hr_staff_members', function (Blueprint $table) {
                $table->id();
                $table->foreignId('user_id')->nullable()->constrained('users')->nullOnDelete();
                $table->string('full_name');
                $table->string('phone', 32);
                $table->string('job_title', 40)->default('supervisor'); // director | department_head | supervisor | staff
                $table->string('department', 120);
                $table->decimal('base_salary', 14, 2)->default(0);
                $table->decimal('overtime_hourly_rate', 12, 2)->default(0);
                $table->decimal('monthly_bonus_default', 14, 2)->default(0);
                $table->string('shift_start', 5)->default('08:30');
                $table->string('shift_end', 5)->default('16:30');
                $table->unsignedSmallInteger('late_grace_minutes')->default(15);
                $table->boolean('is_active')->default(true);
                $table->text('notes')->nullable();
                $table->foreignId('created_by')->nullable()->constrained('users')->nullOnDelete();
                $table->timestamps();

                $table->index(['job_title', 'is_active']);
            });
        }

        if (!Schema::hasTable('hr_attendances')) {
            Schema::create('hr_attendances', function (Blueprint $table) {
                $table->id();
                $table->foreignId('hr_staff_id')->constrained('hr_staff_members')->cascadeOnDelete();
                $table->date('work_date');
                $table->timestamp('check_in_at')->nullable();
                $table->timestamp('check_out_at')->nullable();
                $table->string('status', 20)->default('online'); // online | on_leave | late | absent
                $table->string('verification_method', 20)->default('manual'); // gps | ip | manual | auto
                $table->decimal('check_in_lat', 10, 7)->nullable();
                $table->decimal('check_in_lng', 10, 7)->nullable();
                $table->decimal('check_out_lat', 10, 7)->nullable();
                $table->decimal('check_out_lng', 10, 7)->nullable();
                $table->string('check_in_ip', 64)->nullable();
                $table->string('check_out_ip', 64)->nullable();
                $table->unsignedInteger('overtime_minutes')->default(0);
                $table->text('notes')->nullable();
                $table->foreignId('recorded_by')->nullable()->constrained('users')->nullOnDelete();
                $table->timestamps();

                $table->unique(['hr_staff_id', 'work_date']);
                $table->index(['work_date', 'status']);
            });
        }

        if (!Schema::hasTable('hr_salary_adjustments')) {
            Schema::create('hr_salary_adjustments', function (Blueprint $table) {
                $table->id();
                $table->foreignId('hr_staff_id')->constrained('hr_staff_members')->cascadeOnDelete();
                $table->string('month', 7); // YYYY-MM
                $table->string('type', 20); // bonus | advance
                $table->decimal('amount', 14, 2);
                $table->date('entry_date');
                $table->string('note', 255)->nullable();
                $table->foreignId('created_by')->nullable()->constrained('users')->nullOnDelete();
                $table->timestamps();

                $table->index(['hr_staff_id', 'month', 'type']);
            });
        }

        if (!Schema::hasTable('hr_payrolls')) {
            Schema::create('hr_payrolls', function (Blueprint $table) {
                $table->id();
                $table->foreignId('hr_staff_id')->constrained('hr_staff_members')->cascadeOnDelete();
                $table->string('month', 7); // YYYY-MM
                $table->decimal('base_salary', 14, 2)->default(0);
                $table->unsignedInteger('overtime_minutes')->default(0);
                $table->decimal('overtime_hours', 8, 2)->default(0);
                $table->decimal('overtime_amount', 14, 2)->default(0);
                $table->decimal('bonus_amount', 14, 2)->default(0);
                $table->decimal('advance_amount', 14, 2)->default(0);
                $table->decimal('net_salary', 14, 2)->default(0);
                $table->string('status', 20)->default('pending'); // pending | paid
                $table->timestamp('paid_at')->nullable();
                $table->foreignId('expense_id')->nullable()->constrained('expenses')->nullOnDelete();
                $table->foreignId('paid_by')->nullable()->constrained('users')->nullOnDelete();
                $table->text('notes')->nullable();
                $table->timestamps();

                $table->unique(['hr_staff_id', 'month']);
                $table->index(['month', 'status']);
            });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('hr_payrolls');
        Schema::dropIfExists('hr_salary_adjustments');
        Schema::dropIfExists('hr_attendances');
        Schema::dropIfExists('hr_staff_members');
    }
};
