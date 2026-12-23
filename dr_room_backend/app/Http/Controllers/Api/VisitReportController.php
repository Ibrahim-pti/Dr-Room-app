<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AppNotification;
use App\Models\Driver;
use App\Models\Order;
use App\Models\VisitReport;
use App\Services\OrderNotificationService;
use App\Support\ApiLocale;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class VisitReportController extends Controller
{
    public function storeForDriver(Request $request, int $orderId)
    {
        $validated = $request->validate([
            'blood_pressure' => 'nullable|string|max:40',
            'heart_rate' => 'nullable|integer|min:20|max:300',
            'temperature' => 'nullable|numeric|min:30|max:45',
            'oxygen_saturation' => 'nullable|integer|min:30|max:100',
            'blood_glucose' => 'nullable|numeric|min:20|max:1000',
            'service_performed' => 'required|string|max:255',
            'execution_status' => 'required|string|in:' . implode(',', VisitReport::STATUSES),
            'failure_reason' => 'required_if:execution_status,not_completed|nullable|string|max:1000',
            'nurse_notes' => 'nullable|string|max:2000',
            'complete_order' => 'nullable',
            'images' => 'nullable|array|max:2',
            'images.*' => 'image|mimes:jpeg,jpg,png,webp|max:10240',
        ]);

        $user = $request->user();
        $driver = Driver::firstOrCreate(['user_id' => $user->id]);
        $completeOrder = $request->has('complete_order')
            ? filter_var($request->input('complete_order'), FILTER_VALIDATE_BOOLEAN)
            : true;

        $orderCheck = Order::where('id', $orderId)
            ->where(function ($q) use ($user) {
                $q->where('assigned_driver_id', $user->id)
                  ->orWhere('assigned_nurse_id', $user->id);
            })
            ->with(['patient:id,name', 'items'])
            ->firstOrFail();

        if (in_array($orderCheck->status, ['cancelled', 'rejected'], true)) {
            return response()->json(['message' => 'ئەم داواکارییە هەڵوەشێنراوەتەوە'], 422);
        }

        $storedPaths = [];
        if ($request->hasFile('images')) {
            foreach ($request->file('images') as $idx => $file) {
                $ext = strtolower($file->getClientOriginalExtension() ?: 'jpg');
                $filename = 'visit_' . $orderId . '_' . time() . '_' . $idx . '.' . $ext;
                $storedPaths[] = 'storage/' . $file->storeAs('visit_reports', $filename, 'public');
            }
        }

        $shouldComplete = false;

        $report = DB::transaction(function () use ($orderCheck, $user, $driver, $validated, $storedPaths, $completeOrder, &$shouldComplete) {
            $lockedOrder = Order::where('id', $orderCheck->id)
                ->lockForUpdate()
                ->with(['patient:id,name', 'items'])
                ->firstOrFail();

            $pd = is_array($lockedOrder->patient_details)
                ? $lockedOrder->patient_details
                : (json_decode((string) $lockedOrder->patient_details, true) ?: []);

            $patientName = trim((string) ($pd['name'] ?? ''));
            if ($patientName === '') {
                $patientName = trim((string) ($lockedOrder->patient?->name ?? ''));
            }
            if ($patientName === '') {
                $patientName = 'نەخۆش';
            }

            $existingReport = VisitReport::where('order_id', $lockedOrder->id)->first();
            $finalAttachments = !empty($storedPaths)
                ? $storedPaths
                : ($existingReport?->attachments ?? []);

            $report = VisitReport::updateOrCreate(
                ['order_id' => $lockedOrder->id],
                [
                    'staff_user_id' => $user->id,
                    'patient_id' => $lockedOrder->patient_id,
                    'staff_name' => $user->name ?: 'ستاف',
                    'patient_name' => $patientName,
                    'blood_pressure' => filled($validated['blood_pressure'] ?? null) ? trim($validated['blood_pressure']) : null,
                    'heart_rate' => $validated['heart_rate'] ?? null,
                    'temperature' => $validated['temperature'] ?? null,
                    'oxygen_saturation' => $validated['oxygen_saturation'] ?? null,
                    'blood_glucose' => $validated['blood_glucose'] ?? null,
                    'service_performed' => trim($validated['service_performed']),
                    'execution_status' => $validated['execution_status'],
                    'failure_reason' => filled($validated['failure_reason'] ?? null) ? trim($validated['failure_reason']) : null,
                    'nurse_notes' => filled($validated['nurse_notes'] ?? null) ? trim($validated['nurse_notes']) : null,
                    'attachments' => $finalAttachments,
                    'recorded_at' => now(),
                ]
            );

            if ($completeOrder && !in_array($lockedOrder->status, ['completed', 'cancelled'], true) && $lockedOrder->delivery_status !== 'delivered') {
                $lockedOrder->delivery_status = 'delivered';
                $lockedOrder->finalizeDriverDelivery($driver);
                $lockedOrder->save();
                Driver::syncDutyStatusForUser($user->id);
                $shouldComplete = true;
            }

            return $report;
        });

        $freshOrder = $orderCheck->fresh();
        if ($shouldComplete && $freshOrder) {
            OrderNotificationService::notifyDeliveryStage($freshOrder, 'delivered');
        }

        if ($freshOrder && $freshOrder->patient_id) {
            AppNotification::create([
                'user_id' => $freshOrder->patient_id,
                'title' => 'ڕاپۆرتی سەردان و دۆخی تەندروستیت تۆمارکرا',
                'title_en' => 'Visit Report & Vitals Recorded',
                'title_ar' => 'تم تسجيل تقرير الزيارة والعلامات الحيوية',
                'title_kmr' => 'ڕاپۆرتا سەرەدانێ و نیشانێن سەرەتایی هاتنە تۆمارکرن',
                'message' => "تۆماری سەردان بۆ داواکاری #{$freshOrder->id} لە لایەن {$user->name} زیادکرا",
                'message_en' => "Visit report for order #{$freshOrder->id} was recorded by {$user->name}",
                'message_ar' => "تم تسجيل تقرير الزيارة للطلب #{$freshOrder->id} بواسطة {$user->name}",
                'message_kmr' => "تۆمارا سەرەدانێ بۆ داخازیا #{$freshOrder->id} ژ لایێ {$user->name} هاتە زێدەکرن",
                'type' => 'order',
                'data' => ['order_id' => $freshOrder->id, 'visit_report_id' => $report->id],
            ]);
        }

        return response()->json([
            'success' => true,
            'message' => 'ڕاپۆرتی سەردان بە سەرکەوتوویی تۆمارکرا',
            'data' => $report->toApiArray(ApiLocale::current($request)),
        ], 201);
    }

    public function driverHistory(Request $request)
    {
        $lang = ApiLocale::current($request);
        $reports = VisitReport::where('staff_user_id', $request->user()->id)
            ->orderByDesc('recorded_at')
            ->orderByDesc('id')
            ->limit(100)
            ->get()
            ->map(fn (VisitReport $r) => $r->toApiArray($lang))
            ->values();

        return response()->json([
            'success' => true,
            'data' => $reports,
        ]);
    }

    public function patientShow(Request $request, int $orderId)
    {
        $lang = ApiLocale::current($request);
        $order = Order::where('id', $orderId)
            ->where('patient_id', $request->user()->id)
            ->with('visitReport')
            ->firstOrFail();

        return response()->json([
            'success' => true,
            'data' => $order->visitReport?->toApiArray($lang),
        ]);
    }

    public function adminIndex(Request $request)
    {
        $lang = ApiLocale::current($request);
        $query = VisitReport::query()->orderByDesc('recorded_at')->orderByDesc('id');

        if ($request->filled('execution_status') && $request->query('execution_status') !== 'all') {
            $query->where('execution_status', $request->query('execution_status'));
        }
        if ($request->filled('staff_user_id')) {
            $query->where('staff_user_id', (int) $request->query('staff_user_id'));
        }
        if ($request->filled('q')) {
            $term = '%' . trim((string) $request->query('q')) . '%';
            $query->where(function ($sub) use ($term) {
                $sub->where('staff_name', 'like', $term)
                    ->orWhere('patient_name', 'like', $term)
                    ->orWhere('service_performed', 'like', $term)
                    ->orWhere('nurse_notes', 'like', $term)
                    ->orWhere('order_id', 'like', $term);
            });
        }

        $allForCounts = VisitReport::all(['execution_status']);
        $reports = $query->limit(200)->get()->map(fn (VisitReport $r) => $r->toApiArray($lang))->values();

        return response()->json([
            'success' => true,
            'summary' => [
                'total' => $allForCounts->count(),
                'success_count' => $allForCounts->where('execution_status', 'success')->count(),
                'partial_count' => $allForCounts->where('execution_status', 'partial')->count(),
                'not_completed_count' => $allForCounts->where('execution_status', 'not_completed')->count(),
            ],
            'data' => $reports,
        ]);
    }
}
