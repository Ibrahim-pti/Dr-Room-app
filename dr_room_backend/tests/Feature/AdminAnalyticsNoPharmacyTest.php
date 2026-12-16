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
}
