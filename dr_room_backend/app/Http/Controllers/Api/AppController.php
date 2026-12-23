<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Support\ApiLocale;
use Illuminate\Http\Request;

use App\Models\Banner;
use App\Models\Article;
use App\Models\AppNotification;
use App\Models\Category;

class AppController extends Controller
{
    public function home(Request $request)
    {
        $lang = ApiLocale::current($request);

        $topDoctors = \App\Models\Doctor::whereHas('user', function($q) { $q->where('status', 'approved'); })
            ->whereNotNull('specialty')
            ->whereHas('services')
            ->whereHas('schedules')
            ->with(['user:id,name,name_kmr,name_en,name_ar,email', 'services' => fn ($q) => $q->where('is_active', true), 'schedules'])
            ->orderBy('rating', 'desc')
            ->take(5)
            ->get()
            ->map(function ($doc) use ($lang) {
                $arr = $doc->toArray();
                $arr['name'] = ApiLocale::pickField($doc->user, 'name', $lang, $doc->user->name ?? '');
                $arr['specialty'] = ApiLocale::pickField($doc, 'specialty', $lang, $doc->specialty ?? '');
                $arr['bio'] = ApiLocale::pickField($doc, 'bio', $lang, $doc->bio ?? '');
                $arr['clinic_name'] = ApiLocale::pickField($doc, 'clinic_name', $lang, $doc->clinic_name ?? '');
                $arr['address'] = ApiLocale::pickField($doc, 'address', $lang, $doc->address ?? '');
                return $arr;
            });

        $topNurses = \App\Models\Nurse::where('is_approved', true)
            ->with(['user:id,name,name_en,name_ar,name_kmr,email'])
            ->orderBy('rating', 'desc')
            ->take(6)
            ->get()
            ->map(function ($nurse) use ($lang) {
                $rawImg = $nurse->image_path ?: null;
                $imageUrl = null;
                if ($rawImg) {
                    $imageUrl = str_starts_with($rawImg, 'http') ? $rawImg : asset(ltrim($rawImg, '/'));
                }

                $rawName = trim((string) ($nurse->user->name ?? ''));
                $isAesha = strtolower($rawName) === 'aesha fatih';
                $nameKu = $isAesha ? 'عائشە فاتیح' : $rawName;
                $nameKmr = trim((string) ($nurse->user->name_kmr ?? '')) ?: ($isAesha ? 'عایشە فاتیح' : $nameKu);
                $nameEn = trim((string) ($nurse->user->name_en ?? '')) ?: $rawName;
                $nameAr = trim((string) ($nurse->user->name_ar ?? '')) ?: ($isAesha ? 'عائشة فاتح' : $rawName);

                $rawSpec = trim((string) ($nurse->specialty ?? ''));
                $isGeneral = str_contains(strtolower($rawSpec), 'general care');
                $specKu = $isGeneral ? 'چاودێری گشتی' : $rawSpec;
                $specKmr = trim((string) ($nurse->specialty_kmr ?? '')) ?: ($isGeneral ? 'چاڤدێریا گشتی' : $specKu);
                $specEn = trim((string) ($nurse->specialty_en ?? '')) ?: ($isGeneral ? 'General Care' : $rawSpec);
                $specAr = trim((string) ($nurse->specialty_ar ?? '')) ?: ($isGeneral ? 'رعاية عامة' : $rawSpec);

                $cityRaw = $nurse->city ?: 'Erbil';
                $cityMap = [
                    'ckb' => ApiLocale::cityName($cityRaw, 'ckb'),
                    'kmr' => ApiLocale::cityName($cityRaw, 'kmr'),
                    'ar'  => ApiLocale::cityName($cityRaw, 'ar'),
                    'en'  => ApiLocale::cityName($cityRaw, 'en'),
                ];

                return [
                    'id' => $nurse->id,
                    'name' => ApiLocale::pick(['ckb' => $nameKu, 'kmr' => $nameKmr, 'ar' => $nameAr, 'en' => $nameEn], $lang, $nameKu),
                    'name_ku' => $nameKu,
                    'name_ckb' => $nameKu,
                    'name_en' => $nameEn,
                    'name_ar' => $nameAr,
                    'name_kmr' => $nameKmr,
                    'specialty' => ApiLocale::pick(['ckb' => $specKu, 'kmr' => $specKmr, 'ar' => $specAr, 'en' => $specEn], $lang, $specKu),
                    'specialty_ku' => $specKu,
                    'specialty_ckb' => $specKu,
                    'specialty_kmr' => $specKmr,
                    'specialty_en' => $specEn,
                    'specialty_ar' => $specAr,
                    'bio' => ApiLocale::pickField($nurse, 'bio', $lang, $nurse->bio ?? ''),
                    'bio_en' => $nurse->bio_en ?? ($nurse->bio ?? ''),
                    'bio_ar' => $nurse->bio_ar ?? ($nurse->bio ?? ''),
                    'bio_kmr' => $nurse->bio_kmr ?? ($nurse->bio ?? ''),
                    'phone' => $nurse->phone ?? '',
                    'city' => $cityMap[$lang] ?? $cityMap['ckb'],
                    'city_ku' => $cityMap['ckb'],
                    'city_kmr' => $cityMap['kmr'],
                    'city_ar' => $cityMap['ar'],
                    'city_en' => $cityMap['en'],
                    'address' => ApiLocale::pickField($nurse, 'address', $lang, $nurse->address ?? ''),
                    'address_en' => $nurse->address_en ?? ($nurse->address ?? ''),
                    'address_ar' => $nurse->address_ar ?? ($nurse->address ?? ''),
                    'address_kmr' => $nurse->address_kmr ?? ($nurse->address ?? ''),
                    'latitude' => $nurse->latitude,
                    'longitude' => $nurse->longitude,
                    'service_type' => $nurse->service_type ?: 'home_nursing',
                    'image' => $imageUrl,
                    'profile_image' => $imageUrl,
                    'is_available' => (bool)($nurse->is_available ?? true),
                    'rating' => ($nurse->rating !== null) ? (float)$nurse->rating : 0.0,
                    'total_reviews' => (int)($nurse->total_reviews ?? 0),
                    'fee' => $nurse->fee,
                    'experience_years' => $nurse->experience_years ?? 5,
                    'completed_appointments' => $nurse->completed_appointments ?? 0,
                ];
            });

        $topPharmacies = \App\Models\User::where('role', 'pharmacy')
            ->where('status', 'approved')
            ->with('pharmacy')
            ->take(6)
            ->get()
            ->map(function ($user) use ($lang) {
                $pharmacy = $user->pharmacy;
                $rawImg = $pharmacy && $pharmacy->image_path ? $pharmacy->image_path : null;
                $image = null;
                if ($rawImg) {
                    $image = str_starts_with($rawImg, 'http') ? $rawImg : asset(ltrim($rawImg, '/'));
                }

                $rawCity = $pharmacy && !empty($pharmacy->city)
                    ? $pharmacy->city
                    : ($user->city ?? 'Erbil');
                $city = ApiLocale::cityName($rawCity, $lang);
                $locCkb = $pharmacy->location ?? $city;
                $locKmr = $pharmacy->location_kmr ?? $locCkb;
                $locAr = $pharmacy->location_ar ?? ApiLocale::cityName($rawCity, 'ar');
                $locEn = $pharmacy->location_en ?? ApiLocale::cityName($rawCity, 'en');

                $defaultDelivTime = ApiLocale::pick([
                    'ckb' => '٢٠-٣٠ خولەک',
                    'kmr' => '٢٠-٣٠ خوولەک',
                    'ar'  => '٢٠-٣٠ دقيقة',
                    'en'  => '20-30 min',
                ], $lang);
                $defaultHours = ApiLocale::pick([
                    'ckb' => '٢٤ کاتژمێر',
                    'kmr' => '٢٤ دەمژمێر',
                    'ar'  => '٢٤ ساعة',
                    'en'  => '24 Hours',
                ], $lang);

                return [
                    'id' => $user->id,
                    'name' => ApiLocale::pickField($user, 'name', $lang, $user->name ?? ''),
                    'name_ku' => $user->name,
                    'name_ckb' => $user->name,
                    'name_ar' => $user->name_ar ?? $user->name,
                    'name_en' => $user->name_en ?? $user->name,
                    'name_kmr' => $user->name_kmr ?? $user->name,
                    'email' => $user->email,
                    'phone' => $pharmacy && $pharmacy->phone ? $pharmacy->phone : ($user->phone ?? ''),
                    'city' => $city,
                    'city_ku' => ApiLocale::cityName($rawCity, 'ckb'),
                    'city_kmr' => ApiLocale::cityName($rawCity, 'kmr'),
                    'city_ar' => ApiLocale::cityName($rawCity, 'ar'),
                    'city_en' => ApiLocale::cityName($rawCity, 'en'),
                    'address' => ApiLocale::pick(['ckb' => $locCkb, 'kmr' => $locKmr, 'ar' => $locAr, 'en' => $locEn], $lang, $city),
                    'location' => $locCkb,
                    'location_kmr' => $locKmr,
                    'location_ar' => $locAr,
                    'location_en' => $locEn,
                    'bio' => $pharmacy ? ApiLocale::pickField($pharmacy, 'bio', $lang, $pharmacy->bio ?? '') : '',
                    'profile_image' => $image,
                    'rating' => $pharmacy && $pharmacy->rating !== null ? (double)$pharmacy->rating : 0.0,
                    'total_reviews' => $pharmacy && $pharmacy->total_reviews ? (int)$pharmacy->total_reviews : 0,
                    'delivery_fee' => $pharmacy && $pharmacy->delivery_fee !== null ? (double)$pharmacy->delivery_fee : 1500.0,
                    'delivery_time' => ($pharmacy && $pharmacy->delivery_time && $lang === 'ckb') ? $pharmacy->delivery_time : $defaultDelivTime,
                    'working_hours' => $pharmacy && $pharmacy->working_hours ? $pharmacy->working_hours : $defaultHours,
                    'is_open' => $pharmacy && $pharmacy->is_open !== null ? (bool)$pharmacy->is_open : true,
                ];
            });

        $topLabs = \App\Models\Lab::where('is_approved', true)
            ->with(['user:id,name,name_en,name_ar,name_kmr,email'])
            ->withCount(['tests', 'packages'])
            ->orderBy('rating', 'desc')
            ->take(6)
            ->get()
            ->map(function ($lab) use ($lang) {
                $rawImg = $lab->image_path ?: null;
                $imageUrl = 'assets/images/laboratory.jpg';
                if ($rawImg) {
                    $imageUrl = str_starts_with($rawImg, 'http') ? $rawImg : asset(ltrim($rawImg, '/'));
                }

                $ratingVal = ($lab->rating !== null) ? (float)$lab->rating : 0.0;
                $reviewsCount = ($lab->total_reviews !== null) ? (int)$lab->total_reviews : 0;
                $rawCity = $lab->city ?? 'Erbil';

                return [
                    'id' => $lab->user_id ?? $lab->id,
                    'lab_id' => $lab->id,
                    'name' => ApiLocale::pickField($lab->user, 'name', $lang, $lab->user->name ?? ($lab->name ?? '')),
                    'name_ku' => $lab->user->name ?? ($lab->name ?? ''),
                    'name_en' => $lab->user->name_en ?? ($lab->name_en ?? ($lab->user->name ?? '')),
                    'name_ar' => $lab->user->name_ar ?? ($lab->name_ar ?? ($lab->user->name ?? '')),
                    'name_kmr' => $lab->user->name_kmr ?? ($lab->name_kmr ?? ($lab->user->name ?? '')),
                    'city' => ApiLocale::cityName($rawCity, $lang),
                    'city_ku' => ApiLocale::cityName($rawCity, 'ckb'),
                    'city_kmr' => ApiLocale::cityName($rawCity, 'kmr'),
                    'city_ar' => ApiLocale::cityName($rawCity, 'ar'),
                    'city_en' => ApiLocale::cityName($rawCity, 'en'),
                    'location' => ApiLocale::pickField($lab, 'location', $lang, $lab->location ?? ''),
                    'location_ar' => $lab->location_ar ?? ($lab->location ?? ''),
                    'location_en' => $lab->location_en ?? ($lab->location ?? ''),
                    'location_kmr' => $lab->location_kmr ?? ($lab->location ?? ''),
                    'bio' => ApiLocale::pickField($lab, 'bio', $lang, $lab->bio ?? ''),
                    'bio_ar' => $lab->bio_ar ?? '',
                    'bio_en' => $lab->bio_en ?? '',
                    'bio_kmr' => $lab->bio_kmr ?? '',
                    'about_us' => ApiLocale::pickField($lab, 'about_us', $lang, $lab->about_us ?? ''),
                    'about_us_ar' => $lab->about_us_ar ?? '',
                    'about_us_en' => $lab->about_us_en ?? '',
                    'about_us_kmr' => $lab->about_us_kmr ?? '',
                    'address' => ApiLocale::pickField($lab, 'location', $lang, $lab->location ?? ''),
                    'opening_hours' => $lab->opening_hours ?? '',
                    'home_sample_collection' => (bool)($lab->home_sample_collection ?? true),
                    'is_open' => (bool)($lab->is_approved ?? true),
                    'tests_count' => (int)($lab->tests_count ?? 0),
                    'packages_count' => (int)($lab->packages_count ?? 0),
                    'phone' => $lab->phone ?? ($lab->user->phone ?? ''),
                    'rating' => $ratingVal,
                    'total_reviews' => $reviewsCount,
                    'image' => $imageUrl,
                    'profile_image' => $imageUrl,
                ];
            });

        return response()->json([
            'banners' => Banner::activeVisible()->orderBy('sort_order')->orderByDesc('id')->get(),
            'categories' => Category::all(),
            'latest_articles' => Article::where('is_published', true)->latest()->take(5)->get(),
            'top_doctors' => $topDoctors,
            'top_nurses' => $topNurses,
            'top_labs' => $topLabs,
            'top_pharmacies' => $topPharmacies,
        ]);
    }

    public function banners()
    {
        return Banner::activeVisible()->orderBy('sort_order')->orderByDesc('id')->get();
    }

    public function articles()
    {
        return Article::where('is_published', true)->latest()->get();
    }

    public function notifications(Request $request = null)
    {
        $request = $request ?: request();
        $user = $request->user('sanctum') ?? auth('sanctum')->user();
        $userId = $user ? $user->id : null;
        $userRole = $user ? strtolower((string) $user->role) : 'patient';

        $items = AppNotification::activeVisible()
            ->where(function ($q) use ($userId) {
                $q->whereNull('user_id');
                if ($userId) {
                    $q->orWhere('user_id', $userId);
                }
            })
            ->latest()
            ->get();

        foreach ($items as $item) {
            $existing = is_array($item->data) ? $item->data : [];
            if (empty($existing['target'])) {
                $item->setAttribute('data', $this->inferNotificationData($item, $userRole));
            }
        }

        return $items;
    }

    private function inferNotificationData(AppNotification $item, string $userRole = 'patient'): array
    {
        $existing = is_array($item->data) ? $item->data : [];
        $type = strtolower(trim((string) $item->type));
        $haystack = implode(' ', array_filter([
            $item->title,
            $item->title_en,
            $item->title_ar,
            $item->message,
            $item->message_en,
            $item->message_ar,
        ]));
        $lower = mb_strtolower($haystack);

        // 1. Ticket notifications
        if (str_starts_with($type, 'ticket') || str_starts_with($type, 'support_ticket') || preg_match('/\b(TKT-[A-Z0-9-]+)\b/i', $haystack, $tktMatch)) {
            $ticketNumber = $tktMatch[1] ?? ($existing['ticket_number'] ?? null);
            return array_merge($existing, array_filter([
                'target' => in_array($userRole, ['admin', 'staff'], true) ? 'admin_ticket' : 'support_ticket',
                'ticket_number' => $ticketNumber,
            ], fn ($v) => $v !== null));
        }

        // 2. Lab results
        if ($type === 'lab_result' || $type === 'result' || str_contains($lower, 'ئەنجامی پشکنین') || str_contains($lower, 'lab test result') || str_contains($lower, 'نتائج تحاليلك') || str_contains($lower, 'نتيجة الفحص')) {
            preg_match('/#(\d+)/', $haystack, $ordMatch);
            return array_merge($existing, array_filter([
                'target' => 'lab_result',
                'category' => 'lab',
                'order_id' => isset($ordMatch[1]) ? (int) $ordMatch[1] : ($existing['order_id'] ?? null),
            ], fn ($v) => $v !== null));
        }

        // 3. Driver application alert for admins
        if ($type === 'new_driver_application' || str_contains($lower, 'تیمی پزیشکی گەڕۆک') || str_contains($lower, 'داواکاری پەیوەندیکردن')) {
            return array_merge($existing, ['target' => 'admin_drivers']);
        }

        // 4. Orders & deliveries
        $orderId = $existing['order_id'] ?? null;
        if (!$orderId && preg_match('/#(\d+)/', $haystack, $ordMatch)) {
            $orderId = (int) $ordMatch[1];
        }

        $serviceType = $existing['service_type'] ?? null;
        if (!$serviceType) {
            if (str_contains($lower, 'پەرستار') || str_contains($lower, 'تمريض') || str_contains($lower, 'nurs')) {
                $serviceType = 'nursing';
            } elseif (str_contains($lower, 'دەرمان') || str_contains($lower, 'صيدل') || str_contains($lower, 'دواء') || str_contains($lower, 'pharmac') || str_contains($lower, 'medic')) {
                $serviceType = 'pharmacy';
            } elseif (str_contains($lower, 'تاقیگە') || str_contains($lower, 'مختبر') || str_contains($lower, 'عينة') || str_contains($lower, 'نموونە') || str_contains($lower, 'lab')) {
                $serviceType = 'lab';
            }
        }

        if (str_starts_with($type, 'driver_')) {
            return array_merge($existing, array_filter([
                'target' => 'driver_orders',
                'order_id' => $orderId,
                'service_type' => $serviceType,
            ], fn ($v) => $v !== null));
        }

        if ($orderId || str_starts_with($type, 'order') || str_contains($lower, 'داواکاری') || str_contains($lower, 'الطلب') || str_contains($lower, 'طلبك') || str_contains($lower, 'order')) {
            $target = in_array($userRole, ['admin', 'staff'], true) ? 'admin_orders' : 'order_details';
            return array_merge($existing, array_filter([
                'target' => $target,
                'order_id' => $orderId,
                'service_type' => $serviceType,
            ], fn ($v) => $v !== null));
        }

        // 5. Appointments
        if (in_array($type, ['calendar', 'appointment'], true) || str_contains($lower, 'چاوپێکەوتن') || str_contains($lower, 'موعد') || str_contains($lower, 'appointment')) {
            return array_merge($existing, ['target' => 'appointment']);
        }

        return $existing;
    }

    public function markNotificationsRead(Request $request)
    {
        $user = $request->user('sanctum') ?? auth('sanctum')->user();
        if ($user) {
            AppNotification::where('user_id', $user->id)->update(['is_read' => true]);
        }
        return response()->json([
            'message' => ApiLocale::pick([
                'ckb' => 'هەموو ئاگادارکردنەوەکان وەک خوێندراوە دیاریکران',
                'kmr' => 'هەمی ئاگەهداری وەک خواندی هاتنە دیارکرن',
                'ar'  => 'تم تحديد جميع الإشعارات كمقروءة',
                'en'  => 'All notifications marked as read',
            ], ApiLocale::current($request)),
        ]);
    }

    public function markSingleNotificationRead(Request $request, $id)
    {
        $user = $request->user('sanctum') ?? auth('sanctum')->user();
        if ($user) {
            AppNotification::where('id', $id)
                ->where('user_id', $user->id)
                ->update(['is_read' => true]);
        }
        return response()->json([
            'message' => ApiLocale::pick([
                'ckb' => 'ئاگادارکردنەوەکە خوێندرایەوە',
                'kmr' => 'ئاگەهداری هاتە خواندن',
                'ar'  => 'تم تحديد الإشعار كمقروء',
                'en'  => 'Notification marked as read',
            ], ApiLocale::current($request)),
        ]);
    }

    public function deleteNotification(Request $request, $id)
    {
        $user = $request->user('sanctum') ?? auth('sanctum')->user();
        if ($user) {
            AppNotification::where('id', $id)->where('user_id', $user->id)->delete();
        }
        return response()->json(null, 204);
    }


    public function doctors(Request $request)
    {
        $query = \App\Models\Doctor::whereHas('user', function($q) { $q->where('status', 'approved'); })
            ->whereNotNull('specialty')
            ->whereHas('services')
            ->whereHas('schedules')
            ->with(['user:id,name,name_kmr,name_en,name_ar,email', 'services' => fn ($q) => $q->where('is_active', true), 'schedules']);

        if ($request->filled('specialty')) {
            $term = trim((string) $request->specialty);
            $query->where(function ($q) use ($term) {
                $q->where('specialty', 'like', "%{$term}%")
                    ->orWhere('specialty_en', 'like', "%{$term}%")
                    ->orWhere('specialty_ar', 'like', "%{$term}%")
                    ->orWhere('specialty_kmr', 'like', "%{$term}%");
            });
        }

        return $query->get();
    }

    public function doctor($id)
    {
        $relations = ['user:id,name,name_kmr,name_en,name_ar,email', 'services' => fn ($q) => $q->where('is_active', true), 'schedules'];
        $doctor = \App\Models\Doctor::with($relations)->find($id)
            ?? \App\Models\Doctor::with($relations)->where('user_id', $id)->firstOrFail();

        return response()->json($doctor);
    }
}
