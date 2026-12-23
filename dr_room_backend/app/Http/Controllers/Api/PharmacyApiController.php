<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Api\Concerns\UpsertsPatientReview;
use App\Http\Controllers\Controller;
use App\Models\Medication;
use App\Models\MedicationCategory;
use App\Models\Pharmacy;
use App\Models\PharmacyOffer;
use App\Models\PharmacyReview;
use App\Models\User;
use App\Support\ApiLocale;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class PharmacyApiController extends Controller
{
    use UpsertsPatientReview;
    /**
     * Get medication categories with icons and names
     */
    public function categories(Request $request)
    {
        $lang = ApiLocale::current($request);
        $categories = MedicationCategory::where('is_active', true)
            ->orderBy('sort_order', 'asc')
            ->get()
            ->map(function ($cat) use ($lang) {
                $arr = $cat->toArray();
                $arr['name'] = ApiLocale::pickField($cat, 'name', $lang, $cat->name);
                $arr['name_ku'] = $cat->name;
                $arr['name_kmr'] = $cat->name_kmr ?: $cat->name;
                return $arr;
            });

        if ($categories->isEmpty()) {
            $fallbackList = [
                ['id' => 1, 'name' => 'هەمووی', 'name_ku' => 'هەمووی', 'name_kmr' => 'هەمی', 'name_ar' => 'الكل', 'name_en' => 'All', 'icon' => '💊'],
                ['id' => 2, 'name' => 'ئازارشکێن', 'name_ku' => 'ئازارشکێن', 'name_kmr' => 'ئازارشکێن', 'name_ar' => 'مسكنات الألم', 'name_en' => 'Painkillers', 'icon' => '⚡'],
                ['id' => 3, 'name' => 'دژەهەوکردن', 'name_ku' => 'دژەهەوکردن', 'name_kmr' => 'دژەهەودان', 'name_ar' => 'مضادات الالتهاب', 'name_en' => 'Anti-inflammatory', 'icon' => '🛡️'],
                ['id' => 4, 'name' => 'ڤیتامین', 'name_ku' => 'ڤیتامین', 'name_kmr' => 'ڤیتامین', 'name_ar' => 'فيتامينات', 'name_en' => 'Vitamins', 'icon' => '🍊'],
                ['id' => 5, 'name' => 'گەدە و هەرس', 'name_ku' => 'گەدە و هەرس', 'name_kmr' => 'گەدە و هەرس', 'name_ar' => 'المعدة والجهاز الهضمي', 'name_en' => 'Stomach & Digestion', 'icon' => '🫀'],
                ['id' => 6, 'name' => 'منداڵان', 'name_ku' => 'منداڵان', 'name_kmr' => 'زارۆک', 'name_ar' => 'أدوية الأطفال', 'name_en' => 'Children', 'icon' => '👶'],
            ];
            $categories = collect(array_map(static function (array $item) use ($lang): array {
                $item['name'] = ApiLocale::pickField($item, 'name', $lang, $item['name']);
                return $item;
            }, $fallbackList));
        }

        return response()->json([
            'success' => true,
            'data' => $categories
        ]);
    }

    /**
     * Get a list of all active pharmacies with filters and search
     */
    public function index(Request $request)
    {
        $lang = ApiLocale::current($request);
        $query = User::with(['pharmacy'])
            ->where('role', 'pharmacy')
            ->where('status', 'approved');

        if ($request->filled('city')) {
            $city = $request->query('city');
            $query->whereHas('pharmacy', function ($q) use ($city) {
                $q->where('city', $city)
                    ->orWhere('location', 'like', "%{$city}%")
                    ->orWhere('location_kmr', 'like', "%{$city}%")
                    ->orWhere('location_ar', 'like', "%{$city}%")
                    ->orWhere('location_en', 'like', "%{$city}%");
            });
        }

        if ($request->filled('search')) {
            $search = $request->query('search');
            $query->where(function ($q) use ($search) {
                $q->where('name', 'like', "%{$search}%")
                  ->orWhere('name_kmr', 'like', "%{$search}%")
                  ->orWhere('name_ar', 'like', "%{$search}%")
                  ->orWhere('name_en', 'like', "%{$search}%")
                  ->orWhereHas('pharmacy', function ($pq) use ($search) {
                      $pq->where('location', 'like', "%{$search}%")
                         ->orWhere('location_kmr', 'like', "%{$search}%")
                         ->orWhere('location_ar', 'like', "%{$search}%")
                         ->orWhere('location_en', 'like', "%{$search}%")
                         ->orWhere('city', 'like', "%{$search}%");
                  });
            });
        }

        $users = $query->get();

        $pharmacies = $users->map(function ($user) use ($lang) {
            return $this->formatPharmacy($user, $lang);
        });

        // Filter by open or rating if requested
        if ($request->query('is_open') === 'true' || $request->query('is_open') === '1') {
            $pharmacies = $pharmacies->where('is_open', true)->values();
        }

        return response()->json([
            'success' => true,
            'data' => $pharmacies
        ]);
    }

    /**
     * Get specific pharmacy profile detail
     */
    public function show(Request $request, $id)
    {
        $lang = ApiLocale::current($request);
        $user = User::with(['pharmacy'])->where('role', 'pharmacy')->findOrFail($id);

        return response()->json([
            'success' => true,
            'data' => $this->formatPharmacy($user, $lang),
        ]);
    }

    private function formatPharmacy(User $user, string $lang): array
    {
        $pharmacy = $user->pharmacy;
        $image = $pharmacy && $pharmacy->image_path
            ? (str_starts_with($pharmacy->image_path, 'http') ? $pharmacy->image_path : asset('storage/' . $pharmacy->image_path))
            : ($user->profile_image ? (str_starts_with($user->profile_image, 'http') ? $user->profile_image : asset('storage/' . $user->profile_image)) : null);

        $gallery = [];
        if ($pharmacy && !empty($pharmacy->gallery_images)) {
            $rawGallery = is_array($pharmacy->gallery_images) ? $pharmacy->gallery_images : json_decode($pharmacy->gallery_images, true);
            if (is_array($rawGallery)) {
                $gallery = array_map(function ($img) {
                    return str_starts_with($img, 'http') ? $img : asset('storage/' . $img);
                }, $rawGallery);
            }
        }

        $rawCity = $pharmacy && $pharmacy->city ? $pharmacy->city : 'Erbil';
        $defaultLocCkb = 'هەولێر، شەقامی ١٠٠ مەتری';
        $defaultLocKmr = 'هەولێر، جادەیا ١٠٠ مەتری';
        $defaultLocAr = 'أربيل، شارع ١٠٠ متر';
        $defaultLocEn = 'Erbil, 100m Street';

        $locCkb = ($pharmacy && $pharmacy->location) ? $pharmacy->location : $defaultLocCkb;
        $locKmr = ($pharmacy && $pharmacy->location_kmr) ? $pharmacy->location_kmr : $defaultLocKmr;
        $locAr = ($pharmacy && $pharmacy->location_ar) ? $pharmacy->location_ar : $defaultLocAr;
        $locEn = ($pharmacy && $pharmacy->location_en) ? $pharmacy->location_en : $defaultLocEn;
        $selectedLocation = ApiLocale::pick(['ckb' => $locCkb, 'kmr' => $locKmr, 'ar' => $locAr, 'en' => $locEn], $lang, $locCkb);

        $defaultDeliveryTime = ApiLocale::pick([
            'ckb' => '٢٠-٣٠ خولەک',
            'kmr' => '٢٠-٣٠ خوولەک',
            'ar'  => '٢٠-٣٠ دقيقة',
            'en'  => '20-30 min',
        ], $lang);

        return [
            'id' => $user->id,
            'name' => ApiLocale::pickField($user, 'name', $lang, $user->name ?? ''),
            'name_ku' => $user->name,
            'name_kmr' => $user->name_kmr ?? $user->name,
            'name_ar' => $user->name_ar ?? $user->name,
            'name_en' => $user->name_en ?? $user->name,
            'email' => $user->email,
            'phone' => $pharmacy && $pharmacy->phone ? $pharmacy->phone : ($user->phone ?? '07501234567'),
            'address' => $selectedLocation,
            'location' => $selectedLocation,
            'location_ku' => $locCkb,
            'location_kmr' => $locKmr,
            'location_ar' => $locAr,
            'location_en' => $locEn,
            'city' => ApiLocale::cityName($rawCity, $lang),
            'city_ku' => ApiLocale::cityName($rawCity, 'ckb'),
            'city_kmr' => ApiLocale::cityName($rawCity, 'kmr'),
            'city_ar' => ApiLocale::cityName($rawCity, 'ar'),
            'city_en' => ApiLocale::cityName($rawCity, 'en'),
            'profile_image' => $image,
            'gallery_images' => $gallery,
            'delivery_fee' => $pharmacy && $pharmacy->delivery_fee !== null ? (double) $pharmacy->delivery_fee : 3000.0,
            'delivery_time' => ($pharmacy && $pharmacy->delivery_time && $lang === 'ckb') ? $pharmacy->delivery_time : $defaultDeliveryTime,
            'rating' => $pharmacy && $pharmacy->rating ? (double) $pharmacy->rating : 4.9,
            'total_reviews' => $pharmacy && $pharmacy->total_reviews ? (int) $pharmacy->total_reviews : 0,
            'is_open' => $pharmacy && $pharmacy->is_open !== null ? (bool) $pharmacy->is_open : true,
            'is_verified' => true,
            'facebook_url' => $pharmacy ? $pharmacy->facebook_url : null,
            'latitude' => $pharmacy && $pharmacy->latitude ? (double) $pharmacy->latitude : null,
            'longitude' => $pharmacy && $pharmacy->longitude ? (double) $pharmacy->longitude : null,
            'bio' => $pharmacy ? ApiLocale::pickField($pharmacy, 'bio', $lang, $pharmacy->bio ?? '') : null,
            'bio_ar' => $pharmacy?->bio_ar,
            'bio_en' => $pharmacy?->bio_en,
            'bio_kmr' => $pharmacy?->bio_kmr,
            'available_days' => $pharmacy ? $pharmacy->available_days : null,
        ];
    }

    /**
     * Get medications for a specific pharmacy with category & search filtering
     */
    public function medications(Request $request, $id)
    {
        $lang = ApiLocale::current($request);
        $query = Medication::where('user_id', $id)
            ->where('is_active', true);

        if ($request->filled('category')) {
            $category = trim((string) $request->query('category'));
            if (!in_array(mb_strtolower($category), ['all', 'هەمووی', 'هەمی', 'الكل'], true)) {
                $query->where(function ($q) use ($category) {
                    $q->where('category', $category)
                        ->orWhere('category_kmr', $category)
                        ->orWhere('category_ar', $category)
                        ->orWhere('category_en', $category);
                });
            }
        }

        if ($request->filled('search')) {
            $search = $request->query('search');
            $query->where(function ($q) use ($search) {
                $q->where('name', 'like', "%{$search}%")
                  ->orWhere('name_kmr', 'like', "%{$search}%")
                  ->orWhere('name_ar', 'like', "%{$search}%")
                  ->orWhere('name_en', 'like', "%{$search}%")
                  ->orWhere('description', 'like', "%{$search}%")
                  ->orWhere('description_kmr', 'like', "%{$search}%")
                  ->orWhere('description_ar', 'like', "%{$search}%")
                  ->orWhere('description_en', 'like', "%{$search}%");
            });
        }

        $medications = $query->orderBy('id', 'asc')->get();

        $medications->transform(function ($medication) use ($lang) {
            $medication->image_url = $medication->image_path
                ? (str_starts_with($medication->image_path, 'http') ? $medication->image_path : asset('storage/' . $medication->image_path))
                : null;
            $medication->localized_name = ApiLocale::pickField($medication, 'name', $lang, $medication->name ?? '');
            $medication->localized_description = ApiLocale::pickField($medication, 'description', $lang, $medication->description ?? '');
            $medication->localized_category = ApiLocale::pickField($medication, 'category', $lang, $medication->category ?? '');
            $medication->localized_badge = ApiLocale::pickField($medication, 'badge', $lang, $medication->badge ?? '');
            $medication->localized_dosage_form = ApiLocale::pickField($medication, 'dosage_form', $lang, $medication->dosage_form ?? '');
            return $medication;
        });

        return response()->json([
            'success' => true,
            'data' => $medications
        ]);
    }

    /**
     * Get offers for a specific pharmacy
     */
    public function offers(Request $request, $id)
    {
        $lang = ApiLocale::current($request);
        $offers = PharmacyOffer::where('user_id', $id)
            ->where('is_active', true)
            ->where(function ($query) {
                $query->whereNull('start_date')
                      ->orWhere('start_date', '<=', now());
            })
            ->where(function ($query) {
                $query->whereNull('end_date')
                      ->orWhere('end_date', '>=', now());
            })
            ->orderBy('id', 'desc')
            ->get();

        $offers->transform(function ($offer) use ($lang) {
            $offer->image_url = $offer->image_path
                ? (str_starts_with($offer->image_path, 'http') ? $offer->image_path : asset('storage/' . $offer->image_path))
                : null;
            $offer->localized_title = ApiLocale::pickField($offer, 'title', $lang, $offer->title ?? '');
            $offer->localized_description = ApiLocale::pickField($offer, 'description', $lang, $offer->description ?? '');
            return $offer;
        });

        return response()->json([
            'success' => true,
            'data' => $offers
        ]);
    }

    private function resolvePharmacyUser($id): User
    {
        $byUser = User::where('role', 'pharmacy')->find($id);
        if ($byUser) {
            return $byUser;
        }

        $pharmacy = Pharmacy::with('user')->find($id);
        if ($pharmacy && $pharmacy->user && $pharmacy->user->role === 'pharmacy') {
            return $pharmacy->user;
        }

        abort(404);
    }

    /**
     * Get reviews for a pharmacy
     */
    public function reviews($id)
    {
        $pharmacyUser = $this->resolvePharmacyUser($id);
        $pharmacy = $pharmacyUser->pharmacy;

        $reviews = PharmacyReview::with('user:id,name,name_kmr,name_ar,name_en,profile_image')
            ->where('pharmacy_id', $pharmacyUser->id)
            ->latest()
            ->get();

        $reviews->transform(function ($review) {
            if ($review->user && $review->user->profile_image) {
                $review->user->profile_image_url = str_starts_with($review->user->profile_image, 'http')
                    ? $review->user->profile_image
                    : asset('storage/' . $review->user->profile_image);
            }
            return $review;
        });

        $breakdown = [];
        foreach (range(5, 1) as $star) {
            $breakdown[$star] = PharmacyReview::where('pharmacy_id', $pharmacyUser->id)
                ->whereRaw('ROUND(rating) = ?', [$star])
                ->count();
        }

        $totalReviews = (int) ($pharmacy?->total_reviews ?? $reviews->count());

        return response()->json([
            'success' => true,
            'rating' => (float) ($pharmacy?->rating ?? 5.0),
            'total_reviews' => $totalReviews,
            'breakdown' => $breakdown,
            'data' => $reviews,
        ]);
    }

    /**
     * Store a new review for pharmacy
     */
    public function storeReview(Request $request, $id)
    {
        $lang = ApiLocale::current($request);
        $request->validate([
            'rating' => 'required|numeric|min:1|max:5',
            'comment' => 'nullable|string|max:1000',
        ]);

        $pharmacyUser = $this->resolvePharmacyUser($id);

        $userId = Auth::id();
        if (!$userId) {
            return response()->json([
                'success' => false,
                'message' => ApiLocale::pick([
                    'ckb' => 'تکایە سەرەتا بچۆ ژوورەوە',
                    'kmr' => 'هیڤیدارین ل دەستپێکێ بچۆ ژۆرڤە',
                    'ar'  => 'يرجى تسجيل الدخول أولاً',
                    'en'  => 'Please sign in first',
                ], $lang),
            ], 401);
        }

        $review = $this->upsertVisiblePatientReview(
            PharmacyReview::class,
            ['pharmacy_id' => $pharmacyUser->id, 'user_id' => $userId],
            ['rating' => $request->rating, 'comment' => $request->comment]
        );
        if ($review instanceof JsonResponse) {
            return $review;
        }

        // Recalculate pharmacy rating & total visible reviews
        $totalReviews = PharmacyReview::where('pharmacy_id', $pharmacyUser->id)->count();
        $avgRating = $totalReviews > 0
            ? (float) PharmacyReview::where('pharmacy_id', $pharmacyUser->id)->avg('rating')
            : 5.0;

        $pharmacy = $pharmacyUser->pharmacy;
        if ($pharmacy) {
            $pharmacy->rating = round($avgRating, 1);
            $pharmacy->total_reviews = $totalReviews;
            $pharmacy->save();
        }

        return response()->json([
            'success' => true,
            'message' => ApiLocale::pick([
                'ckb' => 'هەڵسەنگاندنەکەت بە سەرکەوتوویی تۆمارکرا',
                'kmr' => 'هەلسەنگاندنا تە ب سەرکەفتی هاتە تۆمارکرن',
                'ar'  => 'تم إرسال تقييمك بنجاح',
                'en'  => 'Review submitted successfully',
            ], $lang),
            'rating' => $pharmacy ? (float) $pharmacy->rating : round($avgRating, 1),
            'total_reviews' => $totalReviews,
            'data' => $review->load('user:id,name,name_kmr,name_ar,name_en,profile_image'),
        ], 201);
    }
}
