<?php

namespace Tests\Feature;

use App\Models\Driver;
use App\Models\Order;
use App\Models\OrderItem;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class VisitReportTest extends TestCase
{
    use RefreshDatabase;

    private function createUser(string $role, string $name, string $phone): User
    {
        return User::create([
            'name' => $name,
            'phone' => $phone,
            'role' => $role,
            'status' => 'approved',
            'password' => Hash::make('Secret123!'),
        ]);
    }

    public function test_driver_submits_visit_report_with_vitals_and_images_then_all_roles_can_view(): void
    {
        Storage::fake('public');

        $admin = $this->createUser('admin', 'Yahya Admin', '07506148003');
        $nurse = $this->createUser('driver', 'Nurse Karwan', '07502221100');
        $patient = $this->createUser('patient', 'Aras Muhamad', '07503334455');
        $otherPatient = $this->createUser('patient', 'Other Patient', '07509998877');

        Driver::create([
            'user_id' => $nurse->id,
            'city' => 'هەولێر',
            'vehicle_type' => 'car',
            'service_scope' => 'nursing',
            'duty_status' => 'busy',
            'applicant_role' => 'mobile_nurse',
        ]);

        $order = Order::create([
            'patient_id' => $patient->id,
            'service_type' => 'Nursing Services',
            'subtotal' => 45000,
            'extra_fee' => 2500,
            'total_price' => 47500,
            'payment_method' => 'cash',
            'status' => 'processing',
            'delivery_status' => 'arrived',
            'assigned_driver_id' => $nurse->id,
            'assigned_nurse_id' => $nurse->id,
            'patient_details' => ['name' => 'ئاراس محەمەد', 'phone' => '07503334455'],
        ]);

        OrderItem::create([
            'order_id' => $order->id,
            'item_name' => 'دانانی کانۆلا',
            'quantity' => 1,
            'price' => 45000,
        ]);

        // Validation: not_completed requires failure_reason
        $this->actingAs($nurse)->postJson("/api/driver/orders/{$order->id}/visit-report", [
            'service_performed' => 'دانانی کانۆلا',
            'execution_status' => 'not_completed',
        ])->assertStatus(422)->assertJsonValidationErrors('failure_reason');

        // Submit full Visit Report + Vitals + 2 compressed photos -> completes order
        $img1 = UploadedFile::fake()->image('vitals1.jpg', 600, 600);
        $img2 = UploadedFile::fake()->image('rx2.jpg', 600, 600);

        $res = $this->actingAs($nurse)->post("/api/driver/orders/{$order->id}/visit-report", [
            'blood_pressure' => '120/80 mmHg',
            'heart_rate' => 78,
            'temperature' => 36.8,
            'oxygen_saturation' => 98,
            'blood_glucose' => 105.5,
            'service_performed' => 'دانانی کانۆلا',
            'execution_status' => 'success',
            'nurse_notes' => 'دۆخی نەخۆش زۆر جێگیرە و کانۆلاکە بە سەرکەوتوویی دانرا.',
            'complete_order' => 1,
            'images' => [$img1, $img2],
        ], ['Accept' => 'application/json']);

        $res->assertCreated()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.staff_name', 'Nurse Karwan')
            ->assertJsonPath('data.patient_name', 'ئاراس محەمەد')
            ->assertJsonPath('data.blood_pressure', '120/80 mmHg')
            ->assertJsonPath('data.heart_rate', 78)
            ->assertJsonPath('data.oxygen_saturation', 98)
            ->assertJsonPath('data.execution_status', 'success')
            ->assertJsonCount(2, 'data.attachment_urls');

        $order->refresh();
        $this->assertSame('completed', $order->status);
        $this->assertSame('delivered', $order->delivery_status);

        // Driver sees history in profile endpoint & dashboard completed_orders
        $this->actingAs($nurse)->getJson('/api/driver/visit-reports')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.order_id', $order->id);

        $this->actingAs($nurse)->getJson('/api/driver/dashboard')
            ->assertOk()
            ->assertJsonPath('data.completed_orders.0.visit_report.blood_pressure', '120/80 mmHg');

        // Patient sees visit_report on completed order & direct endpoint; other patient gets 404
        $this->actingAs($patient)->getJson('/api/orders')
            ->assertOk()
            ->assertJsonPath('data.0.visit_report.service_performed', 'دانانی کانۆلا')
            ->assertJsonCount(2, 'data.0.visit_report.attachment_urls');

        $this->actingAs($patient)->getJson("/api/orders/{$order->id}/visit-report")
            ->assertOk()
            ->assertJsonPath('data.blood_glucose', 105.5);

        $this->actingAs($otherPatient)->getJson("/api/orders/{$order->id}/visit-report")
            ->assertNotFound();

        // Admin & Medical Supervisor see all reports + dashboard count
        $this->actingAs($admin)->getJson('/api/admin/visit-reports?execution_status=success&q=' . urlencode('کانۆلا'))
            ->assertOk()
            ->assertJsonPath('summary.total', 1)
            ->assertJsonPath('summary.success_count', 1)
            ->assertJsonCount(1, 'data');

        $this->actingAs($admin)->getJson('/api/admin/dashboard')
            ->assertOk()
            ->assertJsonPath('total_visit_reports', 1);
    }
}
