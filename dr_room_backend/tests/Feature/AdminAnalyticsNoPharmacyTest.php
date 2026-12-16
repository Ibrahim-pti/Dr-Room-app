<?php

namespace Tests\Feature;

use App\Models\Order;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AdminAnalyticsNoPharmacyTest extends TestCase
{
    use RefreshDatabase;

    public function test_analytics_overview_excludes_pharmacy_sector_and_accepts_legacy_filter_safely(): void
    {
        $admin = User::create([
            'name' => 'Admin',
            'phone' => '07501110001',
            'role' => 'admin',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);
        $patient = User::create([
            'name' => 'Patient',
            'phone' => '07501110002',
            'role' => 'patient',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);
        $nurse = User::create([
            'name' => 'Nurse',
            'phone' => '07501110003',
            'role' => 'nurse',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);

        Order::create([
            'patient_id' => $patient->id,
            'assigned_nurse_id' => $nurse->id,
            'service_type' => 'nursing',
            'subtotal' => 25000,
            'extra_fee' => 0,
            'total_price' => 25000,
            'commission_rate' => 2000,
            'commission_type' => 'fixed',
            'commission_amount' => 2000,
            'provider_net_amount' => 23000,
            'status' => 'completed',
            'payment_method' => 'cash',
        ]);

        $res = $this->actingAs($admin)
            ->getJson('/api/admin/analytics/overview')
            ->assertOk()
            ->assertJsonPath('success', true);

        $keys = collect($res->json('data.service_breakdown'))->pluck('key')->all();
        $this->assertContains('lab', $keys);
        $this->assertContains('nursing', $keys);
        $this->assertNotContains('pharmacy', $keys);

        // Even if an older client passes service_type=pharmacy, backend falls back to 'all'.
        $this->actingAs($admin)
            ->getJson('/api/admin/analytics/overview?service_type=pharmacy')
            ->assertOk()
            ->assertJsonPath('data.service_type', 'all');
    }

    public function test_analytics_overview_compiles_delivery_summary_top_drivers_and_delivery_filter(): void
    {
        $admin = User::create([
            'name' => 'Admin',
            'phone' => '07501110011',
            'role' => 'admin',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);
        $patient = User::create([
            'name' => 'Patient Two',
            'phone' => '07501110012',
            'role' => 'patient',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);
        $nurse = User::create([
            'name' => 'Nurse Two',
            'phone' => '07501110013',
            'role' => 'nurse',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);
        $lab = User::create([
            'name' => 'Lab One',
            'phone' => '07501110014',
            'role' => 'lab',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);
        $driverUser = User::create([
            'name' => 'Karwan Driver',
            'phone' => '07501110015',
            'role' => 'driver',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);
        \App\Models\Driver::create([
            'user_id' => $driverUser->id,
            'city' => 'هەولێر',
            'duty_status' => 'available',
            'rating' => 4.9,
            'vehicle_type' => 'car',
        ]);

        // 1. Completed cash delivery order for a lab test
        Order::create([
            'patient_id' => $patient->id,
            'assigned_lab_id' => $lab->id,
            'assigned_driver_id' => $driverUser->id,
            'service_type' => 'lab',
            'subtotal' => 30000,
            'delivery_fee' => 3000,
            'total_price' => 33000,
            'commission_amount' => 3000,
            'status' => 'completed',
            'delivery_status' => 'delivered',
            'payment_method' => 'cash',
        ]);

        // 2. Completed online delivery order
        Order::create([
            'patient_id' => $patient->id,
            'assigned_lab_id' => $lab->id,
            'assigned_driver_id' => $driverUser->id,
            'service_type' => 'lab',
            'subtotal' => 20000,
            'delivery_fee' => 2500,
            'total_price' => 22500,
            'commission_amount' => 2000,
            'status' => 'completed',
            'delivery_status' => 'delivered',
            'payment_method' => 'online',
        ]);

        // 3. Active driver delivery order
        Order::create([
            'patient_id' => $patient->id,
            'assigned_lab_id' => $lab->id,
            'assigned_driver_id' => $driverUser->id,
            'service_type' => 'lab',
            'subtotal' => 15000,
            'delivery_fee' => 2500,
            'total_price' => 17500,
            'commission_amount' => 1500,
            'status' => 'processing',
            'delivery_status' => 'on_the_way',
            'payment_method' => 'cash',
        ]);

        // 4. Non-driver nursing order
        Order::create([
            'patient_id' => $patient->id,
            'assigned_nurse_id' => $nurse->id,
            'service_type' => 'nursing',
            'subtotal' => 25000,
            'total_price' => 25000,
            'commission_amount' => 2500,
            'status' => 'completed',
            'payment_method' => 'cash',
        ]);

        $res = $this->actingAs($admin)
            ->getJson('/api/admin/analytics/overview')
            ->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.delivery_summary.total_deliveries', 3)
            ->assertJsonPath('data.delivery_summary.completed_deliveries', 2)
            ->assertJsonPath('data.delivery_summary.active_deliveries', 1)
            ->assertJsonPath('data.delivery_summary.cash_deliveries_count', 1)
            ->assertJsonPath('data.delivery_summary.online_deliveries_count', 1)
            ->assertJsonPath('data.delivery_summary.active_drivers_count', 1);

        $this->assertEquals(5500.0, (float) $res->json('data.delivery_summary.delivery_fees_total'));
        $this->assertEquals(33000.0, (float) $res->json('data.delivery_summary.cash_collected_total'));

        $topDrivers = $res->json('data.top_drivers');
        $this->assertCount(1, $topDrivers);
        $this->assertSame('Karwan Driver', $topDrivers[0]['name']);
        $this->assertSame(2, $topDrivers[0]['orders_count']);
        $this->assertEquals(5500.0, (float) $topDrivers[0]['delivery_fees']);

        // Filtering specifically by delivery staff keeps only the 3 driver-assigned orders.
        $filtered = $this->actingAs($admin)
            ->getJson('/api/admin/analytics/overview?service_type=delivery')
            ->assertOk()
            ->assertJsonPath('data.service_type', 'delivery')
            ->assertJsonPath('data.summary.total_orders', 3)
            ->assertJsonPath('data.summary.completed_orders', 2);
    }
}
