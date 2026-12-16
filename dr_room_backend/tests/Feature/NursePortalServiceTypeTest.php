<?php

namespace Tests\Feature;

use App\Models\Nurse;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class NursePortalServiceTypeTest extends TestCase
{
    use RefreshDatabase;

    private function makeNurse(
        string $phoneSuffix,
        string $name,
        ?string $serviceType,
        string $city = 'Erbil',
        array $extraUser = [],
        array $extraNurse = []
    ): Nurse {
        $user = User::create(array_merge([
            'name' => $name,
            'phone' => '0750' . $phoneSuffix,
            'email' => 'nurse' . $phoneSuffix . '@drroom.test',
            'role' => 'nurse',
            'status' => 'approved',
            'password' => Hash::make('secret123'),
        ], $extraUser));

        return Nurse::create(array_merge(array_filter([
            'user_id' => $user->id,
            'specialty' => 'General Care',
            'bio' => 'Nurse bio',
            'city' => $city,
            'address' => 'Street 1',
            'service_type' => $serviceType,
            'is_approved' => true,
        ], fn ($v) => $v !== null), $extraNurse));
    }

    public function test_nurses_api_filters_by_portal_service_types_and_localizes_all_locales(): void
    {
        $this->makeNurse(
            '7000001',
            'سارا ئەحمەد',
            'home_nursing',
            'Erbil',
            ['name_kmr' => 'سارا بادینی', 'name_en' => 'Sara Ahmed', 'name_ar' => 'سارة أحمد']
        );
        $this->makeNurse('7000002', 'کلینیکی ژین', 'clinic', 'Duhok');
        $this->makeNurse('7000003', 'نەخۆشخانەی ڕزگاری', 'hospital', 'Sulaymaniyah');
        // Legacy null service_type defaults cleanly to home_nursing
        $this->makeNurse('7000004', 'پەرستاری تر', null, 'Erbil');

        // Unfiltered returns all 4 + categories covering all 3 portal service types
        $all = $this->getJson('/api/nurses')->assertOk();
        $this->assertCount(4, $all->json('nurses'));

        $categoryIds = collect($all->json('categories'))->pluck('id')->all();
        $this->assertContains('home_nursing', $categoryIds);
        $this->assertContains('clinic', $categoryIds);
        $this->assertContains('hospital', $categoryIds);

        // Home nursing filter returns both explicit home_nursing and legacy null rows
        $home = $this->getJson('/api/nurses?service_type=home_nursing')->assertOk();
        $this->assertCount(2, $home->json('nurses'));
        $home->assertJsonPath('nurses.0.service_type', 'home_nursing');
        $home->assertJsonPath('nurses.0.service_type_ku', 'پەرستاری ماڵەوە');
        $home->assertJsonPath('nurses.0.service_type_kmr', 'پەرستاریا مالێ');
        $home->assertJsonPath('nurses.0.service_type_ar', 'تمريض منزلي');
        $home->assertJsonPath('nurses.0.service_type_en', 'Home Nursing');

        // Clinic filter returns clinic entries
        $clinic = $this->getJson('/api/nurses?service_type=clinic&lang=ckb')->assertOk();
        $this->assertCount(1, $clinic->json('nurses'));
        $clinic->assertJsonPath('nurses.0.service_type', 'clinic');
        $clinic->assertJsonPath('nurses.0.service_type_label', 'کلینیک');

        $clinicEn = $this->getJson('/api/nurses?service_type=clinic&lang=en')->assertOk();
        $clinicEn->assertJsonPath('nurses.0.service_type_label', 'Clinic');

        // Hospital filter returns hospital entries, localized in Arabic & Badini
        $hospitalAr = $this->getJson('/api/nurses?service_type=hospital&lang=ar')->assertOk();
        $this->assertCount(1, $hospitalAr->json('nurses'));
        $hospitalAr->assertJsonPath('nurses.0.service_type_label', 'مستشفى');

        $homeKmr = $this->getJson('/api/nurses?service_type=home_nursing&lang=kmr')->assertOk();
        $homeKmr->assertJsonPath('nurses.0.name', 'سارا بادینی');
        $homeKmr->assertJsonPath('nurses.0.service_type_label', 'پەرستاریا مالێ');

        // Localized city filtering matches DB English canonical city names
        $erbilKurdish = $this->getJson('/api/nurses?city=' . urlencode('هەولێر'))->assertOk();
        $this->assertCount(2, $erbilKurdish->json('nurses'));

        $duhokClinic = $this->getJson('/api/nurses?city=' . urlencode('دهوك') . '&service_type=clinic')->assertOk();
        $this->assertCount(1, $duhokClinic->json('nurses'));
        $duhokClinic->assertJsonPath('nurses.0.service_type', 'clinic');

        // "All Cities" aliases do not constrain the query
        $allCities = $this->getJson('/api/nurses?city=' . urlencode('هەموو شارەکان'))->assertOk();
        $this->assertCount(4, $allCities->json('nurses'));
    }

    public function test_nurse_portal_profile_update_persists_valid_service_type_and_rejects_invalid(): void
    {
        $nurse = $this->makeNurse('7100001', 'دڵشاد', 'home_nursing', 'Erbil');
        $user = $nurse->user;

        // Switching to hospital in portal persists properly
        $this->actingAs($user, 'web')
            ->put('/nurse/profile', [
                'name' => 'سەنتەری دڵشاد',
                'phone' => $user->phone,
                'city' => 'Erbil',
                'service_type' => 'hospital',
            ])
            ->assertRedirect();

        $this->assertSame('hospital', $nurse->fresh()->service_type);

        // Reject unknown arbitrary service_type
        $this->actingAs($user, 'web')
            ->put('/nurse/profile', [
                'name' => 'سەنتەری دڵشاد',
                'phone' => $user->phone,
                'city' => 'Erbil',
                'service_type' => 'invalid_type',
            ])
            ->assertSessionHasErrors('service_type');
    }
}
