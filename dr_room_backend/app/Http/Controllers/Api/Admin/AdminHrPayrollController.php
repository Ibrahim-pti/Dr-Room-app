<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\AppSetting;
use App\Models\Expense;
use App\Models\HrAttendance;
use App\Models\HrPayroll;
use App\Models\HrSalaryAdjustment;
use App\Models\HrStaffMember;
use App\Models\StaffLeave;
use App\Models\User;
use App\Support\Permissions;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class AdminHrPayrollController extends Controller
{
    public const TIMEZONE = 'Asia/Baghdad';
    public const JOB_TITLES = ['director', 'department_head', 'supervisor', 'staff'];
    public const ATTENDANCE_STATUSES = ['online', 'on_leave', 'late', 'absent'];

    private function nowLocal(): Carbon
    {
        return Carbon::now(self::TIMEZONE);
    }

    private function normalizeMonth(?string $raw): string
    {
        $val = trim((string) $raw);
        if (preg_match('/^\d{4}-\d{2}$/', $val)) {
            return $val;
        }
        return $this->nowLocal()->format('Y-m');
    }

    private function getOfficeConfig(): array
    {
        $saved = AppSetting::get('hr_office_config', []);
        if (!is_array($saved)) {
            $saved = [];
        }

        $ips = $saved['allowed_ips'] ?? [];
        if (is_string($ips)) {
            $ips = array_values(array_filter(array_map('trim', explode(',', $ips))));
        } elseif (!is_array($ips)) {
            $ips = [];
        }

        return [
            'office_name' => (string) ($saved['office_name'] ?? 'DrRoom HQ'),
            'office_lat' => isset($saved['office_lat']) && $saved['office_lat'] !== '' ? (float) $saved['office_lat'] : null,
            'office_lng' => isset($saved['office_lng']) && $saved['office_lng'] !== '' ? (float) $saved['office_lng'] : null,
            'office_radius_meters' => max(20, (int) ($saved['office_radius_meters'] ?? 250)),
            'allowed_ips' => array_values($ips),
            'enforce_verification' => filter_var($saved['enforce_verification'] ?? false, FILTER_VALIDATE_BOOLEAN),
        ];
    }

    private function haversineMeters(float $lat1, float $lng1, float $lat2, float $lng2): float
    {
        $earthRadius = 6371000.0;
        $dLat = deg2rad($lat2 - $lat1);
        $dLng = deg2rad($lng2 - $lng1);
        $a = sin($dLat / 2) ** 2 + cos(deg2rad($lat1)) * cos(deg2rad($lat2)) * sin($dLng / 2) ** 2;
        return 2 * $earthRadius * asin(min(1.0, sqrt($a)));
    }

    private function scheduledShiftBounds(HrStaffMember $staff, string $dateStr): array
    {
        $start = Carbon::parse("{$dateStr} " . ($staff->shift_start ?: '08:30'), self::TIMEZONE);
        $end = Carbon::parse("{$dateStr} " . ($staff->shift_end ?: '16:30'), self::TIMEZONE);
        if ($end->lessThanOrEqualTo($start)) {
            $end->addDay();
        }
        return [$start, $end];
    }

    private function computeOvertimeMinutes(HrStaffMember $staff, string $dateStr, Carbon $checkInLocal, Carbon $checkOutLocal): int
    {
        [$shiftStart, $shiftEnd] = $this->scheduledShiftBounds($staff, $dateStr);
        $scheduledMinutes = max(60, (int) $shiftStart->diffInMinutes($shiftEnd));
        $workedMinutes = max(0, (int) $checkInLocal->diffInMinutes($checkOutLocal, false));
        return max(0, $workedMinutes - $scheduledMinutes);
    }

    private function calculatePayrollRow(HrStaffMember $staff, string $month, ?HrPayroll $existing = null): array
    {
        if ($existing && $existing->status === 'paid') {
            return [
                'id' => $existing->id,
                'hr_staff_id' => $staff->id,
                'month' => $month,
                'base_salary' => (float) $existing->base_salary,
                'overtime_minutes' => (int) $existing->overtime_minutes,
                'overtime_hours' => (float) $existing->overtime_hours,
                'overtime_amount' => (float) $existing->overtime_amount,
                'bonus_amount' => (float) $existing->bonus_amount,
                'advance_amount' => (float) $existing->advance_amount,
                'absence_days' => (int) ($existing->absence_days ?? 0),
                'absence_deduction' => (float) ($existing->absence_deduction ?? 0),
                'net_salary' => (float) $existing->net_salary,
                'status' => 'paid',
                'paid_at' => $existing->paid_at?->toIso8601String(),
                'expense_id' => $existing->expense_id,
                'notes' => $existing->notes,
            ];
        }

        $monthStart = Carbon::parse("{$month}-01", self::TIMEZONE)->startOfMonth()->toDateString();
        $monthEnd = Carbon::parse("{$month}-01", self::TIMEZONE)->endOfMonth()->toDateString();

        $otMinutes = (int) HrAttendance::where('hr_staff_id', $staff->id)
            ->whereBetween('work_date', [$monthStart, $monthEnd])
            ->sum('overtime_minutes');

        $otHours = round($otMinutes / 60, 2);
        $otRate = (float) $staff->overtime_hourly_rate;
        $otAmount = round($otHours * $otRate, 2);

        $extraBonus = (float) HrSalaryAdjustment::where('hr_staff_id', $staff->id)
            ->where('month', $month)
            ->where('type', 'bonus')
            ->sum('amount');
        $bonusAmount = round((float) $staff->monthly_bonus_default + $extraBonus, 2);

        $advanceAmount = round((float) HrSalaryAdjustment::where('hr_staff_id', $staff->id)
            ->where('month', $month)
            ->where('type', 'advance')
            ->sum('amount'), 2);

        // Absent days & Unpaid Leave Deductions
        $absentAttendanceDates = HrAttendance::where('hr_staff_id', $staff->id)
            ->whereBetween('work_date', [$monthStart, $monthEnd])
            ->where('status', 'absent')
            ->pluck('work_date')
            ->map(fn ($d) => $d instanceof \Carbon\CarbonInterface ? $d->toDateString() : substr((string) $d, 0, 10))
            ->unique()
            ->values();

        $deductionDaysSet = collect($absentAttendanceDates);
        $explicitLeaveDeduction = 0.0;

        if ($staff->user_id) {
            $unpaidLeaves = StaffLeave::where('user_id', $staff->user_id)
                ->where('status', 'approved')
                ->whereDate('leave_date', '<=', $monthEnd)
                ->whereDate('end_date', '>=', $monthStart)
                ->where(function ($q) {
                    $q->where('leave_type', 'absent')
                      ->orWhere('is_paid', false)
                      ->orWhere('deduction_amount', '>', 0);
                })
                ->get();

            foreach ($unpaidLeaves as $ul) {
                if ((float) ($ul->deduction_amount ?? 0) > 0) {
                    $explicitLeaveDeduction += (float) $ul->deduction_amount;
                } elseif ($ul->leave_type === 'absent' || !$ul->is_paid) {
                    $cursor = Carbon::parse(max($monthStart, $ul->leave_date->toDateString()), self::TIMEZONE);
                    $endLimit = Carbon::parse(min($monthEnd, $ul->end_date->toDateString()), self::TIMEZONE);
                    while ($cursor->lessThanOrEqualTo($endLimit)) {
                        $deductionDaysSet->push($cursor->toDateString());
                        $cursor->addDay();
                    }
                }
            }
        }

        $absenceDays = $deductionDaysSet->unique()->count();
        $baseSalary = round((float) $staff->base_salary, 2);
        $dailyRate = $baseSalary > 0 ? round($baseSalary / 30, 2) : 0.0;

        $manualDeductions = (float) HrSalaryAdjustment::where('hr_staff_id', $staff->id)
            ->where('month', $month)
            ->where('type', 'deduction')
            ->sum('amount');

        $absenceDeduction = round(($absenceDays * $dailyRate) + $explicitLeaveDeduction + $manualDeductions, 2);
        $netSalary = max(0.0, round($baseSalary + $otAmount + $bonusAmount - $advanceAmount - $absenceDeduction, 2));

        return [
            'id' => $existing?->id,
            'hr_staff_id' => $staff->id,
            'month' => $month,
            'base_salary' => $baseSalary,
            'overtime_minutes' => $otMinutes,
            'overtime_hours' => $otHours,
            'overtime_amount' => $otAmount,
            'bonus_amount' => $bonusAmount,
            'advance_amount' => $advanceAmount,
            'absence_days' => $absenceDays,
            'absence_deduction' => $absenceDeduction,
            'net_salary' => $netSalary,
            'status' => 'pending',
            'paid_at' => null,
            'expense_id' => null,
            'notes' => $existing?->notes,
        ];
    }

    private function formatStaffOverview(
        HrStaffMember $staff,
        string $month,
        string $todayStr,
        $todayAttendancesByStaff,
        $monthAttendancesByStaff,
        $adjustmentsByStaff,
        $payrollsByStaff,
        $approvedLeaveUserIds
    ): array {
        /** @var HrAttendance|null $todayAtt */
        $todayAtt = $todayAttendancesByStaff->get($staff->id);
        $isLinkedOnLeave = $staff->user_id && $approvedLeaveUserIds->contains((int) $staff->user_id);

        if ($todayAtt) {
            $todayStatus = $todayAtt->status;
        } elseif ($isLinkedOnLeave) {
            $todayStatus = 'on_leave';
        } else {
            $todayStatus = 'absent';
        }

        $payroll = $this->calculatePayrollRow($staff, $month, $payrollsByStaff->get($staff->id));
        $monthAtts = $monthAttendancesByStaff->get($staff->id, collect());
        $adjs = $adjustmentsByStaff->get($staff->id, collect());

        return [
            'id' => $staff->id,
            'user_id' => $staff->user_id,
            'full_name' => $staff->full_name,
            'phone' => $staff->phone,
            'job_title' => $staff->job_title,
            'department' => $staff->department,
            'base_salary' => (float) $staff->base_salary,
            'overtime_hourly_rate' => (float) $staff->overtime_hourly_rate,
            'monthly_bonus_default' => (float) $staff->monthly_bonus_default,
            'shift_start' => $staff->shift_start,
            'shift_end' => $staff->shift_end,
            'late_grace_minutes' => (int) $staff->late_grace_minutes,
            'is_active' => (bool) $staff->is_active,
            'notes' => $staff->notes,
            'today_status' => $todayStatus,
            'today_attendance' => $todayAtt ? [
                'id' => $todayAtt->id,
                'work_date' => $todayAtt->work_date?->toDateString(),
                'check_in_at' => $todayAtt->check_in_at?->copy()->setTimezone(self::TIMEZONE)->format('Y-m-d H:i:s'),
                'check_out_at' => $todayAtt->check_out_at?->copy()->setTimezone(self::TIMEZONE)->format('Y-m-d H:i:s'),
                'check_in_time' => $todayAtt->check_in_at?->copy()->setTimezone(self::TIMEZONE)->format('H:i'),
                'check_out_time' => $todayAtt->check_out_at?->copy()->setTimezone(self::TIMEZONE)->format('H:i'),
                'status' => $todayAtt->status,
                'verification_method' => $todayAtt->verification_method,
                'check_in_ip' => $todayAtt->check_in_ip,
                'check_in_lat' => $todayAtt->check_in_lat,
                'check_in_lng' => $todayAtt->check_in_lng,
                'overtime_minutes' => (int) $todayAtt->overtime_minutes,
                'notes' => $todayAtt->notes,
            ] : null,
            'month_stats' => [
                'online_days' => $monthAtts->where('status', 'online')->count(),
                'late_days' => $monthAtts->where('status', 'late')->count(),
                'on_leave_days' => $monthAtts->where('status', 'on_leave')->count(),
                'absent_days' => $monthAtts->where('status', 'absent')->count(),
                'total_overtime_minutes' => (int) $monthAtts->sum('overtime_minutes'),
            ],
            'payroll' => $payroll,
            'adjustments' => $adjs->map(fn (HrSalaryAdjustment $a) => [
                'id' => $a->id,
                'month' => $a->month,
                'type' => $a->type,
                'amount' => (float) $a->amount,
                'entry_date' => $a->entry_date?->toDateString(),
                'note' => $a->note,
            ])->values()->all(),
        ];
    }

    public function overview(Request $request)
    {
        $now = $this->nowLocal();
        $todayStr = $now->toDateString();
        $month = $this->normalizeMonth($request->query('month'));
        $monthStart = Carbon::parse("{$month}-01", self::TIMEZONE)->startOfMonth()->toDateString();
        $monthEnd = Carbon::parse("{$month}-01", self::TIMEZONE)->endOfMonth()->toDateString();

        $staffList = HrStaffMember::orderBy('id', 'desc')->get();
        $ids = $staffList->pluck('id')->all();

        $todayAtts = HrAttendance::whereIn('hr_staff_id', $ids)
            ->whereDate('work_date', $todayStr)
            ->get()
            ->keyBy('hr_staff_id');

        $monthAtts = HrAttendance::whereIn('hr_staff_id', $ids)
            ->whereBetween('work_date', [$monthStart, $monthEnd])
            ->orderByDesc('work_date')
            ->get()
            ->groupBy('hr_staff_id');

        $adjustments = HrSalaryAdjustment::whereIn('hr_staff_id', $ids)
            ->where('month', $month)
            ->orderByDesc('entry_date')
            ->orderByDesc('id')
            ->get()
            ->groupBy('hr_staff_id');

        $payrolls = HrPayroll::whereIn('hr_staff_id', $ids)
            ->where('month', $month)
            ->get()
            ->keyBy('hr_staff_id');

        $userIds = $staffList->pluck('user_id')->filter()->values()->all();
        $approvedLeaveUserIds = empty($userIds)
            ? collect()
            : StaffLeave::whereIn('user_id', $userIds)
                ->where('status', 'approved')
                ->whereDate('leave_date', '<=', $todayStr)
                ->whereDate('end_date', '>=', $todayStr)
                ->pluck('user_id')
                ->map(fn ($v) => (int) $v);

        $rows = $staffList->map(fn (HrStaffMember $s) => $this->formatStaffOverview(
            $s,
            $month,
            $todayStr,
            $todayAtts,
            $monthAtts,
            $adjustments,
            $payrolls,
            $approvedLeaveUserIds
        ))->values();

        $summary = [
            'total_staff' => $rows->count(),
            'online_count' => $rows->where('today_status', 'online')->count(),
            'late_count' => $rows->where('today_status', 'late')->count(),
            'on_leave_count' => $rows->where('today_status', 'on_leave')->count(),
            'absent_count' => $rows->where('today_status', 'absent')->count(),
            'total_net_payroll' => round((float) $rows->sum(fn ($r) => $r['payroll']['net_salary']), 2),
            'paid_payroll_total' => round((float) $rows->filter(fn ($r) => $r['payroll']['status'] === 'paid')->sum(fn ($r) => $r['payroll']['net_salary']), 2),
            'pending_payroll_total' => round((float) $rows->filter(fn ($r) => $r['payroll']['status'] !== 'paid')->sum(fn ($r) => $r['payroll']['net_salary']), 2),
        ];

        $adminUsers = User::whereIn('role', Permissions::STAFF_ROLES)
            ->orderBy('name')
            ->get(['id', 'name', 'phone', 'role']);

        $myStaff = $staffList->firstWhere('user_id', $request->user()?->id);

        return response()->json([
            'success' => true,
            'data' => [
                'month' => $month,
                'today' => $todayStr,
                'client_ip' => $request->ip(),
                'my_hr_staff_id' => $myStaff?->id,
                'office_config' => $this->getOfficeConfig(),
                'summary' => $summary,
                'staff' => $rows,
                'admin_users' => $adminUsers,
            ],
        ]);
    }

    public function storeStaff(Request $request)
    {
        $validated = $request->validate([
            'user_id' => 'nullable|integer|exists:users,id',
            'full_name' => 'required|string|max:255',
            'phone' => 'required|string|max:32',
            'job_title' => 'required|string|in:' . implode(',', self::JOB_TITLES),
            'department' => 'required|string|max:120',
            'base_salary' => 'required|numeric|min:0',
            'overtime_hourly_rate' => 'nullable|numeric|min:0',
            'monthly_bonus_default' => 'nullable|numeric|min:0',
            'shift_start' => 'nullable|string|max:5',
            'shift_end' => 'nullable|string|max:5',
            'late_grace_minutes' => 'nullable|integer|min:0|max:180',
            'notes' => 'nullable|string',
        ]);

        $staff = HrStaffMember::create([
            'user_id' => $validated['user_id'] ?? null,
            'full_name' => trim($validated['full_name']),
            'phone' => trim($validated['phone']),
            'job_title' => $validated['job_title'],
            'department' => trim($validated['department']),
            'base_salary' => (float) $validated['base_salary'],
            'overtime_hourly_rate' => (float) ($validated['overtime_hourly_rate'] ?? 0),
            'monthly_bonus_default' => (float) ($validated['monthly_bonus_default'] ?? 0),
            'shift_start' => $validated['shift_start'] ?? '08:30',
            'shift_end' => $validated['shift_end'] ?? '16:30',
            'late_grace_minutes' => (int) ($validated['late_grace_minutes'] ?? 15),
            'notes' => $validated['notes'] ?? null,
            'created_by' => $request->user()?->id,
        ]);

        return response()->json([
            'success' => true,
            'message' => 'کارمەندی کارگێڕی بە سەرکەوتوویی زیادکرا',
            'data' => $staff,
        ], 201);
    }

    public function updateStaff(Request $request, int $id)
    {
        $staff = HrStaffMember::findOrFail($id);

        $validated = $request->validate([
            'user_id' => 'nullable|integer|exists:users,id',
            'full_name' => 'required|string|max:255',
            'phone' => 'required|string|max:32',
            'job_title' => 'required|string|in:' . implode(',', self::JOB_TITLES),
            'department' => 'required|string|max:120',
            'base_salary' => 'required|numeric|min:0',
            'overtime_hourly_rate' => 'nullable|numeric|min:0',
            'monthly_bonus_default' => 'nullable|numeric|min:0',
            'shift_start' => 'nullable|string|max:5',
            'shift_end' => 'nullable|string|max:5',
            'late_grace_minutes' => 'nullable|integer|min:0|max:180',
            'is_active' => 'nullable|boolean',
            'notes' => 'nullable|string',
        ]);

        $staff->update([
            'user_id' => array_key_exists('user_id', $validated) ? $validated['user_id'] : $staff->user_id,
            'full_name' => trim($validated['full_name']),
            'phone' => trim($validated['phone']),
            'job_title' => $validated['job_title'],
            'department' => trim($validated['department']),
            'base_salary' => (float) $validated['base_salary'],
            'overtime_hourly_rate' => (float) ($validated['overtime_hourly_rate'] ?? $staff->overtime_hourly_rate),
            'monthly_bonus_default' => (float) ($validated['monthly_bonus_default'] ?? $staff->monthly_bonus_default),
            'shift_start' => $validated['shift_start'] ?? $staff->shift_start,
            'shift_end' => $validated['shift_end'] ?? $staff->shift_end,
            'late_grace_minutes' => (int) ($validated['late_grace_minutes'] ?? $staff->late_grace_minutes),
            'is_active' => $validated['is_active'] ?? $staff->is_active,
            'notes' => $validated['notes'] ?? $staff->notes,
        ]);

        return response()->json([
            'success' => true,
            'message' => 'زانیاری کارمەند نوێکرایەوە',
            'data' => $staff->fresh(),
        ]);
    }

    public function destroyStaff(int $id)
    {
        $staff = HrStaffMember::findOrFail($id);
        $staff->delete();

        return response()->json([
            'success' => true,
            'message' => 'کارمەندەکە سڕایەوە',
        ]);
    }

    public function updateOfficeConfig(Request $request)
    {
        $validated = $request->validate([
            'office_name' => 'nullable|string|max:120',
            'office_lat' => 'nullable|numeric|between:-90,90',
            'office_lng' => 'nullable|numeric|between:-180,180',
            'office_radius_meters' => 'nullable|integer|min:20|max:5000',
            'allowed_ips' => 'nullable',
            'enforce_verification' => 'nullable|boolean',
        ]);

        $ips = $validated['allowed_ips'] ?? [];
        if (is_string($ips)) {
            $ips = array_values(array_filter(array_map('trim', explode(',', $ips))));
        } elseif (!is_array($ips)) {
            $ips = [];
        }

        $payload = [
            'office_name' => trim((string) ($validated['office_name'] ?? 'DrRoom HQ')) ?: 'DrRoom HQ',
            'office_lat' => $validated['office_lat'] ?? null,
            'office_lng' => $validated['office_lng'] ?? null,
            'office_radius_meters' => (int) ($validated['office_radius_meters'] ?? 250),
            'allowed_ips' => $ips,
            'enforce_verification' => filter_var($validated['enforce_verification'] ?? false, FILTER_VALIDATE_BOOLEAN),
        ];

        AppSetting::set('hr_office_config', $payload, 'hr', 'HR office GPS and IP check-in configuration');

        return response()->json([
            'success' => true,
            'message' => 'ڕێکخستنی ئۆفیس (GPS و IP) پاشەکەوتکرا',
            'data' => $this->getOfficeConfig(),
        ]);
    }

    public function checkIn(Request $request)
    {
        $validated = $request->validate([
            'hr_staff_id' => 'nullable|integer|exists:hr_staff_members,id',
            'lat' => 'nullable|numeric|between:-90,90',
            'lng' => 'nullable|numeric|between:-180,180',
            'manual_override' => 'nullable|boolean',
            'notes' => 'nullable|string|max:500',
        ]);

        $staff = !empty($validated['hr_staff_id'])
            ? HrStaffMember::findOrFail((int) $validated['hr_staff_id'])
            : HrStaffMember::where('user_id', $request->user()?->id)->first();

        if (!$staff) {
            return response()->json(['success' => false, 'message' => 'کارمەندی کارگێڕی نەدۆزرایەوە'], 404);
        }

        $config = $this->getOfficeConfig();
        $clientIp = $request->ip();
        $lat = isset($validated['lat']) ? (float) $validated['lat'] : null;
        $lng = isset($validated['lng']) ? (float) $validated['lng'] : null;

        $gpsVerified = false;
        if ($lat !== null && $lng !== null && $config['office_lat'] !== null && $config['office_lng'] !== null) {
            $dist = $this->haversineMeters($lat, $lng, $config['office_lat'], $config['office_lng']);
            $gpsVerified = $dist <= $config['office_radius_meters'];
        }

        $ipVerified = !empty($config['allowed_ips']) && in_array($clientIp, $config['allowed_ips'], true);

        $isAdminOverride = $request->boolean('manual_override') && $request->user()?->hasPermission(Permissions::MANAGE_STAFF);

        if ($config['enforce_verification'] && !$gpsVerified && !$ipVerified && !$isAdminOverride) {
            return response()->json([
                'success' => false,
                'message' => 'تۆمارکردنی هاتنەژوورەوە تەنها لە ناو بازنەی GPSـی ئۆفیس یان لەسەر ئینتەرنێتی ئۆفیس (IP) دەکرێت',
            ], 422);
        }

        $verificationMethod = $gpsVerified ? 'gps' : ($ipVerified ? 'ip' : 'manual');
        $now = $this->nowLocal();
        $todayStr = $now->toDateString();

        [$shiftStart] = $this->scheduledShiftBounds($staff, $todayStr);
        $lateDeadline = $shiftStart->copy()->addMinutes($staff->late_grace_minutes);
        $status = $now->greaterThan($lateDeadline) ? 'late' : 'online';

        $attendance = HrAttendance::updateOrCreate(
            ['hr_staff_id' => $staff->id, 'work_date' => $todayStr],
            [
                'check_in_at' => $now->copy()->setTimezone(config('app.timezone', 'UTC')),
                'status' => $status,
                'verification_method' => $verificationMethod,
                'check_in_lat' => $lat,
                'check_in_lng' => $lng,
                'check_in_ip' => $clientIp,
                'notes' => $validated['notes'] ?? null,
                'recorded_by' => $request->user()?->id,
            ]
        );

        return response()->json([
            'success' => true,
            'message' => $status === 'late'
                ? 'هاتنەژوورەوە تۆمارکرا (دواکەوتوو)'
                : 'هاتنەژوورەوە بە سەرکەوتوویی تۆمارکرا',
            'data' => $attendance,
        ]);
    }

    public function checkOut(Request $request)
    {
        $validated = $request->validate([
            'hr_staff_id' => 'nullable|integer|exists:hr_staff_members,id',
            'lat' => 'nullable|numeric|between:-90,90',
            'lng' => 'nullable|numeric|between:-180,180',
            'notes' => 'nullable|string|max:500',
        ]);

        $staff = !empty($validated['hr_staff_id'])
            ? HrStaffMember::findOrFail((int) $validated['hr_staff_id'])
            : HrStaffMember::where('user_id', $request->user()?->id)->first();

        if (!$staff) {
            return response()->json(['success' => false, 'message' => 'کارمەندی کارگێڕی نەدۆزرایەوە'], 404);
        }

        $now = $this->nowLocal();
        $todayStr = $now->toDateString();

        $attendance = HrAttendance::where('hr_staff_id', $staff->id)
            ->whereDate('work_date', $todayStr)
            ->first();

        if (!$attendance || !$attendance->check_in_at) {
            return response()->json([
                'success' => false,
                'message' => 'سەرەتا دەبێت هاتنەژوورەوە (Check-in) تۆمار بکرێت',
            ], 422);
        }

        $checkInLocal = $attendance->check_in_at->copy()->setTimezone(self::TIMEZONE);
        $overtimeMinutes = $this->computeOvertimeMinutes($staff, $todayStr, $checkInLocal, $now);

        $attendance->update([
            'check_out_at' => $now->copy()->setTimezone(config('app.timezone', 'UTC')),
            'check_out_lat' => isset($validated['lat']) ? (float) $validated['lat'] : null,
            'check_out_lng' => isset($validated['lng']) ? (float) $validated['lng'] : null,
            'check_out_ip' => $request->ip(),
            'overtime_minutes' => $overtimeMinutes,
            'notes' => $validated['notes'] ?? $attendance->notes,
        ]);

        return response()->json([
            'success' => true,
            'message' => 'دەرچوون و کاتژمێری زیادە بە سەرکەوتوویی تۆمارکران',
            'data' => $attendance->fresh(),
        ]);
    }

    public function updateAttendanceStatus(Request $request)
    {
        $validated = $request->validate([
            'hr_staff_id' => 'required|integer|exists:hr_staff_members,id',
            'work_date' => 'nullable|date',
            'status' => 'required|string|in:' . implode(',', self::ATTENDANCE_STATUSES),
            'check_in_time' => 'nullable|string|max:5',
            'check_out_time' => 'nullable|string|max:5',
            'overtime_minutes' => 'nullable|integer|min:0|max:1440',
            'notes' => 'nullable|string|max:500',
        ]);

        $staff = HrStaffMember::findOrFail((int) $validated['hr_staff_id']);
        $workDate = !empty($validated['work_date'])
            ? Carbon::parse($validated['work_date'], self::TIMEZONE)->toDateString()
            : $this->nowLocal()->toDateString();

        $appTz = config('app.timezone', 'UTC');
        $checkInLocal = !empty($validated['check_in_time'])
            ? Carbon::parse("{$workDate} {$validated['check_in_time']}", self::TIMEZONE)
            : null;
        $checkOutLocal = !empty($validated['check_out_time'])
            ? Carbon::parse("{$workDate} {$validated['check_out_time']}", self::TIMEZONE)
            : null;

        if ($checkInLocal && $checkOutLocal && $checkOutLocal->lessThanOrEqualTo($checkInLocal)) {
            $checkOutLocal->addDay();
        }

        $otMinutes = array_key_exists('overtime_minutes', $validated) && $validated['overtime_minutes'] !== null
            ? (int) $validated['overtime_minutes']
            : (($checkInLocal && $checkOutLocal)
                ? $this->computeOvertimeMinutes($staff, $workDate, $checkInLocal, $checkOutLocal)
                : 0);

        $existing = HrAttendance::where('hr_staff_id', $staff->id)
            ->whereDate('work_date', $workDate)
            ->first();

        $attendance = HrAttendance::updateOrCreate(
            ['hr_staff_id' => $staff->id, 'work_date' => $workDate],
            [
                'status' => $validated['status'],
                'verification_method' => 'manual',
                'check_in_at' => $checkInLocal
                    ? $checkInLocal->copy()->setTimezone($appTz)
                    : ($validated['status'] === 'online' || $validated['status'] === 'late'
                        ? ($existing?->check_in_at ?? $this->nowLocal()->copy()->setTimezone($appTz))
                        : null),
                'check_out_at' => $checkOutLocal ? $checkOutLocal->copy()->setTimezone($appTz) : $existing?->check_out_at,
                'overtime_minutes' => $otMinutes,
                'notes' => $validated['notes'] ?? $existing?->notes,
                'recorded_by' => $request->user()?->id,
            ]
        );

        return response()->json([
            'success' => true,
            'message' => 'دۆخی ئامادەبوون نوێکرایەوە',
            'data' => $attendance,
        ]);
    }

    public function storeAdjustment(Request $request)
    {
        $validated = $request->validate([
            'hr_staff_id' => 'required|integer|exists:hr_staff_members,id',
            'month' => 'nullable|string|size:7',
            'type' => 'required|string|in:bonus,advance,deduction',
            'amount' => 'required|numeric|min:1',
            'entry_date' => 'nullable|date',
            'note' => 'nullable|string|max:255',
        ]);

        $month = $this->normalizeMonth($validated['month'] ?? null);
        $entryDate = !empty($validated['entry_date'])
            ? Carbon::parse($validated['entry_date'], self::TIMEZONE)->toDateString()
            : $this->nowLocal()->toDateString();

        $adjustment = HrSalaryAdjustment::create([
            'hr_staff_id' => (int) $validated['hr_staff_id'],
            'month' => $month,
            'type' => $validated['type'],
            'amount' => (float) $validated['amount'],
            'entry_date' => $entryDate,
            'note' => $validated['note'] ?? null,
            'created_by' => $request->user()?->id,
        ]);

        return response()->json([
            'success' => true,
            'message' => match ($validated['type']) {
                'advance' => 'پێشینە / قەرز تۆمارکرا',
                'deduction' => 'لێبڕینی غیاب تۆمارکرا',
                default => 'پاداشت / دەرماڵە تۆمارکرا',
            },
            'data' => $adjustment,
        ], 201);
    }

    public function destroyAdjustment(int $id)
    {
        $adjustment = HrSalaryAdjustment::findOrFail($id);
        $alreadyPaid = HrPayroll::where('hr_staff_id', $adjustment->hr_staff_id)
            ->where('month', $adjustment->month)
            ->where('status', 'paid')
            ->exists();

        if ($alreadyPaid) {
            return response()->json([
                'success' => false,
                'message' => 'ناتوانرێت بسڕێتەوە چونکە مووچەی ئەم مانگە پارەدانی بۆ تۆمارکراوە',
            ], 422);
        }

        $adjustment->delete();

        return response()->json([
            'success' => true,
            'message' => 'بڕەکە سڕایەوە',
        ]);
    }

    public function payPayroll(Request $request)
    {
        $validated = $request->validate([
            'hr_staff_id' => 'required|integer|exists:hr_staff_members,id',
            'month' => 'nullable|string|size:7',
            'notes' => 'nullable|string|max:500',
        ]);

        $staff = HrStaffMember::findOrFail((int) $validated['hr_staff_id']);
        $month = $this->normalizeMonth($validated['month'] ?? null);

        $existing = HrPayroll::where('hr_staff_id', $staff->id)
            ->where('month', $month)
            ->first();

        if ($existing && $existing->status === 'paid') {
            return response()->json([
                'success' => false,
                'message' => 'مووچەی ئەم مانگە پێشتر وەک پارەدراو تۆمارکراوە و چووەتە ناو خەرجییەکان',
            ], 422);
        }

        $calc = $this->calculatePayrollRow($staff, $month, $existing);
        if ($calc['net_salary'] <= 0) {
            return response()->json([
                'success' => false,
                'message' => 'مووچەی سافی دەبێت زیاتر بێت لە سفر بۆ تۆمارکردن لە خەرجییەکان',
            ], 422);
        }

        $result = DB::transaction(function () use ($staff, $month, $calc, $validated, $request) {
            $todayStr = $this->nowLocal()->toDateString();
            $expenseNotes = trim(sprintf(
                'مووچەی بنەڕەتی: %s | کاتی زیادە (%s کاتژمێر): %s | پاداشت: %s | پێشینە و قەرز: %s | لێبڕینی غیاب (%s ڕۆژ): %s%s',
                number_format($calc['base_salary']),
                $calc['overtime_hours'],
                number_format($calc['overtime_amount']),
                number_format($calc['bonus_amount']),
                number_format($calc['advance_amount']),
                $calc['absence_days'],
                number_format($calc['absence_deduction']),
                !empty($validated['notes']) ? ' | ' . trim($validated['notes']) : ''
            ));

            $expense = Expense::create([
                'title' => "مووچەی {$staff->full_name} ({$month})",
                'category' => 'salaries',
                'amount' => $calc['net_salary'],
                'currency' => 'IQD',
                'expense_date' => $todayStr,
                'notes' => $expenseNotes,
                'created_by' => $request->user()?->id,
            ]);

            $payroll = HrPayroll::updateOrCreate(
                ['hr_staff_id' => $staff->id, 'month' => $month],
                [
                    'base_salary' => $calc['base_salary'],
                    'overtime_minutes' => $calc['overtime_minutes'],
                    'overtime_hours' => $calc['overtime_hours'],
                    'overtime_amount' => $calc['overtime_amount'],
                    'bonus_amount' => $calc['bonus_amount'],
                    'advance_amount' => $calc['advance_amount'],
                    'absence_days' => $calc['absence_days'],
                    'absence_deduction' => $calc['absence_deduction'],
                    'net_salary' => $calc['net_salary'],
                    'status' => 'paid',
                    'paid_at' => now(),
                    'expense_id' => $expense->id,
                    'paid_by' => $request->user()?->id,
                    'notes' => $validated['notes'] ?? null,
                ]
            );

            return ['payroll' => $payroll, 'expense' => $expense];
        });

        return response()->json([
            'success' => true,
            'message' => 'مووچەکە وەک پارەدراو تۆمارکرا و ڕاستەوخۆ چووە ناو بەشی خەرجییەکان',
            'data' => $result,
        ]);
    }
}
