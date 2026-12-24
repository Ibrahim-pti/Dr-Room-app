<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class AdminAppVersionTest extends TestCase
{
    use RefreshDatabase;

    private function createUser(string $role, string $name, string $phone): User
    {
        return User::create([
            'name' => $name,
            'phone' => $phone,
            'role' => $role,
            'status' => 'approved',
            'password' => Hash::make('Secret123!'),
        ]);
    }

    public function test_admin_can_manage_app_version_force_update_and_store_sync(): void
    {
        $admin = $this->createUser('admin', 'Yahya Admin', '07506148003');
        $patient = $this->createUser('patient', 'Patient Ali', '07501112233');

        // Default public /app-version matches 1.0.7 and has no placeholder 6400000000
        $defaultPublic = $this->getJson('/api/app-version')
            ->assertOk()
            ->assertJsonPath('latest_version', '1.0.7')
            ->assertJsonPath('force_update', false)
            ->assertJsonPath('ios_store_url', '');
        $this->assertStringNotContainsString('6400000000', $defaultPublic->getContent());

        // Patient is forbidden from admin endpoints
        $this->actingAs($patient)->getJson('/api/admin/app-version')->assertForbidden();
        $this->actingAs($patient)->postJson('/api/admin/app-version', [
            'latest_version' => '9.9.9',
            'min_required_version' => '1.0.0',
        ])->assertForbidden();

        // Admin configures version 1.0.8 + min_required_version 1.0.7 + real iOS App ID
        $this->actingAs($admin)->postJson('/api/admin/app-version', [
            'latest_version' => '1.0.8',
            'min_required_version' => '1.0.7',
            'force_update' => true,
            'auto_store_check' => true,
            'android_package_name' => 'com.drroom.app',
            'ios_app_id' => '6740123456',
            'update_title_ckb' => 'وەشانی 1.0.8 بەردەستە',
            'update_message_ckb' => 'تکایە ئەپدەیت بکەرەوە بۆ نوێترین خزمەتگوزاری',
        ])->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.latest_version', '1.0.8')
            ->assertJsonPath('data.ios_store_url', 'https://apps.apple.com/app/id6740123456');

        // Public /api/app-version reflects admin settings cleanly
        $this->getJson('/api/app-version?lang=ckb')
            ->assertOk()
            ->assertJsonPath('latest_version', '1.0.8')
            ->assertJsonPath('min_required_version', '1.0.7')
            ->assertJsonPath('force_update', true)
            ->assertJsonPath('update_title', 'وەشانی 1.0.8 بەردەستە')
            ->assertJsonPath('ios_store_url', 'https://apps.apple.com/app/id6740123456')
            ->assertJsonPath('android_store_url', 'https://play.google.com/store/apps/details?id=com.drroom.app');

        // Syncing from live Apple & Google stores detects higher version (1.1.0)
        Http::fake([
            'itunes.apple.com/*' => Http::response([
                'resultCount' => 1,
                'results' => [[
                    'version' => '1.1.0',
                    'trackId' => 6740123456,
                ]],
            ], 200),
            'play.google.com/*' => Http::response('<html>[[["1.0.9"]]]</html>', 200),
        ]);

        $this->actingAs($admin)->postJson('/api/admin/app-version/sync-stores')
            ->assertOk()
            ->assertJsonPath('detected.ios_version', '1.1.0')
            ->assertJsonPath('detected.android_version', '1.0.9')
            ->assertJsonPath('data.latest_version', '1.1.0');

        $this->getJson('/api/app-version')
            ->assertOk()
            ->assertJsonPath('latest_version', '1.1.0')
            ->assertJsonPath('store_versions.ios', '1.1.0')
            ->assertJsonPath('store_versions.android', '1.0.9');
    }
}
