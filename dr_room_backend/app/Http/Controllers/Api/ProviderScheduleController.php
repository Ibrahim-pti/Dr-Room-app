<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AppNotification;
use App\Models\StaffLeave;
use App\Models\User;
use App\Services\ProviderSlotService;
use Carbon\Carbon;
use Illuminate\Http\Request;

class ProviderScheduleController extends Controller
{
    private function normalizeType(?string $raw): ?string
    {
        $t = strtolower(trim((string) $raw));
        if (str_contains($t, 'nurs')) {
            return 'nurse';
        }
        if (str_contains($t, 'lab')) {
            return 'lab';
        }
        if (str_contains($t, 'driv') || str_contains($t, 'deliv')) {
            return 'driver';
        }
        return ProviderSlotService::isValidType($t) ? $t : null;
    }

    // ─── Admin: section-by-section (nurse | lab | driver) ──────────────────

    public function adminProviders(Request $request)
    {
        $type = $this->normalizeType($request->query('type', 'driver'));
        if (!$type) {
            return response()->json(['success' => false, 'message' => 'جۆری ستاف نادروستە'], 422);
        }

        $category = $request->query('category');
        $normalizedCategory = $category ? $this->normalizeType($category) : null;

        return response()->json([
            'success' => true,
            'type' => $type,
            'data' => ProviderSlotService::providerSummaries($type, $normalizedCategory),
        ]);
    }

    public function adminShow(string $type, int $userId)
    {
        $type = $this->normalizeType($type);
        if (!$type) {
            return response()->json(['success' => false, 'message' => 'جۆری ستاف نادروستە'], 422);
        }

        $resolvedId = ProviderSlotService::resolveUserId($type, $userId);
        if (!$resolvedId) {
            return response()->json(['success' => false, 'message' => 'ستاف نەدۆزرایەوە'], 404);
        }

        $profile = null;
        if ($type === 'driver') {
            $u = User::with('driver')->find($resolvedId);
            if ($u) {
                $fp = $u->driver?->resolvedFieldProfile() ?? [];
                $profile = [
                    'name' => $u->name,
                    'phone' => $u->phone,
                    'avatar_url' => $fp['profile_photo_url'] ?? $u->avatar_url,
                    'city' => $u->driver?->city ?? 'هەولێر',
                    'neighborhood' => $fp['neighborhood'] ?? null,
                    'duty_status' => $u->driver?->duty_status ?? 'offline',
                    'is_on_shift_now' => ProviderSlotService::isOnShift($resolvedId),
                    'applicant_role' => $fp['applicant_role'] ?? 'phlebotomist',
                    'availability_shift' => $fp['availability_shift'] ?? 'full_flex',
                    'work_days' => $fp['work_days'] ?? 'daily',
                    'service_areas' => $fp['service_areas'] ?? null,
                ];
            }
        }

        $today = ProviderSlotService::todayLocal();
        $leaves = StaffLeave::where('user_id', $resolvedId)
            ->orderByDesc('created_at')
            ->limit(20)
            ->get();

        return response()->json([
            'success' => true,
            'data' => [
                'user_id' => $resolvedId,
                'type' => $type,
                'profile' => $profile,
                'week' => ProviderSlotService::week($resolvedId, $type),
                'availability' => ProviderSlotService::availability($type, $resolvedId, $today, 7),
                'upcoming' => ProviderSlotService::upcoming($resolvedId, $type, 14),
                'leave_requests' => $leaves->map(fn (StaffLeave $l) => $l->toSummaryArray())->values()->all(),
            ],
        ]);
    }

    public function adminUpdate(Request $request, string $type, int $userId)
    {
        $type = $this->normalizeType($type);
        if (!$type) {
            return response()->json(['success' => false, 'message' => 'جۆری ستاف نادروستە'], 422);
        }

        $resolvedId = ProviderSlotService::resolveUserId($type, $userId);
        if (!$resolvedId) {
            return response()->json(['success' => false, 'message' => 'ستاف نەدۆزرایەوە'], 404);
        }

        $validated = $request->validate([
            'schedules' => 'required|array|min:1',
            'schedules.*.day_of_week' => 'required|string',
            'schedules.*.start_time' => 'required|string',
            'schedules.*.end_time' => 'required|string',
            'schedules.*.is_available' => 'required',
            'schedules.*.slot_minutes' => 'nullable|integer|min:10|max:240',
            'schedules.*.slot_capacity' => 'nullable|integer|min:1|max:50',
            'schedules.*.max_daily_orders' => 'nullable|integer|min:1|max:200',
        ]);

        ProviderSlotService::saveWeek($resolvedId, $type, $validated['schedules']);

        $today = ProviderSlotService::todayLocal();

        return response()->json([
            'success' => true,
            'message' => 'خشتەی دەوام بە سەرکەوتوویی پاشەکەوتکرا',
            'data' => [
                'week' => ProviderSlotService::week($resolvedId, $type),
                'availability' => ProviderSlotService::availability($type, $resolvedId, $today, 7),
            ],
        ]);
    }

    // ─── User App: public availability & slot validation ────────────────────

    public function availability(Request $request)
    {
        $type = $this->normalizeType($request->query('type', 'nurse'));
        if (!$type) {
            return response()->json(['success' => false, 'message' => 'جۆری خزمەتگوزاری نادروستە'], 422);
        }

        $days = max(1, min(ProviderSlotService::HORIZON_DAYS, (int) $request->query('days', 14)));
        $rawProviderId = $request->query('provider_id');
        $providerUserId = null;

        if ($rawProviderId !== null && $rawProviderId !== '' && $rawProviderId !== '0') {
            $providerUserId = ProviderSlotService::resolveUserId($type, $rawProviderId);
            if (!$providerUserId) {
                return response()->json([
                    'success' => true,
                    'data' => [
                        'type' => $type,
                        'provider_user_id' => null,
                        'days' => [],
                    ],
                ]);
            }
        }

        $today = ProviderSlotService::todayLocal();

        return response()->json([
            'success' => true,
            'data' => [
                'type' => $type,
                'provider_user_id' => $providerUserId,
                'days' => ProviderSlotService::availability($type, $providerUserId, $today, $days),
            ],
        ]);
    }

    public function checkSlot(Request $request)
    {
        $request->validate([
            'type' => 'required|string',
            'scheduled_at' => 'required|date',
            'provider_id' => 'nullable',
        ]);

        $type = $this->normalizeType($request->input('type'));
        if (!$type) {
            return response()->json(['success' => false, 'available' => false, 'message' => 'جۆری خزمەتگوزاری نادروستە'], 422);
        }

        $providerUserId = $request->filled('provider_id')
            ? ProviderSlotService::resolveUserId($type, $request->input('provider_id'))
            : null;

        $at = ProviderSlotService::parseWallClock($request->input('scheduled_at'));
        $available = ProviderSlotService::isBookable($type, $providerUserId, $at);

        return response()->json([
            'success' => true,
            'available' => $available,
            'message' => $available ? 'کاتەکە بەردەستە' : 'ئەم کاتە پڕبووەتەوە (گیراوە) یان بەردەست نییە',
        ]);
    }

    // ─── Driver App: own schedule, booked/free slots & upcoming deliveries ──

    public function driverSchedule(Request $request)
    {
        /** @var User $user */
        $user = $request->user();
        $user->loadMissing('driver');
        $fp = $user->driver?->resolvedFieldProfile() ?? [];
        $today = ProviderSlotService::todayLocal();
        $leaves = StaffLeave::where('user_id', $user->id)
            ->orderByDesc('created_at')
            ->limit(20)
            ->get();
        $isOnShiftNow = ProviderSlotService::isOnShift($user->id);
        $dutyStatus = $user->driver?->duty_status ?? 'offline';
        $attendance = ProviderSlotService::attendanceSnapshot($dutyStatus, $isOnShiftNow, $leaves);

        return response()->json([
            'success' => true,
            'data' => array_merge([
                'user_id' => $user->id,
                'is_on_shift_now' => $isOnShiftNow,
                'duty_status' => $dutyStatus,
                'availability_shift' => $fp['availability_shift'] ?? 'full_flex',
                'work_days' => $fp['work_days'] ?? 'daily',
                'week' => ProviderSlotService::week($user->id, 'driver', $user->driver),
                'availability' => ProviderSlotService::availability('driver', $user->id, $today, 7),
                'upcoming' => ProviderSlotService::upcoming($user->id, 'driver', 14),
            ], $attendance),
        ]);
    }

    // ─── Admin: Leave Requests & Absence Management ──────────────────────────

    public function leaves(Request $request)
    {
        $query = StaffLeave::with('user:id,name,phone')->orderByDesc('created_at');

        if ($request->filled('status') && $request->query('status') !== 'all') {
            $query->where('status', $request->query('status'));
        }
        if ($request->filled('leave_type') && $request->query('leave_type') !== 'all') {
            $query->where('leave_type', $request->query('leave_type'));
        }
        if ($request->filled('user_id')) {
            $query->where('user_id', (int) $request->query('user_id'));
        }

        $items = $query->limit(100)->get()->map(fn (StaffLeave $l) => $l->toSummaryArray(true))->values();

        return response()->json([
            'success' => true,
            'data' => $items,
        ]);
    }

    public function storeLeave(Request $request)
    {
        $validated = $request->validate([
            'user_id' => 'required|integer|exists:users,id',
            'provider_type' => 'nullable|string|in:driver,nurse,lab',
            'leave_date' => 'required|date',
            'start_time' => 'nullable|string|max:5',
            'end_date' => 'nullable|date|after_or_equal:leave_date',
            'end_time' => 'nullable|string|max:5',
            'leave_type' => 'nullable|string|in:leave,absent',
            'leave_category' => 'nullable|string|in:' . implode(',', StaffLeave::CATEGORIES),
            'reason' => 'nullable|string|max:500',
            'admin_note' => 'nullable|string|max:500',
            'status' => 'nullable|string|in:pending,approved,rejected',
            'is_paid' => 'nullable',
            'deduction_amount' => 'nullable|numeric|min:0',
        ]);

        $leaveDate = Carbon::parse($validated['leave_date'], ProviderSlotService::TIMEZONE)->toDateString();
        $endDate = !empty($validated['end_date'])
            ? Carbon::parse($validated['end_date'], ProviderSlotService::TIMEZONE)->toDateString()
            : $leaveDate;

        $status = $validated['status'] ?? 'approved';
        $leaveType = $validated['leave_type'] ?? 'leave';
        $isPaid = array_key_exists('is_paid', $validated)
            ? filter_var($validated['is_paid'], FILTER_VALIDATE_BOOLEAN)
            : ($leaveType !== 'absent');

        $leave = StaffLeave::create([
            'user_id' => (int) $validated['user_id'],
            'provider_type' => $validated['provider_type'] ?? 'driver',
            'leave_date' => $leaveDate,
            'start_time' => $validated['start_time'] ?? '00:00',
            'end_date' => $endDate,
            'end_time' => $validated['end_time'] ?? '23:59',
            'leave_type' => $leaveType,
            'leave_category' => $validated['leave_category'] ?? ($leaveType === 'absent' ? 'absent' : 'regular'),
            'reason' => $validated['reason'] ?? null,
            'admin_note' => $validated['admin_note'] ?? null,
            'status' => $status,
            'is_paid' => $isPaid,
            'deduction_amount' => (float) ($validated['deduction_amount'] ?? 0),
            'reviewed_by' => $status !== 'pending' ? $request->user()?->id : null,
            'reviewed_at' => $status !== 'pending' ? now() : null,
        ]);

        if ($status !== 'pending') {
            $this->notifyStaffOfLeaveDecision($leave, $request->user()?->id);
        }

        return response()->json([
            'success' => true,
            'message' => $leaveType === 'absent'
                ? 'تۆمارکردنی غایب بە سەرکەوتوویی ئەنجامدرا'
                : 'تۆمارکردنی مۆڵەت بە سەرکەوتوویی ئەنجامدرا',
            'data' => $leave->load('user:id,name,phone')->toSummaryArray(true),
        ], 201);
    }

    public function approveLeave(Request $request, int $id)
    {
        $request->validate([
            'is_paid' => 'nullable',
            'deduction_amount' => 'nullable|numeric|min:0',
            'admin_note' => 'nullable|string|max:500',
        ]);

        $leave = StaffLeave::findOrFail($id);
        $isPaid = $request->has('is_paid')
            ? filter_var($request->input('is_paid'), FILTER_VALIDATE_BOOLEAN)
            : ($leave->leave_type !== 'absent');

        $leave->update([
            'status' => 'approved',
            'is_paid' => $isPaid,
            'deduction_amount' => $request->has('deduction_amount')
                ? (float) $request->input('deduction_amount')
                : ($leave->deduction_amount ?? 0),
            'reviewed_by' => $request->user()?->id,
            'reviewed_at' => now(),
            'admin_note' => $request->input('admin_note', $leave->admin_note),
        ]);

        $this->notifyStaffOfLeaveDecision($leave, $request->user()?->id);

        return response()->json([
            'success' => true,
            'message' => 'داواکاری مۆڵەت پەسەندکرا',
            'data' => $leave->load('user:id,name,phone')->toSummaryArray(true),
        ]);
    }

    public function rejectLeave(Request $request, int $id)
    {
        $leave = StaffLeave::findOrFail($id);
        $leave->update([
            'status' => 'rejected',
            'reviewed_by' => $request->user()?->id,
            'reviewed_at' => now(),
            'admin_note' => $request->input('admin_note', $leave->admin_note),
        ]);

        $this->notifyStaffOfLeaveDecision($leave, $request->user()?->id);

        return response()->json([
            'success' => true,
            'message' => 'داواکاری مۆڵەت ڕەتکرایەوە',
            'data' => $leave->load('user:id,name,phone')->toSummaryArray(true),
        ]);
    }

    public function destroyLeave(int $id)
    {
        $leave = StaffLeave::findOrFail($id);
        $leave->delete();

        return response()->json([
            'success' => true,
            'message' => 'تۆمارەکە سڕایەوە',
        ]);
    }

    // ─── Driver App: Leave Requests ─────────────────────────────────────────

    public function driverLeaves(Request $request)
    {
        $leaves = StaffLeave::where('user_id', $request->user()->id)
            ->orderByDesc('created_at')
            ->limit(30)
            ->get()
            ->map(fn (StaffLeave $l) => $l->toSummaryArray())
            ->values();

        return response()->json([
            'success' => true,
            'data' => $leaves,
        ]);
    }

    public function storeDriverLeave(Request $request)
    {
        /** @var User $user */
        $user = $request->user();

        $validated = $request->validate([
            'leave_date' => 'required|date',
            'start_time' => 'nullable|string|max:5',
            'end_date' => 'nullable|date|after_or_equal:leave_date',
            'end_time' => 'nullable|string|max:5',
            'leave_category' => 'nullable|string|in:regular,sick,emergency,shift_swap',
            'reason' => 'required|string|max:500',
            'attachment' => 'nullable|image|mimes:jpeg,jpg,png,webp|max:10240',
        ]);

        $leaveDate = Carbon::parse($validated['leave_date'], ProviderSlotService::TIMEZONE)->toDateString();
        $endDate = !empty($validated['end_date'])
            ? Carbon::parse($validated['end_date'], ProviderSlotService::TIMEZONE)->toDateString()
            : $leaveDate;

        $attachmentPath = null;
        if ($request->hasFile('attachment')) {
            $file = $request->file('attachment');
            $ext = strtolower($file->getClientOriginalExtension() ?: 'jpg');
            $filename = 'leave_' . $user->id . '_' . time() . '.' . $ext;
            $attachmentPath = 'storage/' . $file->storeAs('staff_leaves', $filename, 'public');
        }

        $category = $validated['leave_category'] ?? 'regular';

        $leave = StaffLeave::create([
            'user_id' => $user->id,
            'provider_type' => 'driver',
            'leave_date' => $leaveDate,
            'start_time' => $validated['start_time'] ?? '00:00',
            'end_date' => $endDate,
            'end_time' => $validated['end_time'] ?? '23:59',
            'leave_type' => 'leave',
            'leave_category' => $category,
            'reason' => trim($validated['reason']),
            'attachment_path' => $attachmentPath,
            'status' => 'pending',
            'is_paid' => true,
            'deduction_amount' => 0,
        ]);

        $rangeLabel = $leaveDate === $endDate ? $leaveDate : "$leaveDate → $endDate";
        $adminIds = User::whereIn('role', ['admin', 'staff'])->pluck('id');
        foreach ($adminIds as $adminId) {
            AppNotification::create([
                'user_id' => $adminId,
                'title' => 'داواکاری مۆڵەتی نوێ',
                'title_en' => 'New Leave Request',
                'title_ar' => 'طلب إجازة جديد',
                'title_kmr' => 'داخازا مۆلەتێ یا نوێ',
                'message' => "{$user->name} داوای مۆڵەتی کرد بۆ {$rangeLabel}",
                'message_en' => "{$user->name} requested leave for {$rangeLabel}",
                'message_ar' => "طلب {$user->name} إجازة للفترة {$rangeLabel}",
                'message_kmr' => "{$user->name} داخازا مۆلەتێ کر بۆ {$rangeLabel}",
                'type' => 'system',
                'data' => ['leave_id' => $leave->id, 'user_id' => $user->id],
            ]);
        }

        return response()->json([
            'success' => true,
            'message' => 'داواکاری مۆڵەتەکەت نێردرا بۆ بەڕێوەبەرایەتی',
            'data' => $leave->toSummaryArray(),
        ], 201);
    }

    private function notifyStaffOfLeaveDecision(StaffLeave $leave, ?int $createdBy): void
    {
        $rangeLabel = $leave->leave_date?->toDateString() === $leave->end_date?->toDateString()
            ? ($leave->leave_date?->toDateString() ?? '')
            : (($leave->leave_date?->toDateString() ?? '') . ' → ' . ($leave->end_date?->toDateString() ?? ''));

        if ($leave->leave_type === 'absent') {
            $titles = [
                'ckb' => 'تۆمارکردنی غایب',
                'en' => 'Absence Recorded',
                'ar' => 'تسجيل غياب',
                'kmr' => 'تۆمارکرنا ئامادەنەبوونێ',
            ];
            $msgs = [
                'ckb' => "بۆ ڕۆژی {$rangeLabel} وەک غایب تۆمارکرایت",
                'en' => "You were marked absent for {$rangeLabel}",
                'ar' => "تم تسجيلك كغائب بتاريخ {$rangeLabel}",
                'kmr' => "تۆ بۆ ڕۆژا {$rangeLabel} وەک ئامادەنەبوو هاتیە تۆمارکرن",
            ];
        } elseif ($leave->status === 'approved') {
            $titles = [
                'ckb' => 'داواکاری مۆڵەت پەسەندکرا',
                'en' => 'Leave Request Approved',
                'ar' => 'تمت الموافقة على الإجازة',
                'kmr' => 'داخازا مۆلەتێ هاتە پەسەندکرن',
            ];
            $msgs = [
                'ckb' => "داواکاری مۆڵەتەکەت بۆ {$rangeLabel} پەسەندکرا",
                'en' => "Your leave request for {$rangeLabel} was approved",
                'ar' => "تمت الموافقة على طلب إجازتك للفترة {$rangeLabel}",
                'kmr' => "داخازا مۆلەتا تە بۆ {$rangeLabel} هاتە پەسەندکرن",
            ];
        } else {
            $titles = [
                'ckb' => 'داواکاری مۆڵەت ڕەتکرایەوە',
                'en' => 'Leave Request Rejected',
                'ar' => 'تم رفض طلب الإجازة',
                'kmr' => 'داخازا مۆلەتێ هاتە ڕەتکرن',
            ];
            $msgs = [
                'ckb' => "داواکاری مۆڵەتەکەت بۆ {$rangeLabel} ڕەتکرایەوە",
                'en' => "Your leave request for {$rangeLabel} was rejected",
                'ar' => "تم رفض طلب إجازتك للفترة {$rangeLabel}",
                'kmr' => "داخازا مۆلەتا تە بۆ {$rangeLabel} هاتە ڕەتکرن",
            ];
        }

        AppNotification::create([
            'user_id' => $leave->user_id,
            'title' => $titles['ckb'],
            'title_en' => $titles['en'],
            'title_ar' => $titles['ar'],
            'title_kmr' => $titles['kmr'],
            'message' => $msgs['ckb'],
            'message_en' => $msgs['en'],
            'message_ar' => $msgs['ar'],
            'message_kmr' => $msgs['kmr'],
            'type' => 'system',
            'created_by' => $createdBy,
            'data' => ['leave_id' => $leave->id, 'status' => $leave->status, 'leave_type' => $leave->leave_type],
        ]);
    }

    public function updateDriverSchedule(Request $request)
    {
        /** @var User $user */
        $user = $request->user();

        $validated = $request->validate([
            'schedules' => 'required|array|min:1',
            'schedules.*.day_of_week' => 'required|string',
            'schedules.*.start_time' => 'required|string',
            'schedules.*.end_time' => 'required|string',
            'schedules.*.is_available' => 'required',
            'schedules.*.slot_minutes' => 'nullable|integer|min:10|max:240',
            'schedules.*.slot_capacity' => 'nullable|integer|min:1|max:50',
            'schedules.*.max_daily_orders' => 'nullable|integer|min:1|max:200',
        ]);

        ProviderSlotService::saveWeek($user->id, 'driver', $validated['schedules']);
        $today = ProviderSlotService::todayLocal();
        $leaves = StaffLeave::where('user_id', $user->id)
            ->orderByDesc('created_at')
            ->limit(20)
            ->get();
        $isOnShiftNow = ProviderSlotService::isOnShift($user->id);
        $dutyStatus = $user->driver?->duty_status ?? 'offline';
        $attendance = ProviderSlotService::attendanceSnapshot($dutyStatus, $isOnShiftNow, $leaves);

        return response()->json([
            'success' => true,
            'message' => 'خشتەی دەوامت نوێکرایەوە',
            'data' => array_merge([
                'is_on_shift_now' => $isOnShiftNow,
                'duty_status' => $dutyStatus,
                'week' => ProviderSlotService::week($user->id, 'driver'),
                'availability' => ProviderSlotService::availability('driver', $user->id, $today, 7),
                'upcoming' => ProviderSlotService::upcoming($user->id, 'driver', 14),
            ], $attendance),
        ]);
    }
}
