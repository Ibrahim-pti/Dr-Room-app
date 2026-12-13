<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

class AiClinicalProxyController extends Controller
{
    /**
     * Authenticated proxy for clinical AI image/text analysis so Gemini API keys
     * never need to be embedded inside mobile app binaries.
     */
    public function generate(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'prompt' => 'required|string|max:16000',
            'image_base64' => 'nullable|string',
            'mime_type' => 'nullable|string|in:image/jpeg,image/png,image/webp',
            'model' => 'nullable|string|max:64',
        ]);

        $rawKeys = (string) config('services.gemini.key', '');
        $keys = array_values(array_filter(array_map('trim', explode(',', $rawKeys))));

        if ($keys === []) {
            return response()->json([
                'error' => 'AI service is not configured on the server.',
            ], 503);
        }

        $allowedModels = [
            'gemini-3.5-flash-lite',
            'gemini-3.1-flash-lite',
            'gemini-flash-lite-latest',
            'gemini-flash-latest',
        ];
        $requestedModel = trim((string) ($validated['model'] ?? ''));
        $model = in_array($requestedModel, $allowedModels, true)
            ? $requestedModel
            : (string) config('services.gemini.vision_model', 'gemini-3.5-flash-lite');

        $parts = [['text' => $validated['prompt']]];
        if (!empty($validated['image_base64'])) {
            $parts[] = [
                'inline_data' => [
                    'mime_type' => $validated['mime_type'] ?? 'image/jpeg',
                    'data' => $validated['image_base64'],
                ],
            ];
        }

        $payload = [
            'contents' => [['parts' => $parts]],
            'generationConfig' => [
                'response_mime_type' => 'application/json',
                'temperature' => 0.15,
            ],
        ];

        $url = "https://generativelanguage.googleapis.com/v1beta/models/{$model}:generateContent";

        foreach ($keys as $apiKey) {
            try {
                $response = Http::timeout(25)
                    ->acceptJson()
                    ->withHeaders(['x-goog-api-key' => $apiKey])
                    ->post($url, $payload);

                if (!$response->successful()) {
                    Log::warning('AiClinicalProxy upstream non-200', [
                        'status' => $response->status(),
                        'model' => $model,
                    ]);
                    continue;
                }

                $text = data_get($response->json(), 'candidates.0.content.parts.0.text');
                if (!is_string($text) || trim($text) === '') {
                    continue;
                }

                $cleaned = trim(preg_replace('/^```(?:json)?\s*|\s*```$/m', '', trim($text)));
                $decoded = json_decode($cleaned, true);
                if (is_array($decoded)) {
                    return response()->json(['data' => $decoded]);
                }
            } catch (\Throwable $e) {
                Log::warning('AiClinicalProxy exception: ' . $e->getMessage());
            }
        }

        return response()->json([
            'error' => 'Unable to complete AI analysis right now.',
        ], 502);
    }
}
