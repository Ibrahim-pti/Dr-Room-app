<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use App\Models\Order;
use App\Models\OrderItem;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;

class OrderController extends Controller
{
    public function index(Request $request)
    {
        $lang = \App\Support\ApiLocale::current($request);
        $orders = Order::where('patient_id', Auth::id())
            ->with(['items', 'assignedNurse.nurse', 'assignedPharmacy.pharmacy', 'assignedLab.lab', 'assignedDriver.driver', 'staffReplyAuthor', 'visitReport'])
            ->orderBy('created_at', 'desc')
            ->get();
            
        return response()->json([
            'data' => $orders->map(fn($o) => $this->formatOrder($o, $lang))
        ]);
    }

    public function show(Request $request, $id)
    {
        $lang = \App\Support\ApiLocale::current($request);
        $order = Order::where('patient_id', Auth::id())
            ->with(['items', 'assignedNurse.nurse', 'assignedPharmacy.pharmacy', 'assignedLab.lab', 'assignedDriver.driver', 'staffReplyAuthor', 'visitReport'])
            ->findOrFail($id);

        return response()->json([
            'data' => $this->formatOrder($order, $lang)
        ]);
    }

    public function store(Request $request)
    {
        $request->validate([
            'service_type' => 'required|string',
            'subtotal' => 'required|numeric|min:0',
            'extra_fee' => 'required|numeric|min:0',
            'service_fee' => 'nullable|numeric|min:0',
            'total_price' => 'required|numeric|min:0',
            'payment_method' => 'required|string',
            'items' => 'required|array|min:1',
            'items.*.name' => 'required|string',
            'items.*.price' => 'required|numeric|min:0',
            'items.*.quantity' => 'required|integer|min:1',
        ]);

        try {
            DB::beginTransaction();

            $assignedPharmacyId = $request->assigned_pharmacy_id ?? $request->pharmacy_id;
            $assignedNurseId = $request->assigned_nurse_id ?? $request->nurse_id;
            $assignedLabId = $request->assigned_lab_id ?? $request->lab_id;

            $prescriptionImage = $request->prescription_url ?? $request->prescription_image ?? null;

            // Auto detect assigned pharmacy, nurse, or lab from item extra_data if not directly specified
            if (!empty($request->items)) {
                foreach ($request->items as $item) {
                    if (!$assignedPharmacyId && !empty($item['extra_data']['pharmacy_id'])) {
                        $assignedPharmacyId = $item['extra_data']['pharmacy_id'];
                    }
                    if (!$assignedNurseId && !empty($item['extra_data']['nurse_id'])) {
                        $assignedNurseId = $item['extra_data']['nurse_id'];
                    }
                    if (!$assignedLabId && !empty($item['extra_data']['lab_id'])) {
                        $assignedLabId = $item['extra_data']['lab_id'];
                    }
                    if (!$prescriptionImage && !empty($item['extra_data']['prescription_url'])) {
                        $prescriptionImage = $item['extra_data']['prescription_url'];
                    }
                    if (!$prescriptionImage && !empty($item['extra_data']['prescription_image'])) {
                        $prescriptionImage = $item['extra_data']['prescription_image'];
                    }
                    if (!$prescriptionImage && !empty($item['extra_data']['prescription_path'])) {
                        $prescriptionImage = $item['extra_data']['prescription_path'];
                    }
                }
            }

            if (!$assignedNurseId && !empty($request->patient_details['nurse_id'])) {
                $assignedNurseId = $request->patient_details['nurse_id'];
            }
            if (!$assignedNurseId && !empty($request->patient_details['staff_id'])) {
                $assignedNurseId = $request->patient_details['staff_id'];
            }
            if (!$assignedLabId && !empty($request->patient_details['lab_id'])) {
                $assignedLabId = $request->patient_details['lab_id'];
            }

            // Resolve & verify assigned provider IDs safely
            if ($assignedPharmacyId) {
                if (!\App\Models\User::where('id', $assignedPharmacyId)->where('role', 'pharmacy')->where('status', 'approved')->exists()) {
                    $pharmacyRecord = \App\Models\Pharmacy::find($assignedPharmacyId);
                    $assignedPharmacyId = ($pharmacyRecord && $pharmacyRecord->user_id && \App\Models\User::where('id', $pharmacyRecord->user_id)->where('role', 'pharmacy')->where('status', 'approved')->exists())
                        ? $pharmacyRecord->user_id
                        : null;
                }
                if (!$assignedPharmacyId) {
                    DB::rollBack();
                    return response()->json(['message' => 'دەرمانخانەی دیاریکراو بەردەست نییە یان پەسەند نەکراوە'], 422);
                }
            }

            if ($assignedLabId) {
                if (!\App\Models\User::where('id', $assignedLabId)->where('role', 'lab')->where('status', 'approved')->exists()) {
                    $labRecord = \App\Models\Lab::find($assignedLabId);
                    $assignedLabId = ($labRecord && $labRecord->user_id && \App\Models\User::where('id', $labRecord->user_id)->where('role', 'lab')->where('status', 'approved')->exists())
                        ? $labRecord->user_id
                        : null;
                }
                if (!$assignedLabId) {
                    DB::rollBack();
                    return response()->json(['message' => 'تاقیگەی دیاریکراو بەردەست نییە یان پەسەند نەکراوە'], 422);
                }
            }

            if ($assignedNurseId) {
                if (!\App\Models\User::where('id', $assignedNurseId)->where('role', 'nurse')->where('status', 'approved')->exists()) {
                    $nurseRecord = \App\Models\Nurse::find($assignedNurseId);
                    $assignedNurseId = ($nurseRecord && $nurseRecord->user_id && \App\Models\User::where('id', $nurseRecord->user_id)->where('role', 'nurse')->where('status', 'approved')->exists())
                        ? $nurseRecord->user_id
                        : null;
                }
                if (!$assignedNurseId) {
                    DB::rollBack();
                    return response()->json(['message' => 'پەرستاری دیاریکراو بەردەست نییە یان پەسەند نەکراوە'], 422);
                }
            }

            $patientDetails = $request->patient_details ?? [];
            if ($prescriptionImage) {
                $patientDetails['prescription_image'] = $prescriptionImage;
                $patientDetails['prescription_url'] = $prescriptionImage;
                $patientDetails['is_prescription'] = true;
            }

            $serviceFee = max(0.0, (float) ($request->input('service_fee') ?? ($patientDetails['service_fee'] ?? 0)));
            if ($serviceFee > 0) {
                $patientDetails['service_fee'] = $serviceFee;
            }

            // Authoritative server-side item pricing whenever items reference catalog entities
            $serviceTypeLower = strtolower(trim((string) $request->service_type));
            $resolvedItems = [];
            $computedSubtotal = 0.0;

            foreach ($request->items as $item) {
                $qty = max(1, (int) ($item['quantity'] ?? 1));
                $extra = is_array($item['extra_data'] ?? null) ? $item['extra_data'] : [];
                $resolvedPrice = max(0.0, (float) $item['price']);

                if ($serviceTypeLower === 'pharmacy' && is_numeric($item['id'] ?? null)) {
                    $med = \App\Models\Medication::find((int) $item['id']);
                    if ($med) {
                        if ($assignedPharmacyId && (int) $med->user_id !== (int) $assignedPharmacyId) {
                            DB::rollBack();
                            return response()->json(['message' => 'دەرمانێکی هەڵبژێردراو سەر بەم دەرمانخانەیە نییە'], 422);
                        }
                        $boxPrice = max(0.0, (float) $med->price);
                        $unit = trim((string) ($extra['unit'] ?? ''));
                        $unitLower = mb_strtolower($unit, 'UTF-8');
                        $isWholeBox = $unit === '' ||
                            in_array($unitLower, ['پاکەت', 'packet', 'box', 'علبة', 'قووتی'], true) ||
                            str_contains($unitLower, 'پاکەت') ||
                            str_contains($unitLower, 'packet') ||
                            str_contains($unitLower, 'box') ||
                            str_contains($unitLower, 'قووتی') ||
                            str_contains($unitLower, 'علب');
                        if (!$isWholeBox && $boxPrice > 0) {
                            $divisor = $boxPrice > 2500 ? 3.0 : 2.0;
                            $piece = round(($boxPrice / $divisor) / 250.0) * 250.0;
                            $resolvedPrice = max(min(500.0, $boxPrice), min($piece, $boxPrice));
                        } else {
                            $resolvedPrice = $boxPrice;
                        }
                    }
                } elseif (str_contains($serviceTypeLower, 'lab')) {
                    $itemKind = strtolower((string) ($extra['type'] ?? ''));
                    if ($itemKind === 'package') {
                        $pkgId = $extra['package_id'] ?? (is_numeric($item['id'] ?? null) ? (int) $item['id'] : null);
                        if ($pkgId && ($pkg = \App\Models\LabPackage::find((int) $pkgId))) {
                            $resolvedPrice = max(0.0, (float) $pkg->price);
                        }
                    } else {
                        $testId = $extra['test_id'] ?? (is_numeric($item['id'] ?? null) ? (int) $item['id'] : null);
                        if ($testId && ($test = \App\Models\LabTest::find((int) $testId))) {
                            $resolvedPrice = max(0.0, (float) $test->price);
                        }
                    }
                }

                $computedSubtotal += ($resolvedPrice * $qty);
                $resolvedItems[] = [
                    'id' => $item['id'] ?? null,
                    'name' => $item['name'],
                    'price' => $resolvedPrice,
                    'quantity' => $qty,
                    'extra_data' => $extra,
                ];
            }

            $computedSubtotal = round($computedSubtotal, 2);
            $extraFee = max(0.0, (float) $request->extra_fee);
            if ($serviceTypeLower === 'pharmacy' && $assignedPharmacyId) {
                $pharmacyDeliveryFee = \App\Models\Pharmacy::where('user_id', $assignedPharmacyId)->value('delivery_fee');
                if ($pharmacyDeliveryFee !== null && (float) $pharmacyDeliveryFee > 0) {
                    $extraFee = max($extraFee, (float) $pharmacyDeliveryFee);
                }
            }

            // Coupon & Commission Calculations (with row lock to prevent usage_limit race)
            $couponCode = $request->coupon_code ? strtoupper(trim($request->coupon_code)) : null;
            $discountAmount = 0.0;
            if ($couponCode) {
                $coupon = \App\Models\Coupon::where('code', $couponCode)->lockForUpdate()->first();
                if (!$coupon) {
                    DB::rollBack();
                    return response()->json(['message' => 'کۆدی داشکاندن نادروستە یان بوونی نییە'], 422);
                }
                $couponCheck = $coupon->isValidFor($computedSubtotal);
                if (!$couponCheck['valid']) {
                    DB::rollBack();
                    return response()->json(['message' => $couponCheck['message']], 422);
                }
                $discountAmount = (float) $couponCheck['discount'];
                $coupon->increment('used_count');
            }

            $effectiveTotal = max(0.0, round($computedSubtotal + $extraFee + $serviceFee - $discountAmount, 2));

            // Scheduled slot check (lab & nursing). Rejects when the slot is already full.
            $scheduledAt = null;
            $rawScheduledAt = $request->input('scheduled_at') ?? ($patientDetails['scheduled_at'] ?? null);
            if (!empty($rawScheduledAt)) {
                try {
                    $scheduledAt = \App\Services\ProviderSlotService::parseWallClock($rawScheduledAt);
                } catch (\Throwable) {
                    DB::rollBack();
                    return response()->json(['message' => 'فۆرماتی کاتی دیاریکراو نادروستە'], 422);
                }
                $patientDetails['scheduled_at'] = $scheduledAt->format('Y-m-d H:i');

                $slotType = \App\Services\ProviderSlotService::typeForService($request->service_type);
                if ($slotType !== null) {
                    $providerUserId = $slotType === 'lab' ? $assignedLabId : $assignedNurseId;
                    if (!\App\Services\ProviderSlotService::isBookable($slotType, $providerUserId ? (int) $providerUserId : null, $scheduledAt)) {
                        DB::rollBack();
                        return response()->json([
                            'message' => 'ئەم کاتە پڕبووەتەوە (گیراوە) یان لە دەرەوەی کاتی دەوامە، تکایە کاتێکی تر هەڵبژێرە',
                        ], 422);
                    }
                }
            }

            // Commission uses the assigned provider's custom rate (or the current month's category rate).
            $commCat = \App\Services\CommissionService::categoryFor($request->service_type);
            $commProviderId = $commCat === 'lab'
                ? $assignedLabId
                : ($commCat === 'nursing' ? $assignedNurseId : null);
            if ($commCat === 'lab' && !$commProviderId && is_array($request->items)) {
                foreach ($request->items as $item) {
                    $itemLabId = $item['extra_data']['lab_id'] ?? null;
                    if ($itemLabId) {
                        $commProviderId = \App\Models\Lab::where('id', (int) $itemLabId)->value('user_id');
                        if ($commProviderId) {
                            break;
                        }
                    }
                }
            }
            $commRate = \App\Services\CommissionService::rateForService(
                $request->service_type,
                null,
                $commProviderId ? (int) $commProviderId : null
            );
            [$commAmount, $providerNetAmount] = \App\Services\CommissionService::split(
                $effectiveTotal,
                $commRate,
                \App\Services\CommissionService::MODE_FIXED
            );

            $orderData = [
                'patient_id' => Auth::id(),
                'service_type' => $request->service_type,
                'subtotal' => $computedSubtotal,
                'extra_fee' => $extraFee,
                'total_price' => $effectiveTotal,
                'coupon_code' => $couponCode,
                'discount_amount' => $discountAmount,
                'commission_rate' => $commRate,
                'commission_type' => \App\Services\CommissionService::MODE_FIXED,
                'commission_amount' => $commAmount,
                'provider_net_amount' => $providerNetAmount,
                'status' => 'pending',
                'scheduled_at' => $scheduledAt,
                'payment_method' => $request->payment_method,
                'assigned_pharmacy_id' => $assignedPharmacyId,
                'assigned_nurse_id' => $assignedNurseId,
                'assigned_lab_id' => $assignedLabId,
                'patient_details' => $patientDetails,
                'location_details' => $request->location_details ?? [],
            ];
            if (\Illuminate\Support\Facades\Schema::hasColumn('orders', 'service_fee')) {
                $orderData['service_fee'] = $serviceFee;
            }
            $normMethod = \App\Models\Transaction::normalizeMethod($request->payment_method, 'cash');
            $existingTx = $request->filled('transaction_reference')
                ? \App\Models\Transaction::where(function ($q) use ($request) {
                    $q->where('reference', $request->transaction_reference)
                      ->orWhere('intent_id', $request->transaction_reference);
                })->lockForUpdate()->first()
                : null;

            if ($existingTx && $existingTx->user_id !== null && (int) $existingTx->user_id !== (int) Auth::id()) {
                DB::rollBack();
                return response()->json(['message' => 'دەسەڵاتت نییە بۆ بەکارهێنانی ئەم کۆدی پارەدانە'], 403);
            }

            if ($existingTx && $existingTx->payable_id !== null) {
                DB::rollBack();
                return response()->json(['message' => 'ئەم کۆدی پارەدانە پێشتر بۆ داواکارییەکی تر بەکارهاتووە'], 422);
            }

            if ($existingTx && $existingTx->status === 'completed' && (int) round((float) $existingTx->amount) < (int) round($effectiveTotal)) {
                DB::rollBack();
                return response()->json(['message' => 'بڕی پارەی دراو کەمترە لە کۆی گشتی داواکارییەکە'], 422);
            }

            $isOnline = $request->filled('transaction_reference') || ($normMethod !== 'cash');
            $isPaidOnline = $existingTx && $existingTx->status === 'completed';
            if (\Illuminate\Support\Facades\Schema::hasColumn('orders', 'payment_status')) {
                $orderData['payment_status'] = $isPaidOnline ? 'paid' : 'pending';
            }

            $order = Order::create($orderData);

            foreach ($resolvedItems as $item) {
                OrderItem::create([
                    'order_id' => $order->id,
                    'item_id' => $item['id'] ?? null,
                    'item_name' => $item['name'],
                    'price' => $item['price'],
                    'quantity' => $item['quantity'] ?? 1,
                    'extra_data' => $item['extra_data'] ?? [],
                ]);
            }

            $txStatus = $isPaidOnline ? 'completed' : ($order->status === 'completed' ? 'completed' : 'pending');
            $txDesc = ucfirst($order->service_type ?? 'Medical') . ' Order #' . $order->id . ' (' . ($normMethod === 'cash' ? 'کاش' : (\App\Models\Transaction::METHOD_LABELS[$normMethod] ?? $normMethod)) . ')';

            if ($existingTx && ((int) $existingTx->user_id === (int) Auth::id() || $existingTx->user_id === null)) {
                $existingTx->update([
                    'user_id'      => $existingTx->user_id ?? Auth::id(),
                    'status'       => $existingTx->status === 'completed' ? 'completed' : $txStatus,
                    'method'       => $normMethod !== 'cash' ? $normMethod : $existingTx->method,
                    'description'  => $txDesc,
                    'payable_type' => \App\Models\Order::class,
                    'payable_id'   => $order->id,
                    'paid_at'      => $existingTx->paid_at ?? ($txStatus === 'completed' ? now() : null),
                    'meta'         => array_merge($existingTx->meta ?? [], [
                        'gateway'        => $request->payment_method ?? $normMethod,
                        'wayl_reference' => $request->transaction_reference,
                        'is_online'      => $isOnline,
                    ]),
                ]);
            } else {
                $txRef = $request->transaction_reference
                    ?? (($normMethod === 'cash' ? 'CSH-' : 'ONL-') . date('Ymd') . '-' . strtoupper(\Illuminate\Support\Str::random(5)) . '-' . $order->id);

                \App\Models\Transaction::create([
                    'reference'    => $txRef,
                    'user_id'      => Auth::id(),
                    'amount'       => (float)$order->total_price,
                    'currency'     => 'IQD',
                    'status'       => $txStatus,
                    'method'       => $normMethod,
                    'description'  => $txDesc,
                    'payable_type' => \App\Models\Order::class,
                    'payable_id'   => $order->id,
                    'paid_at'      => $txStatus === 'completed' ? now() : null,
                    'meta'         => [
                        'gateway'          => $request->payment_method ?? $normMethod,
                        'wayl_reference'   => $request->transaction_reference,
                        'rasedi_reference' => $request->transaction_reference,
                        'is_online'        => $isOnline,
                    ],
                ]);
            }

            DB::commit();

            // Notify patient, admins/staff, and any pre-assigned provider
            \App\Services\OrderNotificationService::notifyOrderCreated($order);

            // Automatically dispatch eligible orders (Pharmacy / unassigned Lab pickup)
            // directly to the nearest available delivery driver without admin bottleneck.
            if ($order->needsDeliveryDriver()) {
                try {
                    app(\App\Services\DriverDispatchService::class)->dispatchNearest($order);
                } catch (\Throwable $dispatchErr) {
                    \Illuminate\Support\Facades\Log::warning('Auto-dispatch skipped: ' . $dispatchErr->getMessage());
                }
            }

            $lang = $request->header('Accept-Language', $request->query('lang', 'ckb'));
            $order->load(['items', 'assignedNurse.nurse', 'assignedPharmacy.pharmacy', 'assignedLab.lab', 'assignedDriver.driver']);

            return response()->json([
                'message' => 'Order created successfully',
                'order' => $this->formatOrder($order, $lang),
                'data' => $this->formatOrder($order, $lang),
            ], 201);

        } catch (\Exception $e) {
            DB::rollBack();
            return response()->json(['message' => 'Failed to create order: ' . $e->getMessage()], 500);
        }
    }

    /**
     * Format Order with full translations and resolved media URLs.
     */
    public function formatOrder($order, string $lang = 'ckb'): array
    {
        $langCode = \App\Support\ApiLocale::normalize($lang) ?? \App\Support\ApiLocale::current();

        $serviceTitles = $this->getServiceTitles($order->service_type ?? '');
        $statusLabels = $this->getStatusLabels($order->status ?? 'pending');

        // Format Assigned Nurse
        $assignedNurse = null;
        if ($order->assignedNurse) {
            $u = $order->assignedNurse;
            $n = $u->nurse;
            $rawImg = $u->profile_image ?? ($n->image_path ?? null);
            $imgUrl = $this->resolveImageUrl($rawImg);

            $nameEn = $u->name_en ?: $u->name;
            $nameAr = $u->name_ar ?: ($u->name_en ?: $u->name);
            $nameKmr = $u->name_kmr ?: ($u->name_ckb ?: $u->name);
            $nameCkb = $u->name ?: ($u->name_en ?: '');

            $chosenName = match($langCode) {
                'en' => $nameEn,
                'ar' => $nameAr,
                'kmr' => $nameKmr,
                default => $nameCkb,
            };

            $assignedNurse = [
                'id' => $u->id,
                'nurse_id' => $n->id ?? null,
                'name' => $chosenName,
                'name_en' => $nameEn,
                'name_ar' => $nameAr,
                'name_kmr' => $nameKmr,
                'name_ckb' => $nameCkb,
                'avatar' => $imgUrl,
                'image_url' => $imgUrl,
                'profile_image' => $imgUrl,
                'phone' => $u->phone ?? ($n->phone ?? null),
                'specialty' => $n ? \App\Support\ApiLocale::pickField($n, 'specialty', $langCode, $n->specialty ?? '') : null,
                'specialty_en' => $n->specialty_en ?? ($n->specialty ?? null),
                'specialty_ar' => $n->specialty_ar ?? ($n->specialty ?? null),
                'specialty_kmr' => $n->specialty_kmr ?? ($n->specialty ?? null),
            ];
        }

        // Format Assigned Pharmacy
        $assignedPharmacy = null;
        if ($order->assignedPharmacy) {
            $u = $order->assignedPharmacy;
            $p = $u->pharmacy;
            $rawImg = $u->profile_image ?? ($p->image_path ?? null);
            $imgUrl = $this->resolveImageUrl($rawImg);

            $nameEn = $u->name_en ?: $u->name;
            $nameAr = $u->name_ar ?: ($u->name_en ?: $u->name);
            $nameKmr = $u->name_kmr ?: ($u->name_ckb ?: $u->name);
            $nameCkb = $u->name ?: ($u->name_en ?: '');

            $chosenName = match($langCode) {
                'en' => $nameEn,
                'ar' => $nameAr,
                'kmr' => $nameKmr,
                default => $nameCkb,
            };

            $assignedPharmacy = [
                'id' => $u->id,
                'pharmacy_id' => $p->id ?? null,
                'name' => $chosenName,
                'name_en' => $nameEn,
                'name_ar' => $nameAr,
                'name_kmr' => $nameKmr,
                'name_ckb' => $nameCkb,
                'avatar' => $imgUrl,
                'image_url' => $imgUrl,
                'phone' => $u->phone ?? ($p->phone ?? null),
                'location' => $p ? \App\Support\ApiLocale::pickField($p, 'location', $langCode, $p->location ?? '') : null,
                'location_en' => $p?->location_en,
                'location_ar' => $p?->location_ar,
                'location_kmr' => $p?->location_kmr,
                'latitude' => $p && $p->latitude !== null ? (float) $p->latitude : null,
                'longitude' => $p && $p->longitude !== null ? (float) $p->longitude : null,
            ];
        }

        // Format Assigned Lab
        $assignedLab = null;
        if ($order->assignedLab) {
            $u = $order->assignedLab;
            $l = $u->lab;
            $rawImg = $u->profile_image ?? ($l->image_path ?? null);
            $imgUrl = $this->resolveImageUrl($rawImg);

            $nameEn = $u->name_en ?: $u->name;
            $nameAr = $u->name_ar ?: ($u->name_en ?: $u->name);
            $nameKmr = $u->name_kmr ?: ($u->name_ckb ?: $u->name);
            $nameCkb = $u->name ?: ($u->name_en ?: '');

            $chosenName = match($langCode) {
                'en' => $nameEn,
                'ar' => $nameAr,
                'kmr' => $nameKmr,
                default => $nameCkb,
            };

            $assignedLab = [
                'id' => $u->id,
                'lab_id' => $l->id ?? null,
                'name' => $chosenName,
                'name_en' => $nameEn,
                'name_ar' => $nameAr,
                'name_kmr' => $nameKmr,
                'name_ckb' => $nameCkb,
                'avatar' => $imgUrl,
                'image_url' => $imgUrl,
                'phone' => $u->phone ?? ($l->phone ?? null),
                'location' => $l ? \App\Support\ApiLocale::pickField($l, 'location', $langCode, $l->location ?? '') : null,
                'location_en' => $l?->location_en,
                'location_ar' => $l?->location_ar,
                'location_kmr' => $l?->location_kmr,
                'latitude' => $l && $l->latitude !== null ? (float) $l->latitude : null,
                'longitude' => $l && $l->longitude !== null ? (float) $l->longitude : null,
            ];
        }

        $prescriptionImgUrl = $order->extractPrescriptionUrl();

        // Format Assigned Driver (Live Courier & Delivery Tracking)
        $assignedDriver = null;
        if ($order->assignedDriver) {
            $u = $order->assignedDriver;
            $d = $u->driver;
            $assignedDriver = [
                'id' => $u->id,
                'name' => \App\Support\ApiLocale::pickField($u, 'name', $langCode, $u->name ?? ''),
                'name_en' => $u->name_en ?: $u->name,
                'name_ar' => $u->name_ar ?: $u->name,
                'name_kmr' => $u->name_kmr ?: $u->name,
                'name_ckb' => $u->name,
                'phone' => $u->phone,
                'avatar' => $u->avatar_url,
                'age' => $d?->age,
                'city' => \App\Support\ApiLocale::cityName($d?->city, $langCode),
                'neighborhood' => $d?->neighborhood,
                'vehicle_type' => $d?->vehicle_type ?? 'motorcycle',
                'plate_number' => $d?->plate_number,
                'duty_status' => $d?->duty_status ?? 'offline',
                'current_lat' => $d?->current_lat,
                'current_lng' => $d?->current_lng,
                'last_location_at' => $d?->last_location_at?->toIso8601String(),
            ];
        }

        $estimatedLabels = $order->estimatedDurationLabels();
        $isTerminalOrder = in_array(strtolower((string) $order->status), ['completed', 'delivered', 'done', 'cancelled', 'rejected'], true);
        $estimatedRemainingSeconds = (!$isTerminalOrder && $order->estimated_ready_at !== null)
            ? max(0, (int) round(now()->diffInSeconds($order->estimated_ready_at, false)))
            : null;

        $staffAuthor = $order->staffReplyAuthor ?? $order->assignedNurse;
        $replyAuthorNameCkb = $staffAuthor?->name ?: ($staffAuthor?->name_en ?: null);
        $replyAuthorNameKmr = $staffAuthor?->name_kmr ?: $replyAuthorNameCkb;
        $replyAuthorNameAr = $staffAuthor?->name_ar ?: ($staffAuthor?->name_en ?: $replyAuthorNameCkb);
        $replyAuthorNameEn = $staffAuthor?->name_en ?: $replyAuthorNameCkb;
        $replyAuthorName = match ($langCode) {
            'en' => $replyAuthorNameEn,
            'ar' => $replyAuthorNameAr,
            'kmr' => $replyAuthorNameKmr,
            default => $replyAuthorNameCkb,
        };
        $replyLocalAt = $order->staff_reply_at?->timezone('Asia/Baghdad');

        return [
            'id' => $order->id,
            'patient_id' => $order->patient_id,
            'service_type' => $order->service_type,
            'title' => $serviceTitles[$langCode] ?? $serviceTitles['ckb'],
            'title_ckb' => $serviceTitles['ckb'],
            'title_kmr' => $serviceTitles['kmr'],
            'title_ar' => $serviceTitles['ar'],
            'title_en' => $serviceTitles['en'],
            'subtotal' => $order->subtotal,
            'extra_fee' => $order->extra_fee,
            'service_fee' => (float) ($order->service_fee ?? ($patientDetails['service_fee'] ?? 0)),
            'total_price' => $order->total_price,
            'status' => $order->status,
            'scheduled_at' => $order->scheduled_at?->format('Y-m-d H:i'),
            'scheduled_at_iso' => $order->scheduled_at
                ? \App\Services\ProviderSlotService::parseWallClock($order->scheduled_at)->toIso8601String()
                : null,
            'delivery_status' => $order->delivery_status ?? 'unassigned',
            'delivery_fee' => (float) ($order->delivery_fee ?? 0),
            'driver_assigned_at' => $order->driver_assigned_at?->toIso8601String(),
            'driver_picked_up_at' => $order->driver_picked_up_at?->toIso8601String(),
            'driver_delivered_at' => $order->driver_delivered_at?->toIso8601String(),
            'status_label' => $statusLabels[$langCode] ?? $statusLabels['ckb'],
            'status_labels' => $statusLabels,
            'estimated_duration_minutes' => $order->estimated_duration_minutes,
            'estimated_ready_at' => $order->estimated_ready_at?->toIso8601String(),
            'estimated_remaining_seconds' => $estimatedRemainingSeconds,
            'estimated_duration_label' => $estimatedLabels[$langCode] ?? $estimatedLabels['ckb'],
            'estimated_duration_labels' => $estimatedLabels,
            'staff_reply' => filled($order->staff_reply) ? (string) $order->staff_reply : null,
            'staff_reply_at' => $order->staff_reply_at?->toIso8601String(),
            'staff_reply_at_display' => $replyLocalAt?->format('Y-m-d h:i A'),
            'staff_reply_by_id' => $order->staff_reply_by,
            'staff_reply_by_name' => $replyAuthorName,
            'staff_reply_by_name_ckb' => $replyAuthorNameCkb,
            'staff_reply_by_name_kmr' => $replyAuthorNameKmr,
            'staff_reply_by_name_ar' => $replyAuthorNameAr,
            'staff_reply_by_name_en' => $replyAuthorNameEn,
            'payment_method' => $order->payment_method,
            'assigned_nurse_id' => $order->assigned_nurse_id,
            'assigned_pharmacy_id' => $order->assigned_pharmacy_id,
            'assigned_lab_id' => $order->assigned_lab_id,
            'assigned_driver_id' => $order->assigned_driver_id,
            'patient_details' => $order->patient_details,
            'location_details' => $order->location_details,
            'created_at' => $order->created_at?->toIso8601String(),
            'updated_at' => $order->updated_at?->toIso8601String(),
            'items' => $order->items,
            'assigned_nurse' => $assignedNurse,
            'assigned_pharmacy' => $assignedPharmacy,
            'assigned_lab' => $assignedLab,
            'assigned_driver' => $assignedDriver,
            'prescription_image' => $prescriptionImgUrl,
            'visit_report' => $order->visitReport?->toApiArray($lang),
        ];
    }

    private function resolveImageUrl(?string $raw): ?string
    {
        return Order::resolveStorageUrl($raw);
    }

    private function getServiceTitles(string $serviceType): array
    {
        $lower = strtolower(trim($serviceType));
        if (str_contains($lower, 'nurs')) {
            return [
                'ckb' => 'خزمەتگوزاری پەرستاری',
                'kmr' => 'خزمەتگوزارییێن پەرستاریێ',
                'ar'  => 'خدمات التمريض',
                'en'  => 'Nursing Services',
            ];
        }
        if (str_contains($lower, 'lab')) {
            return [
                'ckb' => 'پشکنینی تاقیگە',
                'kmr' => 'پشکنینێن تاقیگەهێ',
                'ar'  => 'تحاليل المختبر',
                'en'  => 'Lab Tests',
            ];
        }
        if (str_contains($lower, 'pharmac') || str_contains($lower, 'medic')) {
            return [
                'ckb' => 'دەرمانخانە',
                'kmr' => 'دەرمانخانە',
                'ar'  => 'صيدلية',
                'en'  => 'Pharmacy',
            ];
        }
        if (str_contains($lower, 'xray') || str_contains($lower, 'x-ray') || str_contains($lower, 'radiolog')) {
            return [
                'ckb' => 'تیشک و سۆنار',
                'kmr' => 'تیشک و سۆنار',
                'ar'  => 'الأشعة والسونار',
                'en'  => 'X-Ray & Scan',
            ];
        }
        return [
            'ckb' => $serviceType,
            'kmr' => $serviceType,
            'ar'  => $serviceType,
            'en'  => $serviceType,
        ];
    }

    private function getStatusLabels(string $status): array
    {
        return match(strtolower(trim($status))) {
            'pending' => [
                'ckb' => 'چاوەڕوانی پشتڕاستکردنەوەیە',
                'kmr' => 'چاڤەڕێی پشتڕاستکرنێیە',
                'ar'  => 'قيد الانتظار',
                'en'  => 'Pending Confirmation',
            ],
            'on_the_way' => [
                'ckb' => 'لە ڕێگادایە',
                'kmr' => 'د ڕێکێ دایە',
                'ar'  => 'في الطريق إليك',
                'en'  => 'On the Way',
            ],
            'processing', 'in_progress', 'accepted', 'approved' => [
                'ckb' => 'لە قۆناغی جێبەجێکردندایە',
                'kmr' => 'د بجهئینانێ دایە',
                'ar'  => 'قيد التنفيذ',
                'en'  => 'Processing',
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
    }

    /**
     * Upload prescription file (camera / gallery photo)
     */
    public function uploadPrescription(Request $request)
    {
        $request->validate([
            'image' => 'required|file|mimes:jpeg,png,jpg,webp,pdf|max:20480',
        ]);

        if ($request->hasFile('image')) {
            $file = $request->file('image');
            $filename = 'prescription_' . time() . '_' . uniqid() . '.' . $file->getClientOriginalExtension();
            $path = $file->storeAs('prescriptions', $filename, 'public');

            return response()->json([
                'success' => true,
                'path' => 'storage/' . $path,
                'url' => asset('storage/' . $path),
            ]);
        }

        return response()->json(['success' => false, 'message' => 'No image uploaded'], 400);
    }
}
