<?php

namespace Tests\Feature;

use App\Models\Nurse;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class WebLandingAndAdminDashboardTest extends TestCase
{
    use RefreshDatabase;

    public function test_landing_page_shows_updated_nav_labels_and_health_centers_ticker_in_four_languages(): void
    {
        $homeNurse = User::create([
            'name' => 'پەرستار کاروان',
            'name_en' => 'Nurse Karwan',
            'name_ar' => 'الممرض كاروان',
            'name_kmr' => 'پەرستار کاروان',
            'phone' => '07503001111',
            'password' => bcrypt('Secret123!'),
            'role' => 'nurse',
            'status' => 'approved',
        ]);
        Nurse::create([
            'user_id' => $homeNurse->id,
            'service_type' => 'home_nursing',
            'specialty' => 'Home Care',
            'is_approved' => true,
        ]);

        $clinicUser = User::create([
            'name' => 'کلینیکی ڕووناکی',
            'name_en' => 'Runaki Clinic',
            'name_ar' => 'عيادة روناكي',
            'name_kmr' => 'کلینیکا ڕووناکی',
            'phone' => '07503002222',
            'password' => bcrypt('Secret123!'),
            'role' => 'nurse',
            'status' => 'approved',
        ]);
        Nurse::create([
            'user_id' => $clinicUser->id,
            'service_type' => 'clinic',
            'specialty' => 'Clinic Care',
            'is_approved' => true,
        ]);

        $hospitalUser = User::create([
            'name' => 'نەخۆشخانەی هیوا',
            'name_en' => 'Hiwa Hospital',
            'name_ar' => 'مستشفى هيوا',
            'name_kmr' => 'نەخۆشخانا هیوا',
            'phone' => '07503003333',
            'password' => bcrypt('Secret123!'),
            'role' => 'nurse',
            'status' => 'approved',
        ]);
        Nurse::create([
            'user_id' => $hospitalUser->id,
            'service_type' => 'hospital',
            'specialty' => 'Hospital',
            'is_approved' => true,
        ]);

        // Unapproved center must not appear in public ticker
        $pendingNurse = User::create([
            'name' => 'Pending Clinic Hidden',
            'phone' => '07503004444',
            'password' => bcrypt('Secret123!'),
            'role' => 'nurse',
            'status' => 'pending',
        ]);
        Nurse::create([
            'user_id' => $pendingNurse->id,
            'service_type' => 'clinic',
            'is_approved' => false,
        ]);

        $expectations = [
            'ckb' => [
                'ستافی گەڕۆک',
                'دەروازەی ناوەندەکان',
                'ناوەندە تەندروستییەکان',
                '3 ناوەند',
                'پەرستار کاروان',
                'کلینیکی ڕووناکی',
                'نەخۆشخانەی هیوا',
            ],
            'kmr' => [
                'ستافێ گەڕۆک',
                'دەروازەیێ ناڤەندان',
                'ناڤەندێن تەندروستی',
                '3 ناڤەند',
                'کلینیکا ڕووناکی',
            ],
            'ar' => [
                'الكادر الجوال',
                'بوابة المراكز',
                'المراكز الصحية',
                '3 مركز',
                'الممرض كاروان',
                'عيادة روناكي',
                'مستشفى هيوا',
            ],
            'en' => [
                'Mobile Medical Staff',
                'Centers Portal',
                'Health Centers',
                '3 Centers',
                'Nurse Karwan',
                'Runaki Clinic',
                'Hiwa Hospital',
            ],
        ];

        $hiddenAdminLabels = [
            'ckb' => 'داشبۆردی بەڕێوەبەران',
            'kmr' => 'داشبۆردێ ڕێڤەبەران',
            'ar' => 'لوحة الإدارة',
            'en' => 'Management Dashboard',
        ];

        foreach ($expectations as $locale => $terms) {
            $res = $this->get("/{$locale}");
            $res->assertOk();
            $res->assertDontSee('href="/admin"', false);
            $res->assertDontSee($hiddenAdminLabels[$locale], false);
            $res->assertDontSee('Pending Clinic Hidden', false);
            foreach ($terms as $term) {
                $res->assertSee($term, false);
            }
        }
    }

    public function test_web_admin_portal_authentication_and_dashboard_rendering(): void
    {
        $admin = User::create([
            'name' => 'Admin Boss',
            'email' => 'web-admin@drroom.krd',
            'phone' => '07501234567',
            'password' => bcrypt('Secret123!'),
            'role' => 'admin',
            'status' => 'approved',
        ]);

        $patient = User::create([
            'name' => 'Normal Patient',
            'phone' => '07509998888',
            'password' => bcrypt('Secret123!'),
            'role' => 'patient',
            'status' => 'approved',
        ]);

        // Unauthenticated visit to /admin redirects to /admin/login
        $this->get('/admin')->assertRedirect('/admin/login');
        $this->get('/admin/login')->assertOk();

        // Patient rejected from web admin login
        $this->post('/admin/login', [
            'phone' => $patient->phone,
            'password' => 'Secret123!',
        ])->assertSessionHasErrors('phone');
        $this->assertGuest('web');

        // Admin signs in -> session + Sanctum token issued -> /admin renders 200
        $loginRes = $this->post('/admin/login', [
            'phone' => $admin->phone,
            'password' => 'Secret123!',
        ]);
        $loginRes->assertRedirect('/admin');
        $this->assertAuthenticatedAs($admin, 'web');

        $dash = $this->get('/admin?lang=ckb');
        $dash->assertOk();
        $dash->assertSee('داشبۆردی بەڕێوەبەران', false);
        $dash->assertSee('/api', false);

        $this->get('/admin?lang=en')->assertOk()->assertSee('Management Dashboard', false);

        // Logout clears web auth and redirects back to /admin/login
        $this->post('/admin/logout')->assertRedirect('/admin/login');
        $this->assertGuest('web');
    }
}
