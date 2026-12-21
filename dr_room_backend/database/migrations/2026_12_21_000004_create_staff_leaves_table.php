<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        if (!Schema::hasTable('staff_leaves')) {
            Schema::create('staff_leaves', function (Blueprint $table) {
                $table->id();
                $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
                $table->string('provider_type', 20)->default('driver');
                $table->date('leave_date');
                $table->date('end_date');
                $table->string('leave_type', 20)->default('leave'); // leave | absent
                $table->text('reason')->nullable();
                $table->string('status', 20)->default('pending'); // pending | approved | rejected
                $table->foreignId('reviewed_by')->nullable()->constrained('users')->nullOnDelete();
                $table->timestamp('reviewed_at')->nullable();
                $table->text('admin_note')->nullable();
                $table->timestamps();

                $table->index(['user_id', 'leave_date', 'end_date']);
                $table->index(['status', 'leave_type']);
            });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('staff_leaves');
    }
};
