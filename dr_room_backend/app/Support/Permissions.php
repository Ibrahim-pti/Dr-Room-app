<?php

namespace App\Support;

/**
 * Every gate the admin dashboard checks, plus the default set each staff role
 * gets. A user row may override this with its own `permissions` JSON column.
 */
class Permissions
{
    public const MANAGE_CONTENT   = 'manage_content';    // banners, articles, notifications
    public const MANAGE_PROVIDERS = 'manage_providers';  // doctors, nurses, labs, pharmacies, x-rays
    public const MANAGE_ORDERS    = 'manage_orders';     // orders, appointments
    public const MANAGE_USERS     = 'manage_users';      // block/unblock patients
    public const MANAGE_REVIEWS   = 'manage_reviews';    // hide/delete reviews
    public const MANAGE_CATEGORIES = 'manage_categories';
    public const VIEW_PAYMENTS    = 'view_payments';
    public const MANAGE_STAFF     = 'manage_staff';      // create staff, change permissions
    public const VIEW_LOGS        = 'view_logs';

    public const ALL = [
        self::MANAGE_CONTENT,
        self::MANAGE_PROVIDERS,
        self::MANAGE_ORDERS,
        self::MANAGE_USERS,
        self::MANAGE_REVIEWS,
        self::MANAGE_CATEGORIES,
        self::VIEW_PAYMENTS,
        self::MANAGE_STAFF,
        self::VIEW_LOGS,
    ];

    /** Kurdish labels, for the permission checkboxes in the admin app. */
    public const LABELS = [
        self::MANAGE_CONTENT    => 'ناوەڕۆک (بانەر، فریاگوزاری، ئاگاداری)',
        self::MANAGE_PROVIDERS  => 'پێشکەشکاران (پزیشک، پەرستار، تاقیگە، دەرمانخانە)',
        self::MANAGE_ORDERS     => 'داواکاری و نۆرەکان',
        self::MANAGE_USERS      => 'بەکارهێنەران (بلۆک/کردنەوە)',
        self::MANAGE_REVIEWS    => 'هەڵسەنگاندن و کۆمێنتەکان',
        self::MANAGE_CATEGORIES => 'کەتەگۆرییەکان',
        self::VIEW_PAYMENTS     => 'مامەڵە و داهات',
        self::MANAGE_STAFF      => 'ستاف و دەسەڵاتەکان',
        self::VIEW_LOGS         => 'تۆماری چالاکی',
    ];

    /**
     * Roles that may sign in to the admin dashboard, and what each may touch
     * before any per-user override.
     */
    public const ROLE_DEFAULTS = [
        // Full control, including creating other staff. Cannot be restricted.
        'admin' => self::ALL,

        // Day-to-day operations: content, orders, providers — but never staff,
        // payments, or the audit log.
        'staff' => [
            self::MANAGE_CONTENT,
            self::MANAGE_PROVIDERS,
            self::MANAGE_ORDERS,
        ],

        // Community safety only.
        'moderator' => [
            self::MANAGE_REVIEWS,
            self::MANAGE_USERS,
            self::MANAGE_CONTENT,
        ],
    ];

    public const STAFF_ROLES = ['admin', 'staff', 'moderator'];

    public const ROLE_LABELS = [
        'admin'     => 'ئەدمینی سەرەکی',
        'staff'     => 'ستاف',
        'moderator' => 'چاودێری ناوەڕۆک',
    ];

    public static function localizedLabels(?string $locale = null): array
    {
        $lang = ApiLocale::normalize($locale) ?? ApiLocale::current();
        $map = [
            self::MANAGE_CONTENT => ['ckb' => 'ناوەڕۆک (بانەر، فریاگوزاری، ئاگاداری)', 'kmr' => 'ناڤەڕۆک (بانەر، هەوارچوون، ئاگەهداری)', 'ar' => 'المحتوى (البانرات، الإسعافات، الإشعارات)', 'en' => 'Content (Banners, First Aid, Notifications)'],
            self::MANAGE_PROVIDERS => ['ckb' => 'پێشکەشکاران (پزیشک، پەرستار، تاقیگە، دەرمانخانە)', 'kmr' => 'پێشکێشکار (نوژدار، پەرستار، تاقیگەهـ)', 'ar' => 'مقدمو الخدمات (أطباء، ممرضون، مختبرات)', 'en' => 'Providers (Doctors, Nurses, Labs)'],
            self::MANAGE_ORDERS => ['ckb' => 'داواکاری و نۆرەکان', 'kmr' => 'داخازی و سەرە', 'ar' => 'الطلبات والمواعيد', 'en' => 'Orders & Appointments'],
            self::MANAGE_USERS => ['ckb' => 'بەکارهێنەران (بلۆک/کردنەوە)', 'kmr' => 'بکارهێنەر (بلۆک/ڤەکرن)', 'ar' => 'المستخدمون (حظر/تفعيل)', 'en' => 'Users (Block/Unblock)'],
            self::MANAGE_REVIEWS => ['ckb' => 'هەڵسەنگاندن و کۆمێنتەکان', 'kmr' => 'هەلسەنگاندن و کۆمێنت', 'ar' => 'التقييمات والتعليقات', 'en' => 'Reviews & Comments'],
            self::MANAGE_CATEGORIES => ['ckb' => 'کەتەگۆرییەکان', 'kmr' => 'بەش و پۆلین', 'ar' => 'الفئات والتصنيفات', 'en' => 'Categories'],
            self::VIEW_PAYMENTS => ['ckb' => 'مامەڵە و داهات', 'kmr' => 'مامەڵە و داهات', 'ar' => 'المعاملات والإيرادات', 'en' => 'Transactions & Revenue'],
            self::MANAGE_STAFF => ['ckb' => 'ستاف و دەسەڵاتەکان', 'kmr' => 'ستاف و دەستهەلات', 'ar' => 'الموظفون والصلاحيات', 'en' => 'Staff & Permissions'],
            self::VIEW_LOGS => ['ckb' => 'تۆماری چالاکی', 'kmr' => 'تۆمارا چالاکیان', 'ar' => 'سجل النشاط', 'en' => 'Activity Log'],
        ];
        $out = [];
        foreach ($map as $k => $v) {
            $out[$k] = $v[$lang] ?? $v['ckb'];
        }
        return $out;
    }

    public static function localizedRoleLabels(?string $locale = null): array
    {
        $lang = ApiLocale::normalize($locale) ?? ApiLocale::current();
        $map = [
            'admin' => ['ckb' => 'ئەدمینی سەرەکی', 'kmr' => 'ئەدمینێ سەرەکی', 'ar' => 'المشرف الرئيسي', 'en' => 'Super Admin'],
            'staff' => ['ckb' => 'ستاف', 'kmr' => 'ستاف', 'ar' => 'موظف', 'en' => 'Staff'],
            'moderator' => ['ckb' => 'چاودێری ناوەڕۆک', 'kmr' => 'چاڤدێرێ ناڤەڕۆکێ', 'ar' => 'مراقب المحتوى', 'en' => 'Moderator'],
        ];
        $out = [];
        foreach ($map as $k => $v) {
            $out[$k] = $v[$lang] ?? $v['ckb'];
        }
        return $out;
    }

    public static function defaultsFor(?string $role): array
    {
        return self::ROLE_DEFAULTS[$role] ?? [];
    }
}
