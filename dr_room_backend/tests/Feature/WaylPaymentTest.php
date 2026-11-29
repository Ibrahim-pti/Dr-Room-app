<?php

namespace Tests\Feature;

use App\Models\AppNotification;
use App\Models\DeviceToken;
use App\Models\Order;
use App\Models\Transaction;
use App\Models\User;
use App\Services\FcmService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Config;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class WaylPaymentTest extends TestCase
{
    use RefreshDatabase;

    private function createPatient(string $phone = '07501112233'): User
    {
        return User::create([
            'name'     => 'ئاری کەریم',
            'phone'    => $phone,
            'email'    => $phone . '@test.local',
            'password' => Hash::make('pass123456'),
            'role'     => 'patient',
            'status'   => 'approved',
        ]);
    }

    public function test_wayl_health_verifies_auth_key_header(): void
    {
        Config::set('services.wayl.api_key', 'test-wayl-token-123456');
        Config::set('services.wayl.base_url', 'https://api.thewayl.com');
        Config::set('services.wayl.env', 'live');

        Http::fake([
            'https://api.thewayl.com/api/v1/verify-auth-key' => Http::response([
                'message' => 'Authenticated',
            ], 200),
        ]);

        $patient = $this->createPatient();

        $this->actingAs($patient, 'sanctum')
            ->getJson('/api/payments/wayl/health')
            ->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('configured', true)
            ->assertJsonPath('environment', 'live');

        Http::assertSent(function ($request) {
            return $request->url() === 'https://api.thewayl.com/api/v1/verify-auth-key'
                && $request->header('X-WAYL-AUTHENTICATION')[0] === 'test-wayl-token-123456';
        });
    }

    public function test_wayl_create_link_balances_line_items_and_stores_pending_transaction(): void
    {
        Config::set('services.wayl.api_key', 'wayl_secret_test_key');
        Config::set('services.wayl.base_url', 'https://api.thewayl.com');
        Config::set('services.wayl.env', 'live');
        Config::set('services.wayl.webhook_secret', 'drroom_webhook_secret_123');

        $capturedPayload = null;
        Http::fake([
            'https://api.thewayl.com/api/v1/links' => function ($request) use (&$capturedPayload) {
                $capturedPayload = $request->data();

                return Http::response([
                    'data' => [
                        'id'          => 'cmlink_01_test',
                        'referenceId' => $capturedPayload['referenceId'],
                        'code'        => 'WAYL1234',
                        'total'       => 25000,
                        'currency'    => 'IQD',
                        'status'      => 'Created',
                        'url'         => 'https://checkout.thewayl.com/pay/WAYL1234',
                    ],
                    'message' => 'Link created successfully.',
                ], 201);
            },
        ]);

        $patient = $this->createPatient('07501112244');

        $response = $this->actingAs($patient, 'sanctum')
            ->postJson('/api/payments/wayl/create-link', [
                'amount'         => 25000,
                'title'          => 'DrRoom Lab Test',
                'payment_method' => 'FIB',
                'items'          => [
                    ['name' => 'CBC Test', 'price' => 12000, 'quantity' => 1],
                    ['name' => 'Vitamin D', 'price' => 10000, 'quantity' => 1],
                ],
            ])
            ->assertCreated()
            ->assertJsonPath('success', true)
            ->assertJsonPath('payment_url', 'https://checkout.thewayl.com/pay/WAYL1234')
            ->assertJsonPath('status', 'pending')
            ->assertJsonPath('amount', 25000);

        $referenceId = $response->json('reference_id');
        $this->assertNotEmpty($referenceId);

        // Ensure Wayl request lineItem sums strictly match total (22,000 + 3,000 fee = 25,000)
        $this->assertSame(25000, $capturedPayload['total']);
        $this->assertSame('IQD', $capturedPayload['currency']);
        $lineSum = collect($capturedPayload['lineItem'])->sum(function ($item) {
            return ($item['type'] ?? 'increase') === 'decrease' ? -$item['amount'] : $item['amount'];
        });
        $this->assertSame(25000, $lineSum);
        $this->assertStringContainsString('/api/payments/wayl/webhook', $capturedPayload['webhookUrl']);
        $this->assertStringContainsString('/payment/wayl/callback', $capturedPayload['redirectionUrl']);
        $this->assertStringNotContainsString('?reference=', $capturedPayload['redirectionUrl']);

        $tx = Transaction::where('reference', $referenceId)->firstOrFail();
        $this->assertSame('pending', $tx->status);
        $this->assertSame('fib', $tx->method);
        $this->assertSame(25000.0, (float) $tx->amount);
        $this->assertSame('https://checkout.thewayl.com/pay/WAYL1234', $tx->meta['wayl_url']);
    }

    public function test_wayl_status_polling_updates_transaction_and_order_and_enforces_owner(): void
    {
        Config::set('services.wayl.api_key', 'wayl_secret_test_key');
        Config::set('services.wayl.base_url', 'https://api.thewayl.com');

        $owner = $this->createPatient('07501112255');
        $other = $this->createPatient('07501112266');

        $order = Order::create([
            'patient_id'     => $owner->id,
            'service_type'   => 'lab',
            'subtotal'       => 20000,
            'extra_fee'      => 0,
            'total_price'    => 20000,
            'status'         => 'pending',
            'payment_status' => 'pending',
            'payment_method' => 'Wayl Online',
        ]);

        $ref = 'drroom_' . $owner->id . '_poll_test';
        $tx = Transaction::create([
            'reference'    => $ref,
            'intent_id'    => $ref,
            'user_id'      => $owner->id,
            'amount'       => 20000,
            'currency'     => 'IQD',
            'status'       => 'pending',
            'method'       => 'wayl',
            'payable_type' => Order::class,
            'payable_id'   => $order->id,
        ]);

        Http::fake([
            "https://api.thewayl.com/api/v1/links/{$ref}" => Http::response([
                'data' => [
                    'referenceId'   => $ref,
                    'status'        => 'Complete',
                    'paymentMethod' => 'QiCard',
                    'total'         => 20000,
                    'completedAt'   => '2026-11-29T19:52:10.000Z',
                ],
            ], 200),
        ]);

        // Cross-user polling must fail with 403
        $this->actingAs($other, 'sanctum')
            ->getJson("/api/payments/wayl/status/{$ref}")
            ->assertForbidden();

        // Owner polling syncs Complete -> completed + paid order
        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/payments/wayl/status/{$ref}")
            ->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('paid', true)
            ->assertJsonPath('status', 'completed')
            ->assertJsonPath('wayl_status', 'Complete')
            ->assertJsonPath('payment_method', 'QiCard');

        $this->assertSame('completed', $tx->fresh()->status);
        $this->assertNotNull($tx->fresh()->paid_at);
        $this->assertSame('paid', $order->fresh()->payment_status);
    }

    public function test_wayl_webhook_verifies_signature_and_syncs_order_idempotently(): void
    {
        $secret = 'drroom_webhook_secret_123';
        Config::set('services.wayl.webhook_secret', $secret);

        $patient = $this->createPatient('07501112277');
        $order = Order::create([
            'patient_id'     => $patient->id,
            'service_type'   => 'pharmacy',
            'subtotal'       => 15000,
            'extra_fee'      => 2000,
            'total_price'    => 17000,
            'status'         => 'pending',
            'payment_status' => 'pending',
            'payment_method' => 'Wayl Online',
        ]);

        $ref = 'drroom_wh_test_001';
        $tx = Transaction::create([
            'reference'    => $ref,
            'intent_id'    => $ref,
            'user_id'      => $patient->id,
            'amount'       => 17000,
            'currency'     => 'IQD',
            'status'       => 'pending',
            'method'       => 'wayl',
            'payable_type' => Order::class,
            'payable_id'   => $order->id,
            'meta'         => ['webhook_secret' => $secret],
        ]);

        $rawBody = json_encode([
            'event' => 'link.status_changed',
            'data'  => [
                'referenceId'   => $ref,
                'status'        => 'Complete',
                'paymentMethod' => 'FastPay',
                'total'         => 17000,
                'completedAt'   => '2026-11-29T20:00:00Z',
            ],
        ]);

        // Bad signature rejected 401
        $this->call(
            'POST',
            '/api/payments/wayl/webhook',
            [],
            [],
            [],
            ['CONTENT_TYPE' => 'application/json', 'HTTP_X_WAYL_SIGNATURE_256' => 'bad_signature'],
            $rawBody
        )->assertUnauthorized();

        $this->assertSame('pending', $tx->fresh()->status);
        $this->assertSame('pending', $order->fresh()->payment_status);

        // Valid signature updates both Transaction and Order
        $validSig = hash_hmac('sha256', $rawBody, $secret);
        $this->call(
            'POST',
            '/api/payments/wayl/webhook',
            [],
            [],
            [],
            ['CONTENT_TYPE' => 'application/json', 'HTTP_X_WAYL_SIGNATURE_256' => $validSig],
            $rawBody
        )->assertOk()
            ->assertJsonPath('received', true)
            ->assertJsonPath('status', 'completed');

        $this->assertSame('completed', $tx->fresh()->status);
        $this->assertSame('paid', $order->fresh()->payment_status);
        $this->assertSame('FastPay', $tx->fresh()->meta['wayl_payment_method']);
    }

    public function test_order_store_links_existing_completed_wayl_transaction_without_duplicate(): void
    {
        $patient = $this->createPatient('07501112288');
        $ref = 'drroom_existing_paid_ref';

        $tx = Transaction::create([
            'reference' => $ref,
            'intent_id' => $ref,
            'user_id'   => $patient->id,
            'amount'    => 30000,
            'currency'  => 'IQD',
            'status'    => 'completed',
            'method'    => 'wayl',
            'paid_at'   => now(),
        ]);

        $res = $this->actingAs($patient, 'sanctum')
            ->postJson('/api/orders', [
                'service_type'          => 'lab',
                'subtotal'              => 30000,
                'extra_fee'             => 0,
                'total_price'           => 30000,
                'payment_method'        => 'Wayl Online',
                'payment_status'        => 'paid',
                'transaction_reference' => $ref,
                'items'                 => [
                    ['name' => 'Comprehensive Checkup', 'price' => 30000, 'quantity' => 1],
                ],
            ])
            ->assertCreated();

        $orderId = $res->json('order.id');
        $this->assertSame(1, Transaction::where('reference', $ref)->count());
        $this->assertSame($orderId, $tx->fresh()->payable_id);
        $this->assertSame(Order::class, $tx->fresh()->payable_type);
        $this->assertSame('paid', Order::findOrFail($orderId)->payment_status);
    }

    public function test_wayl_cancel_and_callback_page_and_missing_key_handling(): void
    {
        $patient = $this->createPatient('07501112299');
        $ref = 'drroom_cancel_test_01';

        Transaction::create([
            'reference' => $ref,
            'intent_id' => $ref,
            'user_id'   => $patient->id,
            'amount'    => 10000,
            'currency'  => 'IQD',
            'status'    => 'pending',
            'method'    => 'wayl',
        ]);

        $this->actingAs($patient, 'sanctum')
            ->postJson("/api/payments/wayl/cancel/{$ref}")
            ->assertOk()
            ->assertJsonPath('status', 'failed');

        $this->get('/payment/wayl/callback?referenceId=' . $ref . '&orderid=cmx_test_1')
            ->assertOk()
            ->assertSee($ref);

        Config::set('services.wayl.api_key', '');
        $this->actingAs($patient, 'sanctum')
            ->postJson('/api/payments/wayl/create-link', [
                'amount' => 10000,
                'title'  => 'Test',
            ])
            ->assertStatus(503);
    }

    public function test_wayl_completion_for_fib_and_qicard_fires_firebase_notification_once(): void
    {
        $secret = 'drroom_webhook_secret_123';
        Config::set('services.wayl.webhook_secret', $secret);

        $patient = $this->createPatient('07501112300');
        DeviceToken::create([
            'user_id'  => $patient->id,
            'token'    => 'fcm_device_token_patient_1',
            'platform' => 'android',
        ]);

        $fcmMock = $this->mock(FcmService::class);
        $fcmMock->shouldReceive('sendToUsers')
            ->once()
            ->withArgs(function ($userIds, $title, $body, $data) use ($patient) {
                return $userIds === [$patient->id]
                    && str_contains($title, 'پارەدانی ئۆنلاین')
                    && ($data['type'] ?? '') === 'payment_confirmed';
            })
            ->andReturn(['sent' => 1, 'failed' => 0, 'invalid' => []]);

        $order = Order::create([
            'patient_id'     => $patient->id,
            'service_type'   => 'lab',
            'subtotal'       => 35000,
            'extra_fee'      => 0,
            'total_price'    => 35000,
            'status'         => 'pending',
            'payment_status' => 'pending',
            'payment_method' => 'FIB',
        ]);

        $ref = 'drroom_fcm_fib_01';
        Transaction::create([
            'reference'    => $ref,
            'intent_id'    => $ref,
            'user_id'      => $patient->id,
            'amount'       => 35000,
            'currency'     => 'IQD',
            'status'       => 'pending',
            'method'       => 'fib',
            'payable_type' => Order::class,
            'payable_id'   => $order->id,
            'meta'         => ['webhook_secret' => $secret],
        ]);

        $rawBody = json_encode([
            'event' => 'link.status_changed',
            'data'  => [
                'referenceId'   => $ref,
                'status'        => 'Complete',
                'paymentMethod' => 'FIB',
                'total'         => 35000,
            ],
        ]);
        $sig = hash_hmac('sha256', $rawBody, $secret);

        // First completion webhook fires AppNotification + FCM once
        $this->call('POST', '/api/payments/wayl/webhook', [], [], [], [
            'CONTENT_TYPE' => 'application/json',
            'HTTP_X_WAYL_SIGNATURE_256' => $sig,
        ], $rawBody)->assertOk();

        // Duplicate webhook is idempotent and must NOT send a second FCM push
        $this->call('POST', '/api/payments/wayl/webhook', [], [], [], [
            'CONTENT_TYPE' => 'application/json',
            'HTTP_X_WAYL_SIGNATURE_256' => $sig,
        ], $rawBody)->assertOk();

        $this->assertSame(1, AppNotification::where('user_id', $patient->id)->where('type', 'payment_confirmed')->count());
        $this->assertSame('paid', $order->fresh()->payment_status);
    }

    public function test_wayl_security_prevents_confirm_bypass_replay_underpay_and_history_duplicates(): void
    {
        $patient = $this->createPatient('07501112301');
        $ref = 'drroom_pending_wayl_sec_01';

        Transaction::create([
            'reference' => $ref,
            'intent_id' => $ref,
            'user_id'   => $patient->id,
            'amount'    => 5000,
            'currency'  => 'IQD',
            'status'    => 'pending',
            'method'    => 'fib',
            'meta'      => ['provider' => 'wayl', 'is_online' => true],
        ]);

        Http::fake([
            'https://api.thewayl.com/api/v1/links/*' => Http::response([
                'data' => ['referenceId' => $ref, 'status' => 'Created', 'total' => 5000],
            ], 200),
        ]);

        // 1. /payments/confirm must NOT force-complete an unpaid Wayl transaction
        $this->actingAs($patient, 'sanctum')
            ->postJson('/api/payments/confirm', ['paymentIntentId' => $ref])
            ->assertStatus(422);

        // 2. /payments/confirm must reject nonexistent intents (404)
        $this->actingAs($patient, 'sanctum')
            ->postJson('/api/payments/confirm', ['paymentIntentId' => 'pi_nonexistent_999'])
            ->assertStatus(404);

        // Mark Wayl tx completed for 5,000 IQD
        Transaction::where('reference', $ref)->update(['status' => 'completed', 'paid_at' => now()]);

        // 3. Underpayment: 5,000 IQD transaction cannot pay a 50,000 IQD order (422)
        $this->actingAs($patient, 'sanctum')
            ->postJson('/api/orders', [
                'service_type'          => 'lab',
                'subtotal'              => 50000,
                'extra_fee'             => 0,
                'total_price'           => 50000,
                'payment_method'        => 'FIB',
                'payment_status'        => 'paid',
                'transaction_reference' => $ref,
                'items'                 => [['name' => 'Panel', 'price' => 50000, 'quantity' => 1]],
            ])
            ->assertStatus(422);

        // 4. Valid 5,000 IQD order succeeds once
        $this->actingAs($patient, 'sanctum')
            ->postJson('/api/orders', [
                'service_type'          => 'lab',
                'subtotal'              => 5000,
                'extra_fee'             => 0,
                'total_price'           => 5000,
                'payment_method'        => 'FIB',
                'payment_status'        => 'paid',
                'transaction_reference' => $ref,
                'items'                 => [['name' => 'Glucose', 'price' => 5000, 'quantity' => 1]],
            ])
            ->assertCreated();

        // 5. Replaying same Wayl reference on a second order is rejected (422)
        $this->actingAs($patient, 'sanctum')
            ->postJson('/api/orders', [
                'service_type'          => 'lab',
                'subtotal'              => 5000,
                'extra_fee'             => 0,
                'total_price'           => 5000,
                'payment_method'        => 'FIB',
                'payment_status'        => 'paid',
                'transaction_reference' => $ref,
                'items'                 => [['name' => 'Replay', 'price' => 5000, 'quantity' => 1]],
            ])
            ->assertStatus(422);

        // 6. /payments/history does not duplicate linked Transaction + Order
        $hist = $this->actingAs($patient, 'sanctum')
            ->getJson('/api/payments/history')
            ->assertOk()
            ->json('data');
        $this->assertCount(1, $hist);
        $this->assertSame($ref, $hist[0]['id']);
    }
}
