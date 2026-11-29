<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class DriverProfileFieldsTest extends TestCase
{
    use RefreshDatabase;

    public function test_delivery_registration_stores_and_exposes_age_neighborhood_and_personal_photo(): void
    {
        Storage::fake('public');

        $photo = UploadedFile::fake()->image('staff_avatar.jpg', 300, 300);
        $vehiclePhoto = UploadedFile::fake()->image('car.jpg', 400, 300);

        $this->post('/delivery/register', [
            'name' => 'سارا کاروان ئەحمەد',
            'phone' => '07504445566',
            'password' => 'pass123456',
            'password_confirmation' => 'pass123456',
            'applicant_role' => 'both',
            'city' => 'هەولێر',
            'work_city' => 'سلێمانی',
            'service_areas' => 'بەختیاری، ئیمپایەر',
            'availability_shift' => 'night',
            'neighborhood' => 'عەنکاوە',
            'age' => 27,
            'gender' => 'female',
            'plate_number' => '22 A 99881',
            'personal_photo' => $photo,
            'vehicle_photo' => $vehiclePhoto,
            'clinical_skills' => ['pediatric_draw', 'deep_vein_draw'],
            'languages' => [
                ['language' => 'کوردی (سۆرانی)', 'level' => 'native'],
                ['language' => 'عەرەبی', 'level' => 'very_good'],
                ['language' => 'ئینگلیزی', 'level' => 'good'],
            ],
            'work_history' => [
                [
                    'place_name' => 'نەخۆشخانەی ڕزگاری',
                    'location' => 'هەولێر',
                    'role_or_period' => 'پەرستاری فریاکەوتن · ٢ ساڵ',
                ],
            ],
            'agree_terms' => '1',
        ])->assertRedirect();

        $driverUser = User::where('phone', '07504445566')->with('driver')->firstOrFail();
        $this->assertNotNull($driverUser->profile_image);
        Storage::disk('public')->assertExists($driverUser->profile_image);

        $driver = $driverUser->driver;
        $this->assertNotNull($driver);
        $this->assertSame(27, $driver->age);
        $this->assertSame('عەنکاوە', $driver->neighborhood);
        $this->assertSame($driverUser->profile_image, $driver->profile_photo_path);

        $profile = $driver->resolvedFieldProfile();
        $this->assertSame(27, $profile['age']);
        $this->assertSame('عەنکاوە', $profile['neighborhood']);
        $this->assertNotEmpty($profile['profile_photo_url']);
        $this->assertCount(3, $profile['languages']);
        $this->assertSame('native', $profile['languages'][0]['level']);
        $this->assertCount(1, $profile['work_history']);
        $this->assertSame('نەخۆشخانەی ڕزگاری', $profile['work_history'][0]['place_name']);
        $this->assertContains('pediatric_draw', $profile['clinical_skills']);
        $this->assertContains('deep_vein_draw', $profile['clinical_skills']);
        $this->assertSame('سلێمانی', $profile['work_city']);
        $this->assertSame('night', $profile['availability_shift']);
        $this->assertNotEmpty($profile['vehicle_photo_url']);
        Storage::disk('public')->assertExists($driver->vehicle_photo_path);

        // Clear web session before calling Sanctum APIs as Admin/Driver
        Auth::guard('web')->logout();
        $this->flushSession();
        $this->app['auth']->forgetGuards();

        $admin = User::create([
            'name' => 'Admin',
            'phone' => '07500000001',
            'email' => 'admin@test.local',
            'role' => 'admin',
            'status' => 'approved',
            'password' => Hash::make('admin123456'),
        ]);
        $token = $admin->createToken('test')->plainTextToken;

        $this->withToken($token)
            ->getJson('/api/admin/drivers?search=' . urlencode('عەنکاوە'))
            ->assertOk()
            ->assertJsonPath('data.0.age', 27)
            ->assertJsonPath('data.0.neighborhood', 'عەنکاوە')
            ->assertJsonPath('data.0.city', 'هەولێر');

        $this->withToken($token)
            ->getJson("/api/admin/drivers/{$driverUser->id}/profile")
            ->assertOk()
            ->assertJsonPath('data.driver.age', 27)
            ->assertJsonPath('data.driver.neighborhood', 'عەنکاوە')
            ->assertJsonPath('data.driver.languages.0.language', 'کوردی (سۆرانی)')
            ->assertJsonPath('data.driver.work_history.0.place_name', 'نەخۆشخانەی ڕزگاری');

        $driverUser->update(['status' => 'approved']);
        $this->app['auth']->forgetGuards();
        $driverToken = $driverUser->createToken('driver-test')->plainTextToken;
        $this->withToken($driverToken)
            ->getJson('/api/driver/dashboard')
            ->assertOk()
            ->assertJsonPath('data.driver.age', 27)
            ->assertJsonPath('data.driver.neighborhood', 'عەنکاوە')
            ->assertJsonPath('data.driver.languages.1.level', 'very_good')
            ->assertJsonPath('data.driver.work_history.0.location', 'هەولێر');

        $this->get('/delivery/ckb')
            ->assertOk()
            ->assertSee('تەمەن')
            ->assertSee('وێنەی کەسی')
            ->assertSee('گەڕەک / ناوچە')
            ->assertSee('زمانەکان و ئاستی زانین')
            ->assertSee('ئەزموونی کار و شوێنەکانی کارکردنی پێشوو')
            ->assertSee('وەرگرتنی خوێن بۆ منداڵان')
            ->assertSee('دۆزینەوەی خوێنهێنەر و دەماری دیپ (سەخت)')
            ->assertSee('ژمارەی تابلۆی ئۆتۆمبێل')
            ->assertSee('وێنەی ئۆتۆمبێلەکە')
            ->assertSee('ئایا دەتەوێت لە کاتی پشوودا لە کاردا بیت؟')
            ->assertSee('شوێنی کارکردن (گەڕەک / ناوچە)')
            ->assertSee('شەفتی شەو')
            ->assertDontSee('بەشێک لە ڕۆژەکان / پشووەکان')
            ->assertDontSee('ئارەزوومەندانە')
            ->assertDontSee('ئارەزومەندانە')
            ->assertDontSee('ئایا ئۆتۆمبێلی تایبەتی خۆت هەیە بۆ هاتوچۆی ماڵان؟');

        $this->get('/delivery/kmr')
            ->assertOk()
            ->assertSee('جهێ کارکرنێ (تاخ / دەڤەر)')
            ->assertSee('شەفتێ شەڤێ')
            ->assertDontSee('ئارەزوومەندانە')
            ->assertDontSee('ئارەزومەندانە');

        $this->get('/delivery/ar')
            ->assertOk()
            ->assertSee('أربيل')
            ->assertSee('مكان العمل (الأحياء / المناطق)')
            ->assertSee('شفت الليل')
            ->assertDontSee('اختياري');

        $this->get('/delivery/en')
            ->assertOk()
            ->assertSee('Erbil')
            ->assertSee('Sulaymaniyah')
            ->assertSee('Work Area (Zones / Districts)')
            ->assertSee('Night Shift')
            ->assertSee('12:00 AM – 8:00 AM')
            ->assertDontSee('(Optional)');
    }
}
