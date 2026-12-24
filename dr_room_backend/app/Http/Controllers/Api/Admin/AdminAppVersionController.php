<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Services\AppVersionConfigService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AdminAppVersionController extends Controller
{
    public function index(): JsonResponse
    {
        return response()->json([
            'success' => true,
            'data' => AppVersionConfigService::rawConfig(),
        ]);
    }

    public function update(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'latest_version' => ['required', 'regex:/^\d+\.\d+\.\d+$/'],
            'min_required_version' => ['required', 'regex:/^\d+\.\d+\.\d+$/'],
            'force_update' => 'boolean',
            'auto_store_check' => 'boolean',
            'android_package_name' => 'nullable|string|max:160',
            'android_store_url' => 'nullable|url|max:500',
            'ios_app_id' => 'nullable|string|max:64',
            'ios_bundle_id' => 'nullable|string|max:160',
            'ios_store_url' => 'nullable|url|max:500',
            'update_title_ckb' => 'nullable|string|max:200',
            'update_title_kmr' => 'nullable|string|max:200',
            'update_title_ar' => 'nullable|string|max:200',
            'update_title_en' => 'nullable|string|max:200',
            'update_message_ckb' => 'nullable|string|max:1000',
            'update_message_kmr' => 'nullable|string|max:1000',
            'update_message_ar' => 'nullable|string|max:1000',
            'update_message_en' => 'nullable|string|max:1000',
        ]);

        $saved = AppVersionConfigService::save($validated);

        ActivityLog::record(
            'updated_app_version',
            null,
            'v' . $saved['latest_version'],
            [
                'min_required_version' => $saved['min_required_version'],
                'force_update' => $saved['force_update'],
            ]
        );

        return response()->json([
            'success' => true,
            'message' => 'ڕێکخستنی وەشانی ئەپ بە سەرکەوتوویی نوێکرایەوە',
            'data' => $saved,
        ]);
    }

    public function syncStores(): JsonResponse
    {
        $result = AppVersionConfigService::syncFromStores();

        return response()->json([
            'success' => true,
            'message' => 'پشکنینی ستۆرەکانی App Store و Google Play تەواو بوو',
            'detected' => $result['detected'],
            'data' => $result['config'],
        ]);
    }
}
