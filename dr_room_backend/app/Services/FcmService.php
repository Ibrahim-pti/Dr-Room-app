<?php

namespace App\Services;

use App\Models\DeviceToken;
use Google\Auth\Credentials\ServiceAccountCredentials;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

/**
 * Firebase Cloud Messaging over the HTTP v1 API.
 *
 * Needs two things in .env:
 *   FCM_PROJECT_ID=your-firebase-project-id
 *   FCM_CREDENTIALS=storage/app/firebase-service-account.json
 *
 * Without them every send is a no-op that logs a warning, so the rest of the
 * app keeps working while Firebase is not configured yet.
 */
class FcmService
{
    private const ENDPOINT = 'https://fcm.googleapis.com/v1/projects/%s/messages:send';
    private const SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';

    public function isConfigured(): bool
    {
        return filled(config('services.fcm.project_id'))
            && file_exists($this->credentialsPath());
    }

    /**
     * Send to a set of device tokens. Returns [sent, failed, invalid tokens].
     */
    public function sendToTokens(array $tokens, string $title, string $body, array $data = [], ?string $imageUrl = null): array
    {
        $tokens = array_values(array_filter(array_unique($tokens)));

        if ($tokens === []) {
            return ['sent' => 0, 'failed' => 0, 'invalid' => []];
        }

        if (!$this->isConfigured()) {
            Log::warning('FCM is not configured; notification not delivered.', [
                'title' => $title,
                'tokens' => count($tokens),
            ]);
            return ['sent' => 0, 'failed' => count($tokens), 'invalid' => [], 'reason' => 'not_configured'];
        }

        $accessToken = $this->accessToken();
        $url = sprintf(self::ENDPOINT, config('services.fcm.project_id'));

        $sent = 0;
        $failed = 0;
        $invalid = [];

        $notificationPayload = [
            'title' => $title,
            'body'  => $body,
        ];
        if (!empty($imageUrl)) {
            $notificationPayload['image'] = $imageUrl;
            $data['image'] = $imageUrl;
        }

        foreach ($tokens as $token) {
            $androidNotification = [
                'icon' => 'launcher_icon',
                'color' => '#3B82F6',
                'sound' => 'default',
                'channel_id' => 'drroom_high_importance_channel',
                'notification_priority' => 'PRIORITY_MAX',
                'visibility' => 'PUBLIC',
                'default_sound' => true,
                'default_vibrate_timings' => true,
            ];
            if (!empty($imageUrl)) {
                $androidNotification['image'] = $imageUrl;
            }

            $message = [
                'token' => $token,

                'notification' => $notificationPayload,
                'data' => array_map(fn ($v) => (string)$v, $data),
                'android' => [
                    'priority' => 'high',
                    'notification' => $androidNotification,
                ],
                'apns' => [
                    'headers' => [
                        'apns-priority' => '10',
                    ],
                    'payload' => [
                        'aps' => [
                            'sound' => 'default',
                            'badge' => 1,
                            'mutable-content' => 1,
                        ],
                    ],
                ],
            ];

            if (!empty($imageUrl)) {
                $message['apns']['fcm_options'] = ['image' => $imageUrl];
            }


            $response = Http::withToken($accessToken)
                ->acceptJson()
                ->post($url, ['message' => $message]);

            if ($response->successful()) {
                $sent++;
                continue;
            }

            $failed++;

            // 404/UNREGISTERED/INVALID_ARGUMENT means the token is invalid or app uninstalled — drop the token.
            if ($response->status() === 404 || 
                str_contains($response->body(), 'UNREGISTERED') || 
                str_contains($response->body(), 'INVALID_ARGUMENT') ||
                str_contains($response->body(), 'SENDER_ID_MISMATCH')) {
                $invalid[] = $token;
            } else {
                Log::warning('FCM send failed', ['status' => $response->status(), 'body' => $response->body()]);
            }

        }

        if ($invalid !== []) {
            DeviceToken::whereIn('token', $invalid)->delete();
        }

        return ['sent' => $sent, 'failed' => $failed, 'invalid' => $invalid];
    }

    /** Broadcast to every registered device, or just one user's devices. */
    public function sendToUsers(?array $userIds, string $title, string $body, array $data = [], ?string $imageUrl = null): array
    {
        $query = DeviceToken::query();

        if ($userIds !== null) {
            $query->whereIn('user_id', $userIds);
        }

        return $this->sendToTokens($query->pluck('token')->all(), $title, $body, $data, $imageUrl);
    }

    /**
     * Send localized push notifications grouped by each user's preferred locale (`users.locale`).
     *
     * @param array<string, string> $titles   Keys: ckb, kmr, ar, en
     * @param array<string, string> $messages Keys: ckb, kmr, ar, en
     */
    public function sendLocalizedToUsers(
        array $userIds,
        array $titles,
        array $messages,
        array $data = [],
        ?string $imageUrl = null
    ): array {
        $ids = array_values(array_unique(array_filter(array_map('intval', $userIds))));
        if ($ids === []) {
            return ['sent' => 0, 'failed' => 0, 'invalid' => []];
        }

        $users = \App\Models\User::whereIn('id', $ids)->get(['id', 'locale']);
        $grouped = [];
        foreach ($users as $u) {
            $loc = \App\Support\ApiLocale::normalize($u->locale ?? null) ?? 'ckb';
            $grouped[$loc][] = $u->id;
        }
        if ($grouped === []) {
            $grouped['ckb'] = $ids;
        }

        $sent = 0;
        $failed = 0;
        $invalid = [];
        foreach ($grouped as $loc => $locUserIds) {
            $title = \App\Support\ApiLocale::pick($titles, $loc);
            $body = \App\Support\ApiLocale::pick($messages, $loc);
            $res = $this->sendToUsers($locUserIds, $title, $body, $data, $imageUrl);
            $sent += (int) ($res['sent'] ?? 0);
            $failed += (int) ($res['failed'] ?? 0);
            if (!empty($res['invalid']) && is_array($res['invalid'])) {
                $invalid = array_merge($invalid, $res['invalid']);
            }
        }

        return ['sent' => $sent, 'failed' => $failed, 'invalid' => $invalid];
    }

    /** OAuth token for the service account, cached until just before it expires. */
    private function accessToken(): string
    {
        return Cache::remember('fcm.access_token', 3300, function () {
            $credentials = new ServiceAccountCredentials(self::SCOPE, $this->credentialsPath());

            return $credentials->fetchAuthToken()['access_token'];
        });
    }

    private function credentialsPath(): string
    {
        $path = (string)config('services.fcm.credentials');

        return str_starts_with($path, '/') ? $path : base_path($path);
    }
}
