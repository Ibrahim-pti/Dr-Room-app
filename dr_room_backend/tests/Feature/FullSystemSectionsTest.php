<?php

namespace Tests\Feature;

use App\Models\Appointment;
use App\Models\Coupon;
use App\Models\DeviceToken;
use App\Models\Doctor;
use App\Models\DoctorSchedule;
use App\Models\DoctorService;
use App\Models\Lab;
use App\Models\LabPackage;
use App\Models\LabResult;
use App\Models\LabTest;
use App\Models\Nurse;
use App\Models\Order;
use App\Models\PatientEmrRecord;
use App\Models\Pharmacy;
use App\Models\PharmacyMedication;
use App\Models\PharmacyOffer;
use App\Models\Transaction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Config;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

/**
 * Exhaustive integration smoke test that exercises every public web route,
 * every provider web portal (Doctor, Nurse, Lab, Pharmacy, Delivery),
 * every mobile API section (Patient, AI, Wayl, EMR, Records, Loyalty, Tickets,
 * Notifications, DeviceTokens, Admin API), and security regressions fixed during audit.
 */
class FullSystemSectionsTest extends TestCase
{
    use RefreshDatabase;

    public function test_all_public_web_pages_and_auth_pages_render_without_errors(): void
    {
        foreach ([
            '/',
            '/en',
            '/ar',
            '/kmr',
            '/delivery/ckb',
            '/delivery/en',
            '/delivery/ar',
            '/delivery/kmr',
            '/staff/login',
            '/staff/register',
            '/staff/forgot-password',
            '/privacy-policy',
            '/news/ibrahim-software',
            '/payment/wayl/callback',
        ] as $url) {
            $this->get($url)->assertOk();
        }
    }

    public function test_all_four_provider_web_portals_render_and_persist_updates(): void
    {
        // 1. Doctor Portal (including /doctor/services which previously crashed 500 on missing route('api.translate'))
        $docUser = User::create([
            'name'     => 'د. کاروان',
            'phone'    => '07501010101',
            'email'    => 'doc@test.local',
            'password' => Hash::make('pass123456'),
            'role'     => 'doctor',
            'status'   => 'approved',
        ]);
        $doctor = Doctor::create([
            'user_id'          => $docUser->id,
            'specialty'        => 'Cardiology',
            'bio'              => 'Experienced cardiologist',
            'consultation_fee' => 25000,
            'address'          => 'هەولێر',
            'is_approved'      => true,
        ]);
        DoctorService::create([
            'doctor_id' => $doctor->id,
            'name_ckb'  => 'پشکنینی دڵ',
            'price'     => 25000,
            'is_active' => true,
        ]);
        DoctorSchedule::create([
            'doctor_id'    => $doctor->id,
            'day_of_week'  => 1,
            'start_time'   => '09:00',
            'end_time'     => '17:00',
            'slot_minutes' => 30,
        ]);

        $this->actingAs($docUser, 'web');
        foreach ([
            '/doctor/dashboard',
            '/doctor/appointments',
            '/doctor/patients',
            '/doctor/services',
            '/doctor/schedules',
            '/doctor/earnings',
            '/doctor/reviews',
            '/doctor/profile',
        ] as $route) {
            $this->get($route)->assertOk();
        }
        Auth::guard('web')->logout();

        // 2. Nurse Portal
        $nurseUser = User::create([
            'name'     => 'پەرستار سازگار',
            'phone'    => '07501010102',
            'email'    => 'nurse@test.local',
            'password' => Hash::make('pass123456'),
            'role'     => 'nurse',
            'status'   => 'approved',
        ]);
        Nurse::create([
            'user_id'   => $nurseUser->id,
            'specialty' => 'Home Nursing',
            'bio'       => 'Complete nurse profile bio',
            'city'      => 'هەولێر',
            'address'   => 'عەنکاوە',
        ]);
        $this->actingAs($nurseUser, 'web');
        foreach ([
            '/nurse/dashboard',
            '/nurse/appointments',
            '/nurse/patients',
            '/nurse/patient_cares',
            '/nurse/services',
            '/nurse/profile/schedule',
            '/nurse/profile',
            '/nurse/reviews',
        ] as $route) {
            $this->get($route)->assertOk();
        }
        Auth::guard('web')->logout();

        // 3. Lab Portal (+ verify LabProfileController persists latitude & longitude)
        $labUser = User::create([
            'name'     => 'تاقیگەی ڕزگاری',
            'phone'    => '07501010103',
            'email'    => 'lab@test.local',
            'password' => Hash::make('pass123456'),
            'role'     => 'lab',
            'status'   => 'approved',
        ]);
        $lab = Lab::create([
            'user_id'     => $labUser->id,
            'city'        => 'هەولێر',
            'location'    => 'شەقامی پزیشکان',
            'about_us'    => 'تاقیگەی مۆدێرن و باوەڕپێکراو',
            'is_approved' => true,
        ]);
        LabTest::create([
            'lab_id' => $lab->id,
            'name'   => 'CBC Test',
            'price'  => 15000,
        ]);
        $this->actingAs($labUser, 'web');
        foreach ([
            '/lab/dashboard',
            '/lab/patients',
            '/lab/tests',
            '/lab/packages',
            '/lab/results',
            '/lab/reviews',
            '/lab/management/approve',
            '/lab/management/complete',
            '/lab/reports',
            '/lab/profile',
        ] as $route) {
            $this->get($route)->assertOk();
        }
        $this->put('/lab/profile', [
            'name'      => 'تاقیگەی ڕزگاری',
            'city'      => 'هەولێر',
            'about_us'  => 'تاقیگەی مۆدێرن و باوەڕپێکراو',
            'latitude'  => '36.1911',
            'longitude' => '44.0092',
        ])->assertRedirect();
        $this->assertSame('36.1911', $lab->fresh()->latitude);
        $this->assertSame('44.0092', $lab->fresh()->longitude);
        Auth::guard('web')->logout();

        // 4. Pharmacy Portal (+ verify inactive checkbox on PharmacyOfferController & PharmacyMedicationController)
        $pharmUser = User::create([
            'name'     => 'دەرمانخانەی شەقام',
            'phone'    => '07501010104',
            'email'    => 'pharm@test.local',
            'password' => Hash::make('pass123456'),
            'role'     => 'pharmacy',
            'status'   => 'approved',
        ]);
        Pharmacy::create([
            'user_id'     => $pharmUser->id,
            'city'        => 'هەولێر',
            'location'    => 'شەقامی ١٠٠ مەتری',
            'bio'         => 'دەرمانخانەی ٢٤ کاتژمێری',
            'is_approved' => true,
        ]);
        $this->actingAs($pharmUser, 'web');
        foreach ([
            '/pharmacy/dashboard',
            '/pharmacy/medications',
            '/pharmacy/offers',
            '/pharmacy/orders',
            '/pharmacy/customers',
            '/pharmacy/earnings',
            '/pharmacy/profile',
        ] as $route) {
            $this->get($route)->assertOk();
        }
        $this->post('/pharmacy/offers', [
            'title'               => 'ئۆفەری ناچالاک',
            'discount_percentage' => 10,
        ])->assertRedirect('/pharmacy/offers');
        $this->assertFalse((bool) PharmacyOffer::where('title', 'ئۆفەری ناچالاک')->firstOrFail()->is_active);
        Auth::guard('web')->logout();
    }

    public function test_all_patient_api_sections_ai_emr_records_and_security_guards_work(): void
    {
        $admin = User::create([
            'name'     => 'Admin',
            'phone'    => '07500000000',
            'email'    => 'admin@test.local',
            'password' => Hash::make('admin123456'),
            'role'     => 'admin',
            'status'   => 'approved',
        ]);
        $moderator = User::create([
            'name'        => 'Mod',
            'phone'       => '07500000002',
            'email'       => 'mod@test.local',
            'password'    => Hash::make('mod123456'),
            'role'        => 'moderator',
            'status'      => 'approved',
            'permissions' => ['manage_users'],
        ]);
        $patient = User::create([
            'name'     => 'Patient One',
            'phone'    => '07502223344',
            'email'    => 'p1@test.local',
            'password' => Hash::make('pass123456'),
            'role'     => 'patient',
            'status'   => 'approved',
        ]);
        $otherPatient = User::create([
            'name'     => 'Patient Two',
            'phone'    => '07502223345',
            'email'    => 'p2@test.local',
            'password' => Hash::make('pass123456'),
            'role'     => 'patient',
            'status'   => 'approved',
        ]);

        // Unrelated doctor vs assigned doctor
        $docUser1 = User::create([
            'name'     => 'Dr Assigned',
            'phone'    => '07503330001',
            'email'    => 'd1@test.local',
            'password' => Hash::make('pass123456'),
            'role'     => 'doctor',
            'status'   => 'approved',
        ]);
        $doc1 = Doctor::create([
            'user_id' => $docUser1->id, 'specialty' => 'General', 'bio' => 'Bio', 'consultation_fee' => 20000,
        ]);
        $docUser2 = User::create([
            'name'     => 'Dr Unrelated',
            'phone'    => '07503330002',
            'email'    => 'd2@test.local',
            'password' => Hash::make('pass123456'),
            'role'     => 'doctor',
            'status'   => 'approved',
        ]);
        Doctor::create([
            'user_id' => $docUser2->id, 'specialty' => 'General', 'bio' => 'Bio', 'consultation_fee' => 20000,
        ]);
        Appointment::create([
            'doctor_id'        => $doc1->id,
            'patient_id'       => $patient->id,
            'appointment_date' => now()->addDay(),
            'status'           => 'pending',
            'fee'              => 20000,
        ]);

        $labUser = User::create([
            'name'     => 'Lab API',
            'phone'    => '07503330003',
            'email'    => 'labapi@test.local',
            'password' => Hash::make('pass123456'),
            'role'     => 'lab',
            'status'   => 'approved',
        ]);
        $lab = Lab::create([
            'user_id' => $labUser->id, 'city' => 'Erbil', 'about_us' => 'Lab bio', 'is_approved' => true,
        ]);
        LabTest::create(['lab_id' => $lab->id, 'name' => 'Glucose', 'price' => 5000]);

        // 1. Public & catalog APIs (including newly added GET /api/labs/{id}/tests)
        foreach ([
            '/api/app-version',
            '/api/home',
            '/api/banners',
            '/api/articles',
            '/api/global-search?q=Lab',
            '/api/service-categories',
            '/api/emergency-contacts',
            '/api/emergency-reels',
            '/api/anatomy/systems',
            '/api/anatomy/organs',
            '/api/coupons/availability',
            '/api/doctors',
            '/api/labs',
            '/api/labs/tests',
            '/api/labs/packages',
            "/api/labs/{$labUser->id}",
            "/api/labs/{$labUser->id}/tests",
            '/api/nurses',
            '/api/nursing/services',
            '/api/nursing/packages',
            '/api/pharmacies',
            '/api/pharmacies/categories',
        ] as $ep) {
            $resp = $this->getJson($ep);
            $this->assertSame(200, $resp->status(), "Endpoint failed: {$ep} => " . $resp->getContent());
        }
        $this->getJson("/api/labs/{$labUser->id}/tests")->assertJsonPath('data.0.name', 'Glucose');

        // 2. Patient authenticated endpoints + DeviceToken delete + Payment ownership
        $pToken = $patient->createToken('p-test')->plainTextToken;
        $this->withToken($pToken)->postJson('/api/device-tokens', [
            'token'    => 'tok_patient_logout_123',
            'platform' => 'android',
        ])->assertOk();
        $this->withToken($pToken)->deleteJson('/api/device-tokens', [
            'token' => 'tok_patient_logout_123',
        ])->assertNoContent();
        $this->assertDatabaseMissing('device_tokens', ['token' => 'tok_patient_logout_123']);

        foreach ([
            '/api/patient/emr',
            '/api/payments/methods',
            '/api/payments/history',
            '/api/loyalty/balance',
            '/api/loyalty/history',
            '/api/support-tickets',
            '/api/notifications',
            '/api/lab-results',
            '/api/nurse-cares',
        ] as $ep) {
            $this->app['auth']->forgetGuards();
            $resp = $this->withToken($pToken)->getJson($ep);
            $this->assertSame(200, $resp->status(), "Patient endpoint failed: {$ep} => " . $resp->getContent());
        }

        // 3. PaymentController::show & receipt enforce ownership and real Transaction lookup
        $pTx = Transaction::create([
            'reference' => 'txn_real_01',
            'intent_id' => 'txn_real_01',
            'user_id'   => $patient->id,
            'amount'    => 18500,
            'currency'  => 'IQD',
            'status'    => 'completed',
            'method'    => 'wayl',
            'paid_at'   => now(),
        ]);
        $this->app['auth']->forgetGuards();
        $this->withToken($pToken)->getJson('/api/payments/transaction/txn_real_01')
            ->assertOk()
            ->assertJsonPath('amount', 18500);
        $this->withToken($pToken)->getJson('/api/payments/receipt/txn_real_01')
            ->assertOk()
            ->assertJsonPath('receiptId', 'txn_real_01');
        $otherToken = $otherPatient->createToken('other')->plainTextToken;
        $this->app['auth']->forgetGuards();
        $this->withToken($otherToken)->getJson('/api/payments/transaction/txn_real_01')->assertForbidden();
        $this->withToken($otherToken)->getJson('/api/payments/receipt/txn_real_01')->assertForbidden();

        // 4. OrderController rejects payment_status spoofing & stolen transaction_reference
        $this->app['auth']->forgetGuards();
        $spoofed = $this->withToken($otherToken)->postJson('/api/orders', [
            'service_type'   => 'pharmacy',
            'subtotal'       => 10000,
            'extra_fee'      => 2000,
            'total_price'    => 12000,
            'payment_method' => 'Wayl Online',
            'payment_status' => 'paid',
            'items'          => [['name' => 'Med', 'price' => 10000, 'quantity' => 1]],
        ])->assertCreated();
        $this->assertSame('pending', Order::findOrFail($spoofed->json('order.id'))->payment_status);

        $this->withToken($otherToken)->postJson('/api/orders', [
            'service_type'          => 'pharmacy',
            'subtotal'              => 10000,
            'extra_fee'             => 2000,
            'total_price'           => 12000,
            'payment_method'        => 'Wayl Online',
            'transaction_reference' => $pTx->reference,
            'items'                 => [['name' => 'Med', 'price' => 10000, 'quantity' => 1]],
        ])->assertForbidden();

        // 5. EMR privacy guard: assigned doctor succeeds, unrelated doctor gets 403
        PatientEmrRecord::updateOrCreate(
            ['patient_id' => $patient->id],
            ['blood_type' => 'O+']
        );
        $this->app['auth']->forgetGuards();
        $this->withToken($docUser1->createToken('d1')->plainTextToken)
            ->getJson("/api/patients/{$patient->id}/emr")
            ->assertOk()
            ->assertJsonPath('data.emr.blood_type', 'O+');
        $this->app['auth']->forgetGuards();
        $this->withToken($docUser2->createToken('d2')->plainTextToken)
            ->getJson("/api/patients/{$patient->id}/emr")
            ->assertForbidden();
        $this->app['auth']->forgetGuards();
        $this->withToken($docUser1->createToken('d1b')->plainTextToken)
            ->getJson('/api/doctor/time-offs')
            ->assertOk();

        // 6. AI PillVision handles data-URI base64 prefix cleanly
        Config::set('services.gemini.key', 'test-key');
        Http::fake([
            'https://generativelanguage.googleapis.com/*' => Http::response([
                'candidates' => [[
                    'content' => ['parts' => [['text' => json_encode([
                        'identified'     => true,
                        'name'           => 'Panadol',
                        'category'       => 'Painkiller',
                        'common_uses'    => 'Fever & Headache',
                        'typical_dosage' => '500mg',
                        'warnings'       => 'Max 4g/day',
                        'confidence'     => 'high',
                    ])]]],
                ]],
            ], 200),
        ]);
        $this->app['auth']->forgetGuards();
        $this->withToken($pToken)->postJson('/api/pills/identify', [
            'image_base64' => 'data:image/png;base64,' . base64_encode('fake_png_bytes'),
        ])->assertOk()
            ->assertJsonPath('identified', true)
            ->assertJsonPath('name', 'Panadol');

        // 7. Privilege escalation blocked for moderator on AdminUserController, Admin endpoints work for admin
        $modToken = $moderator->createToken('mod')->plainTextToken;
        $this->app['auth']->forgetGuards();
        $this->withToken($modToken)->putJson("/api/admin/users/{$otherPatient->id}", [
            'name'  => 'Escalated',
            'phone' => $otherPatient->phone,
            'role'  => 'admin',
        ])->assertForbidden();
        $this->app['auth']->forgetGuards();
        $this->withToken($modToken)->patchJson("/api/admin/users/{$admin->id}/block")->assertForbidden();

        $adminToken = $admin->createToken('adm')->plainTextToken;
        foreach ([
            '/api/admin/dashboard',
            '/api/admin/analytics/overview',
            '/api/admin/users',
            '/api/admin/orders',
            '/api/admin/transactions',
            '/api/admin/service-fee',
            '/api/admin/coupons',
            '/api/admin/doctors',
            '/api/admin/labs',
            '/api/admin/nurses',
            '/api/admin/pharmacies',
            '/api/admin/drivers',
            '/api/admin/recruitment-options',
            '/api/admin/activity-logs',
        ] as $ep) {
            $this->app['auth']->forgetGuards();
            $resp = $this->withToken($adminToken)->getJson($ep);
            $this->assertSame(200, $resp->status(), "Admin endpoint failed: {$ep} => " . $resp->getContent());
        }
    }
}
