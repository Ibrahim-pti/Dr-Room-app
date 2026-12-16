<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use App\Models\AppNotification;
use App\Services\FcmService;
use Stichoza\GoogleTranslate\GoogleTranslate;

class NotificationController extends Controller
{
    public function index()
    {
        return AppNotification::latest()->get();
    }

    public function store(Request $request)
    {
        $request->validate([
            'title' => 'required|string',
            'message' => 'required|string',
            'type' => 'nullable|string',
            'user_id' => 'nullable|exists:users,id',
            'data' => 'nullable|array',
            'target' => 'nullable|string',
            'image' => 'nullable|image|mimes:jpeg,png,jpg,gif|max:2048'
        ]);

        $extraData = is_array($request->data) ? $request->data : [];
        if ($request->filled('target') && empty($extraData['target'])) {
            $extraData['target'] = (string) $request->target;
        }

        $data = [
            'title' => $request->title,
            'message' => $request->message,
            'type' => $request->type ?? 'general',
            'data' => !empty($extraData) ? $extraData : null,
            'user_id' => $request->user_id,
        ];

        if ($request->hasFile('image')) {
            $data['image_path'] = $request->file('image')->store('notifications', 'public');
        }

        $data['title_en'] = $request->title_en ?: null;
        $data['title_kmr'] = $request->title_kmr ?: null;
        $data['title_ar'] = $request->title_ar ?: null;
        $data['message_en'] = $request->message_en ?: null;
        $data['message_kmr'] = $request->message_kmr ?: null;
        $data['message_ar'] = $request->message_ar ?: null;

        if (empty($data['title_en']) || empty($data['title_ar']) || empty($data['title_kmr']) || empty($data['message_en']) || empty($data['message_ar']) || empty($data['message_kmr'])) {
            try {
                $tr = new GoogleTranslate();
                if (empty($data['title_en'])) $data['title_en'] = $tr->setTarget('en')->translate($request->title);
                if (empty($data['title_ar'])) $data['title_ar'] = $tr->setTarget('ar')->translate($request->title);
                if (empty($data['title_kmr'])) $data['title_kmr'] = \App\Services\TranslationService::translate($request->title, 'kmr', 'ckb');
                if (empty($data['message_en'])) $data['message_en'] = $tr->setTarget('en')->translate($request->message);
                if (empty($data['message_ar'])) $data['message_ar'] = $tr->setTarget('ar')->translate($request->message);
                if (empty($data['message_kmr'])) $data['message_kmr'] = \App\Services\TranslationService::translate($request->message, 'kmr', 'ckb');
            } catch (\Throwable $e) {
                \Log::warning('Translation error: ' . $e->getMessage());
                // Fallback to original text if translation service fails
                $data['title_en'] = $data['title_en'] ?: $request->title;
                $data['title_kmr'] = $data['title_kmr'] ?: $request->title;
                $data['title_ar'] = $data['title_ar'] ?: $request->title;
                $data['message_en'] = $data['message_en'] ?: $request->message;
                $data['message_kmr'] = $data['message_kmr'] ?: $request->message;
                $data['message_ar'] = $data['message_ar'] ?: $request->message;
            }
        }

        $notification = AppNotification::create($data);


        $imageUrl = null;
        if (!empty($notification->image_path)) {
            $imageUrl = url('storage/' . $notification->image_path);
        }

        $pushData = [
            'notification_id' => $notification->id,
            'type' => $notification->type,
            'image_path' => $notification->image_path ?? '',
        ];
        // Null user_id means a broadcast across all users; otherwise localized per user.
        if ($request->user_id) {
            $delivery = app(FcmService::class)->sendLocalizedToUsers(
                [(int) $request->user_id],
                [
                    'ckb' => $notification->title,
                    'kmr' => $notification->title_kmr ?? $notification->title,
                    'ar' => $notification->title_ar ?? $notification->title,
                    'en' => $notification->title_en ?? $notification->title,
                ],
                [
                    'ckb' => $notification->message,
                    'kmr' => $notification->message_kmr ?? $notification->message,
                    'ar' => $notification->message_ar ?? $notification->message,
                    'en' => $notification->message_en ?? $notification->message,
                ],
                $pushData,
                $imageUrl
            );
        } else {
            $allIds = \App\Models\DeviceToken::distinct()->pluck('user_id')->filter()->all();
            $delivery = $allIds !== []
                ? app(FcmService::class)->sendLocalizedToUsers(
                    $allIds,
                    [
                        'ckb' => $notification->title,
                        'kmr' => $notification->title_kmr ?? $notification->title,
                        'ar' => $notification->title_ar ?? $notification->title,
                        'en' => $notification->title_en ?? $notification->title,
                    ],
                    [
                        'ckb' => $notification->message,
                        'kmr' => $notification->message_kmr ?? $notification->message,
                        'ar' => $notification->message_ar ?? $notification->message,
                        'en' => $notification->message_en ?? $notification->message,
                    ],
                    $pushData,
                    $imageUrl
                )
                : ['sent' => 0, 'failed' => 0, 'invalid' => []];
        }

        return response()->json([
            'notification' => $notification,
            'push' => $delivery,
        ], 201);
    }

    public function show(string $id)
    {
        return AppNotification::findOrFail($id);
    }

    public function update(Request $request, string $id)
    {
        $notification = AppNotification::findOrFail($id);
        
        $request->validate([
            'title' => 'nullable|string',
            'message' => 'nullable|string',
            'type' => 'nullable|string',
            'user_id' => 'nullable|exists:users,id'
        ]);

        $data = $request->all();

        if ($request->has('title') && $request->title != $notification->title) {
            try {
                $tr = new GoogleTranslate();
                $data['title_en'] = $request->title_en ?: $tr->setTarget('en')->translate($request->title);
                $tr2 = new GoogleTranslate();
                $data['title_ar'] = $request->title_ar ?: $tr2->setTarget('ar')->translate($request->title);
                $data['title_kmr'] = $request->title_kmr ?: \App\Services\TranslationService::translate($request->title, 'kmr', 'ckb');
            } catch (\Exception $e) {
                \Log::error('Translation error: ' . $e->getMessage());
            }
        }

        if ($request->has('message') && $request->message != $notification->message) {
            try {
                $tr = new GoogleTranslate();
                $data['message_en'] = $request->message_en ?: $tr->setTarget('en')->translate($request->message);
                $tr2 = new GoogleTranslate();
                $data['message_ar'] = $request->message_ar ?: $tr2->setTarget('ar')->translate($request->message);
                $data['message_kmr'] = $request->message_kmr ?: \App\Services\TranslationService::translate($request->message, 'kmr', 'ckb');
            } catch (\Exception $e) {
                \Log::error('Translation error: ' . $e->getMessage());
            }
        }

        $notification->update($data);

        return response()->json($notification);
    }

    public function destroy(string $id)
    {
        $notification = AppNotification::findOrFail($id);
        $notification->delete();

        return response()->json(null, 204);
    }
}
