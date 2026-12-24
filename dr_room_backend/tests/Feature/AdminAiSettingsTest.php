<?php

namespace Tests\Feature;

use App\Models\AppSetting;
use App\Models\User;
use App\Services\AiConfigService;
use App\Services\PillVisionService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Config;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class AdminAiSettingsTest extends TestCase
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

    public function test_admin_can_configure_encrypted_gemini_key_and_model_and_ai_endpoints_use_it_immediately(): void
    {
        $admin = $this->createUser('admin', 'Yahya Admin', '07506148003');
        $patient = $this->createUser('patient', 'Patient Ali', '07501112233');

        Config::set('services.gemini.key', 'env-fallback-key-9999');

        // Patients cannot access or modify AI settings
        $this->actingAs($patient)->getJson('/api/admin/ai-settings')->assertForbidden();
        $this->actingAs($patient)->postJson('/api/admin/ai-settings', [
            'gemini_api_key' => 'evil',
            'vision_model' => 'gemini-2.5-flash',
        ])->assertForbidden();

        // Admin reads initial .env state (masked)
        $initial = $this->actingAs($admin)->getJson('/api/admin/ai-settings')
            ->assertOk()
            ->assertJsonPath('data.source', 'env')
            ->assertJsonPath('data.has_gemini_key', true);
        $this->assertStringNotContainsString('env-fallback-key-9999', $initial->getContent());

        // Admin stores 2 encrypted keys + chooses gemini-2.5-flash
        $saved = $this->actingAs($admin)->postJson('/api/admin/ai-settings', [
            'gemini_api_key' => 'AIzaSyFakeKeyOne1234, AIzaSyFakeKeyTwo5678',
            'vision_model' => 'gemini-2.5-flash',
        ])->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.source', 'database')
            ->assertJsonPath('data.keys_count', 2)
            ->assertJsonPath('data.vision_model', 'gemini-2.5-flash');

        // Secret keys must never appear unmasked in API responses or raw DB row
        $this->assertStringNotContainsString('AIzaSyFakeKeyOne1234', $saved->getContent());
        $this->assertStringNotContainsString('AIzaSyFakeKeyTwo5678', $saved->getContent());

        $row = AppSetting::where('key', AiConfigService::KEY_GEMINI_API_KEY)->firstOrFail();
        $this->assertStringNotContainsString('AIzaSyFakeKeyOne1234', $row->value);

        // Clinical AI proxy and PillVisionService immediately use the new DB key + model
        Http::fake([
            'generativelanguage.googleapis.com/*' => Http::response([
                'candidates' => [[
                    'content' => [
                        'parts' => [[
                            'text' => '{"identified":true,"name":"Panadol","category":"Analgesic","common_uses":"Pain","typical_dosage":"500mg","warnings":"None","confidence":"high"}',
                        ]],
                    ],
                ]],
            ], 200),
        ]);

        $this->actingAs($admin)->postJson('/api/admin/ai-settings/test', [
            'vision_model' => 'gemini-2.5-flash',
        ])->assertOk()
            ->assertJsonPath('success', true);

        $this->actingAs($patient)->postJson('/api/ai/clinical-generate', [
            'prompt' => 'Check Panadol usage',
        ])->assertOk()
            ->assertJsonPath('data.name', 'Panadol');

        $pillResult = app(PillVisionService::class)->identify(base64_encode('fake-img'));
        $this->assertNotNull($pillResult);
        $this->assertSame('gemini#1', $pillResult['provider']);

        Http::assertSent(function ($request) {
            return str_contains($request->url(), 'gemini-2.5-flash:generateContent')
                && $request->header('x-goog-api-key') === ['AIzaSyFakeKeyOne1234'];
        });

        // Clearing DB key reverts cleanly to .env fallback
        $this->actingAs($admin)->postJson('/api/admin/ai-settings', [
            'vision_model' => 'gemini-3.5-flash-lite',
            'clear_gemini_key' => true,
        ])->assertOk()
            ->assertJsonPath('data.source', 'env')
            ->assertJsonPath('data.keys_count', 1);
    }
}
