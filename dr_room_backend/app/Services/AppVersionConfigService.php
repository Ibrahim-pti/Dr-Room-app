<?php

namespace App\Services;

use App\Models\AppSetting;
use App\Support\ApiLocale;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

class AppVersionConfigService
{
    private const GROUP = 'app_version';
    private const CACHE_KEY = 'app_version_store_probe_v1';

    public const DEFAULT_LATEST_VERSION = '1.0.6';
    public const DEFAULT_MIN_VERSION = '1.0.0';
    public const DEFAULT_ANDROID_PACKAGE = 'com.drroom.app';
    public const DEFAULT_IOS_BUNDLE_ID = 'com.drroom.drRoom';

    public static function defaultTitles(): array
    {
        return [
            'ckb' => 'وەشانی نوێ بەردەستە',
            'kmr' => 'ڤێرژنا نوو بەر دەستە',
            'ar'  => 'يتوفر تحديث جديد',
            'en'  => 'New Update Available',
        ];
    }

    public static function defaultMessages(): array
    {
        return [
            'ckb' => 'تکایە ئەپەکە نوێبکەرەوە بۆ بەدەستهێنانی نوێترین تایبەتمەندی و خزمەتگوزارییە تەندروستییەکان.',
            'kmr' => 'هیڤیە ئەپێ نوو بکە بۆ ب دەستڤەئینانا نووترین تایبەتمەندی و خزمەتگوزاریێن ساخلەمیێ.',
            'ar'  => 'يرجى تحديث التطبيق للحصول على أحدث الميزات والخدمات الصحية.',
            'en'  => 'Please update the app to get the latest healthcare features and services.',
        ];
    }

    /**
     * Load raw stored configuration merged with clean defaults.
     *
     * @return array<string, mixed>
     */
    public static function rawConfig(): array
    {
        $titles = self::defaultTitles();
        $messages = self::defaultMessages();

        $androidPackage = trim((string) AppSetting::get('app_android_package_name', self::DEFAULT_ANDROID_PACKAGE));
        if ($androidPackage === '') {
            $androidPackage = self::DEFAULT_ANDROID_PACKAGE;
        }

        $iosAppId = trim((string) AppSetting::get('app_ios_app_id', ''));
        $iosBundleId = trim((string) AppSetting::get('app_ios_bundle_id', self::DEFAULT_IOS_BUNDLE_ID));
        if ($iosBundleId === '') {
            $iosBundleId = self::DEFAULT_IOS_BUNDLE_ID;
        }

        $customAndroidUrl = trim((string) AppSetting::get('app_android_store_url', ''));
        $customIosUrl = trim((string) AppSetting::get('app_ios_store_url', ''));

        $androidStoreUrl = $customAndroidUrl !== ''
            ? $customAndroidUrl
            : 'https://play.google.com/store/apps/details?id=' . $androidPackage;

        $iosStoreUrl = $customIosUrl !== ''
            ? $customIosUrl
            : ($iosAppId !== '' ? 'https://apps.apple.com/app/id' . $iosAppId : '');

        $latestVersion = trim((string) AppSetting::get('app_latest_version', self::DEFAULT_LATEST_VERSION));
        $minVersion = trim((string) AppSetting::get('app_min_required_version', self::DEFAULT_MIN_VERSION));
        $forceUpdate = filter_var(AppSetting::get('app_force_update', '0'), FILTER_VALIDATE_BOOLEAN);
        $autoStoreCheck = filter_var(AppSetting::get('app_auto_store_check', '1'), FILTER_VALIDATE_BOOLEAN);

        return [
            'latest_version' => self::isValidSemver($latestVersion) ? $latestVersion : self::DEFAULT_LATEST_VERSION,
            'min_required_version' => self::isValidSemver($minVersion) ? $minVersion : self::DEFAULT_MIN_VERSION,
            'force_update' => $forceUpdate,
            'auto_store_check' => $autoStoreCheck,
            'android_package_name' => $androidPackage,
            'android_store_url' => $androidStoreUrl,
            'custom_android_store_url' => $customAndroidUrl,
            'ios_app_id' => $iosAppId,
            'ios_bundle_id' => $iosBundleId,
            'ios_store_url' => $iosStoreUrl,
            'custom_ios_store_url' => $customIosUrl,
            'store_detected_android_version' => AppSetting::get('app_store_detected_android_version'),
            'store_detected_ios_version' => AppSetting::get('app_store_detected_ios_version'),
            'store_last_synced_at' => AppSetting::get('app_store_last_synced_at'),
            'update_title_ckb' => (string) AppSetting::get('app_update_title_ckb', $titles['ckb']),
            'update_title_kmr' => (string) AppSetting::get('app_update_title_kmr', $titles['kmr']),
            'update_title_ar'  => (string) AppSetting::get('app_update_title_ar', $titles['ar']),
            'update_title_en'  => (string) AppSetting::get('app_update_title_en', $titles['en']),
            'update_message_ckb' => (string) AppSetting::get('app_update_message_ckb', $messages['ckb']),
            'update_message_kmr' => (string) AppSetting::get('app_update_message_kmr', $messages['kmr']),
            'update_message_ar'  => (string) AppSetting::get('app_update_message_ar', $messages['ar']),
            'update_message_en'  => (string) AppSetting::get('app_update_message_en', $messages['en']),
        ];
    }

    /**
     * Public API response consumed by mobile apps (`GET /api/app-version`).
     *
     * @return array<string, mixed>
     */
    public static function publicPayload(?string $lang = null): array
    {
        $lang = ApiLocale::normalize($lang) ?? ApiLocale::current();
        $cfg = self::rawConfig();

        $effectiveLatest = $cfg['latest_version'];
        $iosVersion = $cfg['store_detected_ios_version'];
        $androidVersion = $cfg['store_detected_android_version'];

        if ($cfg['auto_store_check'] && !app()->environment('testing')) {
            $probed = Cache::remember(self::CACHE_KEY, 21600, function () use ($cfg) {
                return self::probeLiveStores(
                    $cfg['android_package_name'],
                    $cfg['ios_app_id'],
                    $cfg['ios_bundle_id']
                );
            });
            if (is_array($probed)) {
                $iosVersion = $probed['ios_version'] ?? $iosVersion;
                $androidVersion = $probed['android_version'] ?? $androidVersion;
            }
        }

        foreach ([$iosVersion, $androidVersion] as $candidate) {
            if (is_string($candidate) && self::isValidSemver($candidate) && version_compare($candidate, $effectiveLatest, '>')) {
                $effectiveLatest = $candidate;
            }
        }

        $title = match ($lang) {
            'kmr' => $cfg['update_title_kmr'],
            'ar'  => $cfg['update_title_ar'],
            'en'  => $cfg['update_title_en'],
            default => $cfg['update_title_ckb'],
        };

        $message = match ($lang) {
            'kmr' => $cfg['update_message_kmr'],
            'ar'  => $cfg['update_message_ar'],
            'en'  => $cfg['update_message_en'],
            default => $cfg['update_message_ckb'],
        };

        return [
            'latest_version' => $effectiveLatest,
            'min_required_version' => $cfg['min_required_version'],
            'force_update' => $cfg['force_update'],
            'update_title' => $title,
            'update_message' => $message,
            'android_store_url' => $cfg['android_store_url'],
            'ios_store_url' => $cfg['ios_store_url'],
            'ios_app_id' => $cfg['ios_app_id'],
            'android_package_name' => $cfg['android_package_name'],
            'auto_store_check' => $cfg['auto_store_check'],
            'store_versions' => [
                'android' => $androidVersion,
                'ios' => $iosVersion,
            ],
        ];
    }

    /**
     * Save admin configuration to `app_settings`.
     *
     * @param array<string, mixed> $input
     * @return array<string, mixed>
     */
    public static function save(array $input): array
    {
        AppSetting::set('app_latest_version', trim((string) $input['latest_version']), self::GROUP);
        AppSetting::set('app_min_required_version', trim((string) ($input['min_required_version'] ?? self::DEFAULT_MIN_VERSION)), self::GROUP);
        AppSetting::set('app_force_update', !empty($input['force_update']) ? '1' : '0', self::GROUP);

        if (array_key_exists('auto_store_check', $input)) {
            AppSetting::set('app_auto_store_check', !empty($input['auto_store_check']) ? '1' : '0', self::GROUP);
        }

        if (array_key_exists('android_package_name', $input)) {
            AppSetting::set('app_android_package_name', trim((string) ($input['android_package_name'] ?? '')), self::GROUP);
        }
        if (array_key_exists('android_store_url', $input)) {
            AppSetting::set('app_android_store_url', trim((string) ($input['android_store_url'] ?? '')), self::GROUP);
        }
        if (array_key_exists('ios_app_id', $input)) {
            AppSetting::set('app_ios_app_id', trim((string) ($input['ios_app_id'] ?? '')), self::GROUP);
        }
        if (array_key_exists('ios_bundle_id', $input)) {
            AppSetting::set('app_ios_bundle_id', trim((string) ($input['ios_bundle_id'] ?? '')), self::GROUP);
        }
        if (array_key_exists('ios_store_url', $input)) {
            AppSetting::set('app_ios_store_url', trim((string) ($input['ios_store_url'] ?? '')), self::GROUP);
        }

        $titles = self::defaultTitles();
        $messages = self::defaultMessages();
        foreach (['ckb', 'kmr', 'ar', 'en'] as $loc) {
            if (array_key_exists("update_title_{$loc}", $input)) {
                $val = trim((string) ($input["update_title_{$loc}"] ?? ''));
                AppSetting::set("app_update_title_{$loc}", $val !== '' ? $val : $titles[$loc], self::GROUP);
            }
            if (array_key_exists("update_message_{$loc}", $input)) {
                $val = trim((string) ($input["update_message_{$loc}"] ?? ''));
                AppSetting::set("app_update_message_{$loc}", $val !== '' ? $val : $messages[$loc], self::GROUP);
            }
        }

        Cache::forget(self::CACHE_KEY);

        return self::rawConfig();
    }

    /**
     * Probe Apple iTunes Lookup API and Google Play listing immediately,
     * persisting detected live versions and auto-bumping `latest_version`
     * when a newer build is live in either store.
     *
     * @return array<string, mixed>
     */
    public static function syncFromStores(): array
    {
        $cfg = self::rawConfig();
        $probed = self::probeLiveStores(
            $cfg['android_package_name'],
            $cfg['ios_app_id'],
            $cfg['ios_bundle_id']
        );

        AppSetting::set('app_store_detected_android_version', (string) ($probed['android_version'] ?? ''), self::GROUP);
        AppSetting::set('app_store_detected_ios_version', (string) ($probed['ios_version'] ?? ''), self::GROUP);
        AppSetting::set('app_store_last_synced_at', now()->toIso8601String(), self::GROUP);

        $latest = $cfg['latest_version'];
        foreach ([$probed['android_version'] ?? null, $probed['ios_version'] ?? null] as $detected) {
            if (is_string($detected) && self::isValidSemver($detected) && version_compare($detected, $latest, '>')) {
                $latest = $detected;
            }
        }
        AppSetting::set('app_latest_version', $latest, self::GROUP);

        if (!empty($probed['ios_track_id']) && $cfg['ios_app_id'] === '') {
            AppSetting::set('app_ios_app_id', (string) $probed['ios_track_id'], self::GROUP);
        }

        Cache::put(self::CACHE_KEY, $probed, 21600);

        return [
            'detected' => $probed,
            'config' => self::rawConfig(),
        ];
    }

    /**
     * @return array{android_version: ?string, ios_version: ?string, ios_track_id: ?string}
     */
    public static function probeLiveStores(string $androidPackage, string $iosAppId, string $iosBundleId): array
    {
        $iosVersion = null;
        $iosTrackId = null;
        $androidVersion = null;

        // 1. Apple iTunes Lookup API
        try {
            $query = $iosAppId !== ''
                ? ['id' => $iosAppId]
                : ($iosBundleId !== '' ? ['bundleId' => $iosBundleId] : null);

            if ($query !== null) {
                $res = Http::timeout(4)->acceptJson()->get('https://itunes.apple.com/lookup', $query);
                if ($res->successful()) {
                    $first = data_get($res->json(), 'results.0');
                    if (is_array($first)) {
                        $ver = trim((string) ($first['version'] ?? ''));
                        if (self::isValidSemver($ver)) {
                            $iosVersion = $ver;
                        }
                        if (!empty($first['trackId'])) {
                            $iosTrackId = (string) $first['trackId'];
                        }
                    }
                }
            }
        } catch (\Throwable $e) {
            Log::info('iOS store lookup skipped: ' . $e->getMessage());
        }

        // 2. Google Play Store public listing version extract
        try {
            if ($androidPackage !== '') {
                $res = Http::timeout(4)
                    ->withHeaders(['User-Agent' => 'Mozilla/5.0'])
                    ->get('https://play.google.com/store/apps/details', [
                        'id' => $androidPackage,
                        'hl' => 'en',
                        'gl' => 'US',
                    ]);
                if ($res->successful()) {
                    $body = (string) $res->body();
                    if (preg_match('/\[\[\["(\d+\.\d+\.\d+)"\]\]/', $body, $m)) {
                        $androidVersion = $m[1];
                    } elseif (preg_match('/Current Version.*?(\d+\.\d+\.\d+)/is', $body, $m)) {
                        $androidVersion = $m[1];
                    }
                }
            }
        } catch (\Throwable $e) {
            Log::info('Google Play lookup skipped: ' . $e->getMessage());
        }

        return [
            'android_version' => $androidVersion,
            'ios_version' => $iosVersion,
            'ios_track_id' => $iosTrackId,
        ];
    }

    public static function isValidSemver(string $version): bool
    {
        return (bool) preg_match('/^\d+\.\d+\.\d+$/', trim($version));
    }
}
