<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Nurse;
use App\Models\NurseAppointment;
use App\Services\NurseServiceCatalog;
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
            $query->where('specialty', 'like', '%' . $request->specialty . '%');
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
        $nurse = Nurse::where('is_approved', true)
            ->with(['user:id,name,name_en,name_ar,name_kmr,email,profile_image'])
            ->findOrFail($id);

        return response()->json([
            'success' => true,
            'nurse' => $this->formatNurse($nurse, $request),
        ]);
    }

    private static function detectLang(?Request $request): string
    {
        if (!$request) {
            return 'ckb';
        }
        $hdr = strtolower($request->query('lang') ?: $request->header('Accept-Language', 'ckb'));
        if (str_contains($hdr, 'kmr')) {
            return 'kmr';
        }
        if (str_contains($hdr, 'ar')) {
            return 'ar';
        }
        if (str_contains($hdr, 'en')) {
            return 'en';
        }
        return 'ckb';
    }

    /**
     * Format and localize a nurse record.
     */
    public function formatNurse($nurse, $request = null)
    {
        $lang = self::detectLang($request);

        $rawName = $nurse->user->name ?? '';
        $rawNameEn = $nurse->user->name_en ?? $rawName;
        $rawNameAr = $nurse->user->name_ar ?? '';
        $rawNameKu = $nurse->user->name_kmr ?? ($nurse->user->name_ku ?? '');
        $rawNameKmr = $nurse->user->name_kmr ?? '';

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
            $nameKmr = $rawNameKmr ?: ($nameMap[$lowerName]['kmr'] ?? $nameKu);
            $nameAr = $rawNameAr ?: $nameMap[$lowerName]['ar'];
            $nameEn = $nameMap[$lowerName]['en'];
        } else {
            $nameKu = $rawNameKu ?: $rawName;
            $nameKmr = $rawNameKmr ?: $nameKu;
            $nameAr = $rawNameAr ?: $rawName;
            $nameEn = $rawNameEn ?: $rawName;
        }

        // Specialty translation mapping
        $rawSpec = $nurse->specialty ?? '';
        $rawSpecEn = $nurse->specialty_en ?? $rawSpec;
        $rawSpecAr = $nurse->specialty_ar ?? '';
        $rawSpecKu = $nurse->specialty_kmr ?? ($nurse->specialty_ku ?? '');
        $rawSpecKmr = $nurse->specialty_kmr ?? '';

        $specLower = strtolower(trim($rawSpec . ' ' . $rawSpecEn));
        if (str_contains($specLower, 'general care') || str_contains($specLower, 'general') || str_contains($specLower, 'چاودێری گشتی') || str_contains($specLower, 'رعاية عامة')) {
            $specKu = $rawSpecKu ?: 'چاودێری گشتی';
            $specKmr = $rawSpecKmr ?: $specKu;
            $specAr = $rawSpecAr ?: 'رعاية عامة';
            $specEn = 'General Care';
        } elseif (str_contains($specLower, 'sampling') || str_contains($specLower, 'نموونە') || str_contains($specLower, 'سحب')) {
            $specKu = $rawSpecKu ?: 'پسپۆڕی وەرگرتنی نموونە';
            $specKmr = $rawSpecKmr ?: $specKu;
            $specAr = $rawSpecAr ?: 'أخصائي سحب عينات';
            $specEn = 'Sampling Specialist';
        } elseif (str_contains($specLower, 'wound') || str_contains($specLower, 'dressing') || str_contains($specLower, 'برین') || str_contains($specLower, 'جروح')) {
            $specKu = $rawSpecKu ?: 'چارەسەری برین';
            $specKmr = $rawSpecKmr ?: $specKu;
            $specAr = $rawSpecAr ?: 'عناية بالجروح';
            $specEn = 'Wound Care';
        } elseif (str_contains($specLower, 'emergency') || str_contains($specLower, 'فریاکەوتن') || str_contains($specLower, 'طوارئ')) {
            $specKu = $rawSpecKu ?: 'فریاکەوتنی خێرا';
            $specKmr = $rawSpecKmr ?: $specKu;
            $specAr = $rawSpecAr ?: 'طوارئ وإسعافات';
            $specEn = 'Emergency Care';
        } elseif (str_contains($specLower, 'elderly') || str_contains($specLower, 'بەساڵاچوو') || str_contains($specLower, 'مسنين')) {
            $specKu = $rawSpecKu ?: 'چاودێری بەساڵاچووان';
            $specKmr = $rawSpecKmr ?: $specKu;
            $specAr = $rawSpecAr ?: 'رعاية كبار السن';
            $specEn = 'Elderly Care';
        } elseif (str_contains($specLower, 'pediatric') || str_contains($specLower, 'child') || str_contains($specLower, 'منداڵ') || str_contains($specLower, 'أطفال')) {
            $specKu = $rawSpecKu ?: 'چاودێری منداڵان';
            $specKmr = $rawSpecKmr ?: $specKu;
            $specAr = $rawSpecAr ?: 'رعاية أطفال';
            $specEn = 'Pediatric Care';
        } elseif (str_contains($specLower, 'injection') || str_contains($specLower, 'cannula') || str_contains($specLower, 'دەرزی') || str_contains($specLower, 'حقن')) {
            $specKu = $rawSpecKu ?: 'لێدانی دەرزی و کانیۆلا';
            $specKmr = $rawSpecKmr ?: $specKu;
            $specAr = $rawSpecAr ?: 'حقن وتركيب كانيولا';
            $specEn = 'Injections & Cannula';
        } else {
            $specKu = $rawSpecKu ?: $rawSpec;
            $specKmr = $rawSpecKmr ?: $specKu;
            $specAr = $rawSpecAr ?: $rawSpec;
            $specEn = $rawSpecEn ?: $rawSpec;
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

        return [
            'id' => $nurse->id,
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
            'address' => $nurse->address ?? '',
            'address_en' => $nurse->address_en ?? '',
            'address_ar' => $nurse->address_ar ?? '',
            'address_ku' => $nurse->address ?: ($cityKu . ' - کوردستان'),
            'address_ckb' => $nurse->address ?: ($cityKu . ' - کوردستان'),
            'address_kmr' => $nurse->address_kmr ?: ($nurse->address ?: ($cityKmr . ' - کوردستان')),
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
            $nAr = $nAr ?: 'تركيب كانيولا وريدية';
            $nEn = 'IV Cannula Insertion';
        } elseif (str_contains($nLower, 'injection')) {
            $nKu = $nKu ?: 'لێدانی دەرزی (ماسولکە یان دەمار)';
            $nAr = $nAr ?: 'حقن (عضلي / وريدي)';
            $nEn = 'Injections (IM / IV)';
        } elseif (str_contains($nLower, 'serum') || str_contains($nLower, 'fluid')) {
            $nKu = $nKu ?: 'بەستنی موغەزی (سیرۆم)';
            $nAr = $nAr ?: 'إعطاء مغذي ومحاليل وريدية';
            $nEn = 'IV Fluid Infusion';
        } elseif (str_contains($nLower, 'dressing') || str_contains($nLower, 'wound')) {
            $nKu = $nKu ?: 'پاککردنەوە و پانسمانی برین';
            $nAr = $nAr ?: 'تضميد وتعقيم الجروح';
            $nEn = 'Wound Dressing & Care';
        } elseif (str_contains($nLower, 'vitals') || str_contains($nLower, 'pressure')) {
            $nKu = $nKu ?: 'پێوانی پەستان، شەکرە و ئۆکسجین';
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
                    'icon' => $icon,
                    'price' => (float) ($rawCs['price'] ?? 0),
                    'nurse_id' => $nurse->id,
                    'nurse_name' => $nurse->user?->name ?? '',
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
        $packages = [
            [
                'id' => 'pkg_post_op',
                'title' => 'پاکێجی چاودێری پاش نەشتەرگەری',
                'title_en' => 'Post-Operative Recovery Package',
                'title_ar' => 'باقة الرعاية ما بعد الجراحة',
                'desc' => 'چاودێری برین، لێدانی دەرمانی ئازارشکێن و دژەهەوکردن، پێوانی نیشانە سەرەکییەکان (٥ سەردان)',
                'desc_en' => 'Wound dressing, IV meds, pain management and vitals check (5 visits)',
                'desc_ar' => 'غيار الجروح، أدوية مسكنة، ومتابعة العلامات الحيوية (٥ زيارات)',
                'visits' => '٥ سەردانی ماڵەوە',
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
                'title_en' => 'Elderly Routine Home Care',
                'title_ar' => 'باقة رعاية كبار السن المنزلية',
                'desc' => 'پێوانی ڕۆژانەی پەستان و شەکرە، دانان و بەڕێوەبردنی دەرمان، چاودێری تەندروستی (٧ ڕۆژ)',
                'desc_en' => 'Daily vitals monitoring, medication schedule, and general home hygiene (7 days)',
                'desc_ar' => 'متابعة السكر والضغط يومياً وتنظيم الأدوية والرعاية (٧ أيام)',
                'visits' => '٧ سەردانی هەفتانە',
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
                'title_en' => '12-Hour Intensive Home Nursing Shift',
                'title_ar' => 'باقة شفت تمريض منزلي (١٢ ساعة)',
                'desc' => 'مانەوەی تەواوی پەرستاری پسپۆڕ بۆ ماوەی ١٢ کاتژمێر بۆ چاودێری وردی نەخۆشی تایبەت',
                'desc_en' => 'Full shift 12 hours dedicated certified nursing care at home',
                'desc_ar' => 'ممرض متخصص متواجد ١٢ ساعة متواصلة لرعاية الحالات الحرجة',
                'visits' => 'شەفتی ١٢ کاتژمێری',
                'visits_en' => '12-Hour Shift',
                'visits_ar' => 'شفت ١٢ ساعة',
                'original_price' => 90000.0,
                'discount_price' => 65000.0,
                'discount_percent' => '27%',
                'services_count' => 12,
            ],
        ];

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
            'message' => 'داواکارییەکەت بە سەرکەوتوویی نێردرا',
            'appointment' => $appointment,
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
