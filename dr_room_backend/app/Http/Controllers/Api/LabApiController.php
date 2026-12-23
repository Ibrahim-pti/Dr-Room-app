<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Lab;
use App\Models\LabPackage;
use App\Models\LabTest;
use App\Models\User;
use App\Support\ApiLocale;
use Illuminate\Http\Request;

class LabApiController extends Controller
{
    /**
     * Get a list of all active labs
     */
    public function index(Request $request)
    {
        $lang = ApiLocale::current($request);
        $query = User::with('lab')
            ->where('role', 'lab')
            ->where('status', 'approved');

        $users = $query->get();

        $labs = $users->map(function ($user) use ($lang) {
            $lab = $user->lab;
            $rawImg = $lab && $lab->image_path ? $lab->image_path : null;
            $imageUrl = 'assets/images/laboratory.jpg';
            if ($rawImg) {
                $imageUrl = str_starts_with($rawImg, 'http') ? $rawImg : asset(ltrim($rawImg, '/'));
            }

            $discount = $lab && $lab->discount !== null ? (int) $lab->discount : null;
            $isOpen = $lab ? (bool) ($lab->is_active ?? true) : true;
            $ratingVal = ($lab && $lab->rating !== null) ? (float) $lab->rating : 0.0;
            $reviewsCount = ($lab && $lab->total_reviews !== null) ? (int) $lab->total_reviews : ($lab ? (int) $lab->reviews()->count() : 0);
            $rawCity = $lab ? ($lab->city ?? 'Erbil') : 'Erbil';

            return [
                'id' => $user->id,
                'lab_id' => $lab?->id,
                'user_id' => $user->id,
                'name' => ApiLocale::pickField($user, 'name', $lang, $user->name ?? ''),
                'name_ku' => $user->name,
                'name_ar' => $user->name_ar ?? $user->name,
                'name_en' => $user->name_en ?? $user->name,
                'name_kmr' => $user->name_kmr ?? ($lab ? $lab->name_kmr : null) ?? $user->name,
                'profile_image' => $imageUrl,
                'image' => $imageUrl,
                'city' => ApiLocale::cityName($rawCity, $lang),
                'city_ku' => ApiLocale::cityName($rawCity, 'ckb'),
                'city_kmr' => ApiLocale::cityName($rawCity, 'kmr'),
                'city_ar' => ApiLocale::cityName($rawCity, 'ar'),
                'city_en' => ApiLocale::cityName($rawCity, 'en'),
                'rating' => $ratingVal,
                'reviews' => $reviewsCount,
                'discount' => $discount,
                'is_open' => $isOpen,
                'opening_hours' => $lab && $lab->opening_hours ? $lab->opening_hours : '08:00 AM - 10:00 PM',
                'type' => ApiLocale::pick(['ckb' => 'گشتی', 'kmr' => 'گشتی', 'ar' => 'عام', 'en' => 'General'], $lang),
                'home_sample_collection' => $lab ? (bool) $lab->home_sample_collection : false,
                'location' => $lab ? ApiLocale::pickField($lab, 'location', $lang, $lab->location ?? '') : null,
                'location_ar' => $lab ? $lab->location_ar : null,
                'location_en' => $lab ? $lab->location_en : null,
                'location_kmr' => $lab ? $lab->location_kmr : null,
                'about_us' => $lab ? ApiLocale::pickField($lab, 'about_us', $lang, $lab->about_us ?? '') : null,
                'about_us_ar' => $lab ? $lab->about_us_ar : null,
                'about_us_en' => $lab ? $lab->about_us_en : null,
                'about_us_kmr' => $lab ? $lab->about_us_kmr : null,
                'bio' => $lab ? ApiLocale::pickField($lab, 'bio', $lang, $lab->bio ?? '') : null,
                'bio_ar' => $lab ? $lab->bio_ar : null,
                'bio_en' => $lab ? $lab->bio_en : null,
                'bio_kmr' => $lab ? $lab->bio_kmr : null,
            ];
        });

        $dynamicCities = [
            ApiLocale::cityName('all', $lang),
            ApiLocale::cityName('Erbil', $lang),
            ApiLocale::cityName('Sulaymaniyah', $lang),
            ApiLocale::cityName('Duhok', $lang),
        ];

        $allRatingLabel = ApiLocale::cityName('all', $lang);
        $dynamicRatings = [
            ['key' => 'all', 'label' => $allRatingLabel, 'min' => 0.0],
            ['key' => '4_5', 'label' => '4.5+', 'min' => 4.5],
            ['key' => '4_7', 'label' => '4.7+', 'min' => 4.7],
            ['key' => '4_9', 'label' => '4.9+', 'min' => 4.9],
        ];

        return response()->json([
            'success' => true,
            'data' => $labs,
            'filters' => [
                'cities' => $dynamicCities,
                'ratings' => $dynamicRatings,
                'total' => $labs->count(),
            ]
        ]);
    }

    /**
     * Get details for a specific lab
     */
    public function show(Request $request, $id)
    {
        $lang = ApiLocale::current($request);
        $user = User::with(['lab.tests', 'lab.packages'])
            ->where('role', 'lab')
            ->where('status', 'approved')
            ->where(function ($q) use ($id) {
                $q->where('id', $id)
                  ->orWhereHas('lab', function ($lq) use ($id) {
                      $lq->where('id', $id);
                  });
            })
            ->first();

        if (!$user) {
            return response()->json([
                'success' => false,
                'message' => ApiLocale::pick([
                    'ckb' => 'تاقیگەکە نەدۆزرایەوە',
                    'kmr' => 'تاقیگەهـ نەهاتە دیتن',
                    'ar'  => 'المختبر غير موجود',
                    'en'  => 'Lab not found',
                ], $lang),
            ], 404);
        }

        $lab = $user->lab;
        if ($lab) {
            $lab->increment('views_count');
        }

        $rawImg = $lab && $lab->image_path ? $lab->image_path : null;
        $image = 'assets/images/laboratory.jpg';
        if ($rawImg) {
            $image = str_starts_with($rawImg, 'http') ? $rawImg : asset(ltrim($rawImg, '/'));
        }
        $discount = $lab && $lab->discount !== null ? (int) $lab->discount : null;
        $isOpen = $lab ? (bool) ($lab->is_active ?? true) : true;

        $packages = ($lab && $lab->packages && $lab->packages->isNotEmpty()) ? $lab->packages->where('is_active', true)->values()->map(function ($p) use ($lang) {
            $defaultDescCkb = 'پاکێجی تایبەتی تاقیگە بە داشکاندنی ناوازە';
            $defaultDescKmr = 'پاکێجا تایبەت یا تاقیگەهێ ب داشکاندنەکا ناوازە';
            return [
                'id' => (int) $p->id,
                'name' => ApiLocale::pickField($p, 'name', $lang, (string) $p->name),
                'name_ku' => (string) $p->name,
                'name_ar' => $p->name_ar ?: $p->name,
                'name_en' => $p->name_en ?: $p->name,
                'name_kmr' => $p->name_kmr ?: $p->name,
                'desc' => ApiLocale::pickField($p, 'description', $lang, $p->description ?: $defaultDescCkb),
                'description_ar' => $p->description_ar ?: 'باقة مختبر خاصة بخصم مميز',
                'description_en' => $p->description_en ?: 'Special laboratory package with great savings',
                'description_kmr' => $p->description_kmr ?: ($p->description ?: $defaultDescKmr),
                'price' => (int) $p->price,
                'original_price' => (int) ($p->original_price ?? ($p->discount ? round($p->price / (1 - ($p->discount / 100))) : $p->price)),
                'discount' => (int) ($p->discount ?? 0),
                'test_ids' => is_array($p->test_ids) ? array_values(array_map('intval', $p->test_ids)) : [],
            ];
        }) : [];

        $ratingVal = ($lab && $lab->rating !== null) ? (float) $lab->rating : 0.0;
        $reviewsCount = ($lab && $lab->total_reviews !== null) ? (int) $lab->total_reviews : ($lab ? (int) $lab->reviews()->count() : 0);

        $locCkb = ($lab && $lab->location) ? $lab->location : 'هەولێر - شەقامی پزیشکان';
        $locAr = ($lab && $lab->location_ar) ? $lab->location_ar : 'أربيل - شارع الأطباء';
        $locEn = ($lab && $lab->location_en) ? $lab->location_en : 'Erbil - Doctors Street';
        $locKmr = ($lab && $lab->location_kmr) ? $lab->location_kmr : $locCkb;

        $aboutCkb = ($lab && $lab->about_us) ? $lab->about_us : 'تاقیگەیەکی پزیشکیی پێشکەوتووە لە پێناو دابینکردنی وردترین و خێراترین ئەنجامی پشکنینەکان بە ئامێری مۆدێرن و ستافێکی پسپۆڕ.';
        $aboutAr = ($lab && $lab->about_us_ar) ? $lab->about_us_ar : 'مختبر طبي متطور يقدم أدق الفحوصات الطبية بأحدث الأجهزة والكوادر المتخصصة.';
        $aboutEn = ($lab && $lab->about_us_en) ? $lab->about_us_en : 'Advanced medical diagnostic laboratory providing highly accurate and fast test results.';
        $aboutKmr = ($lab && $lab->about_us_kmr) ? $lab->about_us_kmr : 'تاقیگەهەکا پزیشکی یا پێشکەفتیە بۆ دابینکرنا هوورترین و بلەزترین ئەنجامێن پشکنینان ب ئامیرێن مۆدێرن و ستافەکێ پسپۆڕ.';

        $rawCity = $lab ? ($lab->city ?? 'Erbil') : 'Erbil';

        $data = [
            'id' => $user->id,
            'lab_id' => $lab?->id,
            'user_id' => $user->id,
            'name' => ApiLocale::pickField($user, 'name', $lang, $user->name ?? ''),
            'name_ku' => $user->name,
            'name_ar' => $user->name_ar ?? $user->name,
            'name_en' => $user->name_en ?? $user->name,
            'name_kmr' => $user->name_kmr ?? ($lab ? $lab->name_kmr : null) ?? $user->name,
            'email' => $user->email,
            'profile_image' => $image,
            'image' => $image,
            'images' => [
                $image,
                'assets/images/lab2.jpg',
                'assets/images/lab3.jpg',
                'assets/images/lab4.jpg',
            ],
            'city' => ApiLocale::cityName($rawCity, $lang),
            'city_ku' => ApiLocale::cityName($rawCity, 'ckb'),
            'city_kmr' => ApiLocale::cityName($rawCity, 'kmr'),
            'city_ar' => ApiLocale::cityName($rawCity, 'ar'),
            'city_en' => ApiLocale::cityName($rawCity, 'en'),
            'location' => ApiLocale::pick(['ckb' => $locCkb, 'kmr' => $locKmr, 'ar' => $locAr, 'en' => $locEn], $lang, $locCkb),
            'location_ar' => $locAr,
            'location_en' => $locEn,
            'location_kmr' => $locKmr,
            'rating' => $ratingVal,
            'reviews' => $reviewsCount,
            'views_count' => $lab ? (int) $lab->views_count : 0,
            'discount' => $discount,
            'is_open' => $isOpen,
            'opening_hours' => $lab && $lab->opening_hours ? $lab->opening_hours : '08:00 AM - 10:00 PM',
            'youtube_url' => $lab && $lab->youtube_url ? $lab->youtube_url : 'https://www.youtube.com/watch?v=ScMzIvxBSi4',
            'home_sample_collection' => $lab ? (bool) $lab->home_sample_collection : true,
            'about_us' => ApiLocale::pick(['ckb' => $aboutCkb, 'kmr' => $aboutKmr, 'ar' => $aboutAr, 'en' => $aboutEn], $lang, $aboutCkb),
            'about_us_ar' => $aboutAr,
            'about_us_en' => $aboutEn,
            'about_us_kmr' => $aboutKmr,
            'bio' => $lab ? ApiLocale::pickField($lab, 'bio', $lang, $aboutCkb) : $aboutCkb,
            'bio_ar' => $lab ? ($lab->bio_ar ?: $aboutAr) : $aboutAr,
            'bio_en' => $lab ? ($lab->bio_en ?: $aboutEn) : $aboutEn,
            'bio_kmr' => $lab ? ($lab->bio_kmr ?: $aboutKmr) : $aboutKmr,
            'packages' => $packages,
            'tests' => ($lab && $lab->tests && $lab->tests->isNotEmpty()) ? $lab->tests->map(function ($t) use ($discount, $lang) {
                $disc = $t->discount ?? ($discount ? $discount : null);
                $originalPrice = $disc ? round($t->price / (1 - ($disc / 100))) : null;
                $defaultDesc = ApiLocale::pick([
                    'ckb' => 'پشکنینی پزیشکی ورد',
                    'kmr' => 'پشکنینا پزیشکی یا هوور',
                    'ar'  => 'فحص طبي دقيق',
                    'en'  => 'Accurate medical laboratory test',
                ], $lang);
                return [
                    'id' => $t->id,
                    'name' => ApiLocale::pickField($t, 'name', $lang, (string) $t->name),
                    'name_ku' => $t->name,
                    'name_en' => $t->name_en ?: $t->name,
                    'name_ar' => $t->name_ar ?: $t->name,
                    'name_kmr' => $t->name_kmr ?: $t->name,
                    'price' => (int) $t->price,
                    'original_price' => $originalPrice,
                    'discount' => $disc,
                    'type' => $t->type ?? 'General Test',
                    'desc' => ApiLocale::pickField($t, 'description', $lang, $t->desc ?? $defaultDesc),
                    'desc_en' => $t->description_en ?: ($t->description ?: 'Accurate medical laboratory test'),
                    'desc_ar' => $t->description_ar ?: ($t->description ?: 'فحص طبي دقيق'),
                    'desc_kmr' => $t->description_kmr ?: ($t->description ?: 'پشکنینا پزیشکی یا هوور'),
                ];
            }) : [],
        ];

        return response()->json([
            'success' => true,
            'data' => $data
        ]);
    }

    /**
     * Get active tests for a specific lab (supports both User ID and Lab ID).
     */
    public function labTests(Request $request, $id)
    {
        $lang = ApiLocale::current($request);
        $user = User::with('lab.tests')
            ->where('role', 'lab')
            ->where('status', 'approved')
            ->where(function ($q) use ($id) {
                $q->where('id', $id)
                  ->orWhereHas('lab', fn ($lq) => $lq->where('id', $id));
            })
            ->first();

        if (! $user || ! $user->lab) {
            return response()->json([
                'success' => false,
                'message' => ApiLocale::pick([
                    'ckb' => 'تاقیگەکە نەدۆزرایەوە',
                    'kmr' => 'تاقیگەهـ نەهاتە دیتن',
                    'ar'  => 'المختبر غير موجود',
                    'en'  => 'Lab not found',
                ], $lang),
                'data' => [],
            ], 404);
        }

        $lab = $user->lab;
        $discount = $lab->discount !== null ? (int) $lab->discount : null;
        $tests = $lab->tests->map(function ($t) use ($discount, $lang) {
            $disc = $t->discount ?? $discount;
            return [
                'id' => $t->id,
                'name' => ApiLocale::pickField($t, 'name', $lang, (string) $t->name),
                'name_ku' => $t->name,
                'name_en' => $t->name_en ?: $t->name,
                'name_ar' => $t->name_ar ?: $t->name,
                'name_kmr' => $t->name_kmr ?: $t->name,
                'price' => (float) $t->price,
                'discount' => $disc,
                'type' => $t->type ?? 'General Test',
                'desc' => ApiLocale::pickField($t, 'description', $lang, ''),
                'desc_en' => $t->description_en ?: $t->description,
                'desc_ar' => $t->description_ar ?: $t->description,
                'desc_kmr' => $t->description_kmr ?: $t->description,
            ];
        })->values();

        return response()->json([
            'success' => true,
            'data' => $tests,
        ]);
    }

    /**
     * Get all available lab tests dynamically across all labs
     */
    public function allTests(Request $request)
    {
        $lang = ApiLocale::current($request);
        $query = LabTest::with('lab.user')->where('is_active', true);

        if ($request->filled('category')) {
            $query->where('type', $request->category);
        }
        if ($request->filled('lab_id')) {
            $query->where('lab_id', $request->lab_id);
        }
        if ($request->filled('search')) {
            $s = $request->search;
            $query->where(function ($q) use ($s) {
                $q->where('name', 'like', "%$s%")
                  ->orWhere('name_en', 'like', "%$s%")
                  ->orWhere('name_ar', 'like', "%$s%")
                  ->orWhere('name_kmr', 'like', "%$s%")
                  ->orWhere('description', 'like', "%$s%")
                  ->orWhere('description_en', 'like', "%$s%")
                  ->orWhere('description_ar', 'like', "%$s%")
                  ->orWhere('description_kmr', 'like', "%$s%")
                  ->orWhere('type', 'like', "%$s%");
            });
        }

        $tests = $query->get()->map(function ($t) use ($lang) {
            $lab = $t->lab;
            $labUser = $lab ? $lab->user : null;
            $fallbackLabName = ApiLocale::pick([
                'ckb' => 'تاقیگەی پزیشکی',
                'kmr' => 'تاقیگەها پزیشکی',
                'ar'  => 'المختبر الطبي',
                'en'  => 'Medical Laboratory',
            ], $lang);
            $labName = $labUser ? ApiLocale::pickField($labUser, 'name', $lang, $fallbackLabName) : $fallbackLabName;
            $discount = $t->discount ?: ($lab ? $lab->discount : null);
            $originalPrice = $discount ? round($t->price / (1 - ($discount / 100))) : null;

            $nameLower = strtolower(trim($t->name));
            $dict = [
                'cbc' => [
                    'ku' => 'پشکنینی گشتی خوێن (CBC)',
                    'en' => 'Complete Blood Count (CBC)',
                    'ar' => 'فحص الدم الشامل (CBC)',
                    'kmr' => 'پشکنینا گشتی یا خوینێ (CBC)',
                ],
                'esr' => [
                    'ku' => 'خێرایی نیشتنی خوێن (ESR)',
                    'en' => 'Erythrocyte Sedimentation Rate (ESR)',
                    'ar' => 'سرعة ترسيب الدم (ESR)',
                    'kmr' => 'بلەزیا نیشتنا خوینێ (ESR)',
                ],
                'fbs' => [
                    'ku' => 'شەکرەی بەڕۆژوو (FBS)',
                    'en' => 'Fasting Blood Sugar (FBS)',
                    'ar' => 'فحص سكر الدم الصائم (FBS)',
                    'kmr' => 'شەکرا بڕۆژی (FBS)',
                ],
                'hba1c' => [
                    'ku' => 'شەکرەی سێ مانگی (HbA1c)',
                    'en' => 'Glycated Hemoglobin (HbA1c)',
                    'ar' => 'السكر التراكمي (HbA1c)',
                    'kmr' => 'شەکرا سێ هەیڤی (HbA1c)',
                ],
                'lipid profile' => [
                    'ku' => 'چەوری و کۆلیسترۆڵ (Lipid Profile)',
                    'en' => 'Lipid Profile',
                    'ar' => 'تحليل دهون الدم (Lipid Profile)',
                    'kmr' => 'چەوری و کۆلیسترۆڵ (Lipid Profile)',
                ],
                'vitamin d' => [
                    'ku' => 'پشکنینی ڤیتامین دی (Vitamin D)',
                    'en' => 'Vitamin D (25-OH)',
                    'ar' => 'فحص فيتامين د (Vitamin D)',
                    'kmr' => 'پشکنینا ڤیتامین دی (Vitamin D)',
                ],
            ];

            $nameKu = $t->name;
            $nameEn = (!empty($t->name_en) && strtolower(trim($t->name_en)) !== $nameLower) ? $t->name_en : null;
            $nameAr = (!empty($t->name_ar) && strtolower(trim($t->name_ar)) !== $nameLower) ? $t->name_ar : null;
            $nameKmr = (!empty($t->name_kmr) && strtolower(trim($t->name_kmr)) !== $nameLower) ? $t->name_kmr : null;

            if (isset($dict[$nameLower])) {
                $nameKu = $dict[$nameLower]['ku'];
                $nameEn = $nameEn ?: $dict[$nameLower]['en'];
                $nameAr = $nameAr ?: $dict[$nameLower]['ar'];
                $nameKmr = $nameKmr ?: $dict[$nameLower]['kmr'];
            }

            $nameEnFinal = $nameEn ?: $t->name;
            $nameArFinal = $nameAr ?: $t->name;
            $nameKmrFinal = $nameKmr ?: $nameKu;
            $defaultDesc = ApiLocale::pick([
                'ckb' => 'پشکنینی ورد و خێرای تاقیگەیی',
                'kmr' => 'پشکنینا هوور و بلەز یا تاقیگەهێ',
                'ar'  => 'فحص مخبري دقيق وسريع',
                'en'  => 'Fast and accurate laboratory test',
            ], $lang);

            return [
                'id' => (string) $t->id,
                'name' => ApiLocale::pick(['ckb' => $nameKu, 'kmr' => $nameKmrFinal, 'ar' => $nameArFinal, 'en' => $nameEnFinal], $lang, $nameKu),
                'name_ku' => $nameKu,
                'name_en' => $nameEnFinal,
                'name_ar' => $nameArFinal,
                'name_kmr' => $nameKmrFinal,
                'price' => (double) $t->price,
                'original_price' => $originalPrice ? (double) $originalPrice : null,
                'discount' => $discount ? (int) $discount : null,
                'category' => $t->type ?: ApiLocale::pick(['ckb' => 'خوێن', 'kmr' => 'خوین', 'ar' => 'دم', 'en' => 'Blood'], $lang),
                'type' => $t->type ?: 'General',
                'lab_id' => $lab ? $lab->id : null,
                'lab_user_id' => $labUser ? $labUser->id : null,
                'lab' => $labName,
                'lab_name' => $labName,
                'lab_name_ku' => $labUser?->name ?: $labName,
                'lab_name_en' => $labUser?->name_en ?: $labName,
                'lab_name_ar' => $labUser?->name_ar ?: $labName,
                'lab_name_kmr' => $labUser?->name_kmr ?: ($lab?->name_kmr ?: $labName),
                'lab_image' => $lab && $lab->image_path ? $lab->image_path : ($labUser && $labUser->profile_image ? 'storage/' . $labUser->profile_image : 'assets/images/laboratory.jpg'),
                'city' => ApiLocale::cityName($lab ? ($lab->city ?? 'Erbil') : 'Erbil', $lang),
                'location' => $lab ? ApiLocale::pickField($lab, 'location', $lang, $lab->location ?? '') : null,
                'location_en' => $lab?->location_en,
                'location_ar' => $lab?->location_ar,
                'location_kmr' => $lab?->location_kmr,
                'opening_hours' => $lab?->opening_hours,
                'home_sample_collection' => $lab ? (bool) $lab->home_sample_collection : true,
                'desc' => ApiLocale::pickField($t, 'description', $lang, $defaultDesc),
                'desc_en' => $t->description_en ?: ($t->description ?: 'Fast and accurate laboratory test'),
                'desc_ar' => $t->description_ar ?: ($t->description ?: 'فحص مخبري دقيق وسريع'),
                'desc_kmr' => $t->description_kmr ?: ($t->description ?: 'پشکنینا هوور و بلەز یا تاقیگەهێ'),
            ];
        });

        return response()->json([
            'success' => true,
            'data' => $tests,
            'total' => $tests->count(),
        ]);
    }

    /**
     * Get all lab packages dynamically from database
     */
    public function allPackages(Request $request)
    {
        $lang = ApiLocale::current($request);
        $query = LabPackage::with(['lab.user'])->where('is_active', true);

        if ($request->filled('lab_id')) {
            $query->where('lab_id', $request->lab_id);
        }

        $packages = $query->get()->map(function ($p) use ($lang) {
            $lab = $p->lab;
            $labUser = $lab ? $lab->user : null;
            $fallbackLab = ApiLocale::pick([
                'ckb' => 'تاقیگەی پزیشکی',
                'kmr' => 'تاقیگەها پزیشکی',
                'ar'  => 'المختبر الطبي',
                'en'  => 'Medical Laboratory',
            ], $lang);
            $labName = $labUser ? ApiLocale::pickField($labUser, 'name', $lang, $fallbackLab) : $fallbackLab;
            $defaultDesc = ApiLocale::pick([
                'ckb' => 'پاکێجی پشکنینی پزیشکی',
                'kmr' => 'پاکێجا پشکنینا پزیشکی',
                'ar'  => 'باقة فحوصات طبية',
                'en'  => 'Medical laboratory test package',
            ], $lang);

            return [
                'id' => (string) $p->id,
                'name' => ApiLocale::pickField($p, 'name', $lang, $p->name),
                'name_ku' => $p->name,
                'name_ar' => $p->name_ar ?? $p->name,
                'name_en' => $p->name_en ?? $p->name,
                'name_kmr' => $p->name_kmr ?? $p->name,
                'desc' => ApiLocale::pickField($p, 'description', $lang, $defaultDesc),
                'description_ar' => $p->description_ar ?: 'باقة فحوصات طبية',
                'description_en' => $p->description_en ?: 'Medical laboratory test package',
                'description_kmr' => $p->description_kmr ?: ($p->description ?: 'پاکێجا پشکنینا پزیشکی'),
                'price' => (double) $p->price,
                'original_price' => $p->original_price ? (double) $p->original_price : ($p->discount ? round($p->price / (1 - ($p->discount / 100))) : null),
                'discount' => $p->discount ? (int) $p->discount : 0,
                'lab_id' => $lab ? $lab->id : null,
                'lab_user_id' => $labUser ? $labUser->id : null,
                'lab_name' => $labName,
                'lab_name_ku' => $labUser?->name ?: $labName,
                'lab_name_ar' => $labUser?->name_ar ?: $labName,
                'lab_name_en' => $labUser?->name_en ?: $labName,
                'lab_name_kmr' => $labUser?->name_kmr ?: ($lab?->name_kmr ?: $labName),
                'tests_count' => is_array($p->test_ids) ? count($p->test_ids) : $p->tests->count(),
                'tests' => $p->tests->map(fn ($t) => ApiLocale::pickField($t, 'name', $lang, $t->name))->toArray(),
            ];
        });

        return response()->json([
            'success' => true,
            'data' => $packages,
            'total' => $packages->count(),
        ]);
    }

    /**
     * Get real sampling specialists and home care staff dynamically from database
     */
    public function staff(Request $request)
    {
        $lang = ApiLocale::current($request);
        $query = \App\Models\Nurse::with('user')
            ->where('is_approved', true)
            ->where('is_available', true);

        if ($request->filled('city')) {
            $query->where('city', $request->city);
        }

        $staff = $query->get()->map(function ($nurse) use ($lang) {
            $user = $nurse->user;
            $fallbackName = ApiLocale::pick([
                'ckb' => 'کارمەندی تەندروستی',
                'kmr' => 'کارمەندێ تەندروستیێ',
                'ar'  => 'كادر صحي',
                'en'  => 'Healthcare Specialist',
            ], $lang);
            $nameKu = $user ? ($user->name_ku ?? $user->name ?? $nurse->name ?? $fallbackName) : ($nurse->name_ku ?? $nurse->name ?? $fallbackName);
            $nameKmr = $user ? ($user->name_kmr ?? $nameKu) : ($nurse->name_kmr ?? $nameKu);
            $nameEn = $user ? ($user->name_en ?? $nameKu) : ($nurse->name_en ?? $nameKu);
            $nameAr = $user ? ($user->name_ar ?? $nameKu) : ($nurse->name_ar ?? $nameKu);

            $titleFallback = ApiLocale::pick([
                'ckb' => 'پسپۆڕی وەرگرتنی نموونە و پشکنین',
                'kmr' => 'پسپۆڕێ وەرگرتنا نموونان و پشکنینان',
                'ar'  => 'أخصائي سحب العينات والفحوصات',
                'en'  => 'Sample Collection Specialist',
            ], $lang);
            $labTeamLabel = ApiLocale::pick([
                'ckb' => 'تیمی نموونەگری دکتۆر ڕووم',
                'kmr' => 'تیمێ نموونەگرتنێ یێ دکتۆر ڕووم',
                'ar'  => 'فريق سحب العينات - دكتور روم',
                'en'  => 'Dr. Room Sampling Team',
            ], $lang);

            return [
                'id' => (string) ($user ? $user->id : $nurse->id),
                'nurse_id' => (string) $nurse->id,
                'name' => ApiLocale::pick(['ckb' => $nameKu, 'kmr' => $nameKmr, 'ar' => $nameAr, 'en' => $nameEn], $lang, $nameKu),
                'name_en' => $nameEn,
                'name_ar' => $nameAr,
                'name_ku' => $nameKu,
                'name_kmr' => $nameKmr,
                'title' => ApiLocale::pickField($nurse, 'specialty', $lang, $titleFallback),
                'specialty' => ApiLocale::pickField($nurse, 'specialty', $lang, $nurse->specialty ?? ''),
                'specialty_ku' => $nurse->specialty ?? $titleFallback,
                'specialty_en' => $nurse->specialty_en ?? 'Sample Collection Specialist',
                'specialty_ar' => $nurse->specialty_ar ?? 'أخصائي سحب العينات والفحوصات',
                'specialty_kmr' => $nurse->specialty_kmr ?? 'پسپۆڕێ وەرگرتنا نموونان و پشکنینان',
                'lab_name' => $labTeamLabel,
                'lab_id' => null,
                'lab_user_id' => $user ? $user->id : null,
                'rating' => (float) ($nurse->rating ?: 4.9),
                'reviews_count' => (int) ($nurse->total_reviews ?: 0),
                'city' => ApiLocale::cityName($nurse->city ?? 'Erbil', $lang),
                'home_visit' => true,
                'fee' => (double) ($nurse->fee ?: 5000.0),
                'image' => $nurse->image_path
                    ? (str_starts_with($nurse->image_path, 'http') ? $nurse->image_path : asset('storage/' . $nurse->image_path))
                    : ($user && $user->profile_image ? asset('storage/' . $user->profile_image) : null),
                'is_available' => (bool) $nurse->is_available,
            ];
        });

        return response()->json([
            'success' => true,
            'data' => $staff,
            'total' => $staff->count(),
        ]);
    }
}
