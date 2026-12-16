<?php

namespace Tests\Feature;

use App\Models\Lab;
use App\Models\LabPackage;
use App\Models\LabTest;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AdminLabDetailsTest extends TestCase
{
    use RefreshDatabase;

    public function test_admin_labs_endpoint_returns_full_lab_profile_tests_and_packages(): void
    {
        $admin = User::create([
            'name' => 'Admin',
            'phone' => '07501119901',
            'role' => 'admin',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);

        $labUser = User::create([
            'name' => 'تاقیگەی کاژین احمد',
            'name_en' => 'Kazhin Ahmad Lab',
            'name_ar' => 'مختبر كازين أحمد',
            'phone' => '07501112222',
            'email' => 'kazhin@lab.test',
            'role' => 'lab',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);

        $lab = Lab::create([
            'user_id' => $labUser->id,
            'phone' => '07501112222',
            'city' => 'Erbil',
            'location' => 'شەقامی پزیشکان، هەولێر',
            'opening_hours' => '08:00 AM - 10:00 PM',
            'about_us' => 'تاقیگەیەکی پێشکەوتوو بۆ هەموو پشکنینەکان',
            'about_us_en' => 'Modern diagnostic lab',
            'license_number' => 'LAB-KRD-2026',
            'home_sample_collection' => true,
            'equipment_level' => 'Automated German Analyzers',
            'available_days' => ['Saturday', 'Sunday'],
            'discount' => 15,
            'youtube_url' => 'https://youtube.com/watch?v=123',
            'latitude' => '36.1911',
            'longitude' => '44.0091',
            'is_approved' => true,
        ]);

        LabTest::create([
            'lab_id' => $lab->id,
            'name' => 'CBC',
            'price' => 10000,
        ]);

        LabPackage::create([
            'lab_id' => $lab->id,
            'name' => 'پاکێجی گشتی',
            'description' => '١٢ پشکنین',
            'price' => 45000,
        ]);

        $res = $this->actingAs($admin)
            ->getJson('/api/admin/labs')
            ->assertOk();

        $item = collect($res->json())->firstWhere('id', $labUser->id);
        $this->assertNotNull($item);
        $this->assertSame('kazhin@lab.test', $item['email']);
        $this->assertSame('08:00 AM - 10:00 PM', $item['lab']['opening_hours']);
        $this->assertSame('تاقیگەیەکی پێشکەوتوو بۆ هەموو پشکنینەکان', $item['lab']['about_us']);
        $this->assertSame('LAB-KRD-2026', $item['lab']['license_number']);
        $this->assertTrue((bool) $item['lab']['home_sample_collection']);
        $this->assertCount(1, $item['lab']['tests']);
        $this->assertCount(1, $item['lab']['packages']);
    }
}
