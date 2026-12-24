<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Services\AiConfigService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AdminAiSettingsController extends Controller
{
    public function index(): JsonResponse
    {
        return response()->json([
            'success' => true,
            'data' => AiConfigService::adminSummary(),
        ]);
    }

    public function update(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'gemini_api_key' => 'nullable|string|max:2000',
            'vision_model' => 'required|string|in:' . implode(',', AiConfigService::ALLOWED_MODELS),
            'clear_gemini_key' => 'nullable|boolean',
        ]);

        $clearKey = (bool) ($validated['clear_gemini_key'] ?? false);

        AiConfigService::saveSettings(
            $validated['gemini_api_key'] ?? null,
            $validated['vision_model'],
            $clearKey
        );

        ActivityLog::record(
            'updated_ai_settings',
            null,
            'Gemini AI Settings',
            [
                'vision_model' => $validated['vision_model'],
                'key_changed' => filled($validated['gemini_api_key'] ?? null),
                'cleared' => $clearKey,
            ]
        );

        return response()->json([
            'success' => true,
            'message' => 'ڕێکخستنی Gemini AI بە سەرکەوتوویی نوێکرایەوە',
            'data' => AiConfigService::adminSummary(),
        ]);
    }

    public function test(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'gemini_api_key' => 'nullable|string|max:2000',
            'vision_model' => 'nullable|string|in:' . implode(',', AiConfigService::ALLOWED_MODELS),
        ]);

        $result = AiConfigService::testConnection(
            $validated['gemini_api_key'] ?? null,
            $validated['vision_model'] ?? null
        );

        return response()->json([
            'success' => $result['ok'],
            'message' => $result['message'],
            'status_code' => $result['status'],
            'model' => $result['model'],
        ], $result['ok'] ? 200 : 422);
    }
}
