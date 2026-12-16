<?php

namespace Tests\Feature;

use App\Models\Lab;
use App\Models\LabResult;
use App\Models\LabTest;
use App\Models\Nurse;
use App\Models\Order;
use App\Models\OrderItem;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class PatientRecordsDetailsTest extends TestCase
{
    use RefreshDatabase;

    public function test_patient_records_endpoints_return_enriched_provider_and_order_details(): void
    {
        $patient = User::create([
            'name' => 'Patient Ali',
            'phone' => '07504445566',
            'role' => 'patient',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);

        $labUser = User::create([
            'name' => 'تاقیگەی ڕێبین',
            'name_en' => 'Rebin Lab',
            'name_ar' => 'مختبر ريبين',
            'name_kmr' => 'تاقیگەها رێبین',
            'phone' => '07501112233',
            'role' => 'lab',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);

        $lab = Lab::create([
            'user_id' => $labUser->id,
            'phone' => '07501112233',
            'city' => 'Erbil',
            'location' => 'هەولێر - ٦٠ مەتری',
            'location_en' => 'Erbil - 60m St',
            'is_approved' => true,
        ]);

        $test = LabTest::create([
            'lab_id' => $lab->id,
            'name' => 'پشکنینی گشتی خوێن',
            'name_en' => 'Complete Blood Count',
            'type' => 'hematology',
            'price' => 15000,
        ]);

        LabResult::create([
            'lab_id' => $lab->id,
            'patient_id' => $patient->id,
            'test_id' => $test->id,
            'result_value' => 'Normal (14.2 g/dL)',
            'status' => 'completed',
            'notes' => 'هەموو پشکنینەکان ئاسایین',
        ]);

        $nurseUser = User::create([
            'name' => 'karwan muhamad',
            'name_en' => 'Karwan Muhamad',
            'phone' => '07509998877',
            'role' => 'nurse',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);

        Nurse::create([
            'user_id' => $nurseUser->id,
            'specialty' => 'Post-Op Nursing',
            'service_type' => 'home_nursing',
            'city' => 'Erbil',
            'is_approved' => true,
        ]);

        $driverUser = User::create([
            'name' => 'Aram Driver',
            'phone' => '07507776655',
            'role' => 'driver',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);

        $order = Order::create([
            'patient_id' => $patient->id,
            'service_type' => 'nursing',
            'subtotal' => 45000,
            'total_price' => 45000,
            'status' => 'completed',
            'payment_method' => 'cash',
            'assigned_nurse_id' => $nurseUser->id,
            'assigned_driver_id' => $driverUser->id,
            'patient_details' => ['notes' => 'گۆڕینی پانسمان ڕۆژانە'],
            'location_details' => ['address' => 'هەولێر، ئیمپایەر'],
        ]);

        OrderItem::create([
            'order_id' => $order->id,
            'item_name' => 'پاکێجی چاودێری پاش نەشتەرگەری',
            'price' => 45000,
            'quantity' => 1,
        ]);

        $labRes = $this->actingAs($patient)
            ->getJson('/api/lab-results')
            ->assertOk()
            ->json('data.0');

        $this->assertSame('تاقیگەی ڕێبین', $labRes['lab_name']);
        $this->assertSame('Rebin Lab', $labRes['lab_name_en']);
        $this->assertSame('07501112233', $labRes['lab_phone']);
        $this->assertSame('هەولێر', $labRes['lab_city']);
        $this->assertSame('Complete Blood Count', $labRes['test_name_en']);

        $nurseRes = $this->actingAs($patient)
            ->getJson('/api/nurse-cares')
            ->assertOk()
            ->json('data.0');

        $this->assertSame('order', $nurseRes['source']);
        $this->assertSame('karwan muhamad', $nurseRes['nurse_name']);
        $this->assertSame('07509998877', $nurseRes['nurse_phone']);
        $this->assertSame('Aram Driver', $nurseRes['driver_name']);
        $this->assertSame('home_nursing', $nurseRes['service_type']);
        $this->assertSame('هەولێر، ئیمپایەر', $nurseRes['address']);
        $this->assertSame('گۆڕینی پانسمان ڕۆژانە', $nurseRes['notes']);
        $this->assertCount(1, $nurseRes['items']);
    }
}
