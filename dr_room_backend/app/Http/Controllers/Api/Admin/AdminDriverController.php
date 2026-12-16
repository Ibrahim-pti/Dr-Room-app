<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\AppNotification;
use App\Models\Driver;
use App\Models\Order;
use App\Models\User;
use App\Services\FcmService;
use App\Services\OtpService;
use App\Services\ProviderSlotService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

class AdminDriverController extends Controller
{
    public function index(Request $request)
    {
        $baseQuery = User::where('role', 'driver')->with(['driver']);

        $query = clone $baseQuery;

        if ($request->filled('search')) {
            $term = '%' . trim((string) $request->search) . '%';
            $query->where(function ($q) use ($term) {
                $q->where('name', 'like', $term)
                  ->orWhere('phone', 'like', $term)
                  ->orWhereHas('driver', function ($dq) use ($term) {
                      $dq->where('city', 'like', $term)
                         ->orWhere('neighborhood', 'like', $term)
                         ->orWhere('plate_number', 'like', $term);
                  });
            });
        }

        if ($request->filled('status') && $request->status !== 'all') {
            $query->where('status', $request->status);
        }

        if ($request->filled('duty_status') && $request->duty_status !== 'all') {
            $duty = $request->duty_status;
            $query->whereHas('driver', fn ($dq) => $dq->where('duty_status', $duty));
        }

        if ($request->filled('service_scope') && $request->service_scope !== 'all') {
            $scope = $request->service_scope;
            $query->whereHas('driver', fn ($dq) => $dq->where('service_scope', $scope));
        }

        $drivers = $query->orderByRaw("CASE status WHEN 'pending' THEN 0 WHEN 'approved' THEN 1 WHEN 'blocked' THEN 2 WHEN 'rejected' THEN 3 ELSE 4 END")
            ->orderByDesc('created_at')
            ->get()
            ->map(function ($u) {
                $d = $u->driver;
                $activeOrders = Order::where('assigned_driver_id', $u->id)
                    ->whereNotIn('status', ['completed', 'cancelled'])
                    ->where(function ($q) {
                        $q->whereNull('delivery_status')
                          ->orWhere('delivery_status', '!=', 'delivered');
                    })
                    ->orderByDesc('id')
                    ->get(['id', 'service_type', 'delivery_status', 'location_details']);

                $profile = $d?->resolvedFieldProfile() ?? [
                    'applicant_role' => 'phlebotomist',
                    'gender' => null,
                    'age' => null,
                    'neighborhood' => null,
                    'education_level' => null,
                    'experience_years' => null,
                    'clinical_skills' => [],
                    'languages' => [],
                    'work_history' => [],
                    'work_city' => null,
                    'service_areas' => null,
                    'availability_shift' => null,
                    'work_days' => null,
                    'willing_to_travel' => true,
                    'has_private_car' => false,
                    'profile_photo_url' => $u->avatar_url,
                    'vehicle_photo_url' => null,
                    'id_document_url' => null,
                    'certificate_url' => null,
                    'license_url' => null,
                    'cv_url' => null,
                ];

                $finance = $d ? $d->calculateFinancialSummary() : [
                    'earnings_reset_at' => null,
                    'today_deliveries' => 0,
                    'month_deliveries' => 0,
                    'today_earnings' => 0.0,
                    'total_deliveries' => 0,
                    'total_earnings' => 0.0,
                    'cash_today_count' => 0,
                    'cash_today_collected' => 0.0,
                    'cash_today_delivery_fee' => 0.0,
                    'cash_total_count' => 0,
                    'cash_total_collected' => 0.0,
                    'cash_total_delivery_fee' => 0.0,
                    'online_total_count' => 0,
                    'online_total_delivery_fee' => 0.0,
                    'lifetime_deliveries' => 0,
                    'lifetime_earnings' => 0.0,
                    'lifetime_cash_collected' => 0.0,
                ];

                return array_merge([
                    'id' => $u->id,
                    'driver_id' => $d?->id,
                    'name' => $u->name,
                    'phone' => $u->phone,
                    'status' => $u->status,
                    'avatar_url' => $u->avatar_url,
                    'city' => $d?->city ?? 'هەولێر',
                    'neighborhood' => $d?->neighborhood,
                    'age' => $d?->age,
                    'vehicle_type' => $d?->vehicle_type ?? 'motorcycle',
                    'plate_number' => $d?->plate_number,
                    'service_scope' => $d?->service_scope ?? 'both',
                    'duty_status' => $d?->duty_status ?? 'offline',
                    'current_lat' => $d?->current_lat,
                    'current_lng' => $d?->current_lng,
                    'last_location_at' => $d?->last_location_at?->toIso8601String(),
                    'last_seen_seconds' => $d?->last_location_at ? now()->diffInSeconds($d->last_location_at) : null,
                    'completed_deliveries' => $finance['total_deliveries'],
                    'total_earnings' => $finance['total_earnings'],
                    'rating' => (float) ($d?->rating ?? 5.0),
                    'active_orders_count' => $activeOrders->count(),
                    'active_orders' => $activeOrders->map(fn ($o) => [
                        'id' => $o->id,
                        'service_type' => $o->service_type,
                        'delivery_status' => $o->delivery_status,
                    ])->values(),
                    'created_at' => $u->created_at?->format('Y-m-d H:i'),
                ], $profile, $finance);
            })
            ->values();

        $allDrivers = User::where('role', 'driver')->with('driver')->get();

        return response()->json([
            'success' => true,
            'data' => $drivers,
            'meta' => [
                'total' => $allDrivers->count(),
                'pending_count' => $allDrivers->where('status', 'pending')->count(),
                'approved_count' => $allDrivers->where('status', 'approved')->count(),
                'blocked_count' => $allDrivers->whereIn('status', ['blocked', 'rejected'])->count(),
                'online_count' => $allDrivers->where('status', 'approved')->filter(fn ($u) => in_array($u->driver?->duty_status, ['available', 'busy'], true))->count(),
                'available_count' => $allDrivers->where('status', 'approved')->filter(fn ($u) => $u->driver?->duty_status === 'available')->count(),
                'busy_count' => $allDrivers->where('status', 'approved')->filter(fn ($u) => $u->driver?->duty_status === 'busy')->count(),
            ],
        ]);
    }

    public function liveMap()
    {
        $drivers = User::where('role', 'driver')
            ->where('status', 'approved')
            ->with('driver')
            ->get()
            ->map(function ($u) {
                $d = $u->driver;
                $profile = $d?->resolvedFieldProfile() ?? [];
                $activeOrder = Order::where('assigned_driver_id', $u->id)
                    ->whereNotIn('status', ['completed', 'cancelled'])
                    ->where(function ($q) {
                        $q->whereNull('delivery_status')
                          ->orWhere('delivery_status', '!=', 'delivered');
                    })
                    ->orderByDesc('id')
                    ->first();

                $loc = $activeOrder ? $activeOrder->resolvePatientLocation() : ['address' => '', 'lat' => null, 'lng' => null];

                return [
                    'id' => $u->id,
                    'name' => $u->name,
                    'phone' => $u->phone,
                    'avatar_url' => $u->avatar_url,
                    'city' => $d?->city ?? 'هەولێر',
                    'neighborhood' => $d?->neighborhood,
                    'age' => $d?->age,
                    'vehicle_type' => $d?->vehicle_type ?? 'motorcycle',
                    'plate_number' => $d?->plate_number,
                    'applicant_role' => $profile['applicant_role'] ?? 'phlebotomist',
                    'service_scope' => $profile['service_scope'] ?? ($d?->service_scope ?? 'both'),
                    'duty_status' => $d?->duty_status ?? 'offline',
                    'current_lat' => $d?->current_lat,
                    'current_lng' => $d?->current_lng,
                    'last_location_at' => $d?->last_location_at?->toIso8601String(),
                    'last_seen_seconds' => $d?->last_location_at ? now()->diffInSeconds($d->last_location_at) : null,
                    'completed_deliveries' => (int) ($d?->completed_deliveries ?? 0),
                    'active_order' => $activeOrder ? [
                        'id' => $activeOrder->id,
                        'service_type' => $activeOrder->service_type,
                        'delivery_status' => $activeOrder->delivery_status,
                        'dest_lat' => $loc['lat'],
                        'dest_lng' => $loc['lng'],
                        'dest_address' => $loc['address'],
                    ] : null,
                ];
            })
            ->values();

        return response()->json(['success' => true, 'data' => $drivers]);
    }

    public function store(Request $request)
    {
        $localPhone = OtpService::toLocalPhone((string) $request->phone);
        $request->merge(['phone' => $localPhone]);

        $request->validate([
            'name' => 'required|string|max:255',
            'phone' => 'required|string|max:25|unique:users,phone',
            'password' => 'required|string|min:6',
            'city' => 'nullable|string|max:100',
            'neighborhood' => 'nullable|string|max:150',
            'age' => 'nullable|integer|min:16|max:80',
            'personal_photo' => 'nullable|image|mimes:jpg,jpeg,png,webp|max:10240',
            'vehicle_type' => 'nullable|in:motorcycle,car,refrigerated_van',
            'plate_number' => 'nullable|string|max:50',
            'service_scope' => 'nullable|in:pharmacy,lab_sample,both',
        ]);

        $user = DB::transaction(function () use ($request, $localPhone) {
            $u = User::create([
                'name' => trim($request->name),
                'phone' => $localPhone,
                'password' => Hash::make($request->password),
                'role' => 'driver',
                'status' => 'approved',
            ]);

            $photoPath = null;
            if ($request->hasFile('personal_photo') && $request->file('personal_photo')->isValid()) {
                $photoPath = $request->file('personal_photo')->store("driver_photos/{$u->id}", 'public');
                $u->update(['profile_image' => $photoPath]);
            }

            $driverPayload = [
                'user_id' => $u->id,
                'city' => $request->city ?: 'هەولێر',
                'vehicle_type' => $request->vehicle_type ?: 'motorcycle',
                'plate_number' => $request->plate_number,
                'service_scope' => $request->service_scope ?: 'both',
                'duty_status' => 'offline',
            ];
            if (\Illuminate\Support\Facades\Schema::hasColumn('drivers', 'neighborhood') && $request->filled('neighborhood')) {
                $driverPayload['neighborhood'] = trim((string) $request->neighborhood);
            }
            if (\Illuminate\Support\Facades\Schema::hasColumn('drivers', 'age') && $request->filled('age')) {
                $driverPayload['age'] = (int) $request->age;
            }
            if (\Illuminate\Support\Facades\Schema::hasColumn('drivers', 'profile_photo_path') && $photoPath) {
                $driverPayload['profile_photo_path'] = $photoPath;
            }

            Driver::create($driverPayload);

            ProviderSlotService::seedFromDriverProfile($u->id, 'full_flex', 'daily', true);

            return $u;
        });

        return response()->json([
            'message' => 'کارمەندی گەیاندن بە سەرکەوتوویی زیادکرا',
            'user' => $user->load('driver'),
        ], 201);
    }

    public function approve($id)
    {
        $user = User::where('role', 'driver')->findOrFail($id);
        $user->update(['status' => 'approved']);
        $driver = Driver::firstOrCreate(['user_id' => $user->id]);
        $fp = $driver->resolvedFieldProfile();
        ProviderSlotService::seedFromDriverProfile(
            $user->id,
            $fp['availability_shift'] ?? 'full_flex',
            $fp['work_days'] ?? 'daily',
            true
        );

        try {
            $title = 'هەژماری گەیاندنەکەت پەسەندکرا 🎉';
            $titleKmr = 'هەژمارێ گەهاندنێ یێ تە هاتە پەسەندکرن 🎉';
            $titleAr = 'تمت الموافقة على حساب التوصيل 🎉';
            $titleEn = 'Driver Account Approved 🎉';
            $msg = 'پیرۆزە! ئێستا دەتوانیت بە ژمارەی مۆبایل و وشەی تێپەڕەکەت بچیتە ناو ئەپی دکتۆر ڕۆم.';
            $msgKmr = 'پیرۆزە! نوکە دشێی ب ژمارا مۆبایلێ و پەیڤا نهێنی بچییە د ناڤ ئەپا دکتۆر ڕۆم دا.';
            $msgAr = 'مبارك! يمكنك الآن الدخول إلى تطبيق دكتور روم برقم هاتفك وكلمة المرور.';
            $msgEn = 'Congrats! You can now sign in to Dr. Room with your phone number and password.';
            AppNotification::create([
                'user_id' => $user->id,
                'title' => $title,
                'title_kmr' => $titleKmr,
                'title_ar' => $titleAr,
                'title_en' => $titleEn,
                'message' => $msg,
                'message_kmr' => $msgKmr,
                'message_ar' => $msgAr,
                'message_en' => $msgEn,
                'type' => 'system',
                'data' => ['target' => 'driver_dashboard'],
                'is_read' => false,
            ]);

            app(FcmService::class)->sendLocalizedToUsers(
                [$user->id],
                ['ckb' => $title, 'kmr' => $titleKmr, 'ar' => $titleAr, 'en' => $titleEn],
                ['ckb' => $msg, 'kmr' => $msgKmr, 'ar' => $msgAr, 'en' => $msgEn],
                ['target' => 'driver_dashboard', 'type' => 'driver_approved']
            );
        } catch (\Throwable $e) {}

        $smsSent = false;
        $smsError = null;
        try {
            $smsText = "سڵاو {$user->name}، پیرۆزە! هەژماری کارمەندی گەیاندنەکەت لە DrRoom پەسەندکرا. ئێستا دەتوانیت بە ژمارەی مۆبایل و وشەی تێپەڕەکەت بچیتە ناو ئەپەکە.";
            $smsSent = OtpService::sendCustomMessage(
                (string) $user->phone,
                $smsText,
                null,
                $smsError
            );
        } catch (\Throwable $e) {
            $smsError = $e->getMessage();
        }

        return response()->json([
            'message' => 'کارمەندی گەیاندن پەسەندکرا',
            'sms_sent' => $smsSent,
            'sms_error' => $smsSent ? null : $smsError,
            'user' => $user->load('driver'),
        ]);
    }

    public function reject($id)
    {
        $user = User::where('role', 'driver')->findOrFail($id);
        $user->update(['status' => 'blocked']);
        if ($user->driver) {
            $user->driver->update(['duty_status' => 'offline']);
        }

        return response()->json([
            'message' => 'داواکارییەکە ڕەتکرایەوە',
            'user' => $user->load('driver'),
        ]);
    }

    public function toggleBlock($id)
    {
        $user = User::where('role', 'driver')->findOrFail($id);
        $isBlocked = in_array($user->status, ['blocked', 'rejected'], true);
        $newStatus = $isBlocked ? 'approved' : 'blocked';
        $user->update(['status' => $newStatus]);

        if ($newStatus === 'blocked' && $user->driver) {
            $user->driver->update(['duty_status' => 'offline']);
        }

        return response()->json([
            'message' => $newStatus === 'blocked' ? 'کارمەند بلۆککرا' : 'کارمەند چالاککرایەوە',
            'status' => $newStatus,
        ]);
    }

    public function show(Request $request, $id)
    {
        $user = User::where('role', 'driver')->with('driver')->findOrFail($id);
        $driver = $user->driver ?: Driver::firstOrCreate(['user_id' => $user->id]);
        $finance = $driver->calculateFinancialSummary(
            $request->query('month'),
            $request->query('day')
        );
        $selectedMonth = $finance['selected_month'];
        $selectedDay = $finance['selected_day'] ?? null;

        $deliveredOrders = Driver::completedOrdersForPeriod(
            $user->id,
            $selectedMonth,
            $selectedDay,
            ['patient']
        )
            ->map(function (Order $o) use ($driver) {
                $pd = is_array($o->patient_details)
                    ? $o->patient_details
                    : (json_decode((string) $o->patient_details, true) ?: []);
                $effectiveDt = Driver::orderEffectiveDate($o);
                return [
                    'id' => $o->id,
                    'order_number' => '#' . $o->id,
                    'service_type' => $o->service_type,
                    'is_lab' => $o->isLabService(),
                    'is_nursing' => $o->isNursingService(),
                    'patient_name' => $pd['name'] ?? ($o->patient?->name ?? 'نەخۆش'),
                    'patient_phone' => $pd['phone'] ?? ($o->patient?->phone ?? ''),
                    'total_price' => (float) $o->total_price,
                    'delivery_fee' => $o->resolveDeliveryFee(),
                    'payment_method' => $o->payment_method,
                    'is_cash' => Driver::isCashOrder($o),
                    'is_settled' => $driver->isOrderSettled($o),
                    'delivered_at' => $effectiveDt?->format('Y-m-d H:i'),
                    'delivered_date' => $effectiveDt?->format('Y-m-d'),
                    'delivered_weekday' => Driver::weekdayKurdish($effectiveDt),
                    'delivered_month' => $effectiveDt?->format('Y-m'),
                ];
            })
            ->values();

        return response()->json([
            'success' => true,
            'data' => [
                'driver' => array_merge([
                    'id' => $user->id,
                    'driver_id' => $driver->id,
                    'name' => $user->name,
                    'phone' => $user->phone,
                    'status' => $user->status,
                    'avatar_url' => $user->avatar_url,
                    'city' => $driver->city ?? 'هەولێر',
                    'neighborhood' => $driver->neighborhood,
                    'age' => $driver->age,
                    'vehicle_type' => $driver->vehicle_type ?? 'motorcycle',
                    'plate_number' => $driver->plate_number,
                    'service_scope' => $driver->service_scope ?? 'both',
                    'duty_status' => $driver->duty_status ?? 'offline',
                    'rating' => (float) ($driver->rating ?? 5.0),
                    'created_at' => $user->created_at?->format('Y-m-d H:i'),
                ], $driver->resolvedFieldProfile(), $finance),
                'finance' => $finance,
                'orders' => $deliveredOrders,
            ],
        ]);
    }

    public function resetEarnings($id)
    {
        $user = User::where('role', 'driver')->findOrFail($id);
        $driver = Driver::firstOrCreate(['user_id' => $user->id]);
        $before = $driver->calculateFinancialSummary();

        $driver->update([
            'earnings_reset_at' => now(),
        ]);

        try {
            $title = 'پارەی کاش پاکتاو و سفرکرایەوە ✅';
            $titleKmr = 'پارێ کاش هاتە پاکتاوکرن و سفرکرن ✅';
            $titleAr = 'تمت تصفية المبالغ النقدية ✅';
            $titleEn = 'Cash Balance Reset ✅';
            $msg = 'ئەدمین پارەی کاشی وەرگیراوی پاکتاوکرد و سفرکردەوە (داهات و ژمارەی کارەکانت وەک خۆیان پارێزراون).';
            $msgKmr = 'ئەدمینی پارێ کاش یێ وەرگرتی پاکتاوکر و سفرکر (داهات و ژمارا کارێن تە وەک خۆ پاراستی نە).';
            $msgAr = 'قام المشرف بتصفية المبالغ النقدية المستلمة (تبقى أرباحك وعدد طلباتك محفوظة كما هي).';
            $msgEn = 'Admin has settled and reset your collected cash balance (your delivery earnings remain intact).';
            AppNotification::create([
                'user_id' => $user->id,
                'title' => $title,
                'title_kmr' => $titleKmr,
                'title_ar' => $titleAr,
                'title_en' => $titleEn,
                'message' => $msg,
                'message_kmr' => $msgKmr,
                'message_ar' => $msgAr,
                'message_en' => $msgEn,
                'type' => 'system',
                'data' => ['target' => 'driver_dashboard'],
                'is_read' => false,
            ]);

            app(FcmService::class)->sendLocalizedToUsers(
                [$user->id],
                ['ckb' => $title, 'kmr' => $titleKmr, 'ar' => $titleAr, 'en' => $titleEn],
                ['ckb' => $msg, 'kmr' => $msgKmr, 'ar' => $msgAr, 'en' => $msgEn],
                ['target' => 'driver_dashboard', 'type' => 'driver_earnings_reset']
            );
        } catch (\Throwable $e) {}

        return response()->json([
            'success' => true,
            'message' => 'پارەی کاشی کارمەند سفرکرایەوە',
            'reset_before' => $before,
            'finance' => $driver->fresh()->calculateFinancialSummary(),
        ]);
    }
}
