<?php

namespace App\Services;

use App\Models\AppSetting;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

class AiConfigService
{
    public const KEY_GEMINI_API_KEY = 'ai_gemini_api_key';
    public const KEY_GEMINI_VISION_MODEL = 'ai_gemini_vision_model';

    public const ALLOWED_MODELS = [
        'gemini-3.5-flash-lite',
        'gemini-3.1-flash-lite',
        'gemini-flash-lite-latest',
        'gemini-flash-latest',
        'gemini-2.5-flash',
        'gemini-2.5-flash-lite',
    ];

    /**
     * Resolve effective Gemini configuration: encrypted DB override in
     * `app_settings` takes precedence over `.env` / `config/services.php`.
     *
     * @return array{key: string, keys: list<string>, vision_model: string, source: string, updated_at: ?string}
     */
    public static function gemini(): array
    {
        $dbRow = null;
        $rawDbKey = '';
        $dbModel = '';

        try {
            $dbRow = AppSetting::where('key', self::KEY_GEMINI_API_KEY)->first();
            if ($dbRow && trim((string) $dbRow->value) !== '') {
                $rawDbKey = self::decryptValue((string) $dbRow->value);
            }

            $modelRow = AppSetting::where('key', self::KEY_GEMINI_VISION_MODEL)->first();
            if ($modelRow && trim((string) $modelRow->value) !== '') {
                $dbModel = trim((string) $modelRow->value);
            }
        } catch (\Throwable $e) {
            Log::warning('AiConfigService fallback to env config: ' . $e->getMessage());
        }

        $envRawKey = trim((string) config('services.gemini.key', ''));
        $dbKeys = self::splitKeys($rawDbKey);
        $envKeys = self::splitKeys($envRawKey);

        if ($dbKeys !== []) {
            $keys = $dbKeys;
            $source = 'database';
        } elseif ($envKeys !== []) {
            $keys = $envKeys;
            $source = 'env';
        } else {
            $keys = [];
            $source = 'none';
        }

        $defaultModel = (string) config('services.gemini.vision_model', 'gemini-3.5-flash-lite');
        $visionModel = in_array($dbModel, self::ALLOWED_MODELS, true)
            ? $dbModel
            : (in_array($defaultModel, self::ALLOWED_MODELS, true) ? $defaultModel : 'gemini-3.5-flash-lite');

        return [
            'key' => implode(',', $keys),
            'keys' => $keys,
            'vision_model' => $visionModel,
            'source' => $source,
            'updated_at' => $dbRow?->updated_at?->toIso8601String(),
        ];
    }

    /**
     * Safe status payload for Admin UI (never exposes raw API keys).
     *
     * @return array<string, mixed>
     */
    public static function adminSummary(): array
    {
        $cfg = self::gemini();
        $groqKeys = self::splitKeys((string) config('services.groq.key', ''));
        $mistralKeys = self::splitKeys((string) config('services.mistral.key', ''));

        return [
            'has_gemini_key' => $cfg['keys'] !== [],
            'source' => $cfg['source'],
            'keys_count' => count($cfg['keys']),
            'masked_keys' => array_map([self::class, 'maskKey'], $cfg['keys']),
            'vision_model' => $cfg['vision_model'],
            'available_models' => self::ALLOWED_MODELS,
            'groq_configured' => $groqKeys !== [],
            'mistral_configured' => $mistralKeys !== [],
            'env_fallback_available' => self::splitKeys((string) config('services.gemini.key', '')) !== [],
            'updated_at' => $cfg['updated_at'],
        ];
    }

    public static function saveSettings(?string $rawApiKey, ?string $visionModel, bool $clearDatabaseKey = false): void
    {
        if ($clearDatabaseKey) {
            AppSetting::where('key', self::KEY_GEMINI_API_KEY)->delete();
        } elseif ($rawApiKey !== null && trim($rawApiKey) !== '') {
            $cleaned = implode(',', self::splitKeys($rawApiKey));
            if ($cleaned !== '') {
                AppSetting::set(
                    self::KEY_GEMINI_API_KEY,
                    Crypt::encryptString($cleaned),
                    'ai_settings',
                    'Encrypted Gemini API key(s) configured from Admin Panel'
                );
            }
        }

        if ($visionModel !== null && in_array(trim($visionModel), self::ALLOWED_MODELS, true)) {
            AppSetting::set(
                self::KEY_GEMINI_VISION_MODEL,
                trim($visionModel),
                'ai_settings',
                'Active Gemini model configured from Admin Panel'
            );
        }
    }

    /**
     * Run a lightweight live probe against Gemini API using either a provided
     * candidate key or the currently active key(s).
     *
     * @return array{ok: bool, status: int, model: string, message: string}
     */
    public static function testConnection(?string $candidateRawKey = null, ?string $requestedModel = null): array
    {
        $cfg = self::gemini();
        $keys = ($candidateRawKey !== null && trim($candidateRawKey) !== '')
            ? self::splitKeys($candidateRawKey)
            : $cfg['keys'];

        $model = ($requestedModel !== null && in_array(trim($requestedModel), self::ALLOWED_MODELS, true))
            ? trim($requestedModel)
            : $cfg['vision_model'];

        if ($keys === []) {
            return [
                'ok' => false,
                'status' => 422,
                'model' => $model,
                'message' => 'هیچ کلیلێکی Gemini API دانەنراوە.',
            ];
        }

        $url = "https://generativelanguage.googleapis.com/v1beta/models/{$model}:generateContent";
        $payload = [
            'contents' => [[
                'parts' => [['text' => 'Reply strictly with JSON: {"ok":true}']],
            ]],
            'generationConfig' => [
                'response_mime_type' => 'application/json',
                'temperature' => 0.0,
            ],
        ];

        $lastStatus = 502;
        foreach ($keys as $idx => $key) {
            try {
                $response = Http::timeout(15)
                    ->acceptJson()
                    ->withHeaders(['x-goog-api-key' => $key])
                    ->post($url, $payload);

                $lastStatus = $response->status();
                if ($response->successful()) {
                    return [
                        'ok' => true,
                        'status' => $lastStatus,
                        'model' => $model,
                        'message' => count($keys) > 1
                            ? 'پەیوەندی بە Gemini AI سەرکەوتوو بوو (کلیلی #' . ($idx + 1) . ')'
                            : 'پەیوەندی بە Gemini AI بە سەرکەوتوویی پشتڕاستکرایەوە.',
                    ];
                }
            } catch (\Throwable $e) {
                Log::warning('AiConfigService testConnection failed: ' . $e->getMessage());
            }
        }

        return [
            'ok' => false,
            'status' => $lastStatus,
            'model' => $model,
            'message' => 'پەیوەندی سەرکەوتوو نەبوو (HTTP ' . $lastStatus . '). تکایە کلیلەکە یان مۆدێلەکە بپشکنە.',
        ];
    }

    /**
     * @return list<string>
     */
    public static function splitKeys(string $raw): array
    {
        return array_values(array_filter(
            array_map('trim', preg_split('/[\s,]+/', trim($raw)) ?: [])
        ));
    }

    private static function maskKey(string $key): string
    {
        $len = strlen($key);
        if ($len <= 8) {
            return str_repeat('•', max(4, $len));
        }

        return substr($key, 0, 5) . str_repeat('•', 8) . substr($key, -4);
    }

    private static function decryptValue(string $stored): string
    {
        try {
            return Crypt::decryptString($stored);
        } catch (\Throwable) {
            return trim($stored);
        }
    }
}
