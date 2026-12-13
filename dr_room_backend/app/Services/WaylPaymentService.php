<?php

namespace App\Services;

use Illuminate\Support\Facades\Http;

/**
 * HTTP client and webhook verifier for the Wayl payment gateway (api.thewayl.com).
 */
class WaylPaymentService
{
    public function isConfigured(): bool
    {
        return trim((string) config('services.wayl.api_key', '')) !== '';
    }

    public function baseUrl(): string
    {
        return rtrim((string) config('services.wayl.base_url', 'https://api.thewayl.com'), '/');
    }

    public function environment(): string
    {
        $env = strtolower(trim((string) config('services.wayl.env', 'live')));

        return in_array($env, ['test', 'live'], true) ? $env : 'live';
    }

    /**
     * Resolve a deterministic webhook signing secret of at least 10 chars.
     */
    public function webhookSecret(?string $override = null): string
    {
        $candidate = trim((string) ($override ?: config('services.wayl.webhook_secret', '')));
        if (strlen($candidate) >= 10) {
            return $candidate;
        }

        $appKey = (string) config('app.key', '');
        if ($appKey === '') {
            throw new \RuntimeException('WAYL_WEBHOOK_SECRET or APP_KEY must be configured.');
        }

        return substr(hash_hmac('sha256', 'drroom-wayl', $appKey), 0, 32);
    }

    /**
     * Verify the configured Wayl merchant authentication token via GET /api/v1/verify-auth-key.
     */
    public function verifyAuthKey(): array
    {
        if (! $this->isConfigured()) {
            return [
                'ok' => false,
                'status' => 503,
                'message' => 'Wayl API key is not configured.',
                'body' => null,
            ];
        }

        try {
            $response = Http::timeout(15)
                ->acceptJson()
                ->withHeaders($this->authHeaders())
                ->get($this->baseUrl() . '/api/v1/verify-auth-key');

            return [
                'ok' => $response->successful(),
                'status' => $response->status(),
                'message' => $response->successful()
                    ? 'Wayl API authentication key is valid.'
                    : ($response->json('message') ?? 'Wayl API key verification failed.'),
                'body' => $response->json(),
            ];
        } catch (\Throwable $e) {
            return [
                'ok' => false,
                'status' => 502,
                'message' => 'Failed to reach Wayl API: ' . $e->getMessage(),
                'body' => null,
            ];
        }
    }

    /**
     * Create a hosted Wayl payment link via POST /api/v1/links.
     *
     * @param  array{
     *     reference_id: string,
     *     amount: int|float,
     *     title?: string,
     *     currency?: string,
     *     items?: array,
     *     custom_parameter?: string,
     *     redirection_url: string,
     *     webhook_url: string,
     *     webhook_secret?: string,
     * }  $params
     */
    public function createLink(array $params): array
    {
        if (! $this->isConfigured()) {
            return [
                'ok' => false,
                'status' => 503,
                'message' => 'Wayl payment gateway is not configured on the server.',
            ];
        }

        $totalIqd = max(1, (int) round((float) $params['amount']));
        $title = trim((string) ($params['title'] ?? 'DrRoom Medical Service'));
        if ($title === '') {
            $title = 'DrRoom Medical Service';
        }

        $payload = [
            'env'             => $this->environment(),
            'referenceId'     => (string) $params['reference_id'],
            'total'           => $totalIqd,
            'currency'        => strtoupper((string) ($params['currency'] ?? 'IQD')),
            'customParameter' => (string) ($params['custom_parameter'] ?? ''),
            'lineItem'        => $this->buildLineItems($totalIqd, (array) ($params['items'] ?? []), $title),
            'webhookUrl'      => (string) $params['webhook_url'],
            'webhookSecret'   => $this->webhookSecret($params['webhook_secret'] ?? null),
            'redirectionUrl'  => (string) $params['redirection_url'],
        ];

        try {
            $response = Http::timeout(20)
                ->acceptJson()
                ->asJson()
                ->withHeaders($this->authHeaders())
                ->post($this->baseUrl() . '/api/v1/links', $payload);

            $json = $response->json() ?? [];
            $data = is_array($json['data'] ?? null) ? $json['data'] : $json;
            $checkoutUrl = (string) ($data['url'] ?? '');

            if (! $response->successful() || $checkoutUrl === '') {
                return [
                    'ok'      => false,
                    'status'  => $response->status() ?: 502,
                    'message' => (string) ($json['message'] ?? $json['error'] ?? 'Failed to generate Wayl checkout link.'),
                    'raw'     => $json,
                ];
            }

            return [
                'ok'           => true,
                'status'       => $response->status(),
                'url'          => $checkoutUrl,
                'reference_id' => (string) ($data['referenceId'] ?? $params['reference_id']),
                'wayl_id'      => $data['id'] ?? null,
                'code'         => $data['code'] ?? null,
                'wayl_status'  => (string) ($data['status'] ?? 'Created'),
                'raw'          => $json,
                'message'      => (string) ($json['message'] ?? 'Link created successfully.'),
            ];
        } catch (\Throwable $e) {
            return [
                'ok'      => false,
                'status'  => 502,
                'message' => 'Connection to Wayl failed: ' . $e->getMessage(),
                'raw'     => null,
            ];
        }
    }

    /**
     * Fetch the live link status from Wayl via GET /api/v1/links/{referenceId}.
     */
    public function getLink(string $referenceId): array
    {
        if (! $this->isConfigured()) {
            return [
                'ok' => false,
                'status' => 503,
                'message' => 'Wayl payment gateway is not configured on the server.',
            ];
        }

        try {
            $response = Http::timeout(15)
                ->acceptJson()
                ->withHeaders($this->authHeaders())
                ->get($this->baseUrl() . '/api/v1/links/' . urlencode($referenceId));

            $json = $response->json() ?? [];
            $data = is_array($json['data'] ?? null) ? $json['data'] : $json;

            if (! $response->successful()) {
                return [
                    'ok'      => false,
                    'status'  => $response->status() ?: 502,
                    'message' => (string) ($json['message'] ?? 'Unable to fetch Wayl payment status.'),
                    'raw'     => $json,
                ];
            }

            return [
                'ok'             => true,
                'status'         => $response->status(),
                'reference_id'   => (string) ($data['referenceId'] ?? $referenceId),
                'wayl_id'        => $data['id'] ?? null,
                'wayl_status'    => (string) ($data['status'] ?? 'Created'),
                'payment_method' => $data['paymentMethod'] ?? null,
                'total'          => $data['total'] ?? null,
                'completed_at'   => $data['completedAt'] ?? null,
                'url'            => $data['url'] ?? null,
                'raw'            => $json,
                'message'        => (string) ($json['message'] ?? 'OK'),
            ];
        } catch (\Throwable $e) {
            return [
                'ok'      => false,
                'status'  => 502,
                'message' => 'Connection to Wayl failed: ' . $e->getMessage(),
                'raw'     => null,
            ];
        }
    }

    /**
     * Map Wayl link statuses (Created/Pending/Processing/Complete/Delivered/Cancelled/Rejected/Returned)
     * into DrRoom transaction statuses (pending | completed | failed).
     */
    public function mapStatus(?string $waylStatus): string
    {
        $normalized = strtolower(trim((string) $waylStatus));

        if (in_array($normalized, ['complete', 'completed', 'paid', 'delivered', 'success', 'succeeded'], true)) {
            return 'completed';
        }

        if (in_array($normalized, ['cancelled', 'canceled', 'rejected', 'failed', 'expired', 'returned', 'void'], true)) {
            return 'failed';
        }

        return 'pending';
    }

    /**
     * Timing-safe verification of Wayl's `x-wayl-signature-256` HMAC-SHA256 signature.
     */
    public function verifyWebhookSignature(string $rawBody, ?string $signatureHeader, ?string $secretOverride = null): bool
    {
        $header = trim((string) $signatureHeader);
        if ($header === '') {
            return false;
        }

        if (str_starts_with(strtolower($header), 'sha256=')) {
            $header = substr($header, 7);
        }

        $expected = hash_hmac('sha256', $rawBody, $this->webhookSecret($secretOverride));

        return hash_equals(strtolower($expected), strtolower($header));
    }

    /**
     * Build `lineItem` entries whose net sum is guaranteed to equal `$totalIqd`.
     */
    public function buildLineItems(int $totalIqd, array $items, string $fallbackLabel): array
    {
        $normalized = [];
        $runningSum = 0;

        foreach ($items as $item) {
            if (! is_array($item)) {
                continue;
            }
            $label = trim((string) ($item['label'] ?? $item['name'] ?? ''));
            $qty = max(1, (int) ($item['quantity'] ?? 1));
            $unitOrAmount = (float) ($item['amount'] ?? ((float) ($item['price'] ?? 0) * $qty));
            $amountInt = (int) round($unitOrAmount);
            if ($label === '' || $amountInt <= 0) {
                continue;
            }

            $normalized[] = [
                'label'  => mb_substr($qty > 1 && ! isset($item['amount']) ? "{$label} ×{$qty}" : $label, 0, 80),
                'amount' => $amountInt,
                'type'   => 'increase',
            ];
            $runningSum += $amountInt;
        }

        if (empty($normalized) || $runningSum <= 0) {
            return [[
                'label'  => mb_substr($fallbackLabel, 0, 80),
                'amount' => $totalIqd,
                'type'   => 'increase',
            ]];
        }

        $diff = $totalIqd - $runningSum;
        if ($diff > 0) {
            $normalized[] = [
                'label'  => 'خزمەتگوزاری و گەیاندن',
                'amount' => $diff,
                'type'   => 'increase',
            ];
        } elseif ($diff < 0) {
            $discount = abs($diff);
            // If discount equals or exceeds line item sum, fall back to clean net single line item.
            if ($discount >= $runningSum) {
                return [[
                    'label'  => mb_substr($fallbackLabel, 0, 80),
                    'amount' => $totalIqd,
                    'type'   => 'increase',
                ]];
            }
            $normalized[] = [
                'label'  => 'داشکاندن',
                'amount' => $discount,
                'type'   => 'decrease',
            ];
        }

        return $normalized;
    }

    private function authHeaders(): array
    {
        return [
            'X-WAYL-AUTHENTICATION' => (string) config('services.wayl.api_key'),
        ];
    }
}
