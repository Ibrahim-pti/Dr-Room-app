<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        if (!Schema::hasTable('visit_reports')) {
            Schema::create('visit_reports', function (Blueprint $table) {
                $table->id();
                $table->foreignId('order_id')->unique()->constrained('orders')->cascadeOnDelete();
                $table->foreignId('staff_user_id')->constrained('users')->cascadeOnDelete();
                $table->foreignId('patient_id')->nullable()->constrained('users')->nullOnDelete();
                $table->string('staff_name');
                $table->string('patient_name');

                // Vital Signs (all optional)
                $table->string('blood_pressure', 40)->nullable();
                $table->unsignedSmallInteger('heart_rate')->nullable();
                $table->decimal('temperature', 4, 1)->nullable();
                $table->unsignedTinyInteger('oxygen_saturation')->nullable();
                $table->decimal('blood_glucose', 6, 1)->nullable();

                // Service Summary (required)
                $table->string('service_performed', 255);
                $table->string('execution_status', 30)->default('success'); // success | partial | not_completed
                $table->text('failure_reason')->nullable();

                // Nurse Notes & Attachments
                $table->text('nurse_notes')->nullable();
                $table->json('attachments')->nullable();

                $table->timestamp('recorded_at');
                $table->timestamps();

                $table->index(['staff_user_id', 'recorded_at']);
                $table->index(['patient_id', 'recorded_at']);
                $table->index('execution_status');
            });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('visit_reports');
    }
};
