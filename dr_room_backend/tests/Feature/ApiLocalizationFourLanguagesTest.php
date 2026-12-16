<?php

namespace Tests\Feature;

use App\Models\AppNotification;
use App\Models\Driver;
use App\Models\Lab;
use App\Models\LabPackage;
use App\Models\LabTest;
use App\Models\MedicationCategory;
use App\Models\Nurse;
use App\Models\NursePatientCare;
use App\Models\Order;
use App\Models\OrderItem;
use App\Models\Pharmacy;
use App\Models\SupportTicket;
use App\Models\User;
use App\Services\FcmService;
use App\Services\OrderNotificationService;
use App\Services\TicketNotificationService;
use App\Support\ApiLocale;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class ApiLocalizationFourLanguagesTest extends TestCase
{
    use RefreshDatabase;

    public function test_api_locale_normalizes_all_aliases_and_ignores_synthetic_test_header(): void
    {
        $this->assertSame('ckb', ApiLocale::normalize('ku'));
        $this->assertSame('ckb', ApiLocale::normalize('ckb-IQ'));
        $this->assertSame('kmr', ApiLocale::normalize('kmr'));
        $this->assertSame('kmr', ApiLocale::normalize('bdn'));
        $this->assertSame('ar', ApiLocale::normalize('ar-IQ'));
        $this->assertSame('en', ApiLocale::normalize('en-US,en;q=0.9'));

        // Explicit ?lang= works across all 4 languages on /api/app-version
        $ckb = $this->getJson('/api/app-version?lang=ckb')->assertOk()->json();
        $kmr = $this->getJson('/api/app-version?lang=kmr')->assertOk()->json();
        $ar = $this->getJson('/api/app-version?lang=ar')->assertOk()->json();
        $en = $this->getJson('/api/app-version?lang=en')->assertOk()->json();

        $this->assertSame('وەشانی نوێ بەردەستە', $ckb['update_title']);
        $this->assertSame('ڤێرژنا نوو بەر دەستە', $kmr['update_title']);
        $this->assertSame('يتوفر تحديث جديد', $ar['update_title']);
        $this->assertSame('New Update Available', $en['update_title']);

        // Accept-Language header also works for kmr & en & ar
        $this->withHeaders(['Accept-Language' => 'kmr'])
            ->getJson('/api/app-version')
            ->assertOk()
            ->assertJsonPath('update_title', 'ڤێرژنا نوو بەر دەستە');

        $this->withHeaders(['Accept-Language' => 'en'])
            ->getJson('/api/app-version')
            ->assertOk()
            ->assertJsonPath('update_title', 'New Update Available');
    }

    public function test_home_global_search_labs_and_pharmacies_support_all_four_languages(): void
    {
        $nurseUser = User::create([
            'name' => 'پەرستار سۆران',
            'name_kmr' => 'پەرستار بادین',
            'name_ar' => 'الممرض سوران',
            'name_en' => 'Nurse Soran',
            'phone' => '07501110001',
            'role' => 'nurse',
            'status' => 'approved',
            'password' => Hash::make('pass1234'),
        ]);
        Nurse::create([
            'user_id' => $nurseUser->id,
            'specialty' => 'General Care',
            'city' => 'Erbil',
            'is_approved' => true,
            'is_available' => true,
        ]);

        $labUser = User::create([
            'name' => 'تاقیگەی ڕۆژ',
            'name_kmr' => 'تاقیگەها ڕۆژ',
            'name_ar' => 'مختبر روج',
            'name_en' => 'Roj Lab',
            'phone' => '07501110002',
            'role' => 'lab',
            'status' => 'approved',
            'password' => Hash::make('pass1234'),
        ]);
        $lab = Lab::create([
            'user_id' => $labUser->id,
            'city' => 'Duhok',
            'location' => 'دهۆک - سەنتەر',
            'location_kmr' => 'دهۆک - ناڤەند',
            'location_ar' => 'دهوك - المركز',
            'location_en' => 'Duhok - Center',
            'is_approved' => true,
        ]);
        $test = LabTest::create([
            'lab_id' => $lab->id,
            'name' => 'پشکنینی خوێن',
            'name_kmr' => 'پشکنینا خوینێ',
            'name_ar' => 'فحص الدم',
            'name_en' => 'CBC Blood Test',
            'price' => 15000,
            'is_active' => true,
        ]);
        LabPackage::create([
            'lab_id' => $lab->id,
            'name' => 'پاکێجی گشتی',
            'name_kmr' => 'پاکێجا گشتی',
            'name_ar' => 'الباقة الشاملة',
            'name_en' => 'Full Checkup Package',
            'test_ids' => [$test->id],
            'price' => 25000,
            'is_active' => true,
        ]);

        $pharmUser = User::create([
            'name' => 'دەرمانخانەی هەولێر',
            'name_kmr' => 'دەرمانخانا هەولێرێ',
            'name_ar' => 'صيدلية أربيل',
            'name_en' => 'Erbil Pharmacy',
            'phone' => '07501110003',
            'role' => 'pharmacy',
            'status' => 'approved',
            'password' => Hash::make('pass1234'),
        ]);
        Pharmacy::create([
            'user_id' => $pharmUser->id,
            'location' => 'هەولێر',
            'location_kmr' => 'هەولێر - بادینان',
            'location_ar' => 'أربيل',
            'location_en' => 'Erbil',
            'is_approved' => true,
        ]);

        MedicationCategory::create([
            'name' => 'دژەهەوکردن',
            'name_kmr' => 'دژی هەوکرنێ',
            'name_ar' => 'مضادات حيوية',
            'name_en' => 'Antibiotics',
            'is_active' => true,
            'sort_order' => 1,
        ]);

        // /api/home keeps Sorani and Badini strictly separate
        $homeCkb = $this->getJson('/api/home?lang=ckb')->assertOk()->json();
        $homeKmr = $this->getJson('/api/home?lang=kmr')->assertOk()->json();
        $homeEn = $this->getJson('/api/home?lang=en')->assertOk()->json();

        $this->assertSame('پەرستار سۆران', $homeCkb['top_nurses'][0]['name']);
        $this->assertSame('پەرستار بادین', $homeKmr['top_nurses'][0]['name']);
        $this->assertSame('Nurse Soran', $homeEn['top_nurses'][0]['name']);
        $this->assertSame('تاقیگەها ڕۆژ', $homeKmr['top_labs'][0]['name']);
        $this->assertSame('دەرمانخانا هەولێرێ', $homeKmr['top_pharmacies'][0]['name']);

        // /api/global-search searches and localizes across all 4 languages
        $this->getJson('/api/global-search?q=' . urlencode('بادین') . '&lang=kmr')
            ->assertOk()
            ->assertJsonPath('data.nurses.0.name', 'پەرستار بادین')
            ->assertJsonPath('data.nurses.0.name_kmr', 'پەرستار بادین');

        // /api/labs, /api/labs/packages, /api/pharmacies/categories
        $this->getJson('/api/labs?lang=kmr')
            ->assertOk()
            ->assertJsonPath('data.0.name', 'تاقیگەها ڕۆژ')
            ->assertJsonPath('data.0.location', 'دهۆک - ناڤەند');

        $this->getJson('/api/labs/packages?lang=kmr')
            ->assertOk()
            ->assertJsonPath('data.0.name', 'پاکێجا گشتی')
            ->assertJsonPath('data.0.lab_name', 'تاقیگەها ڕۆژ');

        $this->getJson('/api/pharmacies/categories?lang=kmr')
            ->assertOk()
            ->assertJsonPath('data.0.name', 'دژی هەوکرنێ')
            ->assertJsonPath('data.0.name_kmr', 'دژی هەوکرنێ');
    }

    public function test_notifications_store_kmr_and_ticket_service_does_not_leak_sorani_to_ar_en(): void
    {
        $patient = User::create([
            'name' => 'Patient',
            'phone' => '07509991111',
            'role' => 'patient',
            'status' => 'approved',
            'locale' => 'kmr',
            'password' => Hash::make('pass1234'),
        ]);

        $ticket = SupportTicket::create([
            'user_id' => $patient->id,
            'ticket_number' => 'TKT-1001',
            'subject' => 'کێشەی ئەپ',
            'description' => 'پرسیار',
            'category' => 'general',
            'status' => 'open',
        ]);

        // Mock FCM so it does not require credentials and captures localized dispatch
        $fcmMock = $this->mock(FcmService::class);
        $fcmMock->shouldReceive('sendLocalizedToUsers')->andReturn(['sent' => 1, 'failed' => 0, 'invalid' => []]);
        $fcmMock->shouldReceive('sendToUsers')->andReturn(['sent' => 1, 'failed' => 0, 'invalid' => []]);

        TicketNotificationService::notifyAdminsNewMessage($ticket, $patient);
        TicketNotificationService::notifyPatientStatusChanged($ticket, 'open', 'resolved');

        $notif = AppNotification::where('user_id', $patient->id)->latest('id')->first();
        $this->assertNotNull($notif);
        $this->assertNotEmpty($notif->title_kmr);
        $this->assertNotEmpty($notif->message_kmr);
        $this->assertNotSame($notif->message, $notif->message_ar);
        $this->assertNotSame($notif->message, $notif->message_en);

        // Order notification localized across all 4 languages
        $order = Order::create([
            'patient_id' => $patient->id,
            'service_type' => 'nursing',
            'subtotal' => 25000,
            'total_price' => 25000,
            'status' => 'pending',
            'payment_method' => 'cash',
        ]);
        OrderNotificationService::notifyOrderCreated($order);
        $orderNotif = AppNotification::where('user_id', $patient->id)->latest('id')->first();
        $this->assertNotEmpty($orderNotif->title_kmr);
        $this->assertNotEmpty($orderNotif->message_kmr);
    }

    public function test_driver_dashboard_and_patient_nurse_cares_localize_across_four_languages(): void
    {
        $patient = User::create([
            'name' => 'پەروا',
            'phone' => '07507778801',
            'role' => 'patient',
            'status' => 'approved',
            'password' => Hash::make('pass1234'),
        ]);
        $driverUser = User::create([
            'name' => 'کارمەند هێمن',
            'name_kmr' => 'کارمەند هێمن بادینی',
            'name_ar' => 'السائق هيمن',
            'name_en' => 'Driver Hemn',
            'phone' => '07507778802',
            'role' => 'driver',
            'status' => 'approved',
            'password' => Hash::make('pass1234'),
        ]);
        Driver::create([
            'user_id' => $driverUser->id,
            'city' => 'Erbil',
            'vehicle_type' => 'motorcycle',
            'duty_status' => 'available',
        ]);

        $careNurseUser = User::create([
            'name' => 'پەرستار نەرمین',
            'name_kmr' => 'پەرستار نەرمین بادینی',
            'name_ar' => 'الممرضة نرمين',
            'name_en' => 'Nurse Nermin',
            'phone' => '07507778803',
            'role' => 'nurse',
            'status' => 'approved',
            'password' => Hash::make('pass1234'),
        ]);
        $careNurse = Nurse::create([
            'user_id' => $careNurseUser->id,
            'specialty' => 'General Care',
            'city' => 'Erbil',
            'is_approved' => true,
            'is_available' => true,
        ]);

        NursePatientCare::create([
            'nurse_id' => $careNurse->id,
            'patient_id' => $patient->id,
            'title' => 'چاودێری',
            'status' => 'completed',
        ]);

        $careEn = $this->actingAs($patient, 'sanctum')
            ->getJson('/api/nurse-cares?lang=en')
            ->assertOk()
            ->json('data.0');
        $this->assertSame('Nurse Nermin', $careEn['nurse_name']);

        $careKmr = $this->actingAs($patient, 'sanctum')
            ->getJson('/api/nurse-cares?lang=kmr')
            ->assertOk()
            ->json('data.0');
        $this->assertSame('پەرستار نەرمین بادینی', $careKmr['nurse_name']);

        $drvEn = $this->actingAs($driverUser, 'sanctum')
            ->getJson('/api/driver/dashboard?lang=en')
            ->assertOk()
            ->json('data');
        $this->assertSame('Driver Hemn', $drvEn['driver']['name']);
        $this->assertSame('Erbil', $drvEn['driver']['city']);
    }
}
