<?php

namespace App\Services;

use App\Models\AppSetting;
use App\Models\Lab;
use App\Models\Order;
use Carbon\Carbon;

/**
 * Single source of truth for commission rates and commission maths.
 *
 * Resolution priority:
 * 1. Provider monthly custom rate (commission_provider_{type}_{id}_rate_YYYY_MM)
 * 2. Provider default custom rate (commission_provider_{type}_{id}_rate)
 * 3. Category monthly rate        (commission_{type}_rate_YYYY_MM)
 * 4. Category global default      (commission_{type}_rate)
 */
class CommissionService
{
    public const TYPES = ['nursing', 'lab'];

    public const MODE_FIXED = 'fixed';
    public const MODE_PERCENT = 'percent';

    private const DEFAULTS = ['nursing' => 2000.0, 'lab' => 3000.0];

    /** Map an order service_type onto a commission category (or null = no commission category). */
    public static function categoryFor(?string $serviceType): ?string
    {
        $s = mb_strtolower((string) $serviceType, 'UTF-8');
        if (str_contains($s, 'lab') || str_contains($s, 'تاقیگە')) {
            return 'lab';
        }
        if (str_contains($s, 'nurs') || str_contains($s, 'پەرستار')) {
            return 'nursing';
        }
        return null;
    }

    private static function monthKey(string $type, int $year, int $month): string
    {
        return sprintf('commission_%s_rate_%04d_%02d', $type, $year, $month);
    }

    private static function providerDefaultKey(string $type, int $providerId): string
    {
        return "commission_provider_{$type}_{$providerId}_rate";
    }

    private static function providerMonthKey(string $type, int $providerId, int $year, int $month): string
    {
        return sprintf('commission_provider_%s_%d_rate_%04d_%02d', $type, $providerId, $year, $month);
    }

    public static function defaultRate(string $type): float
    {
        return (float) AppSetting::get("commission_{$type}_rate", self::DEFAULTS[$type] ?? 10.0);
    }

    public static function categoryRateFor(string $type, int $year, int $month): float
    {
        $monthly = AppSetting::get(self::monthKey($type, $year, $month));
        return $monthly !== null && $monthly !== '' ? (float) $monthly : self::defaultRate($type);
    }

    /**
     * Resolve commission rate for a category (and optional specific nurse/lab user id).
     */
    public static function rateFor(string $type, int $year, int $month, ?int $providerId = null): float
    {
        if ($providerId !== null && $providerId > 0) {
            $pMonthly = AppSetting::get(self::providerMonthKey($type, $providerId, $year, $month));
            if ($pMonthly !== null && $pMonthly !== '') {
                return (float) $pMonthly;
            }
            $pDefault = AppSetting::get(self::providerDefaultKey($type, $providerId));
            if ($pDefault !== null && $pDefault !== '') {
                return (float) $pDefault;
            }
        }

        return self::categoryRateFor($type, $year, $month);
    }

    /**
     * Inspect whether a specific nurse/lab has a custom override rate for (year, month).
     *
     * @return array{rate: float, category_rate: float, is_custom: bool, custom_scope: ?string}
     */
    public static function providerRateInfo(string $type, int $providerId, int $year, int $month): array
    {
        $categoryRate = self::categoryRateFor($type, $year, $month);
        $pMonthly = AppSetting::get(self::providerMonthKey($type, $providerId, $year, $month));
        if ($pMonthly !== null && $pMonthly !== '') {
            return [
                'rate' => (float) $pMonthly,
                'category_rate' => $categoryRate,
                'is_custom' => true,
                'custom_scope' => 'month',
            ];
        }

        $pDefault = AppSetting::get(self::providerDefaultKey($type, $providerId));
        if ($pDefault !== null && $pDefault !== '') {
            return [
                'rate' => (float) $pDefault,
                'category_rate' => $categoryRate,
                'is_custom' => true,
                'custom_scope' => 'default',
            ];
        }

        return [
            'rate' => $categoryRate,
            'category_rate' => $categoryRate,
            'is_custom' => false,
            'custom_scope' => null,
        ];
    }

    /** @return array{nursing_rate: float, lab_rate: float, is_custom: bool} */
    public static function ratesFor(int $year, int $month): array
    {
        $isCustom = false;
        foreach (self::TYPES as $t) {
            if (AppSetting::get(self::monthKey($t, $year, $month)) !== null) {
                $isCustom = true;
            }
        }

        return [
            'nursing_rate' => self::categoryRateFor('nursing', $year, $month),
            'lab_rate' => self::categoryRateFor('lab', $year, $month),
            'is_custom' => $isCustom,
            'commission_mode' => self::MODE_FIXED,
        ];
    }

    /** Rate for a service type (and optional provider user id) at a given moment. */
    public static function rateForService(?string $serviceType, ?Carbon $at = null, ?int $providerId = null): float
    {
        $at ??= now();
        $cat = self::categoryFor($serviceType);
        return $cat ? self::rateFor($cat, (int) $at->year, (int) $at->month, $providerId) : 0.0;
    }

    /**
     * Resolve the responsible nurse or lab user id for an order.
     */
    public static function resolveOrderProviderId(Order $order, ?string $cat = null): ?int
    {
        $cat ??= self::categoryFor($order->service_type);
        if ($cat === 'nursing') {
            return $order->assigned_nurse_id ? (int) $order->assigned_nurse_id : null;
        }
        if ($cat === 'lab') {
            if ($order->assigned_lab_id) {
                return (int) $order->assigned_lab_id;
            }
            $order->loadMissing('items');
            if ($order->items->isNotEmpty()) {
                $extra = $order->items->first()->extra_data ?? [];
                if (is_string($extra)) {
                    $extra = json_decode($extra, true) ?: [];
                }
                if (is_array($extra) && !empty($extra['lab_id'])) {
                    $uid = Lab::where('id', (int) $extra['lab_id'])->value('user_id');
                    return $uid ? (int) $uid : null;
                }
            }
        }
        return null;
    }

    /**
     * Save category rates for a month. Also updates the global default when saving
     * the current (or a future) month, so following months inherit them.
     * Returns the number of orders whose commission was recalculated.
     */
    public static function saveRates(int $year, int $month, float $nursing, float $lab): int
    {
        $rates = ['nursing' => $nursing, 'lab' => $lab];
        foreach ($rates as $type => $rate) {
            AppSetting::set(self::monthKey($type, $year, $month), $rate, 'commission');
        }

        $selected = Carbon::create($year, $month, 1)->startOfMonth();
        if ($selected->greaterThanOrEqualTo(now()->startOfMonth())) {
            foreach ($rates as $type => $rate) {
                AppSetting::set("commission_{$type}_rate", $rate, 'commission');
            }
        }

        return self::recalculateMonth($year, $month);
    }

    /**
     * Save or update a custom commission rate for an individual nurse or lab.
     * Updates the provider's persistent default when saving for current/future month.
     */
    public static function saveProviderRate(string $type, int $providerId, int $year, int $month, float $rate): array
    {
        if (!in_array($type, self::TYPES, true)) {
            throw new \InvalidArgumentException("Invalid commission type: {$type}");
        }

        AppSetting::set(self::providerMonthKey($type, $providerId, $year, $month), $rate, 'commission');

        $selected = Carbon::create($year, $month, 1)->startOfMonth();
        if ($selected->greaterThanOrEqualTo(now()->startOfMonth())) {
            AppSetting::set(self::providerDefaultKey($type, $providerId), $rate, 'commission');
        }

        $recalculated = self::recalculateProviderMonth($type, $providerId, $year, $month);

        return array_merge(
            [
                'provider_id' => $providerId,
                'service_type' => $type,
                'year' => $year,
                'month' => $month,
                'recalculated_orders' => $recalculated,
            ],
            self::providerRateInfo($type, $providerId, $year, $month),
        );
    }

    /**
     * Remove a provider's custom commission rate so they revert to the category rate.
     */
    public static function removeProviderRate(string $type, int $providerId, int $year, int $month): array
    {
        if (!in_array($type, self::TYPES, true)) {
            throw new \InvalidArgumentException("Invalid commission type: {$type}");
        }

        AppSetting::where('key', self::providerMonthKey($type, $providerId, $year, $month))->delete();
        AppSetting::where('key', self::providerDefaultKey($type, $providerId))->delete();

        $recalculated = self::recalculateProviderMonth($type, $providerId, $year, $month);

        return array_merge(
            [
                'provider_id' => $providerId,
                'service_type' => $type,
                'year' => $year,
                'month' => $month,
                'recalculated_orders' => $recalculated,
            ],
            self::providerRateInfo($type, $providerId, $year, $month),
        );
    }

    /** Re-apply the effective fixed fee (respecting per-provider overrides) to an order. */
    public static function applyRateToOrder(Order $order, ?int $year = null, ?int $month = null): void
    {
        $cat = self::categoryFor($order->service_type);
        if (!$cat) {
            $order->forceFill([
                'commission_rate' => 0.0,
                'commission_type' => self::MODE_FIXED,
                'commission_amount' => 0.0,
                'provider_net_amount' => round(max(0.0, (float) $order->total_price), 2),
            ])->saveQuietly();
            return;
        }

        $at = $order->created_at ? Carbon::parse($order->created_at) : now();
        $y = $year ?? (int) $at->year;
        $m = $month ?? (int) $at->month;
        $providerId = self::resolveOrderProviderId($order, $cat);
        $rate = self::rateFor($cat, $y, $m, $providerId);
        [$comm, $net] = self::split((float) $order->total_price, $rate, self::MODE_FIXED);

        $order->forceFill([
            'commission_rate' => $rate,
            'commission_type' => self::MODE_FIXED,
            'commission_amount' => $comm,
            'provider_net_amount' => $net,
        ])->saveQuietly();
    }

    /** Re-apply the month's rates (including per-provider custom rates) to every non-cancelled order. */
    public static function recalculateMonth(int $year, int $month): int
    {
        $start = Carbon::create($year, $month, 1)->startOfMonth();
        $end = (clone $start)->endOfMonth();

        $count = 0;
        Order::with('items')
            ->whereBetween('created_at', [$start, $end])
            ->whereNotIn('status', ['cancelled', 'rejected'])
            ->chunkById(200, function ($orders) use ($year, $month, &$count) {
                foreach ($orders as $order) {
                    self::applyRateToOrder($order, $year, $month);
                    $count++;
                }
            });

        return $count;
    }

    /** Re-apply the effective rate for one provider's orders in (year, month). */
    public static function recalculateProviderMonth(string $type, int $providerId, int $year, int $month): int
    {
        $start = Carbon::create($year, $month, 1)->startOfMonth();
        $end = (clone $start)->endOfMonth();

        $count = 0;
        Order::with('items')
            ->whereBetween('created_at', [$start, $end])
            ->whereNotIn('status', ['cancelled', 'rejected'])
            ->chunkById(200, function ($orders) use ($type, $providerId, $year, $month, &$count) {
                foreach ($orders as $order) {
                    $cat = self::categoryFor($order->service_type);
                    if ($cat !== $type) {
                        continue;
                    }
                    $resolvedProviderId = self::resolveOrderProviderId($order, $cat);
                    if ($resolvedProviderId !== $providerId) {
                        continue;
                    }
                    self::applyRateToOrder($order, $year, $month);
                    $count++;
                }
            });

        return $count;
    }

    /** @return array{0: float, 1: float} [commission, provider net] — always sum to total. */
    public static function split(float $total, float $rate, string $mode = self::MODE_FIXED): array
    {
        $total = max(0.0, $total);
        $value = max(0.0, $rate);
        if ($mode === self::MODE_PERCENT) {
            $comm = round($total * min(100.0, $value) / 100, 2);
            return [$comm, round($total - $comm, 2)];
        }
        // Fixed IQD per completed order, capped so commission never exceeds order total.
        $comm = round(min($total, $value), 2);
        return [$comm, round($total - $comm, 2)];
    }

    /** Commission of an existing order, falling back to the effective fixed fee if never stored. */
    public static function commissionOf(Order $order): float
    {
        $total = max(0.0, (float) $order->total_price);
        if ((float) ($order->commission_amount ?? 0) > 0) {
            return min($total, (float) $order->commission_amount);
        }
        if ((float) ($order->commission_rate ?? 0) > 0) {
            $mode = ($order->commission_type ?? self::MODE_FIXED) === self::MODE_PERCENT
                ? self::MODE_PERCENT
                : self::MODE_FIXED;
            return self::split($total, (float) $order->commission_rate, $mode)[0];
        }
        $at = $order->created_at ? Carbon::parse($order->created_at) : now();
        $providerId = self::resolveOrderProviderId($order);
        return self::split($total, self::rateForService($order->service_type, $at, $providerId), self::MODE_FIXED)[0];
    }
}
