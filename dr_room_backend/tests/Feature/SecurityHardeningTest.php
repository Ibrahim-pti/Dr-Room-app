<?php

namespace Tests\Feature;

use App\Models\Lab;
use App\Models\LabTest;
use App\Models\Medication;
use App\Models\Order;
use App\Models\Pharmacy;
use App\Models\Transaction;
use App\Models\User;
use App\Services\OtpService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Config;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class SecurityHardeningTest extends TestCase
{
    use RefreshDatabase;

    private function makeUser(string $role, string $phone, ?array $permissions = null, string $status = 'approved'): User
    {
        return User::create([
            'name' => ucfirst($role) . ' Test',
            'phone' => $phone,
            'email' => $phone . '@test.local',
            'password' => Hash::make('secret123'),
            'role' => $role,
            'status' => $status,
            'permissions' => $permissions,
        ]);
    }

    public function test_otp_test_backdoor_is_disabled_in_production_and_otp_is_hidden_from_json(): void
    {
        $admin = $this->makeUser('admin', '07500000000');
        $admin->otp_code = '9876';
        $admin->otp_expires_at = now()->addMinutes(5);
        $admin->save();

        // User JSON serialization must never leak otp_code or otp_expires_at
        $json = $admin->fresh()->toArray();
        $this->assertArrayNotHasKey('otp_code', $json);
        $this->assertArrayNotHasKey('otp_expires_at', $json);

        // Simulate production environment: static '1234' must NOT work
        app()->detectEnvironment(fn () => 'production');
        try {
            $this->assertFalse(OtpService::verifyOtp($admin->fresh(), '1234'));
            $this->assertTrue(OtpService::verifyOtp($admin->fresh(), '9876'));
        } finally {
            app()->detectEnvironment(fn () => 'testing');
        }
    }

    public function test_verify_otp_locks_out_after_five_failed_attempts(): void
    {
        $patient = $this->makeUser('patient', '07507778899');
        $patient->otp_code = '4321';
        $patient->otp_expires_at = now()->addMinutes(5);
        $patient->save();

        for ($i = 0; $i < 5; $i++) {
            $this->postJson('/api/verify-otp', [
                'phone' => '07507778899',
                'otp_code' => '0000',
            ])->assertStatus(400);
        }

        // 6th attempt must be rate-limited even with the right OTP
        $this->postJson('/api/verify-otp', [
            'phone' => '07507778899',
            'otp_code' => '4321',
        ])->assertStatus(429);
    }

    public function test_order_store_enforces_server_catalog_prices_and_rejects_fake_discount(): void
    {
        $patient = $this->makeUser('patient', '07501119988');
        $pharmacyUser = $this->makeUser('pharmacy', '07502223344');
        Pharmacy::create([
            'user_id' => $pharmacyUser->id,
            'delivery_fee' => 3000,
            'is_approved' => true,
        ]);
        $med = Medication::create([
            'user_id' => $pharmacyUser->id,
            'name' => 'Amoxicillin 500mg',
            'price' => 12000,
            'stock' => 20,
            'is_active' => true,
        ]);

        // Attacker tries to set item price=0, subtotal=0, extra_fee=0, discount_amount=9999, total_price=0
        $res = $this->actingAs($patient, 'sanctum')
            ->postJson('/api/orders', [
                'service_type' => 'pharmacy',
                'assigned_pharmacy_id' => $pharmacyUser->id,
                'subtotal' => 0,
                'extra_fee' => 0,
                'discount_amount' => 9999,
                'total_price' => 0,
                'payment_method' => 'cash',
                'items' => [
                    [
                        'id' => $med->id,
                        'name' => 'Amoxicillin 500mg',
                        'price' => 0,
                        'quantity' => 2,
                        'extra_data' => ['unit' => 'پاکەت', 'pharmacy_id' => $pharmacyUser->id],
                    ],
                ],
            ])
            ->assertCreated();

        $order = Order::findOrFail($res->json('order.id'));
        $this->assertSame(24000.0, (float) $order->subtotal);
        $this->assertSame(3000.0, (float) $order->extra_fee);
        $this->assertSame(0.0, (float) $order->discount_amount);
        $this->assertSame(27000.0, (float) $order->total_price);

        // Lab test price enforcement
        $labUser = $this->makeUser('lab', '07503334455');
        $lab = Lab::create(['user_id' => $labUser->id, 'is_approved' => true]);
        $labTest = LabTest::create([
            'lab_id' => $lab->id,
            'name' => 'CBC',
            'price' => 15000,
            'is_active' => true,
        ]);

        $labRes = $this->actingAs($patient, 'sanctum')
            ->postJson('/api/orders', [
                'service_type' => 'lab',
                'assigned_lab_id' => $labUser->id,
                'subtotal' => 1,
                'extra_fee' => 0,
                'total_price' => 1,
                'payment_method' => 'cash',
                'items' => [
                    [
                        'id' => $labTest->id,
                        'name' => 'CBC',
                        'price' => 1,
                        'quantity' => 1,
                        'extra_data' => ['type' => 'test', 'test_id' => $labTest->id, 'lab_id' => $labUser->id],
                    ],
                ],
            ])
            ->assertCreated();

        $labOrder = Order::findOrFail($labRes->json('order.id'));
        $this->assertSame(15000.0, (float) $labOrder->subtotal);
        $this->assertSame(15000.0, (float) $labOrder->total_price);
    }

    public function test_wayl_create_link_enforces_order_ownership_and_amount_and_cash_confirm_blocks_patients(): void
    {
        Config::set('services.wayl.api_key', 'wayl_test_key');
        Config::set('services.wayl.base_url', 'https://api.thewayl.com');

        $owner = $this->makeUser('patient', '07504445566');
        $attacker = $this->makeUser('patient', '07505556677');

        $order = Order::create([
            'patient_id' => $owner->id,
            'service_type' => 'lab',
            'subtotal' => 40000,
            'extra_fee' => 0,
            'total_price' => 40000,
            'status' => 'pending',
            'payment_status' => 'pending',
            'payment_method' => 'Wayl Online',
        ]);

        // Attacker cannot link Wayl payment to owner's order
        $this->actingAs($attacker, 'sanctum')
            ->postJson('/api/payments/wayl/create-link', [
                'amount' => 40000,
                'order_id' => $order->id,
            ])
            ->assertForbidden();

        // Owner cannot create underpaid Wayl link for 40,000 IQD order
        $this->actingAs($owner, 'sanctum')
            ->postJson('/api/payments/wayl/create-link', [
                'amount' => 1000,
                'order_id' => $order->id,
            ])
            ->assertStatus(422);

        // Patient cannot self-confirm a cash intent
        $tx = Transaction::create([
            'reference' => 'txn_cash_self_test',
            'intent_id' => 'pi_cash_self_test',
            'user_id' => $owner->id,
            'amount' => 40000,
            'currency' => 'IQD',
            'status' => 'pending',
            'method' => 'cash',
        ]);

        $this->actingAs($owner, 'sanctum')
            ->postJson('/api/payments/confirm', ['paymentIntentId' => $tx->intent_id])
            ->assertForbidden();
    }

    public function test_rbac_hardening_prevents_role_escalation_and_admin_blocking(): void
    {
        $admin = $this->makeUser('admin', '07500000001');
        $userManager = $this->makeUser('staff', '07500000002', ['manage_users']);
        $moderator = $this->makeUser('moderator', '07500000003');
        $patient = $this->makeUser('patient', '07500000004');

        // manage_users staff cannot promote patient to staff/moderator
        $this->actingAs($userManager, 'sanctum')
            ->putJson("/api/admin/users/{$patient->id}", [
                'name' => $patient->name,
                'phone' => $patient->phone,
                'role' => 'staff',
            ])
            ->assertForbidden();

        // manage_users staff cannot block admin via /api/admin/patients/{id}/toggle-block
        $this->actingAs($userManager, 'sanctum')
            ->patchJson("/api/admin/patients/{$admin->id}/toggle-block")
            ->assertNotFound();

        // moderator cannot access driver fleet / profiles
        $this->actingAs($moderator, 'sanctum')
            ->getJson('/api/admin/drivers')
            ->assertForbidden();
    }

    public function test_ai_clinical_proxy_requires_auth_and_returns_parsed_json(): void
    {
        $this->postJson('/api/ai/clinical-generate', ['prompt' => 'Test'])
            ->assertUnauthorized();

        Config::set('services.gemini.key', 'test-gemini-key');
        Http::fake([
            'https://generativelanguage.googleapis.com/*' => Http::response([
                'candidates' => [[
                    'content' => [
                        'parts' => [[
                            'text' => '{"title":"Paracetamol","summary":"Pain relief"}',
                        ]],
                    ],
                ]],
            ], 200),
        ]);

        $patient = $this->makeUser('patient', '07506667788');
        $this->actingAs($patient, 'sanctum')
            ->postJson('/api/ai/clinical-generate', ['prompt' => 'Explain Paracetamol'])
            ->assertOk()
            ->assertJsonPath('data.title', 'Paracetamol')
            ->assertJsonPath('data.summary', 'Pain relief');
    }

    public function test_staff_auth_blocks_rejected_users_and_admin_web_login(): void
    {
        $rejectedDoctor = $this->makeUser('doctor', '07508889900', null, 'rejected');
        $admin = $this->makeUser('admin', '07508889901', null, 'approved');

        $this->post('/staff/login', [
            'phone' => '07508889900',
            'password' => 'secret123',
        ])->assertSessionHasErrors('phone');
        $this->assertGuest();

        $this->post('/staff/login', [
            'phone' => '07508889901',
            'password' => 'secret123',
        ])->assertSessionHasErrors('phone');
        $this->assertGuest();
    }
}
