<?php

namespace App\Services;

use App\Models\Nurse;

/**
 * Shared catalog, dashboard place/provider translations, and baseline
 * nursing procedures shared between the Nurse Web Dashboard and Mobile API.
 */
class NurseServiceCatalog
{
    public const PRESET_PLACES = [
        'independent_nurse' => [
            'ku' => 'پەرستاری سەربەخۆ',
            'kmr' => 'پەرستارێ سەربەخۆ',
            'ar' => 'ممرض مستقل',
            'en' => 'Independent Nurse',
        ],
        'home_nursing' => [
            'ku' => 'پەرستاری ماڵەوە',
            'kmr' => 'پەرستاریا مالێ',
            'ar' => 'تمريض منزلي',
            'en' => 'Home Nursing',
        ],
        'clinic' => [
            'ku' => 'کلینیک',
            'kmr' => 'کلینیک',
            'ar' => 'عيادة',
            'en' => 'Clinic',
        ],
        'hospital' => [
            'ku' => 'نەخۆشخانە',
            'kmr' => 'نەخۆشخانە',
            'ar' => 'مستشفى',
            'en' => 'Hospital',
        ],
        'home_and_clinic' => [
            'ku' => 'ماڵەوە و کلینیک',
            'kmr' => 'مال و کلینیک',
            'ar' => 'المنزل والعيادة',
            'en' => 'Home & Clinic',
        ],
        'at_home_independent' => [
            'ku' => 'لە ماڵەوە • پەرستاری سەربەخۆ',
            'kmr' => 'ل مالێ • پەرستارێ سەربەخۆ',
            'ar' => 'في المنزل • ممرض مستقل',
            'en' => 'At Home • Independent Nurse',
        ],
    ];

    /** Preset options shown in the Nurse Dashboard datalist. */
    public static function presetOptions(): array
    {
        return [
            self::PRESET_PLACES['independent_nurse']['ku'],
            self::PRESET_PLACES['home_nursing']['ku'],
            self::PRESET_PLACES['clinic']['ku'],
            self::PRESET_PLACES['hospital']['ku'],
            self::PRESET_PLACES['home_and_clinic']['ku'],
        ];
    }

    /** Match canonical place phrases without calling an external translator. */
    public static function matchPresetPlace(?string $raw): ?array
    {
        $needle = mb_strtolower(trim((string) $raw));
        if ($needle === '') {
            return null;
        }

        foreach (self::PRESET_PLACES as $key => $entry) {
            if ($needle === $key) {
                return $entry;
            }
            foreach ($entry as $variant) {
                if (mb_strtolower($variant) === $needle) {
                    return $entry;
                }
            }
        }

        return null;
    }

    /**
     * Resolve localized place/provider labels (`ku`, `kmr`, `ar`, `en`) for a
     * nursing service row, falling back cleanly to the owning nurse's profile.
     */
    public static function resolvePlaceTranslations(
        ?string $rawPlace,
        ?string $rawKmr = null,
        ?string $rawAr = null,
        ?string $rawEn = null,
        ?Nurse $nurse = null,
        bool $useMachineTranslate = false
    ): array {
        $placeKu = trim((string) $rawPlace);
        $placeKmr = trim((string) $rawKmr);
        $placeAr = trim((string) $rawAr);
        $placeEn = trim((string) $rawEn);

        $preset = self::matchPresetPlace($placeKu)
            ?? self::matchPresetPlace($placeEn)
            ?? self::matchPresetPlace($placeAr)
            ?? self::matchPresetPlace($placeKmr);

        if ($preset !== null) {
            return [
                'place' => $placeKu !== '' ? $placeKu : $preset['ku'],
                'place_ku' => $preset['ku'],
                'place_ckb' => $preset['ku'],
                'place_kmr' => $placeKmr !== '' ? $placeKmr : $preset['kmr'],
                'place_ar' => $placeAr !== '' ? $placeAr : $preset['ar'],
                'place_en' => $placeEn !== '' ? $placeEn : $preset['en'],
            ];
        }

        if ($placeKu !== '') {
            if ($useMachineTranslate) {
                try {
                    if ($placeEn === '') {
                        $placeEn = TranslationService::translate($placeKu, 'en');
                    }
                    if ($placeAr === '') {
                        $placeAr = TranslationService::translate($placeKu, 'ar');
                    }
                    if ($placeKmr === '') {
                        $placeKmr = TranslationService::translate($placeKu, 'ku');
                    }
                } catch (\Throwable) {
                    // Fallback gracefully to the provided source label
                }
            }

            return [
                'place' => $placeKu,
                'place_ku' => $placeKu,
                'place_ckb' => $placeKu,
                'place_kmr' => $placeKmr !== '' ? $placeKmr : $placeKu,
                'place_ar' => $placeAr !== '' ? $placeAr : $placeKu,
                'place_en' => $placeEn !== '' ? $placeEn : $placeKu,
            ];
        }

        // Fall back to Nurse's configured workplace type (`service_type`) + name
        if ($nurse) {
            $typeKey = match (strtolower(trim((string) $nurse->service_type))) {
                'clinic' => 'clinic',
                'hospital' => 'hospital',
                default => 'home_nursing',
            };
            $base = self::PRESET_PLACES[$typeKey];
            $u = $nurse->user;
            $nKu = trim((string) ($u?->name ?? ''));
            $nKmr = trim((string) ($u?->name_kmr ?: $nKu));
            $nAr = trim((string) ($u?->name_ar ?: $nKu));
            $nEn = trim((string) ($u?->name_en ?: $nKu));

            $withOwner = static fn (string $label, string $owner): string =>
                $owner !== '' ? "$label • $owner" : $label;

            return [
                'place' => $withOwner($base['ku'], $nKu),
                'place_ku' => $withOwner($base['ku'], $nKu),
                'place_ckb' => $withOwner($base['ku'], $nKu),
                'place_kmr' => $withOwner($base['kmr'], $nKmr),
                'place_ar' => $withOwner($base['ar'], $nAr),
                'place_en' => $withOwner($base['en'], $nEn),
            ];
        }

        $fallback = self::PRESET_PLACES['at_home_independent'];

        return [
            'place' => $fallback['ku'],
            'place_ku' => $fallback['ku'],
            'place_ckb' => $fallback['ku'],
            'place_kmr' => $fallback['kmr'],
            'place_ar' => $fallback['ar'],
            'place_en' => $fallback['en'],
        ];
    }

    /** Pick localized field from a multi-language map (`ku`/`kmr`/`ar`/`en`). */
    public static function pickByLang(array $entry, string $prefix, string $lang): string
    {
        return match ($lang) {
            'ar' => (string) ($entry["{$prefix}_ar"] ?? $entry[$prefix] ?? ''),
            'en' => (string) ($entry["{$prefix}_en"] ?? $entry[$prefix] ?? ''),
            'kmr' => (string) ($entry["{$prefix}_kmr"] ?? $entry["{$prefix}_ku"] ?? $entry[$prefix] ?? ''),
            default => (string) ($entry["{$prefix}_ku"] ?? $entry[$prefix] ?? ''),
        };
    }

    /** Baseline nursing procedure catalog when no custom overrides match. */
    public static function baselineServices(): array
    {
        $defaultPlace = self::PRESET_PLACES['at_home_independent'];
        $base = [
            [
                'id' => 'injection',
                'name' => 'لێدانی دەرزی (ماسولکە یان دەمار)',
                'name_kmr' => 'لێدانا دەرزیێ (ماسۆلکە یان دەمار)',
                'name_en' => 'Injections (IM / IV)',
                'name_ar' => 'حقن (عضلي / وريدي)',
                'description' => 'دەرزی ماسولکە، دەمار، یان ژێر پێست لە ماڵەوە',
                'description_kmr' => 'لێدانا دەرزییا ماسۆلکە، دەمار یان بن پێستی ل مال',
                'description_en' => 'Intramuscular, intravenous, or subcutaneous injections at home',
                'description_ar' => 'حقن عضلية أو وريدية أو تحت الجلد في المنزل',
                'icon' => 'health',
                'price' => 15000,
            ],
            [
                'id' => 'cannula',
                'name' => 'دانانی کانیۆلا و دەرزی دەمار',
                'name_kmr' => 'دانانا کانیۆلا و دەرزییا دەمارێ',
                'name_en' => 'IV Cannula Insertion',
                'name_ar' => 'تركيب كانيولا وريدية',
                'description' => 'دانان و چاودێریکردنی کانیۆلای دەمار بە شێوەیەکی پڕۆفیشناڵ',
                'description_kmr' => 'دانان و چاڤدێریا کانیۆلا دەمارێ ب شێوەیەکێ پرۆفیشنال',
                'description_en' => 'Professional IV cannula insertion and monitoring at home',
                'description_ar' => 'تركيب ومتابعة الكانيولا الوريدية باحترافية',
                'icon' => 'activity',
                'price' => 20000,
            ],
            [
                'id' => 'serum',
                'name' => 'بەستنی موغەزی (سیرۆم)',
                'name_kmr' => 'بەستنا موغەزی (سیرۆم)',
                'name_en' => 'IV Fluid Infusion (Serum)',
                'name_ar' => 'إعطاء مغذي ومحاليل وريدية',
                'description' => 'بەستنی سیرۆم و چاودێری ڤیتامین و دەرمان بە دەمار',
                'description_kmr' => 'گرێدانا سیرۆمی و چاڤدێریا ڤیتامین و دەرمانان ب دەمارێ',
                'description_en' => 'IV drip infusion with vitamins and prescribed medications',
                'description_ar' => 'تركيب المغذي الوريدي ومتابعة الفيتامينات والأدوية',
                'icon' => 'drop',
                'price' => 20000,
            ],
            [
                'id' => 'dressing',
                'name' => 'پاککردنەوە و پانسمانی برین',
                'name_kmr' => 'پاقژکرن و پانسمانا برینێ',
                'name_en' => 'Wound Cleaning & Dressing',
                'name_ar' => 'تنظيف وتضميد الجروح',
                'description' => 'پاککردنەوە و پێچانەوەی برین و دوای نەشتەرگەری',
                'description_kmr' => 'پاقژکرن و پێچانا برینان و پشتی نەشتەرگەریێ',
                'description_en' => 'Sterile wound cleaning, care, and post-operative dressing',
                'description_ar' => 'تعقيم وتنظيف وتضميد الجروح ومتابعة ما بعد العمليات',
                'icon' => 'shield_tick',
                'price' => 25000,
            ],
            [
                'id' => 'checkup',
                'name' => 'پێوانی پەستان، شەکرە و ئۆکسجین',
                'name_kmr' => 'پیڤانا فشارێ، شەکرێ و ئۆکسجینێ',
                'name_en' => 'Vital Signs Monitoring Check',
                'name_ar' => 'فحص الضغط والسكر والأكسجين',
                'description' => 'پشکنینی سەرەتایی، پەستانی خوێن، و چاودێری نیشانە ژیانییەکان',
                'description_kmr' => 'پشکنینا دەستپێکی، فشارا خوینێ و چاڤدێریا نیشانێن ژیانێ',
                'description_en' => 'Blood pressure, blood glucose, oxygen saturation, and vital signs check',
                'description_ar' => 'فحص الضغط والسكري ونسبة الأكسجين والعلامات الحيوية',
                'icon' => 'heart',
                'price' => 10000,
            ],
            [
                'id' => 'catheter',
                'name' => 'دانان یان گۆڕینی سۆندەی میز (کاسیتەر)',
                'name_kmr' => 'دانان یان گوهۆڕینا سۆندەیا میزێ',
                'name_en' => 'Urinary Catheter Care',
                'name_ar' => 'تركيب أو تبديل القسطرة البولية',
                'description' => 'دانان و چاودێری سۆندەی میز بە شێوازێکی پزیشکی و پاکژ',
                'description_kmr' => 'دانان و گوهۆڕینا سۆندەیا میزێ ب شێوەیەکێ پزیشکی و پاقژ',
                'description_en' => 'Sterile insertion, replacement, and care of urinary catheter',
                'description_ar' => 'تركيب أو تبديل القسطرة البولية بطريقة طبية معقمة',
                'icon' => 'activity',
                'price' => 25000,
            ],
            [
                'id' => 'physiotherapy',
                'name' => 'ڕاهێنانی فیزیۆتێراپی و چارەسەری سروشتی',
                'name_kmr' => 'ڕاهێنانا فیزیۆتێراپی و چارەسەریا سروشتی',
                'name_en' => 'Physical Therapy & Rehabilitation',
                'name_ar' => 'العلاج الطبيعي والتأهيل البدني',
                'description' => 'ڕاهێنانی جەستەیی بۆ دوای نەشتەرگەری و جەڵتە و لاوازی ماسولکە',
                'description_kmr' => 'ڕاهێنانێن لەشی بۆ پشتی نەشتەرگەریێ و جەلتێ و لاوازیا ماسۆلکان',
                'description_en' => 'Home rehabilitation and physiotherapy for post-surgery and muscle recovery',
                'description_ar' => 'جلسات علاج طبيعي وتأهيل حركي بعد العمليات والجلطات',
                'icon' => 'blend',
                'price' => 35000,
            ],
            [
                'id' => 'elderly_hygiene',
                'name' => 'چاودێری پاکوخاوێنی و خۆشوشتنی نەخۆش لە جێگە',
                'name_kmr' => 'چاڤدێریا پاقژیێ و شووشتنا نەخۆشی د جهـ دا',
                'name_en' => 'Bedbound Patient Hygiene & Bathing',
                'name_ar' => 'العناية بالنظافة والاستحمام للمريض طريح الفراش',
                'description' => 'خۆشوشتن و خاوێنکردنەوەی نەخۆشی بێدەسەڵات لەناو جێگە',
                'description_kmr' => 'شووشتن و پاقژکرنا نەخۆشێ بێدەستهەلات د ناڤ جهـ دا',
                'description_en' => 'Personal hygiene assistance and bed bathing for bedbound patients',
                'description_ar' => 'العناية الشخصية والاستحمام للمرضى طريحي الفراش',
                'icon' => 'scissor',
                'price' => 30000,
            ],
        ];

        return array_map(static function (array $s) use ($defaultPlace): array {
            $s['name_ku'] = $s['name'];
            $s['name_ckb'] = $s['name'];
            $s['place'] = $defaultPlace['ku'];
            $s['place_ku'] = $defaultPlace['ku'];
            $s['place_ckb'] = $defaultPlace['ku'];
            $s['place_kmr'] = $defaultPlace['kmr'];
            $s['place_ar'] = $defaultPlace['ar'];
            $s['place_en'] = $defaultPlace['en'];
            return $s;
        }, $base);
    }
}
