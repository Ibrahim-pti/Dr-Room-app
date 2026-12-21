<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\AppNotification;
use App\Models\DeviceToken;
use App\Services\FcmService;
use App\Services\TranslationService;
use App\Support\ApiLocale;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;
use Stichoza\GoogleTranslate\GoogleTranslate;

class NotificationController extends Controller
{
    public function index(Request $request)
    {
        $lang = ApiLocale::current($request);
        $scope = trim((string) $request->input('scope', ''));
        $statusFilter = trim((string) $request->input('status', 'all')); // all|active|archived
        $dateFilter = trim((string) $request->input('date', ''));
        $fromDate = trim((string) $request->input('from_date', ''));
        $toDate = trim((string) $request->input('to_date', ''));
        $weekdayFilter = $request->filled('weekday') ? (int) $request->input('weekday') : null; // 1=Mon .. 7=Sun (ISO-8601)
        $typeFilter = trim((string) $request->input('type', ''));

        $query = AppNotification::query();

        if (in_array($scope, ['admin', 'broadcast'], true)) {
            $query->where(function ($q) {
                $q->whereNull('user_id')->orWhereNotNull('created_by');
            });
        }

        if ($typeFilter !== '' && $typeFilter !== 'all') {
            $query->where('type', $typeFilter);
        }

        $items = $query
            ->orderByDesc('notification_date')
            ->orderByDesc('id')
            ->get()
            ->filter(function (AppNotification $item) use ($statusFilter, $dateFilter, $fromDate, $toDate, $weekdayFilter) {
                $isArchived = $item->isEffectivelyArchived();
                if ($statusFilter === 'active' && $isArchived) {
                    return false;
                }
                if ($statusFilter === 'archived' && !$isArchived) {
                    return false;
                }

                $eff = $item->effectiveCarbon();
                $ymd = $eff->format('Y-m-d');
                if ($dateFilter !== '' && $ymd !== $dateFilter) {
                    return false;
                }
                if ($fromDate !== '' && $ymd < $fromDate) {
                    return false;
                }
                if ($toDate !== '' && $ymd > $toDate) {
                    return false;
                }
                if ($weekdayFilter !== null && $eff->dayOfWeekIso !== $weekdayFilter) {
                    return false;
                }

                return true;
            })
            ->sortByDesc(function (AppNotification $item) {
                return sprintf('%s-%010d', $item->effectiveCarbon()->format('Y-m-d'), $item->id);
            })
            ->map(fn (AppNotification $n) => $this->formatNotification($n, $lang))
            ->values();

        return response()->json($items);
    }

    public function store(Request $request)
    {
        $request->validate([
            'title' => 'required|string|max:255',
            'message' => 'required|string|max:4000',
            'type' => 'nullable|string|max:50',
            'user_id' => 'nullable|exists:users,id',
            'data' => 'nullable|array',
            'target' => 'nullable|string|max:100',
            'notification_date' => 'nullable|date',
            'date' => 'nullable|date',
            'end_date' => 'nullable|date|after_or_equal:notification_date',
            'is_archived' => 'nullable|boolean',
            'image' => 'nullable|image|mimes:jpeg,png,jpg,gif,webp|max:4096',
        ]);

        $extraData = is_array($request->data) ? $request->data : [];
        if ($request->filled('target') && empty($extraData['target'])) {
            $extraData['target'] = (string) $request->target;
        }

        $rawDate = $request->input('notification_date') ?? $request->input('date');
        $notificationDate = $rawDate
            ? Carbon::parse((string) $rawDate)->format('Y-m-d')
            : now('Asia/Baghdad')->format('Y-m-d');

        $endDate = $request->filled('end_date')
            ? Carbon::parse((string) $request->input('end_date'))->format('Y-m-d')
            : null;

        if ($endDate !== null && $endDate < $notificationDate) {
            return response()->json([
                'message' => 'End date must be on or after the notification date.',
            ], 422);
        }

        $isArchived = $request->boolean('is_archived', false);

        $data = [
            'title' => $request->title,
            'message' => $request->message,
            'type' => $request->type ?? 'general',
            'notification_date' => $notificationDate,
            'end_date' => $endDate,
            'data' => !empty($extraData) ? $extraData : null,
            'user_id' => $request->user_id,
            'is_archived' => $isArchived,
            'archived_at' => $isArchived ? now() : null,
            'created_by' => $request->user()?->id,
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

        if (
            empty($data['title_en']) ||
            empty($data['title_ar']) ||
            empty($data['title_kmr']) ||
            empty($data['message_en']) ||
            empty($data['message_ar']) ||
            empty($data['message_kmr'])
        ) {
            try {
                $tr = new GoogleTranslate();
                if (empty($data['title_en'])) {
                    $data['title_en'] = $tr->setTarget('en')->translate($request->title);
                }
                if (empty($data['title_ar'])) {
                    $data['title_ar'] = $tr->setTarget('ar')->translate($request->title);
                }
                if (empty($data['title_kmr'])) {
                    $data['title_kmr'] = TranslationService::translate($request->title, 'kmr', 'ckb');
                }
                if (empty($data['message_en'])) {
                    $data['message_en'] = $tr->setTarget('en')->translate($request->message);
                }
                if (empty($data['message_ar'])) {
                    $data['message_ar'] = $tr->setTarget('ar')->translate($request->message);
                }
                if (empty($data['message_kmr'])) {
                    $data['message_kmr'] = TranslationService::translate($request->message, 'kmr', 'ckb');
                }
            } catch (\Throwable $e) {
                \Log::warning('Translation error: ' . $e->getMessage());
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

        if ($notification->isEffectivelyArchived()) {
            $delivery = ['sent' => 0, 'failed' => 0, 'invalid' => [], 'skipped' => 'archived'];
        } elseif ($request->user_id) {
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
            $allIds = DeviceToken::distinct()->pluck('user_id')->filter()->all();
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
            'notification' => $this->formatNotification($notification->fresh(), ApiLocale::current($request)),
            'push' => $delivery,
        ], 201);
    }

    public function show(Request $request, string $id)
    {
        $notification = AppNotification::findOrFail($id);
        return response()->json($this->formatNotification($notification, ApiLocale::current($request)));
    }

    public function update(Request $request, string $id)
    {
        $notification = AppNotification::findOrFail($id);

        $request->validate([
            'title' => 'nullable|string|max:255',
            'message' => 'nullable|string|max:4000',
            'type' => 'nullable|string|max:50',
            'user_id' => 'nullable|exists:users,id',
            'notification_date' => 'nullable|date',
            'date' => 'nullable|date',
            'end_date' => 'nullable|date',
            'is_archived' => 'nullable|boolean',
        ]);

        $data = [];
        foreach (['title', 'message', 'type', 'user_id', 'title_en', 'title_ar', 'title_kmr', 'message_en', 'message_ar', 'message_kmr'] as $field) {
            if ($request->has($field)) {
                $data[$field] = $request->input($field);
            }
        }

        if ($request->has('notification_date') || $request->has('date')) {
            $rawDate = $request->input('notification_date') ?? $request->input('date');
            $data['notification_date'] = $rawDate
                ? Carbon::parse((string) $rawDate)->format('Y-m-d')
                : null;
        }

        if ($request->has('end_date')) {
            $rawEnd = $request->input('end_date');
            $data['end_date'] = $rawEnd
                ? Carbon::parse((string) $rawEnd)->format('Y-m-d')
                : null;
        }

        if ($request->has('is_archived')) {
            $arch = $request->boolean('is_archived');
            $data['is_archived'] = $arch;
            $data['archived_at'] = $arch ? now() : null;
        }

        if ($request->filled('title') && $request->title !== $notification->title) {
            try {
                $tr = new GoogleTranslate();
                $data['title_en'] = $request->title_en ?: $tr->setTarget('en')->translate($request->title);
                $tr2 = new GoogleTranslate();
                $data['title_ar'] = $request->title_ar ?: $tr2->setTarget('ar')->translate($request->title);
                $data['title_kmr'] = $request->title_kmr ?: TranslationService::translate($request->title, 'kmr', 'ckb');
            } catch (\Throwable $e) {
                \Log::error('Translation error: ' . $e->getMessage());
            }
        }

        if ($request->filled('message') && $request->message !== $notification->message) {
            try {
                $tr = new GoogleTranslate();
                $data['message_en'] = $request->message_en ?: $tr->setTarget('en')->translate($request->message);
                $tr2 = new GoogleTranslate();
                $data['message_ar'] = $request->message_ar ?: $tr2->setTarget('ar')->translate($request->message);
                $data['message_kmr'] = $request->message_kmr ?: TranslationService::translate($request->message, 'kmr', 'ckb');
            } catch (\Throwable $e) {
                \Log::error('Translation error: ' . $e->getMessage());
            }
        }

        $notification->update($data);

        return response()->json($this->formatNotification($notification->fresh(), ApiLocale::current($request)));
    }

    public function archive(Request $request, string $id)
    {
        $notification = AppNotification::findOrFail($id);
        $notification->update([
            'is_archived' => true,
            'archived_at' => now(),
        ]);

        ActivityLog::record('updated', $notification, 'ئەرشیفکردنی ئاگادارکردنەوە #' . $notification->id);

        return response()->json($this->formatNotification($notification->fresh(), ApiLocale::current($request)));
    }

    public function restore(Request $request, string $id)
    {
        $notification = AppNotification::findOrFail($id);
        $today = now('Asia/Baghdad')->toDateString();

        $updates = [
            'is_archived' => false,
            'archived_at' => null,
        ];
        if ($notification->end_date !== null && $notification->end_date->format('Y-m-d') < $today) {
            $updates['end_date'] = null;
        }
        $notification->update($updates);

        ActivityLog::record('updated', $notification, 'گەڕاندنەوەی ئاگادارکردنەوە #' . $notification->id);

        return response()->json($this->formatNotification($notification->fresh(), ApiLocale::current($request)));
    }

    public function destroy(string $id)
    {
        $notification = AppNotification::findOrFail($id);
        if (!empty($notification->image_path)) {
            Storage::disk('public')->delete($notification->image_path);
        }
        $notification->delete();

        return response()->json(null, 204);
    }

    private function formatNotification(AppNotification $n, string $lang): array
    {
        $eff = $n->effectiveCarbon();
        $weekdayNames = match ($lang) {
            'kmr' => [1 => 'دووشەم', 2 => 'سێشەم', 3 => 'چوارشەم', 4 => 'پێنجشەم', 5 => 'ئەینی', 6 => 'شەم', 7 => 'ئێکشەم'],
            'ar' => [1 => 'الإثنين', 2 => 'الثلاثاء', 3 => 'الأربعاء', 4 => 'الخميس', 5 => 'الجمعة', 6 => 'السبت', 7 => 'الأحد'],
            'en' => [1 => 'Monday', 2 => 'Tuesday', 3 => 'Wednesday', 4 => 'Thursday', 5 => 'Friday', 6 => 'Saturday', 7 => 'Sunday'],
            default => [1 => 'دووشەممە', 2 => 'سێشەممە', 3 => 'چوارشەممە', 4 => 'پێنجشەممە', 5 => 'هەینی', 6 => 'شەممە', 7 => 'یەکشەممە'],
        };

        $localizedTitle = match ($lang) {
            'kmr' => $n->title_kmr ?: $n->title,
            'ar' => $n->title_ar ?: $n->title,
            'en' => $n->title_en ?: $n->title,
            default => $n->title,
        };

        $localizedMessage = match ($lang) {
            'kmr' => $n->message_kmr ?: $n->message,
            'ar' => $n->message_ar ?: $n->message,
            'en' => $n->message_en ?: $n->message,
            default => $n->message,
        };

        return [
            'id' => $n->id,
            'title' => $n->title,
            'title_en' => $n->title_en,
            'title_ar' => $n->title_ar,
            'title_kmr' => $n->title_kmr,
            'localized_title' => $localizedTitle,
            'message' => $n->message,
            'message_en' => $n->message_en,
            'message_ar' => $n->message_ar,
            'message_kmr' => $n->message_kmr,
            'localized_message' => $localizedMessage,
            'type' => $n->type ?? 'general',
            'notification_date' => $n->notification_date?->format('Y-m-d') ?? $eff->format('Y-m-d'),
            'end_date' => $n->end_date?->format('Y-m-d'),
            'weekday' => $eff->dayOfWeekIso,
            'weekday_label' => $weekdayNames[$eff->dayOfWeekIso] ?? '',
            'data' => $n->data,
            'user_id' => $n->user_id,
            'is_read' => (bool) $n->is_read,
            'is_archived' => (bool) $n->is_archived,
            'is_effectively_archived' => $n->isEffectivelyArchived(),
            'archived_at' => $n->archived_at?->toIso8601String(),
            'created_by' => $n->created_by,
            'image_path' => $n->image_path,
            'image_url' => \App\Models\Order::resolveStorageUrl($n->image_path),
            'created_at' => $n->created_at?->toIso8601String(),
            'updated_at' => $n->updated_at?->toIso8601String(),
        ];
    }
}
