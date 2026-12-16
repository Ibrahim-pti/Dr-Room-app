<?php

namespace App\Models;

use App\Models\Concerns\LogsActivity;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Str;

class ServiceCategory extends Model
{
    use LogsActivity;

    protected $guarded = [];

    protected $casts = [
        'is_active'  => 'boolean',
        'sort_order' => 'integer',
    ];

    /** Every list the admin app can manage, with its Kurdish label. */
    public const SCOPES = [
        'nursing'   => 'خزمەتگوزاری پەرستاری',
        'lab'       => 'پشکنینەکانی تاقیگە',
        'pharmacy'  => 'بەشەکانی دەرمانخانە',
        'doctor'    => 'پسپۆڕی پزیشکان',
        'xray'      => 'خزمەتگوزاری تیشک',
        'first_aid' => 'کەتەگۆری فریاگوزاری',
    ];

    public static function localizedScopes(?string $locale = null): array
    {
        $lang = \App\Support\ApiLocale::normalize($locale) ?? \App\Support\ApiLocale::current();
        $map = [
            'nursing'   => ['ckb' => 'خزمەتگوزاری پەرستاری', 'kmr' => 'خزمەتگوزاریێن پەرستاریێ', 'ar' => 'خدمات التمريض', 'en' => 'Nursing Services'],
            'lab'       => ['ckb' => 'پشکنینەکانی تاقیگە', 'kmr' => 'پشکنینێن تاقیگەهێ', 'ar' => 'فحوصات المختبر', 'en' => 'Laboratory Tests'],
            'pharmacy'  => ['ckb' => 'بەشەکانی دەرمانخانە', 'kmr' => 'پشکێن دەرمانخانێ', 'ar' => 'أقسام الصيدلية', 'en' => 'Pharmacy Categories'],
            'doctor'    => ['ckb' => 'پسپۆڕی پزیشکان', 'kmr' => 'پسپۆڕیێن نوژداران', 'ar' => 'تخصصات الأطباء', 'en' => 'Doctor Specialties'],
            'xray'      => ['ckb' => 'خزمەتگوزاری تیشک', 'kmr' => 'خزمەتگوزاریێن تیشکێ', 'ar' => 'خدمات الأشعة', 'en' => 'Radiology Services'],
            'first_aid' => ['ckb' => 'کەتەگۆری فریاگوزاری', 'kmr' => 'بەشێ هەوارچوونێ', 'ar' => 'فئات الإسعافات', 'en' => 'First Aid Categories'],
        ];
        $out = [];
        foreach ($map as $k => $v) {
            $out[$k] = $v[$lang] ?? $v['ckb'];
        }
        return $out;
    }

    protected static function booted(): void
    {
        static::saving(function (self $category) {
            if (blank($category->slug)) {
                $category->slug = Str::slug($category->name_en ?: $category->name, '-') ?: null;
            }
        });
    }

    public function scopeActive($query)
    {
        return $query->where('is_active', true);
    }

    public function scopeOfScope($query, string $scope)
    {
        return $query->where('scope', $scope);
    }
}
