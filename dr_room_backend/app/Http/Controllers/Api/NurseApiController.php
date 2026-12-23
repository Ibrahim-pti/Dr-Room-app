<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Nurse;
use App\Models\NurseAppointment;
use App\Services\NurseServiceCatalog;
use App\Support\ApiLocale;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class NurseApiController extends Controller
{
    /**
     * List all approved nurses (like the doctor listing).
     */
    public function index(Request $request)
    {
        $query = Nurse::where('is_approved', true)
            ->with(['user:id,name,name_en,name_ar,name_kmr,email,profile_image']);

        if ($request->has('specialty') && $request->specialty) {
            $term = '%' . trim((string) $request->specialty) . '%';
            $query->where(function ($q) use ($term) {
                $q->where('specialty', 'like', $term)
                    ->orWhere('specialty_en', 'like', $term)
                    ->orWhere('specialty_ar', 'like', $term)
                    ->orWhere('specialty_kmr', 'like', $term);
            });
        }

        // Filter by city across localized variants (e.g. "هەولێر" matches "Erbil")
        if ($request->filled('city')) {
            $rawCity = trim((string) $request->city);
            $lowerCity = mb_strtolower($rawCity);
            if (!in_array($lowerCity, ['all', 'هەمووی', 'هەموو شارەکان', 'هەمی', 'الكل', 'جميع المدن'], true)) {
                $cityEntry = self::findCityEntry($rawCity, self::cityTranslationsMap());
                if ($cityEntry !== null) {
                    $variants = array_values(array_unique(array_map(
                        static fn (string $v): string => mb_strtolower(trim($v)),
                        array_values($cityEntry)
                    )));
                    $placeholders = implode(', ', array_fill(0, count($variants), '?'));
                    $query->whereRaw("LOWER(TRIM(city)) IN ({$placeholders})", $variants);
                } else {
                    $query->whereRaw('LOWER(TRIM(city)) = ?', [$lowerCity]);
                }
            }
        }

        // Filter by service_type (home_nursing, clinic, hospital)
        if ($request->filled('service_type') && strtolower((string) $request->service_type) !== 'all') {
            $wantedType = self::normalizeServiceType($request->service_type);
            if ($wantedType === 'home_nursing') {
                $query->where(function ($q) {
                    $q->whereRaw('LOWER(service_type) = ?', ['home_nursing'])
                        ->orWhereRaw('LOWER(service_type) = ?', ['home'])
                        ->orWhereNull('service_type')
                        ->orWhere('service_type', '');
                });
            } else {
                $query->whereRaw('LOWER(service_type) = ?', [$wantedType]);
            }
        }

        $nurses = $query->get()->map(function ($nurse) use ($request) {
            return $this->formatNurse($nurse, $request);
        });

        // Dynamic city categories from database
        $cities = Nurse::where('is_approved', true)
            ->whereNotNull('city')
            ->where('city', '!=', '')
            ->distinct()
            ->pluck('city')
            ->toArray();

        // Build city categories with Kurdish/Arabic/English names
        $cityMap = self::cityTranslationsMap();

        $categories = [
            [
                'id' => 'home_nursing',
                'name' => 'پەرستاری ماڵەوە',
                'name_kmr' => 'پەرستاریا مالێ',
                'name_en' => 'Home Nursing',
                'name_ar' => 'تمريض منزلي',
                'type' => 'service_type',
                'icon' => 'home',
            ],
            [
                'id' => 'clinic',
                'name' => 'کلینیک',
                'name_kmr' => 'کلینیک',
                'name_en' => 'Clinic',
                'name_ar' => 'عيادة',
                'type' => 'service_type',
                'icon' => 'building',
            ],
            [
                'id' => 'hospital',
                'name' => 'نەخۆشخانە',
                'name_kmr' => 'نەخۆشخانە',
                'name_en' => 'Hospital',
                'name_ar' => 'مستشفى',
                'type' => 'service_type',
                'icon' => 'hospital',
            ],
        ];

        // Add dynamic city categories from DB
        foreach ($cities as $city) {
            $mapped = self::findCityEntry($city, $cityMap) ?? ['name' => $city, 'name_en' => $city, 'name_ar' => $city];
            $categories[] = [
                'id' => $city,
                'name' => $mapped['ku'] ?? ($mapped['name'] ?? $city),
                'name_kmr' => $mapped['kmr'] ?? ($mapped['ku'] ?? ($mapped['name'] ?? $city)),
                'name_en' => $mapped['en'] ?? ($mapped['name_en'] ?? $city),
                'name_ar' => $mapped['ar'] ?? ($mapped['name_ar'] ?? $city),
                'type' => 'city',
                'icon' => 'location',
            ];
        }

        return response()->json([
            'success' => true,
            'nurses' => $nurses,
            'categories' => $categories,
        ]);
    }

    /**
     * Show a single nurse's details.
     */
    public function show(Request $request, $id)
    {
        $baseQuery = Nurse::where('is_approved', true)
            ->with(['user:id,name,name_en,name_ar,name_kmr,email,profile_image']);

        $nurse = (clone $baseQuery)->find($id)
            ?? (clone $baseQuery)->where('user_id', $id)->firstOrFail();

        return response()->json([
            'success' => true,
            'nurse' => $this->formatNurse($nurse, $request),
        ]);
    }

    private static function detectLang(?Request $request): string
    {
        return ApiLocale::current($request);
    }

    /**
     * Format and localize a nurse record.
     */
    public function formatNurse($nurse, $request = null)
    {
        $lang = self::detectLang($request);

        $rawName = trim((string) ($nurse->user->name ?? ''));
        $rawNameEn = trim((string) ($nurse->user->name_en ?? $rawName));
        $rawNameAr = trim((string) ($nurse->user->name_ar ?? ''));
        $rawNameKu = trim((string) ($nurse->user->name_ku ?? ($nurse->user->name_ckb ?? $rawName)));
        $rawNameKmr = trim((string) ($nurse->user->name_kmr ?? ''));

        // Name translation mapping
        $nameMap = [
            'aesha fatih' => [
                'ku' => 'عائشە فاتیح',
                'kmr' => 'عایشە فاتیح',
                'ar' => 'عائشة فاتح',
                'en' => 'Aesha Fatih',
            ],
            'aesha' => [
                'ku' => 'عائشە',
                'kmr' => 'عایشە',
                'ar' => 'عائشة',
                'en' => 'Aesha',
            ],
        ];

        $lowerName = strtolower(trim($rawName ?: $rawNameEn));
        if (isset($nameMap[$lowerName])) {
            $nameKu = $rawNameKu ?: $nameMap[$lowerName]['ku'];
            $nameKmr = $rawNameKmr ?: $nameMap[$lowerName]['kmr'];
            $nameAr = $rawNameAr ?: $nameMap[$lowerName]['ar'];
            $nameEn = $nameMap[$lowerName]['en'];
        } else {
            $nameKu = $rawNameKu ?: $rawName;
            $nameKmr = $rawNameKmr ?: $nameKu;
            $nameAr = $rawNameAr ?: $rawName;
            $nameEn = $rawNameEn ?: $rawName;
        }

        // Specialty translation mapping
        $rawSpec = trim((string) ($nurse->specialty ?? ''));
        $rawSpecEn = trim((string) ($nurse->specialty_en ?? ''));
        $rawSpecAr = trim((string) ($nurse->specialty_ar ?? ''));
        $rawSpecKu = trim((string) ($nurse->specialty_ku ?? ($nurse->specialty_ckb ?? '')));
        $rawSpecKmr = trim((string) ($nurse->specialty_kmr ?? ''));

        $specLower = mb_strtolower(trim($rawSpec . ' ' . $rawSpecEn), 'UTF-8');
        if (str_contains($specLower, 'general care') || str_contains($specLower, 'general') || str_contains($specLower, 'چاودێری گشتی') || str_contains($specLower, 'رعاية عامة')) {
            $specKu = $rawSpecKu !== '' ? $rawSpecKu : 'چاودێری گشتی';
            $specKmr = $rawSpecKmr !== '' ? $rawSpecKmr : 'چاڤدێریا گشتی';
            $specAr = $rawSpecAr !== '' ? $rawSpecAr : 'رعاية عامة';
            $specEn = $rawSpecEn !== '' ? $rawSpecEn : 'General Care';
        } elseif (str_contains($specLower, 'sampling') || str_contains($specLower, 'نموونە') || str_contains($specLower, 'سحب')) {
            $specKu = $rawSpecKu !== '' ? $rawSpecKu : 'پسپۆڕی وەرگرتنی نموونە';
            $specKmr = $rawSpecKmr !== '' ? $rawSpecKmr : 'پسپۆڕێ وەرگرتنا نموونان';
            $specAr = $rawSpecAr !== '' ? $rawSpecAr : 'أخصائي سحب عينات';
            $specEn = $rawSpecEn !== '' ? $rawSpecEn : 'Sampling Specialist';
        } elseif (str_contains($specLower, 'wound') || str_contains($specLower, 'dressing') || str_contains($specLower, 'برین') || str_contains($specLower, 'جروح')) {
            $specKu = $rawSpecKu !== '' ? $rawSpecKu : 'چارەسەری برین';
            $specKmr = $rawSpecKmr !== '' ? $rawSpecKmr : 'چارەسەریا برینان';
            $specAr = $rawSpecAr !== '' ? $rawSpecAr : 'عناية بالجروح';
            $specEn = $rawSpecEn !== '' ? $rawSpecEn : 'Wound Care';
        } elseif (str_contains($specLower, 'emergency') || str_contains($specLower, 'فریاکەوتن') || str_contains($specLower, 'طوارئ')) {
            $specKu = $rawSpecKu !== '' ? $rawSpecKu : 'فریاکەوتنی خێرا';
            $specKmr = $rawSpecKmr !== '' ? $rawSpecKmr : 'هەوارچوونا لەزگین';
            $specAr = $rawSpecAr !== '' ? $rawSpecAr : 'طوارئ وإسعافات';
            $specEn = $rawSpecEn !== '' ? $rawSpecEn : 'Emergency Care';
        } elseif (str_contains($specLower, 'elderly') || str_contains($specLower, 'بەساڵاچوو') || str_contains($specLower, 'مسنين')) {
            $specKu = $rawSpecKu !== '' ? $rawSpecKu : 'چاودێری بەساڵاچووان';
            $specKmr = $rawSpecKmr !== '' ? $rawSpecKmr : 'چاڤدێریا ب تەمەن داچوویان';
            $specAr = $rawSpecAr !== '' ? $rawSpecAr : 'رعاية كبار السن';
            $specEn = $rawSpecEn !== '' ? $rawSpecEn : 'Elderly Care';
        } elseif (str_contains($specLower, 'pediatric') || str_contains($specLower, 'child') || str_contains($specLower, 'منداڵ') || str_contains($specLower, 'أطفال')) {
            $specKu = $rawSpecKu !== '' ? $rawSpecKu : 'چاودێری منداڵان';
            $specKmr = $rawSpecKmr !== '' ? $rawSpecKmr : 'چاڤدێریا زارۆکان';
            $specAr = $rawSpecAr !== '' ? $rawSpecAr : 'رعاية أطفال';
            $specEn = $rawSpecEn !== '' ? $rawSpecEn : 'Pediatric Care';
        } elseif (str_contains($specLower, 'injection') || str_contains($specLower, 'cannula') || str_contains($specLower, 'دەرزی') || str_contains($specLower, 'حقن')) {
            $specKu = $rawSpecKu !== '' ? $rawSpecKu : 'لێدانی دەرزی و کانیۆلا';
            $specKmr = $rawSpecKmr !== '' ? $rawSpecKmr : 'لێدانا دەرزیێ و کانیۆلا';
            $specAr = $rawSpecAr !== '' ? $rawSpecAr : 'حقن وتركيب كانيولا';
            $specEn = $rawSpecEn !== '' ? $rawSpecEn : 'Injections & Cannula';
        } else {
            $specKu = $rawSpecKu !== '' ? $rawSpecKu : $rawSpec;
            $specKmr = $rawSpecKmr !== '' ? $rawSpecKmr : $specKu;
            $specAr = $rawSpecAr !== '' ? $rawSpecAr : $rawSpec;
            $specEn = $rawSpecEn !== '' ? $rawSpecEn : $rawSpec;
        }

        // Bio translation
        $rawBio = $nurse->bio ?? '';
        $rawBioEn = $nurse->bio_en ?? $rawBio;
        $rawBioAr = $nurse->bio_ar ?? '';
        $rawBioKu = $nurse->bio_ku ?? '';
        $rawBioKmr = $nurse->bio_kmr ?? '';

        if (empty($rawBioKu) && (empty($rawBio) || preg_match('/^[a-zA-Z\s,.-]+$/', $rawBio))) {
            $bioKu = 'پەرستاری پسپۆڕ لە بواری پێشکەشکردنی چاودێری تەندروستی، لێدانی دەرزی، کانیۆلا، و چاودێریکردنی وردی نەخۆش بە ئەزموونێکی بەرز.';
            $bioKmr = $rawBioKmr ?: 'پەرستارێ پسپۆڕ د پێشکێشکرنا چاڤدێریا تەندروستی، لێدانا دەرزی، کانیۆلا و چاڤدێریا هوور یا نەخۆشان دا ب ئەزموونەکا بلند.';
            $bioAr = $rawBioAr ?: 'ممرض متخصص في تقديم الرعاية الصحية وإعطاء المحاليل والعناية بالمرضى بأعلى معايير الجودة.';
            $bioEn = $rawBioEn ?: 'Specialized registered nurse providing high quality healthcare, IV infusions, injections, and patient monitoring.';
        } else {
            $bioKu = $rawBioKu ?: $rawBio;
            $bioKmr = $rawBioKmr ?: $bioKu;
            $bioAr = $rawBioAr ?: $rawBio;
            $bioEn = $rawBioEn ?: $rawBio;
        }

        // City translation
        $city = $nurse->city ?: 'Erbil';
        $cityMap = self::cityTranslationsMap();
        $cityEntry = self::findCityEntry($city, $cityMap);
        $cityKu = $cityEntry['ku'] ?? $city;
        $cityKmr = $cityEntry['kmr'] ?? $cityKu;
        $cityAr = $cityEntry['ar'] ?? $city;
        $cityEn = $cityEntry['en'] ?? $city;

        $normalizedServiceType = self::normalizeServiceType($nurse->service_type);
        $serviceTypeLabels = self::serviceTypeTranslations($normalizedServiceType);

        // Custom services translation
        $customServices = $nurse->custom_services ?? [];
        if (is_array($customServices)) {
            $customServices = array_map(
                fn ($cs) => is_array($cs) ? self::formatCustomServiceEntry($cs, $nurse, $lang) : $cs,
                $customServices
            );
        }

        $selectedName = match ($lang) {
            'ar' => $nameAr,
            'en' => $nameEn,
            'kmr' => $nameKmr,
            default => $nameKu,
        };
        $selectedSpecialty = match ($lang) {
            'ar' => $specAr,
            'en' => $specEn,
            'kmr' => $specKmr,
            default => $specKu,
        };
        $selectedBio = match ($lang) {
            'ar' => $bioAr,
            'en' => $bioEn,
            'kmr' => $bioKmr,
            default => $bioKu,
        };
        $selectedCity = match ($lang) {
            'ar' => $cityAr,
            'en' => $cityEn,
            'kmr' => $cityKmr,
            default => $cityKu,
        };
        $selectedServiceTypeLabel = match ($lang) {
            'ar' => $serviceTypeLabels['ar'],
            'en' => $serviceTypeLabels['en'],
            'kmr' => $serviceTypeLabels['kmr'],
            default => $serviceTypeLabels['ku'],
        };

        $image = $nurse->image_path
            ? (str_starts_with($nurse->image_path, 'http') ? $nurse->image_path : asset('storage/' . $nurse->image_path))
            : ($nurse->user && $nurse->user->profile_image
                ? asset('storage/' . $nurse->user->profile_image)
                : null);

        $addressKu = trim((string) ($nurse->address ?: ($cityKu . ' - کوردستان')));
        $addressKmr = trim((string) ($nurse->address_kmr ?: ($nurse->address ?: ($cityKmr . ' - کوردستان'))));
        $addressAr = trim((string) ($nurse->address_ar ?: ($cityAr . ' - كردستان')));
        $addressEn = trim((string) ($nurse->address_en ?: ($cityEn . ', Kurdistan')));
        $selectedAddress = match ($lang) {
            'ar' => $addressAr,
            'en' => $addressEn,
            'kmr' => $addressKmr,
            default => $addressKu,
        };

        return [
            'id' => $nurse->id,
            'nurse_id' => $nurse->id,
            'user_id' => $nurse->user_id,
            'name' => $selectedName ?: $nameKu,
            'name_ku' => $nameKu,
            'name_ckb' => $nameKu,
            'name_kmr' => $nameKmr,
            'name_ar' => $nameAr,
            'name_en' => $nameEn,
            'specialty' => $selectedSpecialty ?: $specKu,
            'specialty_ku' => $specKu,
            'specialty_ckb' => $specKu,
            'specialty_kmr' => $specKmr,
            'specialty_ar' => $specAr,
            'specialty_en' => $specEn,
            'bio' => $selectedBio ?: $bioKu,
            'bio_ku' => $bioKu,
            'bio_kmr' => $bioKmr,
            'bio_ar' => $bioAr,
            'bio_en' => $bioEn,
            'phone' => $nurse->phone ?? '',
            'city' => $selectedCity ?: $cityKu,
            'city_ku' => $cityKu,
            'city_kmr' => $cityKmr,
            'city_ar' => $cityAr,
            'city_en' => $cityEn,
            'address' => $selectedAddress,
            'address_en' => $addressEn,
            'address_ar' => $addressAr,
            'address_ku' => $addressKu,
            'address_ckb' => $addressKu,
            'address_kmr' => $addressKmr,
            'latitude' => $nurse->latitude,
            'longitude' => $nurse->longitude,
            'service_type' => $normalizedServiceType,
            'service_type_label' => $selectedServiceTypeLabel,
            'service_type_ku' => $serviceTypeLabels['ku'],
            'service_type_ckb' => $serviceTypeLabels['ku'],
            'service_type_kmr' => $serviceTypeLabels['kmr'],
            'service_type_ar' => $serviceTypeLabels['ar'],
            'service_type_en' => $serviceTypeLabels['en'],
            'image' => $image,
            'is_available' => $nurse->is_available ?? true,
            'fee' => $nurse->fee,
            'rating' => (float) ($nurse->rating ?? 0),
            'total_reviews' => (int) ($nurse->total_reviews ?? 0),
            'experience_years' => $nurse->experience_years ?? 0,
            'offered_services' => $nurse->offered_services ?? [],
            'custom_services' => $customServices,
            'completed_appointments' => $nurse->nurseAppointments()
                ->where('status', 'completed')->count(),
        ];
    }

    private static function normalizeServiceType(?string $raw): string
    {
        $val = strtolower(trim((string) $raw));
        if ($val === '' || $val === 'home' || $val === 'home_nursing' || str_contains($val, 'home') || str_contains($val, 'ماڵ') || str_contains($val, 'مال') || str_contains($val, 'منزل')) {
            return 'home_nursing';
        }
        if ($val === 'clinic' || str_contains($val, 'clinic') || str_contains($val, 'کلینیک') || str_contains($val, 'سەنتەر') || str_contains($val, 'عياد')) {
            return 'clinic';
        }
        if ($val === 'hospital' || str_contains($val, 'hospital') || str_contains($val, 'نەخۆشخانە') || str_contains($val, 'خەستەخانە') || str_contains($val, 'مستشف')) {
            return 'hospital';
        }

        return 'home_nursing';
    }

    private static function serviceTypeTranslations(string $type): array
    {
        return match ($type) {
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
            default => [
                'ku' => 'پەرستاری ماڵەوە',
                'kmr' => 'پەرستاریا مالێ',
                'ar' => 'تمريض منزلي',
                'en' => 'Home Nursing',
            ],
        };
    }

    private static function cityTranslationsMap(): array
    {
        return [
            'Erbil'        => ['ku' => 'هەولێر',  'kmr' => 'هەولێر',  'en' => 'Erbil',        'ar' => 'أربيل'],
            'Sulaymaniyah' => ['ku' => 'سلێمانی', 'kmr' => 'سلێمانی', 'en' => 'Sulaymaniyah', 'ar' => 'السليمانية'],
            'Duhok'        => ['ku' => 'دهۆک',    'kmr' => 'دهۆک',    'en' => 'Duhok',        'ar' => 'دهوك'],
            'Kirkuk'       => ['ku' => 'کەرکووک', 'kmr' => 'کەرکووک', 'en' => 'Kirkuk',       'ar' => 'كركوك'],
            'Halabja'      => ['ku' => 'هەڵەبجە', 'kmr' => 'هەڵەبجە', 'en' => 'Halabja',      'ar' => 'حلبجة'],
            'Zakho'        => ['ku' => 'زاخۆ',    'kmr' => 'زاخۆ',    'en' => 'Zakho',        'ar' => 'زاخو'],
            'Soran'        => ['ku' => 'سۆران',   'kmr' => 'سۆران',   'en' => 'Soran',        'ar' => 'سوران'],
            'Koya'         => ['ku' => 'کۆیە',    'kmr' => 'کۆیە',    'en' => 'Koya',         'ar' => 'كويسنجق'],
            'Ranya'        => ['ku' => 'ڕانیە',   'kmr' => 'ڕانیە',   'en' => 'Ranya',        'ar' => 'رانية'],
            'Garmian'      => ['ku' => 'گەرمیان', 'kmr' => 'گەرمیان', 'en' => 'Garmian',      'ar' => 'كرميان'],
            'Shaqlawa'     => ['ku' => 'شەقڵاوە', 'kmr' => 'شەقڵاوە', 'en' => 'Shaqlawa',     'ar' => 'شقلاوة'],
            'Akre'         => ['ku' => 'ئاکرێ',   'kmr' => 'ئاکرێ',   'en' => 'Akre',         'ar' => 'عقرة'],
        ];
    }

    private static function findCityEntry(string $city, array $cityMap): ?array
    {
        if (isset($cityMap[$city])) {
            return $cityMap[$city];
        }
        $lower = mb_strtolower(trim($city));
        foreach ($cityMap as $entry) {
            foreach ($entry as $variant) {
                if (mb_strtolower($variant) === $lower) {
                    return $entry;
                }
            }
        }

        return null;
    }

    private static function formatCustomServiceEntry(array $cs, ?Nurse $nurse, string $lang): array
    {
        $n = $cs['name'] ?? '';
        $nLower = strtolower(trim($n));
        $nKu = $cs['name_ku'] ?? ($cs['name_ckb'] ?? '');
        $nKmr = $cs['name_kmr'] ?? '';
        $nAr = $cs['name_ar'] ?? '';
        $nEn = $cs['name_en'] ?? $n;

        if (str_contains($nLower, 'cannula')) {
            $nKu = $nKu ?: 'دانانی کانیۆلا و دەرزی دەمار';
            $nKmr = $nKmr ?: 'دانانا کانیۆلا و دەرزییا دەمارێ';
            $nAr = $nAr ?: 'تركيب كانيولا وريدية';
            $nEn = 'IV Cannula Insertion';
        } elseif (str_contains($nLower, 'injection')) {
            $nKu = $nKu ?: 'لێدانی دەرزی (ماسولکە یان دەمار)';
            $nKmr = $nKmr ?: 'لێدانا دەرزیێ (ماسۆلکە یان دەمار)';
            $nAr = $nAr ?: 'حقن (عضلي / وريدي)';
            $nEn = 'Injections (IM / IV)';
        } elseif (str_contains($nLower, 'serum') || str_contains($nLower, 'fluid')) {
            $nKu = $nKu ?: 'بەستنی موغەزی (سیرۆم)';
            $nKmr = $nKmr ?: 'بەستنا موغەزی (سیرۆم)';
            $nAr = $nAr ?: 'إعطاء مغذي ومحاليل وريدية';
            $nEn = 'IV Fluid Infusion';
        } elseif (str_contains($nLower, 'dressing') || str_contains($nLower, 'wound')) {
            $nKu = $nKu ?: 'پاککردنەوە و پانسمانی برین';
            $nKmr = $nKmr ?: 'پاقژکرن و پانسمانا برینێ';
            $nAr = $nAr ?: 'تضميد وتعقيم الجروح';
            $nEn = 'Wound Dressing & Care';
        } elseif (str_contains($nLower, 'vitals') || str_contains($nLower, 'pressure')) {
            $nKu = $nKu ?: 'پێوانی پەستان، شەکرە و ئۆکسجین';
            $nKmr = $nKmr ?: 'پیڤانا فشارێ، شەکرێ و ئۆکسجینێ';
            $nAr = $nAr ?: 'قياس الضغط والسكر والعلامات الحيوية';
            $nEn = 'Vital Signs Check';
        }

        $cs['name_ku'] = $nKu ?: $n;
        $cs['name_ckb'] = $nKu ?: $n;
        $cs['name_kmr'] = $nKmr ?: ($nKu ?: $n);
        $cs['name_ar'] = $nAr ?: $n;
        $cs['name_en'] = $nEn ?: $n;
        $cs['name'] = NurseServiceCatalog::pickByLang($cs, 'name', $lang);

        $placeFields = NurseServiceCatalog::resolvePlaceTranslations(
            $cs['place'] ?? ($cs['location'] ?? ($cs['provider_label'] ?? null)),
            $cs['place_kmr'] ?? null,
            $cs['place_ar'] ?? null,
            $cs['place_en'] ?? null,
            $nurse
        );
        $cs['place_ku'] = $placeFields['place_ku'];
        $cs['place_ckb'] = $placeFields['place_ckb'];
        $cs['place_kmr'] = $placeFields['place_kmr'];
        $cs['place_ar'] = $placeFields['place_ar'];
        $cs['place_en'] = $placeFields['place_en'];
        $cs['place'] = NurseServiceCatalog::pickByLang($placeFields, 'place', $lang);

        return $cs;
    }

    /**
     * Get the list of available nursing services synced from approved nurse
     * dashboards plus baseline catalog entries.
     */
    public function getServices(Request $request)
    {
        $lang = self::detectLang($request);
        $services = [];
        $seenNames = [];

        $approvedNurses = Nurse::where('is_approved', true)
            ->with(['user:id,name,name_kmr,name_ar,name_en'])
            ->get();

        foreach ($approvedNurses as $nurse) {
            $customList = $nurse->custom_services ?? [];
            if (!is_array($customList)) {
                continue;
            }
            foreach ($customList as $idx => $rawCs) {
                if (!is_array($rawCs) || trim((string) ($rawCs['name'] ?? '')) === '') {
                    continue;
                }
                $formatted = self::formatCustomServiceEntry($rawCs, $nurse, $lang);
                $dedupeKey = trim(mb_strtolower($formatted['name_ku'] ?? $formatted['name']));
                if ($dedupeKey === '' || isset($seenNames[$dedupeKey])) {
                    continue;
                }
                $seenNames[$dedupeKey] = true;

                $catLower = mb_strtolower((string) ($rawCs['category'] ?? '') . ' ' . ($formatted['name_en'] ?? ''));
                $icon = 'health';
                if (str_contains($catLower, 'cannula') || str_contains($catLower, 'کانیۆلا') || str_contains($catLower, 'catheter')) {
                    $icon = 'activity';
                } elseif (str_contains($catLower, 'serum') || str_contains($catLower, 'سیرۆم') || str_contains($catLower, 'fluid')) {
                    $icon = 'drop';
                } elseif (str_contains($catLower, 'dressing') || str_contains($catLower, 'برین') || str_contains($catLower, 'wound')) {
                    $icon = 'shield_tick';
                } elseif (str_contains($catLower, 'pressure') || str_contains($catLower, 'vital') || str_contains($catLower, 'پەستان')) {
                    $icon = 'heart';
                }

                $services[] = [
                    'id' => "nurse_{$nurse->id}_svc_{$idx}",
                    'name' => $formatted['name'],
                    'name_ku' => $formatted['name_ku'],
                    'name_ckb' => $formatted['name_ckb'],
                    'name_kmr' => $formatted['name_kmr'],
                    'name_ar' => $formatted['name_ar'],
                    'name_en' => $formatted['name_en'],
                    'category' => $rawCs['category'] ?? '',
                    'place' => $formatted['place'],
                    'place_ku' => $formatted['place_ku'],
                    'place_ckb' => $formatted['place_ckb'],
                    'place_kmr' => $formatted['place_kmr'],
                    'place_ar' => $formatted['place_ar'],
                    'place_en' => $formatted['place_en'],
                    'description' => $formatted['place'],
                    'description_ku' => $formatted['place_ku'],
                    'description_ckb' => $formatted['place_ckb'],
                    'description_kmr' => $formatted['place_kmr'],
                    'description_ar' => $formatted['place_ar'],
                    'description_en' => $formatted['place_en'],
                    'icon' => $icon,
                    'price' => (float) ($rawCs['price'] ?? 0),
                    'nurse_id' => $nurse->id,
                    'nurse_name' => ApiLocale::pickField($nurse->user, 'name', $lang),
                    'nurse_name_ku' => $nurse->user?->name ?? '',
                    'nurse_name_kmr' => $nurse->user?->name_kmr ?: ($nurse->user?->name ?? ''),
                    'nurse_name_ar' => $nurse->user?->name_ar ?: ($nurse->user?->name ?? ''),
                    'nurse_name_en' => $nurse->user?->name_en ?: ($nurse->user?->name ?? ''),
                    'service_type' => self::normalizeServiceType($nurse->service_type),
                ];
            }
        }

        foreach (NurseServiceCatalog::baselineServices() as $s) {
            $dedupeKey = trim(mb_strtolower($s['name_ku'] ?? $s['name']));
            if (isset($seenNames[$dedupeKey])) {
                continue;
            }
            $seenNames[$dedupeKey] = true;
            $s['name'] = NurseServiceCatalog::pickByLang($s, 'name', $lang);
            $s['place'] = NurseServiceCatalog::pickByLang($s, 'place', $lang);
            $s['description'] = ApiLocale::pickField($s, 'description', $lang, $s['description'] ?? '');
            $services[] = $s;
        }

        return response()->json([
            'success' => true,
            'services' => $services,
            'data' => $services,
            'total' => count($services),
        ]);
    }

    /**
     * Get the list of nursing care packages.
     */
    public function packages(Request $request)
    {
        $lang = self::detectLang($request);
        $rawPackages = [
            [
                'id' => 'pkg_post_op',
                'title' => 'پاکێجی چاودێری پاش نەشتەرگەری',
                'title_ckb' => 'پاکێجی چاودێری پاش نەشتەرگەری',
                'title_kmr' => 'پاکێجا چاڤدێریا پشتی نەشتەرگەریێ',
                'title_en' => 'Post-Operative Recovery Package',
                'title_ar' => 'باقة الرعاية ما بعد الجراحة',
                'desc' => 'چاودێری برین، لێدانی دەرمانی ئازارشکێن و دژەهەوکردن، پێوانی نیشانە سەرەکییەکان (٥ سەردان)',
                'desc_ckb' => 'چاودێری برین، لێدانی دەرمانی ئازارشکێن و دژەهەوکردن، پێوانی نیشانە سەرەکییەکان (٥ سەردان)',
                'desc_kmr' => 'پاقژکرنا برینێ، دەرمانێن ئازارشکێن و دژەهەودانێ، پیڤانا نیشانێن سەرەکی (٥ سەرەدان)',
                'desc_en' => 'Wound dressing, IV meds, pain management and vitals check (5 visits)',
                'desc_ar' => 'غيار الجروح، أدوية مسكنة، ومتابعة العلامات الحيوية (٥ زيارات)',
                'visits' => '٥ سەردانی ماڵەوە',
                'visits_ckb' => '٥ سەردانی ماڵەوە',
                'visits_kmr' => '٥ سەرەدانێن مالێ',
                'visits_en' => '5 Home Visits',
                'visits_ar' => '٥ زيارات منزلية',
                'original_price' => 125000.0,
                'discount_price' => 89000.0,
                'discount_percent' => '28%',
                'services_count' => 5,
            ],
            [
                'id' => 'pkg_elderly',
                'title' => 'پاکێجی چاودێری بەساڵاچووان',
                'title_ckb' => 'پاکێجی چاودێری بەساڵاچووان',
                'title_kmr' => 'پاکێجا چاڤدێریا ب تەمەن داچوویان',
                'title_en' => 'Elderly Routine Home Care',
                'title_ar' => 'باقة رعاية كبار السن المنزلية',
                'desc' => 'پێوانی ڕۆژانەی پەستان و شەکرە، دانان و بەڕێوەبردنی دەرمان، چاودێری تەندروستی (٧ ڕۆژ)',
                'desc_ckb' => 'پێوانی ڕۆژانەی پەستان و شەکرە، دانان و بەڕێوەبردنی دەرمان، چاودێری تەندروستی (٧ ڕۆژ)',
                'desc_kmr' => 'پیڤانا ڕۆژانە یا فشار و شەکرێ، رێکخستنا دەرمانان و چاڤدێریا تەندروستی (٧ ڕۆژ)',
                'desc_en' => 'Daily vitals monitoring, medication schedule, and general home hygiene (7 days)',
                'desc_ar' => 'متابعة السكر والضغط يومياً وتنظيم الأدوية والرعاية (٧ أيام)',
                'visits' => '٧ سەردانی هەفتانە',
                'visits_ckb' => '٧ سەردانی هەفتانە',
                'visits_kmr' => '٧ سەرەدانێن حەفتیانە',
                'visits_en' => '7 Weekly Visits',
                'visits_ar' => '٧ زيارات أسبوعية',
                'original_price' => 175000.0,
                'discount_price' => 119000.0,
                'discount_percent' => '32%',
                'services_count' => 7,
            ],
            [
                'id' => 'pkg_shift_12h',
                'title' => 'پاکێجی مانەوەی پەرستار (١٢ کاتژمێری)',
                'title_ckb' => 'پاکێجی مانەوەی پەرستار (١٢ کاتژمێری)',
                'title_kmr' => 'پاکێجا مانا پەرستاری (١٢ دەمژمێری)',
                'title_en' => '12-Hour Intensive Home Nursing Shift',
                'title_ar' => 'باقة شفت تمريض منزلي (١٢ ساعة)',
                'desc' => 'مانەوەی تەواوی پەرستاری پسپۆڕ بۆ ماوەی ١٢ کاتژمێر بۆ چاودێری وردی نەخۆشی تایبەت',
                'desc_ckb' => 'مانەوەی تەواوی پەرستاری پسپۆڕ بۆ ماوەی ١٢ کاتژمێر بۆ چاودێری وردی نەخۆشی تایبەت',
                'desc_kmr' => 'مانا تەمام یا پەرستارێ پسپۆڕ بۆ ماوێ ١٢ دەمژمێران بۆ چاڤدێریا هوور یا نەخۆشی',
                'desc_en' => 'Full shift 12 hours dedicated certified nursing care at home',
                'desc_ar' => 'ممرض متخصص متواجد ١٢ ساعة متواصلة لرعاية الحالات الحرجة',
                'visits' => 'شەفتی ١٢ کاتژمێری',
                'visits_ckb' => 'شەفتی ١٢ کاتژمێری',
                'visits_kmr' => 'شەفتێ ١٢ دەمژمێری',
                'visits_en' => '12-Hour Shift',
                'visits_ar' => 'شفت ١٢ ساعة',
                'original_price' => 90000.0,
                'discount_price' => 65000.0,
                'discount_percent' => '27%',
                'services_count' => 12,
            ],
        ];

        $packages = array_map(static function (array $pkg) use ($lang): array {
            $pkg['title'] = ApiLocale::pickField($pkg, 'title', $lang, $pkg['title']);
            $pkg['desc'] = ApiLocale::pickField($pkg, 'desc', $lang, $pkg['desc']);
            $pkg['description'] = $pkg['desc'];
            $pkg['description_ckb'] = $pkg['desc_ckb'];
            $pkg['description_kmr'] = $pkg['desc_kmr'];
            $pkg['description_ar'] = $pkg['desc_ar'];
            $pkg['description_en'] = $pkg['desc_en'];
            $pkg['visits'] = ApiLocale::pickField($pkg, 'visits', $lang, $pkg['visits']);
            return $pkg;
        }, $rawPackages);

        return response()->json([
            'success' => true,
            'data' => $packages,
            'packages' => $packages,
            'total' => count($packages),
        ]);
    }

    /**
     * Book a nursing service.
     */
    public function book(Request $request)
    {
        $request->validate([
            'nurse_id' => 'nullable|exists:nurses,id',
            'services' => 'required|array',
            'address' => 'required|string',
            'phone' => 'required|string',
            'latitude' => 'nullable|numeric',
            'longitude' => 'nullable|numeric',
            'appointment_date' => 'required|date',
            'notes' => 'nullable|string',
        ]);

        $nurseId = $request->nurse_id;
        $fee = 0;

        if ($nurseId) {
            $nurse = Nurse::find($nurseId);
            // In a real app, fee calculation might be more complex. For now, use the nurse's base fee.
            $fee = $nurse->fee ?? $this->calculateTotalFee($request->services);
        } else {
            $fee = $this->calculateTotalFee($request->services);
        }

        $appointment = NurseAppointment::create([
            'patient_id' => Auth::id(),
            'nurse_id' => $nurseId,
            'services' => $request->services, // ['injection', 'cannula']
            'address' => $request->address,
            'phone' => $request->phone,
            'latitude' => $request->latitude,
            'longitude' => $request->longitude,
            'appointment_date' => $request->appointment_date,
            'notes' => $request->notes,
            'status' => 'pending',
            'type' => 'home_visit', // Usually home visit from the app
            'fee' => $fee,
        ]);

        return response()->json([
            'success' => true,
            'message' => ApiLocale::pick([
                'ckb' => 'داواکارییەکەت بە سەرکەوتوویی نێردرا',
                'kmr' => 'داخازا تە ب سەرکەفتی هاتە فرێکرن',
                'ar'  => 'تم إرسال طلبك بنجاح',
                'en'  => 'Your request has been submitted successfully',
            ], ApiLocale::current($request)),
            'appointment' => $appointment,
        ]);
    }

    /**
     * List the authenticated patient's recent nursing orders/prescriptions and staff replies.
     */
    public function prescriptionReplies(Request $request)
    {
        $lang = ApiLocale::current($request);
        $userId = Auth::id();

        $orders = \App\Models\Order::where('patient_id', $userId)
            ->forNursing()
            ->with(['assignedNurse:id,name,name_en,name_ar,name_kmr,profile_image', 'staffReplyAuthor:id,name,name_en,name_ar,name_kmr,profile_image', 'items'])
            ->orderByRaw('CASE WHEN staff_reply IS NOT NULL AND staff_reply != "" THEN 0 ELSE 1 END')
            ->orderByDesc('staff_reply_at')
            ->orderByDesc('created_at')
            ->limit(25)
            ->get();

        $statusLabelsMap = static fn (string $st): array => match (strtolower(trim($st))) {
            'pending' => [
                'ckb' => 'چاوەڕوانی وەڵامی ستافە',
                'kmr' => 'چاڤەڕێی بەرسڤا ستافییە',
                'ar'  => 'بانتظار رد الطاقم',
                'en'  => 'Awaiting Staff Reply',
            ],
            'processing', 'in_progress', 'accepted', 'approved', 'confirmed' => [
                'ckb' => 'لە قۆناغی جێبەجێکردندایە',
                'kmr' => 'د بجهئینانێ دایە',
                'ar'  => 'قيد التنفيذ',
                'en'  => 'In Progress',
            ],
            'on_the_way' => [
                'ckb' => 'پەرستار لە ڕێگادایە',
                'kmr' => 'پەرستار د ڕێکێ دایە',
                'ar'  => 'الممرض في الطريق',
                'en'  => 'Nurse On The Way',
            ],
            'completed', 'delivered', 'done' => [
                'ckb' => 'تەواوکراوە',
                'kmr' => 'تمامکری',
                'ar'  => 'مكتمل',
                'en'  => 'Completed',
            ],
            'cancelled', 'rejected' => [
                'ckb' => 'هەڵوەشێنراوەتەوە',
                'kmr' => 'هاتیە هەلوەشاندن',
                'ar'  => 'ملغي',
                'en'  => 'Cancelled',
            ],
            default => [
                'ckb' => 'چاوەڕوانی',
                'kmr' => 'چاڤەڕێ',
                'ar'  => 'قيد الانتظار',
                'en'  => 'Pending',
            ],
        };

        $replies = $orders->map(function (\App\Models\Order $order) use ($lang, $statusLabelsMap) {
            $author = $order->staffReplyAuthor ?? $order->assignedNurse;
            $fallbackNurse = ApiLocale::pick([
                'ckb' => 'ستافی دکتۆر ڕووم',
                'kmr' => 'ستافێ دکتۆر رووم',
                'ar'  => 'طاقم دكتور روم',
                'en'  => 'Dr. Room Staff',
            ], $lang);

            $nameCkb = $author?->name ?: ($author?->name_en ?: 'ستافی دکتۆر ڕووم');
            $nameKmr = $author?->name_kmr ?: ($author?->name ?: 'ستافێ دکتۆر رووم');
            $nameAr = $author?->name_ar ?: ($author?->name_en ?: 'طاقم دكتور روم');
            $nameEn = $author?->name_en ?: ($author?->name ?: 'Dr. Room Staff');
            $chosenNurse = match ($lang) {
                'en' => $nameEn,
                'ar' => $nameAr,
                'kmr' => $nameKmr,
                default => $nameCkb,
            } ?: $fallbackNurse;

            $statusMap = $statusLabelsMap((string) ($order->status ?? 'pending'));
            $createdLocal = $order->created_at?->timezone('Asia/Baghdad');
            $replyLocal = $order->staff_reply_at?->timezone('Asia/Baghdad');
            $patientDetails = is_array($order->patient_details)
                ? $order->patient_details
                : (json_decode((string) $order->patient_details, true) ?: []);

            return [
                'order_id' => $order->id,
                'order_number' => '#' . $order->id,
                'status' => $order->status,
                'status_label' => $statusMap[$lang] ?? $statusMap['ckb'],
                'status_labels' => $statusMap,
                'staff_reply' => filled($order->staff_reply) ? (string) $order->staff_reply : null,
                'has_reply' => filled($order->staff_reply),
                'staff_reply_at' => $order->staff_reply_at?->toIso8601String(),
                'staff_reply_at_display' => $replyLocal?->format('Y-m-d h:i A'),
                'created_at' => $order->created_at?->toIso8601String(),
                'created_at_display' => $createdLocal?->format('Y-m-d h:i A'),
                'nurse_name' => $chosenNurse,
                'nurse_name_ckb' => $nameCkb,
                'nurse_name_kmr' => $nameKmr,
                'nurse_name_ar' => $nameAr,
                'nurse_name_en' => $nameEn,
                'nurse_avatar' => \App\Models\Order::resolveStorageUrl($author?->profile_image),
                'prescription_url' => $order->extractPrescriptionUrl(),
                'patient_notes' => filled($patientDetails['notes'] ?? null) ? (string) $patientDetails['notes'] : null,
                'items_summary' => collect($order->items ?? [])->pluck('item_name')->filter()->implode(' • '),
            ];
        })->values();

        return response()->json([
            'success' => true,
            'data' => $replies,
            'replies' => $replies,
            'total_replied' => $replies->where('has_reply', true)->count(),
        ]);
    }

    private function calculateTotalFee(array $serviceIds)
    {
        $prices = [
            'injection' => 15000,
            'cannula' => 20000,
            'dressing' => 25000,
            'checkup' => 10000,
        ];

        $total = 0;
        foreach ($serviceIds as $id) {
            if (isset($prices[$id])) {
                $total += $prices[$id];
            }
        }
        return $total;
    }
}
