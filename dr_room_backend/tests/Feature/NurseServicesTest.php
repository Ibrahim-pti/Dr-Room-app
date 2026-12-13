<?php

namespace Tests\Feature;

use App\Models\Nurse;
use App\Models\Order;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class NurseServicesTest extends TestCase
{
    use RefreshDatabase;

    public function test_nurse_services_page_updates_preserves_on_profile_save_and_exposes_in_api(): void
    {
        $nurseUser = User::create([
            'name' => 'پەرستاری تاقیکردنەوە',
            'phone' => '07504441122',
            'role' => 'nurse',
            'status' => 'approved',
            'password' => Hash::make('nurse123456'),
        ]);

        $nurse = Nurse::create([
            'user_id' => $nurseUser->id,
            'phone' => '07504441122',
            'specialty' => 'General Care',
            'city' => 'Erbil',
            'is_approved' => true,
            'is_available' => true,
        ]);

        $this->actingAs($nurseUser, 'web')
            ->get(route('nurse.services.index'))
            ->assertOk()
            ->assertSee('خزمەتگوزارییەکان و نرخەکان')
            ->assertSee('nurse-categories-list', false)
            ->assertSee('دەرزی و سیرۆم');

        $this->actingAs($nurseUser, 'web')
            ->put(route('nurse.services.update'), [
                'custom_services' => [
                    [
                        'category' => 'دەرزی و سیرۆم',
                        'name' => 'دانانی کانیۆلا',
                        'name_kmr' => 'دانانا کانیۆلا',
                        'name_en' => 'IV Cannula',
                        'name_ar' => 'تركيب كانيولا',
                        'place' => 'پەرستاری سەربەخۆ',
                        'price' => 15000,
                    ],
                ],
            ])
            ->assertRedirect();

        $nurse->refresh();
        $this->assertCount(1, $nurse->custom_services);
        $this->assertSame('دەرزی و سیرۆم', $nurse->custom_services[0]['category']);
        $this->assertSame('دانانی کانیۆلا', $nurse->custom_services[0]['name']);
        $this->assertSame('پەرستاری سەربەخۆ', $nurse->custom_services[0]['place']);
        $this->assertSame('پەرستارێ سەربەخۆ', $nurse->custom_services[0]['place_kmr']);
        $this->assertSame('Independent Nurse', $nurse->custom_services[0]['place_en']);
        $this->assertSame('ممرض مستقل', $nurse->custom_services[0]['place_ar']);
        $this->assertSame(15000.0, (float) $nurse->custom_services[0]['price']);

        // Translate endpoint translates place presets alongside service names
        $this->actingAs($nurseUser, 'web')
            ->postJson(route('nurse.services.translate'), [
                'custom_services' => [
                    [
                        'name' => 'دانانی کانیۆلا',
                        'name_kmr' => 'دانانا کانیۆلا',
                        'name_en' => 'IV Cannula',
                        'name_ar' => 'تركيب كانيولا',
                        'place' => 'پەرستاری سەربەخۆ',
                    ],
                ],
            ])
            ->assertOk()
            ->assertJsonPath('data.custom_services_translated.0.place_kmr', 'پەرستارێ سەربەخۆ')
            ->assertJsonPath('data.custom_services_translated.0.place_en', 'Independent Nurse')
            ->assertJsonPath('data.custom_services_translated.0.place_ar', 'ممرض مستقل');

        // Updating profile must NOT wipe custom_services managed on the standalone services page
        $this->actingAs($nurseUser, 'web')
            ->put(route('nurse.profile.update'), [
                'name' => 'پەرستاری نوێ',
                'name_kmr' => 'پەرستارێ نووی',
                'name_en' => 'New Nurse',
                'name_ar' => 'ممرض جديد',
                'phone' => '07504441122',
                'city' => 'Erbil',
                'address' => '60m Street',
                'address_kmr' => 'جادا 60 مەتری',
                'address_en' => '60m Street',
                'address_ar' => 'شارع 60',
                'bio' => 'تاقیکردنەوە',
                'bio_kmr' => 'تاقیکرن',
                'bio_en' => 'Bio test',
                'bio_ar' => 'تجربة',
                'specialties' => [
                    ['name' => 'پەرستاری گشتی', 'name_en' => 'General Nursing', 'name_ar' => 'تمريض عام'],
                ],
            ])
            ->assertRedirect();

        $nurse->refresh();
        $this->assertCount(1, $nurse->custom_services);

        // API continues to serve custom_services properly across languages including place
        $this->withHeaders(['Accept-Language' => 'kmr'])
            ->getJson("/api/nurses/{$nurse->id}?lang=kmr")
            ->assertOk()
            ->assertJsonPath('nurse.custom_services.0.name', 'دانانا کانیۆلا')
            ->assertJsonPath('nurse.custom_services.0.name_kmr', 'دانانا کانیۆلا')
            ->assertJsonPath('nurse.custom_services.0.name_en', 'IV Cannula')
            ->assertJsonPath('nurse.custom_services.0.name_ar', 'تركيب كانيولا')
            ->assertJsonPath('nurse.custom_services.0.place', 'پەرستارێ سەربەخۆ')
            ->assertJsonPath('nurse.custom_services.0.place_en', 'Independent Nurse')
            ->assertJsonPath('nurse.custom_services.0.price', 15000);

        // /api/nursing/services merges dashboard services with localized place and zero duration labels
        $clinicUser = User::create([
            'name' => 'کلینیکی ڕۆژ',
            'name_kmr' => 'کلینیکا ڕۆژ',
            'name_en' => 'Roj Clinic',
            'name_ar' => 'عيادة روج',
            'phone' => '07504441199',
            'role' => 'nurse',
            'status' => 'approved',
            'password' => Hash::make('nurse123456'),
        ]);
        Nurse::create([
            'user_id' => $clinicUser->id,
            'phone' => '07504441199',
            'specialty' => 'Wound Care',
            'city' => 'Erbil',
            'service_type' => 'clinic',
            'is_approved' => true,
            'is_available' => true,
            'custom_services' => [
                [
                    'category' => 'پانسمانی برین',
                    'name' => 'پانسمانی تایبەت',
                    'name_kmr' => 'پانسمانا تایبەت',
                    'name_en' => 'Special Dressing',
                    'name_ar' => 'تضميد خاص',
                    'price' => 22000,
                ],
            ],
        ]);

        $svcsCkb = $this->getJson('/api/nursing/services?lang=ckb')->assertOk();
        $svcsCkb->assertJsonPath('services.0.place', 'پەرستاری سەربەخۆ');
        $svcsCkb->assertJsonPath('services.1.place', 'کلینیک • کلینیکی ڕۆژ');
        $this->assertArrayNotHasKey('duration', $svcsCkb->json('services.0'));

        $svcsEn = $this->getJson('/api/nursing/services?lang=en')->assertOk();
        $svcsEn->assertJsonPath('services.0.place', 'Independent Nurse');
        $svcsEn->assertJsonPath('services.1.place', 'Clinic • Roj Clinic');
        $svcsEn->assertJsonPath('services.2.place', 'At Home • Independent Nurse');
    }

    public function test_nurse_appointments_and_patients_pages_render_local_baghdad_time_and_aligned_tables(): void
    {
        $nurseUser = User::create([
            'name' => 'پەرستار',
            'phone' => '07504441133',
            'role' => 'nurse',
            'status' => 'approved',
            'password' => Hash::make('nurse123456'),
        ]);

        Nurse::create([
            'user_id' => $nurseUser->id,
            'phone' => '07504441133',
            'specialty' => 'General Care',
            'city' => 'Erbil',
            'is_approved' => true,
            'is_available' => true,
        ]);

        $patient = User::create([
            'name' => 'نەخۆش تاقیکردنەوە',
            'phone' => '07500000000',
            'role' => 'patient',
            'status' => 'approved',
            'password' => Hash::make('patient123'),
        ]);

        $order = Order::create([
            'patient_id' => $patient->id,
            'service_type' => 'nursing',
            'subtotal' => 35000,
            'extra_fee' => 0,
            'total_price' => 35000,
            'status' => 'pending',
            'payment_method' => 'cash',
            'patient_details' => ['location' => 'هەولێر'],
        ]);
        $order->created_at = \Carbon\Carbon::create(2026, 11, 15, 22, 14, 0, 'UTC');
        $order->save();

        $this->actingAs($nurseUser, 'web')
            ->get(route('nurse.appointments.index'))
            ->assertOk()
            ->assertSee('2026-11-16')
            ->assertSee('01:14 AM')
            ->assertDontSee('2026-11-15');

        // Accept unassigned nursing request with estimated duration
        $this->actingAs($nurseUser, 'web')
            ->post(route('nurse.appointments.accept', $order), [
                'estimated_duration_minutes' => 30,
            ])
            ->assertRedirect();

        $order->refresh();
        $this->assertSame($nurseUser->id, (int) $order->assigned_nurse_id);
        $this->assertSame('processing', $order->status);
        $this->assertSame(30, $order->estimated_duration_minutes);
        $this->assertNotNull($order->estimated_ready_at);

        // Update status + custom estimated duration from nurse appointments dashboard
        $this->actingAs($nurseUser, 'web')
            ->patch(route('nurse.appointments.update_status', $order), [
                'status' => 'processing',
                'estimated_duration_minutes' => 45,
            ])
            ->assertRedirect();

        $order->refresh();
        $this->assertSame(45, $order->estimated_duration_minutes);

        // API exposes nurse order status & estimated countdown fields to Flutter app
        $this->actingAs($patient, 'sanctum')
            ->getJson('/api/orders/' . $order->id)
            ->assertOk()
            ->assertJsonPath('data.status', 'processing')
            ->assertJsonPath('data.estimated_duration_minutes', 45)
            ->assertJsonPath('data.estimated_duration_label', '45 خولەک');

        // Switching nurse order status to on_the_way translates cleanly across all 4 languages
        $this->actingAs($nurseUser, 'web')
            ->patch(route('nurse.appointments.update_status', $order), [
                'status' => 'on_the_way',
                'estimated_duration_minutes' => 15,
            ])
            ->assertRedirect();

        $this->actingAs($patient, 'sanctum')
            ->getJson('/api/orders/' . $order->id)
            ->assertOk()
            ->assertJsonPath('data.status', 'on_the_way')
            ->assertJsonPath('data.status_labels.ckb', 'لە ڕێگادایە')
            ->assertJsonPath('data.status_labels.kmr', 'د ڕێکێ دایە')
            ->assertJsonPath('data.status_labels.ar', 'في الطريق إليك')
            ->assertJsonPath('data.status_labels.en', 'On the Way');

        $assignedOrder = Order::create([
            'patient_id' => $patient->id,
            'assigned_nurse_id' => $nurseUser->id,
            'service_type' => 'nursing',
            'subtotal' => 35000,
            'extra_fee' => 0,
            'total_price' => 35000,
            'status' => 'processing',
            'payment_method' => 'cash',
            'patient_details' => ['location' => 'هەولێر'],
        ]);
        $assignedOrder->created_at = \Carbon\Carbon::create(2026, 11, 15, 22, 14, 0, 'UTC');
        $assignedOrder->save();

        $this->actingAs($nurseUser, 'web')
            ->get(route('nurse.appointments.index'))
            ->assertOk()
            ->assertSee('بینینی زانیاری تەواو')
            ->assertSee('openNurseOrderModal', false)
            ->assertSee('orderModalMap', false)
            ->assertSee('وردەکاری تەواوی سەردان');

        $this->actingAs($nurseUser, 'web')
            ->get(route('nurse.patients.index'))
            ->assertOk()
            ->assertSee('لیستی نەخۆشەکانم')
            ->assertSee('2026-11-16')
            ->assertDontSee('table-fixed');
    }

    public function test_nurses_index_exposes_localized_names_and_specialties_across_languages(): void
    {
        $nurseUser = User::create([
            'name' => 'پەرستار ئاسۆ',
            'name_en' => 'Nurse Aso',
            'name_ar' => 'الممرض آسو',
            'name_kmr' => 'پەرستار ئاسۆ بادینی',
            'phone' => '07505556677',
            'role' => 'nurse',
            'status' => 'approved',
            'password' => Hash::make('nurse123456'),
        ]);

        Nurse::create([
            'user_id' => $nurseUser->id,
            'phone' => '07505556677',
            'specialty' => 'General Care',
            'city' => 'Erbil',
            'is_approved' => true,
            'is_available' => true,
        ]);

        $this->getJson('/api/nurses')
            ->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('nurses.0.name_ckb', 'پەرستار ئاسۆ بادینی')
            ->assertJsonPath('nurses.0.name_kmr', 'پەرستار ئاسۆ بادینی')
            ->assertJsonPath('nurses.0.name_ar', 'الممرض آسو')
            ->assertJsonPath('nurses.0.name_en', 'Nurse Aso')
            ->assertJsonPath('nurses.0.specialty_ckb', 'چاودێری گشتی')
            ->assertJsonPath('nurses.0.specialty_kmr', 'چاودێری گشتی')
            ->assertJsonPath('nurses.0.specialty_ar', 'رعاية عامة')
            ->assertJsonPath('nurses.0.specialty_en', 'General Care');
    }
}
