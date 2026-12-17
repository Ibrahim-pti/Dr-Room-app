<?php

namespace Tests\Feature;

use App\Models\AppNotification;
use App\Models\Driver;
use App\Models\Nurse;
use App\Models\Order;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class NursingTeamPrescriptionFlowTest extends TestCase
{
    use RefreshDatabase;

    private function createPatient(): User
    {
        return User::create([
            'name' => 'Patient Karwan',
            'phone' => '07501112233',
            'email' => 'patient' . rand(100, 9999) . '@drroom.com',
            'role' => 'patient',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);
    }

    private function createWebNurse(string $name = 'Web Nurse Hawkar'): User
    {
        $user = User::create([
            'name' => $name,
            'phone' => '0750' . rand(1000000, 9999999),
            'email' => 'webnurse' . rand(100, 9999) . '@drroom.com',
            'role' => 'nurse',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);
        Nurse::create([
            'user_id' => $user->id,
            'specialty' => 'Home Care',
            'phone' => $user->phone,
            'city' => 'Erbil',
            'is_approved' => true,
            'is_available' => true,
        ]);
        return $user;
    }

    private function createDriverUser(string $applicantRole, ?string $notes = null, string $duty = 'available', string $name = 'Field Staff'): User
    {
        $user = User::create([
            'name' => $name,
            'phone' => '0750' . rand(1000000, 9999999),
            'email' => 'driver' . rand(100, 9999) . '@drroom.com',
            'role' => 'driver',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);

        Driver::create([
            'user_id' => $user->id,
            'city' => 'هەولێر',
            'vehicle_type' => 'car',
            'service_scope' => 'all',
            'applicant_role' => $notes ? 'phlebotomist' : $applicantRole,
            'notes' => $notes,
            'duty_status' => $duty,
            'current_lat' => 36.1911,
            'current_lng' => 44.0091,
        ]);

        return $user;
    }

    public function test_unassigned_nursing_prescription_broadcasts_and_allows_mobile_nurse_claim_with_resolved_url_and_notifications(): void
    {
        $patient = $this->createPatient();
        $webNurse = $this->createWebNurse();
        $mobileNurseOne = $this->createDriverUser('mobile_nurse', null, 'available', 'Nurse Sara');
        // Legacy notes-based mobile_nurse fallback should also receive team broadcasts
        $mobileNurseLegacy = $this->createDriverUser('phlebotomist', json_encode(['applicant_role' => 'mobile_nurse']), 'available', 'Nurse Aram');
        $courier = $this->createDriverUser('courier', null, 'available', 'Courier Ali');

        $createRes = $this->actingAs($patient, 'sanctum')->postJson('/api/orders', [
            'service_type' => 'nursing',
            'subtotal' => 15000,
            'extra_fee' => 0,
            'service_fee' => 0,
            'total_price' => 15000,
            'payment_method' => 'cash',
            'location_details' => 'گەڕەکی بەختیاری، هەولێر',
            'patient_details' => [
                'name' => 'Patient Karwan',
                'phone' => '07501112233',
                'patient_gender' => 'male',
                'lat' => 36.1930,
                'lng' => 44.0120,
            ],
            'items' => [
                [
                    'name' => 'داواکاری خزمەتگوزاری پەرستاری بە وێنەی ڕەچەتە',
                    'price' => 15000,
                    'quantity' => 1,
                    'extra_data' => [
                        'prescription_path' => 'prescriptions/rx-nurse-01.jpg',
                        'prescription_url' => 'prescriptions/rx-nurse-01.jpg',
                        'prescription_image' => 'prescriptions/rx-nurse-01.jpg',
                        'is_prescription' => true,
                        'type' => 'nursing_prescription',
                        'nurse_broadcast' => true,
                    ],
                ],
            ],
        ]);

        $createRes->assertStatus(201);
        $orderId = (int) $createRes->json('order.id');
        $order = Order::findOrFail($orderId);

        $this->assertSame('pending', $order->status);
        $this->assertNull($order->assigned_nurse_id);
        $this->assertNull($order->assigned_driver_id);

        // Broadcast notifications reach web nurse and both mobile nurses, NOT ordinary courier
        $this->assertDatabaseHas('app_notifications', [
            'user_id' => $webNurse->id,
            'type' => 'nurse_pool_order',
        ]);
        $this->assertDatabaseHas('app_notifications', [
            'user_id' => $mobileNurseOne->id,
            'type' => 'nurse_pool_order',
        ]);
        $this->assertDatabaseHas('app_notifications', [
            'user_id' => $mobileNurseLegacy->id,
            'type' => 'nurse_pool_order',
        ]);
        $this->assertDatabaseMissing('app_notifications', [
            'user_id' => $courier->id,
            'type' => 'nurse_pool_order',
        ]);

        // Mobile nurse dashboard exposes unassigned nursing order with resolved storage prescription_url
        $nurseDash = $this->actingAs($mobileNurseOne, 'sanctum')->getJson('/api/driver/dashboard');
        $nurseDash->assertOk();
        $available = collect($nurseDash->json('data.available_orders'));
        $poolItem = $available->firstWhere('id', $orderId);
        $this->assertNotNull($poolItem);
        $this->assertTrue($poolItem['is_nursing']);
        $this->assertStringContainsString('/storage/prescriptions/rx-nurse-01.jpg', $poolItem['prescription_url']);

        // Ordinary pharmacy/lab courier must NOT see nursing request in pool
        $courierDash = $this->actingAs($courier, 'sanctum')->getJson('/api/driver/dashboard');
        $courierDash->assertOk();
        $this->assertNull(collect($courierDash->json('data.available_orders'))->firstWhere('id', $orderId));

        // First mobile nurse accepts the request
        $claimRes = $this->actingAs($mobileNurseOne, 'sanctum')->postJson("/api/driver/orders/{$orderId}/claim");
        $claimRes->assertOk();
        $this->assertSame($mobileNurseOne->id, $claimRes->json('order.assigned_nurse_id'));
        $this->assertSame('accepted', $claimRes->json('order.delivery_status'));
        $this->assertSame('processing', $claimRes->json('order.status'));

        // Second nurse cannot claim an already-accepted request (409) and no longer sees it in pool
        $this->actingAs($mobileNurseLegacy, 'sanctum')
            ->postJson("/api/driver/orders/{$orderId}/claim")
            ->assertStatus(409);

        $secondDash = $this->actingAs($mobileNurseLegacy, 'sanctum')->getJson('/api/driver/dashboard');
        $this->assertNull(collect($secondDash->json('data.available_orders'))->firstWhere('id', $orderId));

        // Patient got acceptance notification naming the nurse
        $acceptNotif = AppNotification::where('user_id', $patient->id)
            ->where('type', 'order_update')
            ->latest('id')
            ->first();
        $this->assertNotNull($acceptNotif);
        $this->assertStringContainsString('Nurse Sara', $acceptNotif->message);

        // Mobile nurse progresses directly through on_the_way -> arrived -> delivered (skipping picked_up)
        $this->actingAs($mobileNurseOne, 'sanctum')
            ->postJson("/api/driver/orders/{$orderId}/status", ['delivery_status' => 'on_the_way'])
            ->assertOk();
        $onWayNotif = AppNotification::where('user_id', $patient->id)->latest('id')->first();
        $this->assertStringContainsString('پەرستار', $onWayNotif->title);
        $this->assertStringNotContainsString('شۆفێر', $onWayNotif->message);

        $this->actingAs($mobileNurseOne, 'sanctum')
            ->postJson("/api/driver/orders/{$orderId}/status", ['delivery_status' => 'arrived'])
            ->assertOk();
        $arrivedNotif = AppNotification::where('user_id', $patient->id)->latest('id')->first();
        $this->assertStringContainsString('پەرستار', $arrivedNotif->title);

        $this->actingAs($mobileNurseOne, 'sanctum')
            ->postJson("/api/driver/orders/{$orderId}/status", ['delivery_status' => 'delivered'])
            ->assertOk();
        $doneNotif = AppNotification::where('user_id', $patient->id)->latest('id')->first();
        $this->assertStringContainsString('پەرستاری تەواوکرا', $doneNotif->title);

        $order->refresh();
        $this->assertSame('completed', $order->status);
        $this->assertSame('paid', $order->payment_status);
        $this->assertSame('delivered', $order->delivery_status);
    }

    public function test_web_nurse_acceptance_removes_nursing_request_from_mobile_nurse_pool(): void
    {
        $patient = $this->createPatient();
        $webNurse = $this->createWebNurse('Web Nurse Daban');
        $mobileNurse = $this->createDriverUser('mobile_nurse', null, 'available', 'Mobile Nurse Alan');

        $createRes = $this->actingAs($patient, 'sanctum')->postJson('/api/orders', [
            'service_type' => 'nursing',
            'subtotal' => 15000,
            'extra_fee' => 0,
            'total_price' => 15000,
            'payment_method' => 'cash',
            'location_details' => 'ئەندازیاران، هەولێر',
            'items' => [
                [
                    'name' => 'داواکاری خزمەتگوزاری پەرستاری بە وێنەی ڕەچەتە',
                    'price' => 15000,
                    'quantity' => 1,
                    'extra_data' => [
                        'prescription_path' => 'prescriptions/rx-web.jpg',
                        'is_prescription' => true,
                        'type' => 'nursing_prescription',
                    ],
                ],
            ],
        ]);
        $createRes->assertStatus(201);
        $order = Order::findOrFail((int) $createRes->json('order.id'));

        $this->actingAs($webNurse, 'web')
            ->post(route('nurse.appointments.accept', $order), [
                'estimated_duration_minutes' => 45,
            ])
            ->assertRedirect();

        $order->refresh();
        $this->assertSame($webNurse->id, $order->assigned_nurse_id);
        $this->assertSame('processing', $order->status);

        $dash = $this->actingAs($mobileNurse, 'sanctum')->getJson('/api/driver/dashboard');
        $dash->assertOk();
        $this->assertNull(collect($dash->json('data.available_orders'))->firstWhere('id', $order->id));
    }

    public function test_web_nurse_reply_stores_staff_reply_notifies_patient_and_returns_in_prescription_replies(): void
    {
        $patient = $this->createPatient();
        $webNurse = $this->createWebNurse('Sarwar Nurse');
        $webNurse->update([
            'name_en' => 'Nurse Sarwar',
            'name_ar' => 'الممرض سرور',
            'name_kmr' => 'پەرستار سەروەر',
        ]);

        $createRes = $this->actingAs($patient, 'sanctum')->postJson('/api/orders', [
            'service_type' => 'nursing',
            'subtotal' => 15000,
            'extra_fee' => 0,
            'total_price' => 15000,
            'payment_method' => 'cash',
            'location_details' => 'گەڕەکی بەختیاری، هەولێر',
            'items' => [
                [
                    'name' => 'داواکاری خزمەتگوزاری پەرستاری بە وێنەی ڕەچەتە',
                    'price' => 15000,
                    'quantity' => 1,
                    'extra_data' => [
                        'prescription_path' => 'prescriptions/rx-reply.jpg',
                        'is_prescription' => true,
                        'type' => 'nursing_prescription',
                    ],
                ],
            ],
        ]);
        $createRes->assertStatus(201);
        $order = Order::findOrFail((int) $createRes->json('order.id'));

        $this->actingAs($webNurse, 'web')
            ->post(route('nurse.appointments.reply', $order), [
                'staff_reply' => 'پەرستار ئامادەیە بۆ سەردان، تکایە لە ماڵەوە بمێنەرەوە.',
            ])
            ->assertRedirect();

        $order->refresh();
        $this->assertSame($webNurse->id, $order->assigned_nurse_id);
        $this->assertSame('processing', $order->status);
        $this->assertSame('پەرستار ئامادەیە بۆ سەردان، تکایە لە ماڵەوە بمێنەرەوە.', $order->staff_reply);
        $this->assertSame($webNurse->id, $order->staff_reply_by);
        $this->assertNotNull($order->staff_reply_at);

        // Localized AppNotification created for patient
        $notif = \App\Models\AppNotification::where('user_id', $patient->id)
            ->where('type', 'staff_reply')
            ->latest('id')
            ->first();
        $this->assertNotNull($notif);
        $this->assertNotEmpty($notif->title_kmr);
        $this->assertNotEmpty($notif->title_ar);
        $this->assertNotEmpty($notif->title_en);
        $this->assertStringContainsString('پەرستار ئامادەیە بۆ سەردان', (string) $notif->message);

        // Verify /api/nursing/prescription-replies across locales
        $enReplies = $this->actingAs($patient, 'sanctum')->getJson('/api/nursing/prescription-replies?lang=en');
        $enReplies->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('total_replied', 1)
            ->assertJsonPath('data.0.order_id', $order->id)
            ->assertJsonPath('data.0.has_reply', true)
            ->assertJsonPath('data.0.staff_reply', 'پەرستار ئامادەیە بۆ سەردان، تکایە لە ماڵەوە بمێنەرەوە.')
            ->assertJsonPath('data.0.nurse_name', 'Nurse Sarwar');

        $arReplies = $this->actingAs($patient, 'sanctum')->getJson('/api/nursing/prescription-replies?lang=ar');
        $arReplies->assertOk()
            ->assertJsonPath('data.0.nurse_name', 'الممرض سرور');

        $kmrReplies = $this->actingAs($patient, 'sanctum')->getJson('/api/nursing/prescription-replies?lang=kmr');
        $kmrReplies->assertOk()
            ->assertJsonPath('data.0.nurse_name', 'پەرستار سەروەر');

        // Verify /api/orders/{id} exposes staff_reply & staff_reply_by_name
        $showRes = $this->actingAs($patient, 'sanctum')->getJson("/api/orders/{$order->id}?lang=en");
        $showRes->assertOk()
            ->assertJsonPath('data.staff_reply', 'پەرستار ئامادەیە بۆ سەردان، تکایە لە ماڵەوە بمێنەرەوە.')
            ->assertJsonPath('data.staff_reply_by_name', 'Nurse Sarwar');
    }

    public function test_mobile_nurse_can_reply_via_driver_api_and_claims_unassigned_nursing_order(): void
    {
        $patient = $this->createPatient();
        $mobileNurse = $this->createDriverUser('mobile_nurse', null, 'available', 'Mobile Nurse Alan');

        $createRes = $this->actingAs($patient, 'sanctum')->postJson('/api/orders', [
            'service_type' => 'nursing',
            'subtotal' => 20000,
            'extra_fee' => 0,
            'total_price' => 20000,
            'payment_method' => 'cash',
            'location_details' => 'شەقامی ١٠٠ مەتری، هەولێر',
            'items' => [
                [
                    'name' => 'داواکاری پەرستاری',
                    'price' => 20000,
                    'quantity' => 1,
                ],
            ],
        ]);
        $createRes->assertStatus(201);
        $order = Order::findOrFail((int) $createRes->json('order.id'));

        $replyRes = $this->actingAs($mobileNurse, 'sanctum')->postJson("/api/driver/orders/{$order->id}/reply?lang=en", [
            'staff_reply' => 'I have reviewed your prescription and will arrive in 20 minutes.',
        ]);
        $replyRes->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('order.staff_reply', 'I have reviewed your prescription and will arrive in 20 minutes.');

        $order->refresh();
        $this->assertSame($mobileNurse->id, $order->assigned_nurse_id);
        $this->assertSame($mobileNurse->id, $order->assigned_driver_id);
        $this->assertSame('processing', $order->status);
        $this->assertSame($mobileNurse->id, $order->staff_reply_by);
    }
}
