<?php

namespace App\Support;

use Illuminate\Http\Request;

class ApiLocale
{
    public const SUPPORTED = ['ckb', 'kmr', 'ar', 'en'];

    public const DEFAULT_LOCALE = 'ckb';

    /**
     * Normalize any locale tag/alias ('ku', 'ckb-IQ', 'bdn', 'ar-IQ', 'en-US', 'en-US,ar;q=0.8')
     * into one of ['ckb', 'kmr', 'ar', 'en'], or null if unrecognized.
     */
    public static function normalize(?string $raw): ?string
    {
        if ($raw === null) {
            return null;
        }
        $trimmed = trim($raw);
        if ($trimmed === '') {
            return null;
        }

        // Parse Accept-Language priority list or single tag.
        foreach (explode(',', $trimmed) as $part) {
            $tag = trim(explode(';', $part)[0]);
            if ($tag === '') {
                continue;
            }
            $primary = strtolower(trim(explode('_', str_replace('-', '_', $tag))[0]));
            $mapped = match ($primary) {
                'ckb', 'ku', 'kur', 'sorani' => 'ckb',
                'kmr', 'bdn', 'badini', 'kurmanji' => 'kmr',
                'ar', 'arb', 'arabic' => 'ar',
                'en', 'eng', 'english' => 'en',
                default => null,
            };
            if ($mapped !== null) {
                return $mapped;
            }
        }

        return null;
    }

    /**
     * Resolve the active locale for the current API request or user.
     */
    public static function current(?Request $request = null, string $default = self::DEFAULT_LOCALE): string
    {
        $req = $request ?? (app()->bound('request') ? request() : null);

        if ($req) {
            foreach ([
                $req->query('lang'),
                $req->query('locale'),
                $req->header('X-App-Locale'),
            ] as $candidate) {
                $norm = self::normalize(is_string($candidate) ? $candidate : null);
                if ($norm !== null) {
                    return $norm;
                }
            }

            $acceptLang = $req->header('Accept-Language');
            if (is_string($acceptLang) && strtolower(trim($acceptLang)) !== 'en-us,en;q=0.5') {
                $normAccept = self::normalize($acceptLang);
                if ($normAccept !== null) {
                    return $normAccept;
                }
            }

            try {
                $user = $req->user();
                if ($user && !empty($user->locale)) {
                    $normUser = self::normalize((string) $user->locale);
                    if ($normUser !== null) {
                        return $normUser;
                    }
                }
            } catch (\Throwable) {
            }

            try {
                if ($req->hasSession() && session()->has('locale')) {
                    $normSession = self::normalize((string) session()->get('locale'));
                    if ($normSession !== null) {
                        return $normSession;
                    }
                }
            } catch (\Throwable) {
            }
        }

        // Only honor app()->getLocale() when explicitly set to a non-default supported locale
        // (config/app.php starts as 'en' before SetLocale middleware runs).
        $appNorm = self::normalize(app()->getLocale());
        if ($appNorm !== null && $appNorm !== 'en') {
            return $appNorm;
        }

        return self::normalize($default) ?? self::DEFAULT_LOCALE;
    }

    /**
     * Pick a localized string from a keyed map supporting ckb/ku, kmr, ar, en.
     *
     * @param array<string, mixed> $translations
     */
    public static function pick(array $translations, ?string $locale = null, string $fallback = ''): string
    {
        $lang = self::normalize($locale) ?? self::current();

        $aliases = match ($lang) {
            'kmr' => ['kmr', 'bdn', 'ckb', 'ku', 'en', 'ar'],
            'ar'  => ['ar', 'en', 'ckb', 'ku', 'kmr'],
            'en'  => ['en', 'ckb', 'ku', 'ar', 'kmr'],
            default => ['ckb', 'ku', 'kmr', 'en', 'ar'],
        };

        foreach ($aliases as $key) {
            if (isset($translations[$key]) && trim((string) $translations[$key]) !== '') {
                return trim((string) $translations[$key]);
            }
        }

        return $fallback;
    }

    /**
     * Extract a localized field from an Eloquent model or associative array without
     * ever mixing Badini (_kmr) into Sorani (_ckb/_ku) or dropping translations.
     */
    public static function pickField($source, string $field, ?string $locale = null, string $fallback = ''): string
    {
        if ($source === null) {
            return $fallback;
        }

        $get = static function (string $key) use ($source) {
            if (is_array($source)) {
                return $source[$key] ?? null;
            }
            if (is_object($source)) {
                return $source->{$key} ?? null;
            }
            return null;
        };

        $lang = self::normalize($locale) ?? self::current();

        $candidateKeys = match ($lang) {
            'en'  => ["{$field}_en", "{$field}_english", $field, "{$field}_ckb", "{$field}_ku", "{$field}_ar", "{$field}_kmr"],
            'ar'  => ["{$field}_ar", "{$field}_arabic", $field, "{$field}_ckb", "{$field}_ku", "{$field}_en", "{$field}_kmr"],
            'kmr' => ["{$field}_kmr", "{$field}_badini", "{$field}_ckb", "{$field}_ku", $field, "{$field}_ar", "{$field}_en"],
            default => ["{$field}_ckb", "{$field}_ku", $field, "{$field}_kurdish", "{$field}_kmr", "{$field}_en", "{$field}_ar"],
        };

        foreach ($candidateKeys as $key) {
            $val = $get($key);
            if ($val !== null && trim((string) $val) !== '') {
                return trim((string) $val);
            }
        }

        return $fallback;
    }

    /**
     * Ensure a 4-key array has keys for ckb, kmr, ar, en, falling back cleanly
     * without polluting Sorani with Badini.
     */
    public static function expandField($source, string $field, string $default = ''): array
    {
        $get = static function (string $key) use ($source): string {
            $val = is_array($source)
                ? ($source[$key] ?? null)
                : (is_object($source) ? ($source->{$key} ?? null) : null);
            return $val !== null ? trim((string) $val) : '';
        };

        $base = $get($field);
        $ckb = $get("{$field}_ckb") ?: $get("{$field}_ku") ?: $base;
        $kmr = $get("{$field}_kmr") ?: $ckb;
        $ar = $get("{$field}_ar") ?: $ckb;
        $en = $get("{$field}_en") ?: $ckb;

        return [
            'ckb' => $ckb !== '' ? $ckb : $default,
            'kmr' => $kmr !== '' ? $kmr : $default,
            'ar'  => $ar !== '' ? $ar : $default,
            'en'  => $en !== '' ? $en : $default,
        ];
    }

    public static function monthName(int $month, ?string $locale = null): string
    {
        $idx = max(1, min(12, $month));
        $lang = self::normalize($locale) ?? self::current();

        $months = [
            'ckb' => [
                1 => 'کانوونی دووەم', 2 => 'شوبات', 3 => 'ئازار', 4 => 'نیسان',
                5 => 'ئایار', 6 => 'حوزەیران', 7 => 'تەممووز', 8 => 'ئاب',
                9 => 'ئەیلوول', 10 => 'تشرینی یەکەم', 11 => 'تشرینی دووەم', 12 => 'کانوونی یەکەم',
            ],
            'kmr' => [
                1 => 'کانوونا دووێ', 2 => 'شوبات', 3 => 'ئادار', 4 => 'نیسان',
                5 => 'گولان', 6 => 'خزیران', 7 => 'تیرمەهـ', 8 => 'تەباخ',
                9 => 'ئیلوون', 10 => 'تشرینا ئێکێ', 11 => 'تشرینا دووێ', 12 => 'کانوونا ئێکێ',
            ],
            'ar' => [
                1 => 'كانون الثاني', 2 => 'شباط', 3 => 'آذار', 4 => 'نيسان',
                5 => 'أيار', 6 => 'حزيران', 7 => 'تموز', 8 => 'آب',
                9 => 'أيلول', 10 => 'تشرين الأول', 11 => 'تشرين الثاني', 12 => 'كانون الأول',
            ],
            'en' => [
                1 => 'January', 2 => 'February', 3 => 'March', 4 => 'April',
                5 => 'May', 6 => 'June', 7 => 'July', 8 => 'August',
                9 => 'September', 10 => 'October', 11 => 'November', 12 => 'December',
            ],
        ];

        return $months[$lang][$idx] ?? $months['ckb'][$idx];
    }

    public static function weekdayName(int $isoDay, ?string $locale = null): string
    {
        $lang = self::normalize($locale) ?? self::current();
        $days = [
            'ckb' => [1 => 'دووشەممە', 2 => 'سێشەممە', 3 => 'چوارشەممە', 4 => 'پێنجشەممە', 5 => 'هەینی', 6 => 'شەممە', 7 => 'یەکشەممە'],
            'kmr' => [1 => 'دووشەمب', 2 => 'سێشەمب', 3 => 'چارشەمب', 4 => 'پێنجشەمب', 5 => 'ئین', 6 => 'شەمبی', 7 => 'ئێکشەمب'],
            'ar'  => [1 => 'الإثنين', 2 => 'الثلاثاء', 3 => 'الأربعاء', 4 => 'الخميس', 5 => 'الجمعة', 6 => 'السبت', 7 => 'الأحد'],
            'en'  => [1 => 'Monday', 2 => 'Tuesday', 3 => 'Wednesday', 4 => 'Thursday', 5 => 'Friday', 6 => 'Saturday', 7 => 'Sunday'],
        ];
        return $days[$lang][$isoDay] ?? '';
    }

    public static function cityName(?string $city, ?string $locale = null): string
    {
        $raw = trim((string) $city);
        $lang = self::normalize($locale) ?? self::current();
        if ($raw === '') {
            $raw = 'Erbil';
        }
        $lower = mb_strtolower($raw, 'UTF-8');

        $map = [
            'erbil'        => ['ckb' => 'هەولێر', 'kmr' => 'هەولێر', 'ar' => 'أربيل', 'en' => 'Erbil'],
            'sulaymaniyah' => ['ckb' => 'سلێمانی', 'kmr' => 'سلێمانی', 'ar' => 'السليمانية', 'en' => 'Sulaymaniyah'],
            'duhok'        => ['ckb' => 'دهۆک', 'kmr' => 'دهۆک', 'ar' => 'دهوك', 'en' => 'Duhok'],
            'kirkuk'       => ['ckb' => 'کەرکووک', 'kmr' => 'کەرکووک', 'ar' => 'كركوك', 'en' => 'Kirkuk'],
            'halabja'      => ['ckb' => 'هەڵەبجە', 'kmr' => 'هەڵەبجە', 'ar' => 'حلبجة', 'en' => 'Halabja'],
            'zakho'        => ['ckb' => 'زاخۆ', 'kmr' => 'زاخۆ', 'ar' => 'زاخو', 'en' => 'Zakho'],
            'soran'        => ['ckb' => 'سۆران', 'kmr' => 'سۆران', 'ar' => 'سوران', 'en' => 'Soran'],
            'all'          => ['ckb' => 'هەمووی', 'kmr' => 'هەمی', 'ar' => 'الكل', 'en' => 'All'],
        ];

        $canonical = match (true) {
            str_contains($lower, 'erbil') || str_contains($lower, 'hawler') || str_contains($lower, 'هەولێر') || str_contains($lower, 'أربيل') => 'erbil',
            str_contains($lower, 'sulay') || str_contains($lower, 'slemani') || str_contains($lower, 'سلێمانی') || str_contains($lower, 'السليمانية') => 'sulaymaniyah',
            str_contains($lower, 'duhok') || str_contains($lower, 'dohuk') || str_contains($lower, 'دهۆک') || str_contains($lower, 'دهوك') => 'duhok',
            str_contains($lower, 'kirkuk') || str_contains($lower, 'کەرکووک') || str_contains($lower, 'كركوك') => 'kirkuk',
            str_contains($lower, 'halabja') || str_contains($lower, 'هەڵەبجە') || str_contains($lower, 'حلبجة') => 'halabja',
            str_contains($lower, 'zakho') || str_contains($lower, 'زاخۆ') || str_contains($lower, 'زاخو') => 'zakho',
            str_contains($lower, 'soran') || str_contains($lower, 'سۆران') || str_contains($lower, 'سوران') => 'soran',
            $lower === 'all' || $lower === 'هەمووی' || $lower === 'هەمی' || $lower === 'الكل' => 'all',
            default => null,
        };

        if ($canonical !== null && isset($map[$canonical][$lang])) {
            return $map[$canonical][$lang];
        }

        return $raw;
    }

    public static function serviceTypeLabel(?string $serviceType, ?string $locale = null): string
    {
        $st = mb_strtolower(trim((string) $serviceType), 'UTF-8');
        $lang = self::normalize($locale) ?? self::current();

        if (str_contains($st, 'lab') || str_contains($st, 'تاقیگە') || str_contains($st, 'مختبر')) {
            return self::pick([
                'ckb' => 'پشکنینی تاقیگە',
                'kmr' => 'پشکنینا تاقیگەهێ',
                'ar'  => 'فحوصات المختبر',
                'en'  => 'Lab Tests',
            ], $lang);
        }
        if (str_contains($st, 'nurs') || str_contains($st, 'پەرستار') || str_contains($st, 'تمريض')) {
            return self::pick([
                'ckb' => 'پەرستاری ماڵەوە',
                'kmr' => 'پەرستاریا مالان',
                'ar'  => 'التمريض المنزلي',
                'en'  => 'Home Nursing',
            ], $lang);
        }
        if (str_contains($st, 'pharm') || str_contains($st, 'medic') || str_contains($st, 'دەرمان') || str_contains($st, 'صيدل')) {
            return self::pick([
                'ckb' => 'دەرمانخانە',
                'kmr' => 'دەرمانخانە',
                'ar'  => 'الصيدلية',
                'en'  => 'Pharmacy',
            ], $lang);
        }
        if (str_contains($st, 'driver') || str_contains($st, 'deliver') || str_contains($st, 'گەیاندن') || str_contains($st, 'توصيل')) {
            return self::pick([
                'ckb' => 'کارمەندی گەیاندن',
                'kmr' => 'کارمەندێ گەهاندنێ',
                'ar'  => 'خدمة التوصيل',
                'en'  => 'Delivery Service',
            ], $lang);
        }

        return self::pick([
            'ckb' => 'خزمەتگوزاری پزیشکی',
            'kmr' => 'خزمەتگوزاریا پزیشکی',
            'ar'  => 'خدمة طبية',
            'en'  => 'Medical Service',
        ], $lang);
    }

    public static function orderStatusLabel(?string $status, ?string $locale = null): string
    {
        $st = strtolower(trim((string) $status));
        $lang = self::normalize($locale) ?? self::current();

        return match ($st) {
            'pending' => self::pick(['ckb' => 'چاوەڕوان', 'kmr' => 'چاڤەڕێ', 'ar' => 'قيد الانتظار', 'en' => 'Pending'], $lang),
            'accepted', 'confirmed' => self::pick(['ckb' => 'قبوڵکراو', 'kmr' => 'هاتیە وەرگرتن', 'ar' => 'مقبول', 'en' => 'Accepted'], $lang),
            'processing', 'in_progress' => self::pick(['ckb' => 'لە کاردایە', 'kmr' => 'د کاردایە', 'ar' => 'قيد التنفيذ', 'en' => 'In Progress'], $lang),
            'on_the_way' => self::pick(['ckb' => 'لە ڕێگادایە', 'kmr' => 'د ڕێکێ دایە', 'ar' => 'في الطريق', 'en' => 'On the Way'], $lang),
            'completed', 'delivered' => self::pick(['ckb' => 'تەواوکراو', 'kmr' => 'تەمامکری', 'ar' => 'مكتمل', 'en' => 'Completed'], $lang),
            'cancelled', 'rejected' => self::pick(['ckb' => 'هەڵوەشاوە', 'kmr' => 'هەلوەشاندی', 'ar' => 'ملغي', 'en' => 'Cancelled'], $lang),
            default => $st !== '' ? $st : self::pick(['ckb' => 'نەزانراو', 'kmr' => 'نەزانراو', 'ar' => 'غير معروف', 'en' => 'Unknown'], $lang),
        };
    }

    public static function statusBucketLabel(string $bucket, ?string $locale = null): string
    {
        $lang = self::normalize($locale) ?? self::current();
        return match ($bucket) {
            'completed' => self::pick(['ckb' => 'تەواوکراو', 'kmr' => 'تەمامکری', 'ar' => 'مكتمل', 'en' => 'Completed'], $lang),
            'active'    => self::pick(['ckb' => 'چالاک / چاوەڕوان', 'kmr' => 'چالاک / چاڤەڕێ', 'ar' => 'نشط / قيد الانتظار', 'en' => 'Active / Pending'], $lang),
            'cancelled' => self::pick(['ckb' => 'هەڵوەشاوە', 'kmr' => 'هەلوەشاندی', 'ar' => 'ملغي', 'en' => 'Cancelled'], $lang),
            default     => $bucket,
        };
    }
}
