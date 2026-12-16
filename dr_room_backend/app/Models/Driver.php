<?php

namespace App\Models;

use App\Models\Concerns\LogsActivity;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Driver extends Model
{
    use HasFactory, LogsActivity;

    protected $guarded = [];

    protected $casts = [
        'current_lat' => 'float',
        'current_lng' => 'float',
        'last_location_at' => 'datetime',
        'completed_deliveries' => 'integer',
        'total_earnings' => 'float',
        'earnings_reset_at' => 'datetime',
        'rating' => 'float',
        'age' => 'integer',
        'experience_years' => 'integer',
        'clinical_skills' => 'array',
        'languages' => 'array',
        'work_history' => 'array',
        'willing_to_travel' => 'boolean',
        'has_private_car' => 'boolean',
    ];

    /**
     * Extract normalized field-care profile merging dedicated columns with legacy JSON notes fallback.
     */
    public function resolvedFieldProfile(): array
    {
        $decodedNotes = [];
        if (is_string($this->notes) && str_starts_with(trim($this->notes), '{')) {
            $parsed = json_decode($this->notes, true);
            if (is_array($parsed)) {
                $decodedNotes = $parsed['field_profile'] ?? $parsed;
            }
        }

        $skills = $this->clinical_skills;
        if (empty($skills) && !empty($decodedNotes['clinical_skills']) && is_array($decodedNotes['clinical_skills'])) {
            $skills = $decodedNotes['clinical_skills'];
        }

        $languages = $this->languages;
        if (empty($languages) && !empty($decodedNotes['languages']) && is_array($decodedNotes['languages'])) {
            $languages = $decodedNotes['languages'];
        }

        $workHistory = $this->work_history;
        if (empty($workHistory) && !empty($decodedNotes['work_history']) && is_array($decodedNotes['work_history'])) {
            $workHistory = $decodedNotes['work_history'];
        }

        $toStorageUrl = static function (?string $path): ?string {
            if (!$path) {
                return null;
            }
            if (str_starts_with($path, 'http')) {
                return $path;
            }
            $clean = ltrim($path, '/');
            if (str_starts_with($clean, 'storage/')) {
                $clean = substr($clean, 8);
            }
            return url('storage/' . $clean);
        };

        $idPath = $this->id_document_path ?? ($decodedNotes['id_document_path'] ?? null);
        $certPath = $this->certificate_path ?? ($decodedNotes['certificate_path'] ?? null);
        $licPath = $this->license_path ?? ($decodedNotes['license_path'] ?? null);
        $cvPath = $this->cv_path ?? ($decodedNotes['cv_path'] ?? null);
        $photoPath = $this->profile_photo_path ?? ($decodedNotes['profile_photo_path'] ?? null);
        $vehiclePhotoPath = $this->vehicle_photo_path ?? ($decodedNotes['vehicle_photo_path'] ?? null);
        $resolvedAge = $this->age ?? (isset($decodedNotes['age']) ? (int) $decodedNotes['age'] : null);
        $resolvedNeighborhood = $this->neighborhood ?? ($decodedNotes['neighborhood'] ?? null);

        $colRole = $this->applicant_role;
        $notesRole = $decodedNotes['applicant_role'] ?? null;
        $resolvedApplicantRole = ($colRole && !($colRole === 'phlebotomist' && in_array($notesRole, ['mobile_nurse', 'both', 'courier'], true)))
            ? $colRole
            : ($notesRole ?? ($colRole ?? 'phlebotomist'));

        $resolvedServiceScope = match ($resolvedApplicantRole) {
            'courier' => $this->service_scope ?: 'both',
            'mobile_nurse' => 'nursing',
            'phlebotomist' => 'lab_sample',
            'both' => 'nursing_lab',
            default => $this->service_scope ?: 'both',
        };

        return [
            'applicant_role' => $resolvedApplicantRole,
            'service_scope' => $resolvedServiceScope,
            'gender' => $this->gender ?? ($decodedNotes['gender'] ?? null),
            'age' => $resolvedAge,
            'neighborhood' => $resolvedNeighborhood,
            'education_level' => $this->education_level ?? ($decodedNotes['education_level'] ?? null),
            'experience_years' => $this->experience_years ?? ($decodedNotes['experience_years'] ?? null),
            'clinical_skills' => is_array($skills) ? array_values($skills) : [],
            'languages' => is_array($languages) ? array_values($languages) : [],
            'work_history' => is_array($workHistory) ? array_values($workHistory) : [],
            'work_city' => $this->work_city ?? ($decodedNotes['work_city'] ?? $this->city),
            'service_areas' => $this->service_areas ?? ($decodedNotes['service_areas'] ?? null),
            'availability_shift' => $this->availability_shift ?? ($decodedNotes['availability_shift'] ?? null),
            'work_days' => $this->work_days ?? ($decodedNotes['work_days'] ?? null),
            'willing_to_travel' => $this->willing_to_travel ?? ($decodedNotes['willing_to_travel'] ?? true),
            'has_private_car' => $this->has_private_car ?? ($decodedNotes['has_private_car'] ?? false),
            'profile_photo_url' => $toStorageUrl($photoPath) ?? $this->user?->avatar_url,
            'vehicle_photo_url' => $toStorageUrl($vehiclePhotoPath),
            'id_document_url' => $toStorageUrl($idPath),
            'certificate_url' => $toStorageUrl($certPath),
            'license_url' => $toStorageUrl($licPath),
            'cv_url' => $toStorageUrl($cvPath),
        ];
    }

    public function user()
    {
        return $this->belongsTo(User::class);
    }

    /**
     * Keep driver duty_status accurate ('busy' if active orders remain, otherwise
     * 'available') without forcing an offline driver online.
     */
    public static function syncDutyStatusForUser(?int $driverUserId): void
    {
        if (!$driverUserId) {
            return;
        }

        $driver = self::where('user_id', $driverUserId)->first();
        if (!$driver || $driver->duty_status === 'offline') {
            return;
        }

        $activeCount = Order::where('assigned_driver_id', $driverUserId)
            ->whereNotIn('status', ['completed', 'cancelled'])
            ->whereIn('delivery_status', ['accepted', 'picked_up', 'on_the_way', 'arrived'])
            ->count();

        $nextDuty = $activeCount > 0 ? 'busy' : 'available';
        if ($driver->duty_status !== $nextDuty) {
            $driver->update(['duty_status' => $nextDuty]);
        }
    }

    /**
     * Determine whether an order was paid in cash.
     */
    public static function isCashOrder(Order $order): bool
    {
        $method = strtolower(trim((string) ($order->payment_method ?? '')));
        return $method === '' || str_contains($method, 'cash') || str_contains($method, 'کاش');
    }

    /**
     * Determine whether a delivered order has already been settled/reset.
     */
    public function isOrderSettled(Order $order): bool
    {
        if (!$this->earnings_reset_at) {
            return false;
        }
        $dt = $order->driver_delivered_at ?? $order->created_at;
        return $dt ? $dt->lte($this->earnings_reset_at) : false;
    }

    /**
     * Resolve effective delivery timestamp in Asia/Baghdad timezone.
     */
    public static function orderEffectiveDate(Order $order): ?\Carbon\Carbon
    {
        $dt = $order->driver_delivered_at ?? $order->created_at;
        return $dt ? $dt->copy()->timezone('Asia/Baghdad') : null;
    }

    /**
     * Check whether a delivered order falls into the given 'YYYY-MM' month (or 'all').
     */
    public static function orderMatchesMonth(Order $order, ?string $month): bool
    {
        if (!$month || $month === 'all') {
            return true;
        }
        $dt = self::orderEffectiveDate($order);
        return $dt ? $dt->format('Y-m') === $month : false;
    }

    /**
     * Check whether a delivered order falls on the given 'YYYY-MM-DD' date (Asia/Baghdad).
     */
    public static function orderMatchesDay(Order $order, ?string $day): bool
    {
        if (!$day) {
            return true;
        }
        $dt = self::orderEffectiveDate($order);
        return $dt ? $dt->format('Y-m-d') === $day : false;
    }

    /**
     * Kurdish weekday name for a Carbon date.
     */
    public static function weekdayKurdish(?\Carbon\Carbon $dt, ?string $locale = null): string
    {
        if (!$dt) {
            return '';
        }

        return \App\Support\ApiLocale::weekdayName($dt->dayOfWeekIso, $locale);
    }

    /**
     * Format a 'YYYY-MM-DD' key into a readable weekday + date label in any supported locale.
     */
    public static function dayLabelKurdish(string $ymd, ?\Carbon\Carbon $nowBaghdad = null, ?string $locale = null): string
    {
        try {
            $dt = \Carbon\Carbon::createFromFormat('Y-m-d', $ymd, 'Asia/Baghdad');
        } catch (\Throwable) {
            return $ymd;
        }
        if (!$dt) {
            return $ymd;
        }

        $lang = \App\Support\ApiLocale::normalize($locale) ?? \App\Support\ApiLocale::current();
        $now = $nowBaghdad ?? now('Asia/Baghdad');
        $weekday = \App\Support\ApiLocale::weekdayName($dt->dayOfWeekIso, $lang);
        $base = "{$weekday} · {$ymd}";

        if ($dt->isSameDay($now)) {
            $tag = \App\Support\ApiLocale::pick([
                'ckb' => 'ئەمڕۆ',
                'kmr' => 'ئەڤرۆ',
                'ar'  => 'اليوم',
                'en'  => 'Today',
            ], $lang);
            return "{$base} ({$tag})";
        }
        if ($dt->isSameDay($now->copy()->subDay())) {
            $tag = \App\Support\ApiLocale::pick([
                'ckb' => 'دوێنێ',
                'kmr' => 'دوهی',
                'ar'  => 'أمس',
                'en'  => 'Yesterday',
            ], $lang);
            return "{$base} ({$tag})";
        }

        return $base;
    }

    /**
     * Fetch completed/delivered orders for a driver filtered accurately by day or month.
     */
    public static function completedOrdersForPeriod(
        int $driverUserId,
        ?string $selectedMonth,
        ?string $selectedDay = null,
        array $with = [],
        int $limit = 500
    ): \Illuminate\Support\Collection {
        $matchingIds = Order::where('assigned_driver_id', $driverUserId)
            ->whereNotIn('status', ['cancelled', 'rejected'])
            ->where(function ($q) {
                $q->where('status', 'completed')
                  ->orWhere('delivery_status', 'delivered');
            })
            ->orderByDesc('driver_delivered_at')
            ->orderByDesc('id')
            ->get(['id', 'driver_delivered_at', 'created_at'])
            ->filter(fn (Order $o) => $selectedDay
                ? self::orderMatchesDay($o, $selectedDay)
                : self::orderMatchesMonth($o, $selectedMonth))
            ->take($limit)
            ->pluck('id')
            ->values();

        if ($matchingIds->isEmpty()) {
            return collect();
        }

        return Order::whereIn('id', $matchingIds)
            ->with($with)
            ->orderByDesc('driver_delivered_at')
            ->orderByDesc('id')
            ->get();
    }

    /**
     * Aggregate financial and category counts for an arbitrary slice of delivered orders.
     */
    private function summarizeOrderSlice(\Illuminate\Support\Collection $orders, callable $sumFee): array
    {
        $cash = $orders->filter(fn (Order $o) => self::isCashOrder($o));
        $cashUnsettled = $cash->reject(fn (Order $o) => $this->isOrderSettled($o));
        $online = $orders->reject(fn (Order $o) => self::isCashOrder($o));

        $labCount = $orders->filter(fn (Order $o) => $o->isLabService())->count();
        $nursingCount = $orders->filter(fn (Order $o) => !$o->isLabService() && $o->isNursingService())->count();
        $pharmacyCount = $orders->count() - $labCount - $nursingCount;

        return [
            'deliveries' => $orders->count(),
            'earnings' => $sumFee($orders),
            'cash_count' => $cash->count(),
            'cash_collected' => (float) $cash->sum('total_price'),
            'cash_unsettled_count' => $cashUnsettled->count(),
            'cash_unsettled_collected' => (float) $cashUnsettled->sum('total_price'),
            'cash_delivery_fee' => $sumFee($cash),
            'online_count' => $online->count(),
            'online_delivery_fee' => $sumFee($online),
            'online_total_price' => (float) $online->sum('total_price'),
            'lab_count' => $labCount,
            'pharmacy_count' => $pharmacyCount,
            'nursing_count' => $nursingCount,
        ];
    }

    /**
     * Format a 'YYYY-MM' key into a readable Kurdish month + year label.
     */
    public static function monthLabelKurdish(string $ym, ?string $locale = null): string
    {
        $parts = explode('-', $ym);
        if (count($parts) !== 2) {
            return $ym;
        }
        $year = $parts[0];
        $monthNum = (int) $parts[1];
        if ($monthNum < 1 || $monthNum > 12) {
            return $ym;
        }
        $lang = \App\Support\ApiLocale::normalize($locale) ?? \App\Support\ApiLocale::current();
        $monthName = \App\Support\ApiLocale::monthName($monthNum, $lang);
        return "{$monthName} {$year}";
    }

    /**
     * Compute current-cycle (unsettled cash), daily/monthly breakdown, and lifetime earnings metrics.
     */
    public function calculateFinancialSummary(?string $month = null, ?string $day = null, ?string $locale = null): array
    {
        $lang = \App\Support\ApiLocale::normalize($locale) ?? \App\Support\ApiLocale::current();
        $allMonthsLabel = \App\Support\ApiLocale::pick([
            'ckb' => 'هەموو مانگەکان',
            'kmr' => 'هەمی هەیڤ',
            'ar'  => 'كل الأشهر',
            'en'  => 'All Months',
        ], $lang);
        $allDelivered = Order::where('assigned_driver_id', $this->user_id)
            ->whereNotIn('status', ['cancelled', 'rejected'])
            ->where(function ($q) {
                $q->where('status', 'completed')
                  ->orWhere('delivery_status', 'delivered');
            })
            ->orderByDesc('driver_delivered_at')
            ->orderByDesc('id')
            ->get([
                'id',
                'service_type',
                'total_price',
                'delivery_fee',
                'extra_fee',
                'payment_method',
                'patient_details',
                'driver_delivered_at',
                'created_at',
            ]);

        $nowBaghdad = now('Asia/Baghdad');
        $yesterdayBaghdad = $nowBaghdad->copy()->subDay();
        $todayYmd = $nowBaghdad->format('Y-m-d');
        $yesterdayYmd = $yesterdayBaghdad->format('Y-m-d');
        $currentMonthYm = $nowBaghdad->format('Y-m');

        $todayOrders = $allDelivered->filter(function (Order $o) use ($nowBaghdad) {
            $dt = self::orderEffectiveDate($o);
            return $dt && $dt->isSameDay($nowBaghdad);
        });

        $yesterdayOrders = $allDelivered->filter(function (Order $o) use ($yesterdayBaghdad) {
            $dt = self::orderEffectiveDate($o);
            return $dt && $dt->isSameDay($yesterdayBaghdad);
        });

        $currentMonthOrders = $allDelivered->filter(
            fn (Order $o) => self::orderMatchesMonth($o, $currentMonthYm)
        );

        // Earnings & delivery counts never reset; only uncollected cash resets on settlement.
        $allCashOrders = $allDelivered->filter(fn (Order $o) => self::isCashOrder($o));
        $unsettledCashOrders = $allCashOrders->reject(fn (Order $o) => $this->isOrderSettled($o))->values();
        $unsettledCashTodayOrders = $unsettledCashOrders->filter(function (Order $o) use ($nowBaghdad) {
            $dt = self::orderEffectiveDate($o);
            return $dt && $dt->isSameDay($nowBaghdad);
        });
        $onlineOrders = $allDelivered->reject(fn (Order $o) => self::isCashOrder($o));

        $sumFee = static fn ($list): float => (float) $list->sum(fn (Order $o) => $o->resolveDeliveryFee());

        $selectedDay = null;
        if ($day !== null && preg_match('/^\d{4}-\d{2}-\d{2}$/', $day)) {
            $parsedDay = \Carbon\Carbon::createFromFormat('Y-m-d', $day, 'Asia/Baghdad');
            if ($parsedDay && $parsedDay->format('Y-m-d') === $day) {
                $selectedDay = $day;
            }
        }

        if ($selectedDay !== null) {
            $selectedMonth = $month === 'all' ? 'all' : substr($selectedDay, 0, 7);
        } elseif ($month === 'all') {
            $selectedMonth = 'all';
        } elseif ($month && preg_match('/^\d{4}-\d{2}$/', $month)) {
            $selectedMonth = $month;
        } else {
            $selectedMonth = ($currentMonthOrders->isNotEmpty() || $allDelivered->isEmpty())
                ? $currentMonthYm
                : 'all';
        }

        // Build per-month breakdown sorted newest first (always include current month + selected month if YYYY-MM).
        $groupedByMonth = $allDelivered->groupBy(function (Order $o) use ($currentMonthYm) {
            $dt = self::orderEffectiveDate($o);
            return $dt ? $dt->format('Y-m') : $currentMonthYm;
        });

        $monthKeys = $groupedByMonth->keys()->toArray();
        if (!in_array($currentMonthYm, $monthKeys, true)) {
            $monthKeys[] = $currentMonthYm;
        }
        if ($selectedMonth !== 'all' && !in_array($selectedMonth, $monthKeys, true)) {
            $monthKeys[] = $selectedMonth;
        }
        rsort($monthKeys);

        $availableMonths = array_map(function (string $ym) use ($groupedByMonth, $sumFee, $lang) {
            $list = $groupedByMonth->get($ym, collect());
            return array_merge([
                'month' => $ym,
                'label' => self::monthLabelKurdish($ym, $lang),
            ], $this->summarizeOrderSlice($list, $sumFee));
        }, $monthKeys);

        $monthOrders = $allDelivered->filter(fn (Order $o) => self::orderMatchesMonth($o, $selectedMonth))->values();

        // Build per-day breakdown for the active month (or recent 90 worked days in 'all' mode).
        $groupedByDay = $monthOrders->groupBy(function (Order $o) use ($todayYmd) {
            $dt = self::orderEffectiveDate($o);
            return $dt ? $dt->format('Y-m-d') : $todayYmd;
        });
        $dayKeys = $groupedByDay->keys()->toArray();
        rsort($dayKeys);
        if ($selectedMonth === 'all' && count($dayKeys) > 90) {
            $dayKeys = array_slice($dayKeys, 0, 90);
        }

        $dailyBreakdown = array_map(function (string $ymd) use ($groupedByDay, $sumFee, $nowBaghdad, $yesterdayBaghdad, $lang) {
            $dayList = $groupedByDay->get($ymd, collect());
            $dt = \Carbon\Carbon::createFromFormat('Y-m-d', $ymd, 'Asia/Baghdad');
            return array_merge([
                'date' => $ymd,
                'label' => self::dayLabelKurdish($ymd, $nowBaghdad, $lang),
                'short_date' => $dt ? $dt->format('m/d') : $ymd,
                'weekday' => self::weekdayKurdish($dt, $lang),
                'is_today' => $dt ? $dt->isSameDay($nowBaghdad) : false,
                'is_yesterday' => $dt ? $dt->isSameDay($yesterdayBaghdad) : false,
            ], $this->summarizeOrderSlice($dayList, $sumFee));
        }, $dayKeys);

        $periodOrders = $selectedDay !== null
            ? $allDelivered->filter(fn (Order $o) => self::orderMatchesDay($o, $selectedDay))->values()
            : $monthOrders;

        $periodMode = $selectedDay !== null
            ? 'day'
            : ($selectedMonth === 'all' ? 'all' : 'month');
        $periodLabel = $selectedDay !== null
            ? self::dayLabelKurdish($selectedDay, $nowBaghdad, $lang)
            : ($selectedMonth === 'all' ? $allMonthsLabel : self::monthLabelKurdish($selectedMonth, $lang));

        $periodSlice = $this->summarizeOrderSlice($periodOrders, $sumFee);
        $activeDaysCount = $periodOrders
            ->map(fn (Order $o) => self::orderEffectiveDate($o)?->format('Y-m-d'))
            ->filter()
            ->unique()
            ->count();
        $avgDeliveriesPerDay = $activeDaysCount > 0 ? round($periodSlice['deliveries'] / $activeDaysCount, 1) : 0.0;
        $avgEarningsPerDay = $activeDaysCount > 0 ? round($periodSlice['earnings'] / $activeDaysCount, 0) : 0.0;

        return [
            'earnings_reset_at' => $this->earnings_reset_at?->toIso8601String(),
            'today_date' => $todayYmd,
            'yesterday_date' => $yesterdayYmd,
            'today_deliveries' => $todayOrders->count(),
            'yesterday_deliveries' => $yesterdayOrders->count(),
            'yesterday_earnings' => $sumFee($yesterdayOrders),
            'month_deliveries' => $currentMonthOrders->count(),
            'month_earnings' => $sumFee($currentMonthOrders),
            'today_earnings' => $sumFee($todayOrders),
            'total_deliveries' => $allDelivered->count(),
            'total_earnings' => $sumFee($allDelivered),
            'cash_today_count' => $unsettledCashTodayOrders->count(),
            'cash_today_collected' => (float) $unsettledCashTodayOrders->sum('total_price'),
            'cash_today_delivery_fee' => $sumFee($unsettledCashTodayOrders),
            'cash_total_count' => $unsettledCashOrders->count(),
            'cash_total_collected' => (float) $unsettledCashOrders->sum('total_price'),
            'cash_all_time_count' => $allCashOrders->count(),
            'cash_total_delivery_fee' => $sumFee($allCashOrders),
            'online_total_count' => $onlineOrders->count(),
            'online_total_delivery_fee' => $sumFee($onlineOrders),
            'lifetime_deliveries' => $allDelivered->count(),
            'lifetime_earnings' => $sumFee($allDelivered),
            'lifetime_cash_collected' => (float) $allCashOrders->sum('total_price'),
            'selected_month' => $selectedMonth,
            'selected_month_label' => $selectedMonth === 'all' ? $allMonthsLabel : self::monthLabelKurdish($selectedMonth, $lang),
            'selected_day' => $selectedDay,
            'selected_day_label' => $selectedDay !== null ? self::dayLabelKurdish($selectedDay, $nowBaghdad, $lang) : null,
            'period_mode' => $periodMode,
            'active_days_count' => $activeDaysCount,
            'period_summary' => array_merge([
                'period_mode' => $periodMode,
                'month' => $selectedMonth,
                'date' => $selectedDay,
                'label' => $periodLabel,
                'active_days_count' => $activeDaysCount,
                'avg_deliveries_per_day' => $avgDeliveriesPerDay,
                'avg_earnings_per_day' => $avgEarningsPerDay,
            ], $periodSlice),
            'available_months' => array_values($availableMonths),
            'daily_breakdown' => array_values($dailyBreakdown),
        ];
    }
}

