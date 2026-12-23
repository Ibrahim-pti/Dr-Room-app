<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AppNotification;
use App\Models\Driver;
use App\Models\Order;
use App\Models\User;
use App\Services\DriverDispatchService;
use App\Services\FcmService;
use App\Services\OrderNotificationService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;

class DriverController extends Controller
{
    public function __construct(private readonly DriverDispatchService $dispatch) {}

    public function dashboard(Request $request)
    {
        $lang = \App\Support\ApiLocale::current($request);
        $user = $request->user() ?: Auth::user();
        $driver = Driver::firstOrCreate(['user_id' => $user->id]);

        $withRelations = ['items', 'patient.emrRecord', 'assignedPharmacy.pharmacy', 'assignedLab.lab', 'assignedNurse.nurse', 'staffReplyAuthor', 'visitReport'];

        $activeOrders = Order::where('assigned_driver_id', $user->id)
            ->whereNotIn('status', ['completed', 'cancelled'])
            ->where(function ($q) {
                $q->whereNull('delivery_status')
                  ->orWhere('delivery_status', '!=', 'delivered');
            })
            ->with($withRelations)
            ->orderByRaw("CASE WHEN delivery_status = 'assigned' THEN 0 ELSE 1 END")
            ->orderByDesc('driver_assigned_at')
            ->orderByDesc('id')
            ->get()
            ->map(fn ($o) => $this->formatDriverOrder($o, $driver, $lang))
            ->values();

        $finance = $driver->calculateFinancialSummary(
            $request->query('month'),
            $request->query('day'),
            $lang
        );
        $selectedMonth = $finance['selected_month'];
        $selectedDay = $finance['selected_day'] ?? null;

        $completedOrders = Driver::completedOrdersForPeriod(
            $user->id,
            $selectedMonth,
            $selectedDay,
            $withRelations
        )
            ->map(fn ($o) => $this->formatDriverOrder($o, $driver, $lang))
            ->values();

        $fieldProfile = $driver->resolvedFieldProfile();
        $isMobileNurse = in_array($fieldProfile['applicant_role'] ?? '', ['mobile_nurse', 'both'], true);

        // Fallback unassigned delivery pool (plus unassigned nursing requests for mobile nurses)
        $poolQuery = Order::whereNull('assigned_driver_id')
            ->whereIn('status', ['pending', 'processing', 'accepted', 'confirmed', 'approved', 'in_progress'])
            ->with($withRelations)
            ->orderByDesc('id');

        $poolQuery->where(function ($outer) use ($driver, $isMobileNurse) {
            if ($driver->service_scope === 'pharmacy') {
                $outer->where(function ($q) {
                    $q->where('service_type', 'like', '%pharmac%')
                      ->orWhere('service_type', 'like', '%medic%')
                      ->orWhere('service_type', 'like', '%دەرمان%');
                });
            } elseif ($driver->service_scope === 'lab_sample') {
                $outer->where(function ($q) {
                    $q->where('service_type', 'like', '%lab%')
                      ->orWhere('service_type', 'like', '%تاقیگە%');
                });
            } else {
                $outer->where(function ($q) {
                    $q->where('service_type', 'like', '%pharmac%')
                      ->orWhere('service_type', 'like', '%lab%')
                      ->orWhere('service_type', 'like', '%medic%')
                      ->orWhere('service_type', 'like', '%تاقیگە%')
                      ->orWhere('service_type', 'like', '%دەرمان%');
                });
            }
            if ($isMobileNurse) {
                $outer->orWhere(function ($nq) {
                    $nq->whereNull('assigned_nurse_id')->forNursing();
                });
            }
        });

        $availableOrders = $poolQuery->take(50)->get()
            ->filter(function ($o) use ($user, $isMobileNurse) {
                if (in_array((int) $user->id, $this->dispatch->getDeclinedDriverIds($o), true)) {
                    return false;
                }
                if ($o->isNursingService() && empty($o->assigned_nurse_id)) {
                    return $isMobileNurse;
                }
                return $o->needsDeliveryDriver();
            })
            ->sortBy(fn ($o) => $this->dispatch->distanceForDriver($o, $driver) ?? 999999.0)
            ->take(25)
            ->map(fn ($o) => $this->formatDriverOrder($o, $driver, $lang))
            ->values();

        $unreadNotifications = AppNotification::where('user_id', $user->id)
            ->where('is_read', false)
            ->count();

        return response()->json([
            'data' => [
                'driver' => array_merge([
                    'id' => $driver->id,
                    'user_id' => $user->id,
                    'name' => \App\Support\ApiLocale::pickField($user, 'name', $lang, $user->name ?? ''),
                    'name_ku' => $user->name,
                    'name_kmr' => $user->name_kmr ?? $user->name,
                    'name_ar' => $user->name_ar ?? $user->name,
                    'name_en' => $user->name_en ?? $user->name,
                    'phone' => $user->phone,
                    'avatar_url' => $user->avatar_url,
                    'city' => \App\Support\ApiLocale::cityName($driver->city, $lang),
                    'vehicle_type' => $driver->vehicle_type,
                    'plate_number' => $driver->plate_number,
                    'service_scope' => $driver->service_scope,
                    'duty_status' => $driver->duty_status,
                    'current_lat' => $driver->current_lat,
                    'current_lng' => $driver->current_lng,
                    'last_location_at' => $driver->last_location_at?->toIso8601String(),
                    'rating' => (float) $driver->rating,
                    'completed_deliveries' => $finance['total_deliveries'],
                    'total_earnings' => $finance['total_earnings'],
                    'earnings_reset_at' => $finance['earnings_reset_at'],
                ], $driver->resolvedFieldProfile()),
                'stats' => array_merge([
                    'active_count' => $activeOrders->count(),
                    'available_count' => $availableOrders->count(),
                    'unread_notifications' => $unreadNotifications,
                    'is_on_shift' => \App\Services\ProviderSlotService::isOnShift($user->id),
                    'upcoming_scheduled_count' => \App\Services\ProviderSlotService::upcoming($user->id, 'driver', 7)->count(),
                ], $finance),
                'active_orders' => $activeOrders,
                'available_orders' => $availableOrders,
                'completed_orders' => $completedOrders,
            ],
        ]);
    }

    public function updateDuty(Request $request)
    {
        $request->validate([
            'duty_status' => 'required|in:available,offline',
        ]);

        $user = $request->user();
        $driver = Driver::firstOrCreate(['user_id' => $user->id]);

        if ($request->duty_status === 'offline') {
            $activeAccepted = Order::where('assigned_driver_id', $user->id)
                ->whereNotIn('status', ['completed', 'cancelled'])
                ->whereIn('delivery_status', ['accepted', 'picked_up', 'on_the_way', 'arrived'])
                ->count();

            if ($activeAccepted > 0) {
                return response()->json([
                    'message' => 'تکایە سەرەتا گەیاندنە چالاکەکان تەواو بکە پێش ئەوەی ئۆفلاین بیت.',
                ], 422);
            }

            // Release any pending unaccepted offers and immediately pass to next nearest driver
            $pendingOffers = Order::where('assigned_driver_id', $user->id)
                ->whereNotIn('status', ['completed', 'cancelled'])
                ->where('delivery_status', 'assigned')
                ->get();

            $driver->duty_status = 'offline';
            $driver->save();

            foreach ($pendingOffers as $offered) {
                $this->dispatch->recordDeclinedDriver($offered, $user->id);
                $offered->assigned_driver_id = null;
                $offered->delivery_status = 'unassigned';
                $offered->driver_assigned_at = null;
                $offered->save();
                $this->dispatch->dispatchNearest($offered);
            }
        } else {
            $driver->duty_status = $request->duty_status;
            $driver->save();
            $this->dispatch->autoAssignWaitingOrdersForDriver($user, $driver);
        }

        return response()->json([
            'message' => $driver->duty_status === 'available'
                ? 'ئێستا ئامادەیت بۆ وەرگرتنی داواکاری'
                : 'دۆخەکەت گۆڕدرا بۆ ئۆفلاین',
            'duty_status' => $driver->duty_status,
        ]);
    }

    public function updateLocation(Request $request)
    {
        $request->validate([
            'lat' => 'required|numeric|between:-90,90',
            'lng' => 'required|numeric|between:-180,180',
            'speed' => 'nullable|numeric|min:0',
            'heading' => 'nullable|numeric|between:0,360',
        ]);

        $user = $request->user();
        $driver = Driver::firstOrCreate(['user_id' => $user->id]);

        $prevLat = $driver->current_lat !== null ? (float) $driver->current_lat : null;
        $prevLng = $driver->current_lng !== null ? (float) $driver->current_lng : null;
        $newLat = (float) $request->lat;
        $newLng = (float) $request->lng;

        $movedMeters = ($prevLat !== null && $prevLng !== null)
            ? DriverDispatchService::distanceKm($prevLat, $prevLng, $newLat, $newLng) * 1000.0
            : null;
        $speedMps = is_numeric($request->input('speed')) ? (float) $request->input('speed') : 0.0;
        $isMoving = $speedMps >= 1.4 || ($movedMeters !== null && $movedMeters >= 45.0);

        $driver->update([
            'current_lat' => $newLat,
            'current_lng' => $newLng,
            'last_location_at' => now(),
        ]);

        if ($driver->duty_status === 'available') {
            $this->dispatch->autoAssignWaitingOrdersForDriver($user, $driver);
        }

        $autoUpdates = $this->evaluateAutoGeofences($user, $newLat, $newLng, $isMoving);

        return response()->json([
            'success' => true,
            'last_location_at' => $driver->last_location_at?->toIso8601String(),
            'auto_updates' => $autoUpdates,
        ]);
    }

    /**
     * Talabat-style automatic proximity state transitions when the courier/staff
     * moves along the route and approaches pickup or the patient's destination.
     */
    private function evaluateAutoGeofences(User $user, float $dLat, float $dLng, bool $isMoving): array
    {
        $orders = Order::where('assigned_driver_id', $user->id)
            ->whereNotIn('status', ['completed', 'cancelled'])
            ->whereIn('delivery_status', ['accepted', 'picked_up', 'on_the_way'])
            ->with(['assignedPharmacy.pharmacy', 'assignedLab.lab'])
            ->get();

        $updates = [];

        foreach ($orders as $order) {
            $oldStage = (string) $order->delivery_status;
            $isLab = $order->isLabService();

            $pickupLat = null;
            $pickupLng = null;
            if ($isLab && $order->assignedLab?->lab) {
                $l = $order->assignedLab->lab;
                $pickupLat = is_numeric($l->latitude) ? (float) $l->latitude : null;
                $pickupLng = is_numeric($l->longitude) ? (float) $l->longitude : null;
            } elseif ($order->assignedPharmacy?->pharmacy) {
                $p = $order->assignedPharmacy->pharmacy;
                $pickupLat = is_numeric($p->latitude) ? (float) $p->latitude : null;
                $pickupLng = is_numeric($p->longitude) ? (float) $p->longitude : null;
            }

            $patientLoc = $order->resolvePatientLocation();
            $patientLat = $patientLoc['lat'];
            $patientLng = $patientLoc['lng'];

            $distToPickupM = ($pickupLat !== null && $pickupLng !== null)
                ? DriverDispatchService::distanceKm($dLat, $dLng, $pickupLat, $pickupLng) * 1000.0
                : null;
            $distToPatientM = ($patientLat !== null && $patientLng !== null)
                ? DriverDispatchService::distanceKm($dLat, $dLng, $patientLat, $patientLng) * 1000.0
                : null;

            $nextStage = null;

            if ($isLab) {
                if ($order->driver_picked_up_at === null) {
                    if (in_array($oldStage, ['accepted', 'on_the_way'], true) && $distToPatientM !== null && $distToPatientM <= 150.0) {
                        $nextStage = 'arrived';
                    } elseif ($oldStage === 'accepted' && $isMoving && ($distToPatientM === null || $distToPatientM > 150.0)) {
                        $nextStage = 'on_the_way';
                    }
                } else {
                    if (in_array($oldStage, ['picked_up', 'on_the_way'], true) && $distToPickupM !== null && $distToPickupM <= 150.0) {
                        $nextStage = 'arrived';
                    } elseif ($oldStage === 'picked_up' && (($distToPatientM === null && $isMoving) || ($distToPatientM !== null && $distToPatientM > 200.0))) {
                        $nextStage = 'on_the_way';
                    }
                }
            } else {
                if ($oldStage === 'accepted') {
                    if ($distToPickupM !== null) {
                        if ($distToPickupM <= 150.0 && ($distToPatientM === null || $distToPatientM > 150.0)) {
                            $nextStage = 'picked_up';
                        } elseif ($distToPatientM !== null && $distToPatientM <= 150.0) {
                            $nextStage = 'arrived';
                        }
                    } else {
                        if ($distToPatientM !== null && $distToPatientM <= 150.0) {
                            $nextStage = 'arrived';
                        } elseif ($isMoving && $distToPatientM !== null && $distToPatientM > 150.0) {
                            $nextStage = 'on_the_way';
                        }
                    }
                } elseif ($oldStage === 'picked_up') {
                    if ($distToPatientM !== null && $distToPatientM <= 150.0) {
                        $nextStage = 'arrived';
                    } elseif (($distToPickupM !== null && $distToPickupM > 200.0) || ($distToPickupM === null && $isMoving)) {
                        $nextStage = 'on_the_way';
                    }
                } elseif ($oldStage === 'on_the_way') {
                    if ($distToPatientM !== null && $distToPatientM <= 150.0) {
                        $nextStage = 'arrived';
                    }
                }
            }

            if ($nextStage !== null && $nextStage !== $oldStage) {
                $order->delivery_status = $nextStage;
                if ($nextStage === 'picked_up' && $order->driver_picked_up_at === null) {
                    $order->driver_picked_up_at = now();
                }
                if ($order->status === 'pending') {
                    $order->status = 'processing';
                }
                $order->save();

                OrderNotificationService::notifyDeliveryStage($order->fresh(), $nextStage);

                $updates[] = [
                    'order_id' => $order->id,
                    'from' => $oldStage,
                    'to' => $nextStage,
                ];
            }
        }

        return $updates;
    }

    public function claimOrder(Request $request, $id)
    {
        $request->validate([
            'staff_reply' => 'nullable|string|max:1500',
        ]);

        $user = $request->user();
        $driver = Driver::firstOrCreate(['user_id' => $user->id]);

        if ($driver->duty_status === 'offline') {
            return response()->json([
                'message' => 'تکایە سەرەتا دۆخەکەت بکەرە ئۆنلاین (ئامادە) پێش وەرگرتنی داواکاری.',
            ], 422);
        }

        $isMobileNurse = in_array($driver->resolvedFieldProfile()['applicant_role'] ?? '', ['mobile_nurse', 'both'], true);
        $replyText = trim((string) $request->input('staff_reply', ''));

        $claimed = DB::transaction(function () use ($id, $user, $driver, $isMobileNurse, $replyText) {
            $order = Order::where('id', $id)->lockForUpdate()->firstOrFail();

            if ($order->assigned_driver_id !== null && (int) $order->assigned_driver_id !== (int) $user->id) {
                return null;
            }
            $isNursingPool = $isMobileNurse && $order->isNursingService();
            if ($isNursingPool && $order->assigned_nurse_id !== null && (int) $order->assigned_nurse_id !== (int) $user->id) {
                return null;
            }
            if (in_array($order->status, ['completed', 'cancelled'], true) || (!$order->needsDeliveryDriver() && !$isNursingPool)) {
                return false;
            }

            $order->assigned_driver_id = $user->id;
            $newlyAssignedNurse = false;
            if ($isNursingPool && $order->assigned_nurse_id === null) {
                $order->assigned_nurse_id = $user->id;
                $newlyAssignedNurse = true;
            }
            $order->delivery_status = 'accepted';
            $order->driver_assigned_at = $order->driver_assigned_at ?? now();
            if ($order->delivery_fee <= 0) {
                $order->delivery_fee = $order->resolveDeliveryFee();
            }
            if ($order->status === 'pending') {
                $order->status = 'processing';
            }
            if ($isNursingPool && $replyText !== '') {
                $order->staff_reply = $replyText;
                $order->staff_reply_at = now();
                $order->staff_reply_by = $user->id;
            }
            $order->save();
            if ($newlyAssignedNurse) {
                \App\Services\CommissionService::applyRateToOrder($order);
            }

            $driver->update(['duty_status' => 'busy']);

            return $order;
        });

        if ($claimed === null) {
            return response()->json(['message' => 'ئەم داواکارییە پێشتر لەلایەن شۆفێرێکی ترەوە وەرگیراوە.'], 409);
        }
        if ($claimed === false) {
            return response()->json(['message' => 'ئەم داواکارییە چیتر بەردەست نییە یان بۆ دلیڤەری نییە.'], 422);
        }

        if ($claimed->isNursingService()) {
            OrderNotificationService::notifyStatusChanged($claimed->fresh(['assignedNurse', 'assignedDriver']), 'processing');
            if ($isMobileNurse && $replyText !== '') {
                OrderNotificationService::notifyStaffReply($claimed->fresh(['assignedNurse', 'staffReplyAuthor']), $replyText, $user);
            }
        } else {
            OrderNotificationService::notifyDeliveryStage($claimed, 'accepted');
        }

        return response()->json([
            'message' => 'داواکارییەکە بە سەرکەوتوویی وەرگیرا',
            'order' => $this->formatDriverOrder($claimed->fresh(['items', 'patient.emrRecord', 'assignedPharmacy.pharmacy', 'assignedLab.lab', 'assignedNurse.nurse', 'staffReplyAuthor', 'visitReport']), $driver),
        ]);
    }

    /**
     * Allow a mobile nurse / assigned field staff to send a visible reply to the patient's order or prescription.
     */
    public function replyOrder(Request $request, $id)
    {
        $request->validate([
            'staff_reply' => 'required|string|max:1500',
        ]);

        $user = $request->user();
        $lang = \App\Support\ApiLocale::current($request);
        $driver = Driver::firstOrCreate(['user_id' => $user->id]);
        $isMobileNurse = in_array($driver->resolvedFieldProfile()['applicant_role'] ?? '', ['mobile_nurse', 'both'], true);
        $replyText = trim((string) $request->input('staff_reply'));

        if ($replyText === '') {
            return response()->json([
                'message' => \App\Support\ApiLocale::pick([
                    'ckb' => 'تکایە وەڵامەکەت بنووسە.',
                    'kmr' => 'هیڤیە بەرسڤا خۆ بنڤیسە.',
                    'ar'  => 'يرجى كتابة الرد أولاً.',
                    'en'  => 'Please enter a reply.',
                ], $lang),
            ], 422);
        }

        $outcome = DB::transaction(function () use ($id, $user, $driver, $isMobileNurse, $replyText) {
            $order = Order::where('id', $id)->lockForUpdate()->firstOrFail();

            $isAssignedToMe = (int) $order->assigned_driver_id === (int) $user->id
                || (int) $order->assigned_nurse_id === (int) $user->id;
            $isOpenNursingPool = $isMobileNurse
                && $order->isNursingService()
                && $order->assigned_nurse_id === null
                && ($order->assigned_driver_id === null || (int) $order->assigned_driver_id === (int) $user->id);

            if (!$isAssignedToMe && !$isOpenNursingPool) {
                return null;
            }

            if (in_array($order->status, ['cancelled', 'rejected'], true)) {
                return false;
            }

            $newlyAssignedNurse = false;
            if ($isOpenNursingPool) {
                $order->assigned_driver_id = $user->id;
                $order->assigned_nurse_id = $user->id;
                $newlyAssignedNurse = true;
                if ($order->delivery_status === null || $order->delivery_status === 'unassigned') {
                    $order->delivery_status = 'accepted';
                    $order->driver_assigned_at = $order->driver_assigned_at ?? now();
                }
                if ($order->status === 'pending') {
                    $order->status = 'processing';
                }
            }

            $order->staff_reply = $replyText;
            $order->staff_reply_at = now();
            $order->staff_reply_by = $user->id;
            $order->save();

            if ($newlyAssignedNurse) {
                \App\Services\CommissionService::applyRateToOrder($order);
            }

            return $order;
        });

        if ($outcome === null) {
            return response()->json([
                'message' => \App\Support\ApiLocale::pick([
                    'ckb' => 'دەسەڵاتی وەڵامدانەوەی ئەم داواکارییەت نییە.',
                    'kmr' => 'دەستهەلاتا بەرسڤدانا ڤێ داخازێ ل دەڤ تە نینە.',
                    'ar'  => 'ليس لديك صلاحية للرد على هذا الطلب.',
                    'en'  => 'You are not authorized to reply to this order.',
                ], $lang),
            ], 403);
        }

        if ($outcome === false) {
            return response()->json([
                'message' => \App\Support\ApiLocale::pick([
                    'ckb' => 'ناتوانرێت وەڵام بۆ داواکاری هەڵوەشاوە بنێردرێت.',
                    'kmr' => 'نەشێت بەرسڤ بۆ داخازەکا هەلوەشاندی بهێتە فرێکرن.',
                    'ar'  => 'لا يمكن الرد على طلب ملغي.',
                    'en'  => 'Cannot reply to a cancelled order.',
                ], $lang),
            ], 422);
        }

        $freshOrder = $outcome->fresh(['items', 'patient.emrRecord', 'assignedPharmacy.pharmacy', 'assignedLab.lab', 'assignedNurse.nurse', 'staffReplyAuthor', 'visitReport']);
        OrderNotificationService::notifyStaffReply($freshOrder, $replyText, $user);

        return response()->json([
            'success' => true,
            'message' => \App\Support\ApiLocale::pick([
                'ckb' => 'وەڵامەکەت بە سەرکەوتوویی بۆ نەخۆش نێردرا',
                'kmr' => 'بەرسڤا تە ب سەرکەفتی بۆ نەخۆشی هاتە فرێکرن',
                'ar'  => 'تم إرسال ردك إلى المريض بنجاح',
                'en'  => 'Your reply has been sent to the patient',
            ], $lang),
            'order' => $this->formatDriverOrder($freshOrder, $driver, $lang),
        ]);
    }

    public function updateOrderStatus(Request $request, $id)
    {
        $request->validate([
            'delivery_status' => 'required|in:accepted,picked_up,on_the_way,arrived,delivered,rejected',
            'notes' => 'nullable|string|max:500',
        ]);

        $user = $request->user();
        $driver = Driver::firstOrCreate(['user_id' => $user->id]);
        $order = Order::where('id', $id)->where('assigned_driver_id', $user->id)->firstOrFail();

        if (in_array($order->status, ['completed', 'cancelled'], true) || $order->delivery_status === 'delivered') {
            return response()->json(['message' => 'ئەم داواکارییە پێشتر داخراوە.'], 422);
        }

        $next = $request->delivery_status;

        if ($next === 'rejected') {
            if (in_array($order->delivery_status, ['picked_up', 'on_the_way', 'arrived', 'delivered'], true)) {
                return response()->json(['message' => 'ناتوانرێت داواکارییەک ڕەتبکرێتەوە دوای وەرگرتنی.'], 422);
            }

            $this->dispatch->recordDeclinedDriver($order, $user->id);

            $order->assigned_driver_id = null;
            if ($order->isNursingService() && (int) $order->assigned_nurse_id === (int) $user->id) {
                $order->assigned_nurse_id = null;
            }
            $order->delivery_status = 'unassigned';
            $order->driver_assigned_at = null;
            $order->driver_notes = $request->notes;
            $order->save();

            Driver::syncDutyStatusForUser($user->id);

            // Automatically forward the declined order to the next nearest online driver
            $nextDriver = $this->dispatch->dispatchNearest($order);

            return response()->json([
                'message' => $nextDriver
                    ? 'داواکارییەکە ئاڕاستەی نزیکترین شۆفێری داهاتوو کرا'
                    : 'داواکارییەکە گەڕێندرایەوە بۆ لیستە بەردەستەکان',
            ]);
        }

        $result = DB::transaction(function () use ($id, $driver, $user, $next, $request) {
            $lockedOrder = Order::where('id', $id)
                ->where('assigned_driver_id', $user->id)
                ->lockForUpdate()
                ->firstOrFail();

            if (in_array($lockedOrder->status, ['completed', 'cancelled'], true) || $lockedOrder->delivery_status === 'delivered') {
                return null;
            }

            $lockedOrder->delivery_status = $next;
            if ($request->filled('notes')) {
                $lockedOrder->driver_notes = $request->notes;
            }

            if ($next === 'accepted') {
                $lockedOrder->driver_assigned_at = $lockedOrder->driver_assigned_at ?? now();
                if ($lockedOrder->status === 'pending') {
                    $lockedOrder->status = 'processing';
                }
            } elseif ($next === 'picked_up') {
                $lockedOrder->driver_picked_up_at = $lockedOrder->driver_picked_up_at ?? now();
                $lockedOrder->status = 'processing';
            } elseif (in_array($next, ['on_the_way', 'arrived'], true)) {
                $lockedOrder->status = 'processing';
            } elseif ($next === 'delivered') {
                $lockedOrder->finalizeDriverDelivery($driver);
            }

            $lockedOrder->save();

            Driver::syncDutyStatusForUser($user->id);

            return $lockedOrder;
        });

        if ($result === null) {
            return response()->json(['message' => 'ئەم داواکارییە پێشتر داخراوە.'], 422);
        }

        $order = $result;

        OrderNotificationService::notifyDeliveryStage($order->fresh(), $next);

        return response()->json([
            'message' => 'دۆخی گەیاندن نوێکرایەوە',
            'order' => $this->formatDriverOrder($order->fresh(['items', 'patient.emrRecord', 'assignedPharmacy.pharmacy', 'assignedLab.lab', 'assignedNurse.nurse', 'staffReplyAuthor', 'visitReport']), $driver),
        ]);
    }

    private function formatDriverOrder(Order $order, ?Driver $viewerDriver = null, ?string $locale = null): array
    {
        $lang = \App\Support\ApiLocale::normalize($locale) ?? \App\Support\ApiLocale::current();
        $patientDetails = is_array($order->patient_details)
            ? $order->patient_details
            : (json_decode((string) $order->patient_details, true) ?: []);

        $isLab = $order->isLabService();
        $isNursing = $order->isNursingService();

        $pickupName = '';
        $pickupPhone = '';
        $pickupAddress = '';
        $pickupLat = null;
        $pickupLng = null;

        if ($isNursing) {
            $pickupName = \App\Support\ApiLocale::serviceTypeLabel('nursing', $lang);
        } elseif ($isLab && $order->assignedLab) {
            $u = $order->assignedLab;
            $l = $u->lab;
            $pickupName = \App\Support\ApiLocale::pickField($u, 'name', $lang, \App\Support\ApiLocale::serviceTypeLabel('lab', $lang));
            $pickupPhone = filled($u->phone) ? $u->phone : ($l->phone ?? '');
            $pickupAddress = $l ? \App\Support\ApiLocale::pickField($l, 'location', $lang, $l->location ?? '') : '';
            $pickupLat = $l && $l->latitude !== null ? (float) $l->latitude : null;
            $pickupLng = $l && $l->longitude !== null ? (float) $l->longitude : null;
        } elseif ($order->assignedPharmacy) {
            $u = $order->assignedPharmacy;
            $p = $u->pharmacy;
            $pickupName = \App\Support\ApiLocale::pickField($u, 'name', $lang, \App\Support\ApiLocale::serviceTypeLabel('pharmacy', $lang));
            $pickupPhone = filled($u->phone) ? $u->phone : ($p->phone ?? '');
            $pickupAddress = $p ? \App\Support\ApiLocale::pickField($p, 'location', $lang, $p->location ?? '') : '';
            $pickupLat = $p && $p->latitude !== null ? (float) $p->latitude : null;
            $pickupLng = $p && $p->longitude !== null ? (float) $p->longitude : null;
        } else {
            // Fallback from item extra_data if order not yet accepted by specific provider user
            foreach ($order->items ?? [] as $item) {
                $ex = is_array($item->extra_data) ? $item->extra_data : (json_decode((string) $item->extra_data, true) ?: []);
                if (!empty($ex['pharmacy_name'])) { $pickupName = $ex['pharmacy_name']; break; }
                if (!empty($ex['lab_name'])) { $pickupName = $ex['lab_name']; break; }
            }
            if ($pickupName === '') {
                $pickupName = $isLab
                    ? \App\Support\ApiLocale::serviceTypeLabel('lab', $lang)
                    : \App\Support\ApiLocale::serviceTypeLabel('pharmacy', $lang);
            }
        }

        $loc = $order->resolvePatientLocation();
        $effectiveDt = Driver::orderEffectiveDate($order);
        $replyAuthor = $order->staffReplyAuthor ?? $order->assignedNurse;
        $replyAuthorName = $replyAuthor
            ? \App\Support\ApiLocale::pickField($replyAuthor, 'name', $lang)
            : null;
        $replyLocalAt = $order->staff_reply_at?->timezone('Asia/Baghdad');

        return [
            'id' => $order->id,
            'order_number' => '#' . $order->id,
            'service_type' => $order->service_type,
            'service_type_label' => \App\Support\ApiLocale::serviceTypeLabel($order->service_type, $lang),
            'is_lab' => $isLab,
            'is_nursing' => $isNursing,
            'assigned_nurse_id' => $order->assigned_nurse_id,
            'distance_km' => $this->dispatch->distanceForDriver($order, $viewerDriver),
            'status' => $order->status,
            'scheduled_at' => $order->scheduled_at?->format('Y-m-d H:i'),
            'scheduled_at_iso' => $order->scheduled_at
                ? \App\Services\ProviderSlotService::parseWallClock($order->scheduled_at)->toIso8601String()
                : null,
            'is_scheduled' => $order->scheduled_at !== null,
            'delivery_status' => $order->delivery_status ?? 'unassigned',
            'total_price' => (float) $order->total_price,
            'delivery_fee' => $order->resolveDeliveryFee(),
            'payment_method' => $order->payment_method,
            'is_cash' => Driver::isCashOrder($order),
            'payment_status' => $order->payment_status ?? 'pending',
            'driver_assigned_at' => $order->driver_assigned_at?->toIso8601String(),
            'driver_picked_up_at' => $order->driver_picked_up_at?->toIso8601String(),
            'driver_delivered_at' => $order->driver_delivered_at?->toIso8601String(),
            'delivered_at_display' => $effectiveDt?->format('Y-m-d H:i'),
            'delivered_date' => $effectiveDt?->format('Y-m-d'),
            'delivered_weekday' => Driver::weekdayKurdish($effectiveDt, $lang),
            'delivered_month' => $effectiveDt?->format('Y-m'),
            'is_settled' => $viewerDriver ? $viewerDriver->isOrderSettled($order) : false,
            'created_at' => $order->created_at?->toIso8601String(),
            'patient_id' => $order->patient_id,
            'pickup' => [
                'name' => $pickupName,
                'phone' => $pickupPhone,
                'address' => $pickupAddress,
                'lat' => $pickupLat,
                'lng' => $pickupLng,
            ],
            'patient' => [
                'name' => filled($patientDetails['name'] ?? null)
                    ? $patientDetails['name']
                    : ($order->patient ? \App\Support\ApiLocale::pickField($order->patient, 'name', $lang) : \App\Support\ApiLocale::pick(['ckb' => 'نەخۆش', 'kmr' => 'نەخۆش', 'ar' => 'مريض', 'en' => 'Patient'], $lang)),
                'phone' => filled($patientDetails['phone'] ?? null) ? $patientDetails['phone'] : ($order->patient?->phone ?? ''),
                'age' => $patientDetails['age'] ?? null,
                'gender' => $patientDetails['patient_gender'] ?? ($patientDetails['gender'] ?? null),
                'collection_method' => $patientDetails['collection_method'] ?? null,
                'address' => $loc['address'],
                'lat' => $loc['lat'],
                'lng' => $loc['lng'],
                'notes' => $loc['notes'],
            ],
            'patient_emr' => ($emr = $order->patient?->emrRecord) ? [
                'blood_type' => $emr->blood_type,
                'height_cm' => $emr->height_cm,
                'weight_kg' => $emr->weight_kg,
                'chronic_diseases' => $emr->chronic_diseases ?? [],
                'allergies' => $emr->allergies ?? [],
                'current_medications' => $emr->current_medications ?? [],
                'past_surgeries' => $emr->past_surgeries ?? [],
                'emergency_notes' => $emr->emergency_notes,
                'updated_at' => $emr->updated_at?->toIso8601String(),
            ] : null,
            'prescription_url' => $order->extractPrescriptionUrl(),
            'staff_reply' => filled($order->staff_reply) ? (string) $order->staff_reply : null,
            'staff_reply_at' => $order->staff_reply_at?->toIso8601String(),
            'staff_reply_at_display' => $replyLocalAt?->format('Y-m-d h:i A'),
            'staff_reply_by_name' => $replyAuthorName,
            'visit_report' => $order->visitReport?->toApiArray($lang),
            'items' => collect($order->items ?? [])->map(fn ($it) => [
                'name' => $it->item_name ?? $it->name ?? \App\Support\ApiLocale::pick(['ckb' => 'خزمەتگوزاری', 'kmr' => 'خزمەتگوزاری', 'ar' => 'خدمة', 'en' => 'Service'], $lang),
                'quantity' => (int) ($it->quantity ?? 1),
                'price' => (float) ($it->price ?? 0),
            ])->values(),
        ];
    }
}

