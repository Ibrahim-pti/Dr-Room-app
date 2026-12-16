<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\LabResult;
use App\Models\NurseAppointment;
use App\Models\NursePatientCare;
use App\Models\Order;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class PatientRecordController extends Controller
{
    /**
     * Get all lab results for the authenticated patient
     */
    public function labResults(Request $request = null)
    {
        $lang = \App\Support\ApiLocale::current($request);
        $patient = Auth::user();
        $patientId = $patient ? $patient->id : null;
        $defaultLabName = \App\Support\ApiLocale::pick([
            'ckb' => 'تاقیگەی گشتی',
            'kmr' => 'تاقیگەها گشتی',
            'ar'  => 'المختبر العام',
            'en'  => 'General Laboratory',
        ], $lang);
        $defaultPatientName = \App\Support\ApiLocale::pick([
            'ckb' => 'نەخۆش',
            'kmr' => 'نەخۆش',
            'ar'  => 'مريض',
            'en'  => 'Patient',
        ], $lang);
        $defaultTestName = \App\Support\ApiLocale::serviceTypeLabel('lab', $lang);
        $recentLabel = \App\Support\ApiLocale::pick([
            'ckb' => 'لەم دواییەدا',
            'kmr' => 'د ڤان دەمێن داویێ دا',
            'ar'  => 'مؤخراً',
            'en'  => 'Recently',
        ], $lang);

        $results = LabResult::with(['lab.user', 'test'])
            ->where('patient_id', $patientId)
            ->latest()
            ->get()
            ->map(function ($result) use ($patient, $lang, $defaultLabName, $defaultPatientName, $defaultTestName, $recentLabel) {
                $lab = $result->lab;
                $labUser = $lab?->user;
                $labName = $labUser ? \App\Support\ApiLocale::pickField($labUser, 'name', $lang, $defaultLabName) : ($lab?->name ?? $defaultLabName);
                return [
                    'id' => $result->id,
                    'lab_id' => $result->lab_id,
                    'lab_name' => $labName,
                    'lab_name_ku' => $labUser?->name ?? $lab?->name ?? $defaultLabName,
                    'lab_name_en' => $labUser?->name_en ?? $labName,
                    'lab_name_ar' => $labUser?->name_ar ?? $labName,
                    'lab_name_kmr' => $labUser?->name_kmr ?? $labName,
                    'lab_phone' => $lab?->phone ?? ($labUser?->phone ?? null),
                    'lab_city' => \App\Support\ApiLocale::cityName($lab?->city ?? null, $lang),
                    'lab_location' => $lab ? \App\Support\ApiLocale::pickField($lab, 'location', $lang, $lab->location ?? '') : null,
                    'lab_location_en' => $lab?->location_en ?? null,
                    'lab_location_ar' => $lab?->location_ar ?? null,
                    'lab_location_kmr' => $lab?->location_kmr ?? null,
                    'lab_image' => $lab?->image_path ?? $labUser?->profile_image ?? null,
                    'patient_name' => $patient ? \App\Support\ApiLocale::pickField($patient, 'name', $lang, $defaultPatientName) : $defaultPatientName,
                    'patient_phone' => $patient?->phone ?? null,
                    'test_name' => $result->test ? \App\Support\ApiLocale::pickField($result->test, 'name', $lang, $defaultTestName) : $defaultTestName,
                    'test_name_en' => $result->test?->name_en ?? null,
                    'test_name_ar' => $result->test?->name_ar ?? null,
                    'test_name_kmr' => $result->test?->name_kmr ?? null,
                    'test_type' => $result->test?->type ?? null,
                    'result_value' => $result->result_value,
                    'status' => $result->status,
                    'file_url' => $result->file_path ? url('storage/' . $result->file_path) : null,
                    'official_report_url' => \Illuminate\Support\Facades\URL::signedRoute('reports.lab.official', ['result' => $result->id]),
                    'notes' => $result->notes,
                    'created_at' => $result->created_at ? $result->created_at->timezone('Asia/Baghdad')->format('Y-m-d H:i') : now('Asia/Baghdad')->format('Y-m-d H:i'),
                    'created_at_iso' => $result->created_at?->toIso8601String(),
                    'created_at_human' => $result->created_at ? $result->created_at->locale($lang)->diffForHumans() : $recentLabel,
                ];
            });

        return response()->json([
            'success' => true,
            'branding' => \App\Services\ReportBrandingService::get(),
            'data' => $results,
        ]);
    }

    /**
     * Get all nurse care records for the authenticated patient:
     * merges manual NursePatientCare clinical entries + completed nursing orders
     * and completed nurse appointments so nursing records never appear empty.
     */
    public function nurseCares(Request $request = null)
    {
        $lang = \App\Support\ApiLocale::current($request);
        $patient = Auth::user();
        $patientId = $patient ? $patient->id : null;
        if (!$patientId) {
            return response()->json(['success' => true, 'data' => []]);
        }

        $mobileNurseLabel = \App\Support\ApiLocale::pick([
            'ckb' => 'پەرستاری گەڕۆک',
            'kmr' => 'پەرستارێ گەڕۆک',
            'ar'  => 'ممرض منزلي',
            'en'  => 'Mobile Nurse',
        ], $lang);
        $careDefaultTitle = \App\Support\ApiLocale::pick([
            'ckb' => 'چاودێری پەرستاری',
            'kmr' => 'چاڤدێریا پەرستاریێ',
            'ar'  => 'رعاية تمريضية',
            'en'  => 'Nursing Care',
        ], $lang);
        $recordedStatusLabel = \App\Support\ApiLocale::pick([
            'ckb' => 'تۆمارکراو',
            'kmr' => 'تۆمارکری',
            'ar'  => 'مسجل',
            'en'  => 'Recorded',
        ], $lang);
        $completedStatusLabel = \App\Support\ApiLocale::orderStatusLabel('completed', $lang);
        $nursingServiceTitle = \App\Support\ApiLocale::serviceTypeLabel('nursing', $lang);
        $nurseVisitTitle = \App\Support\ApiLocale::pick([
            'ckb' => 'سەردانی پەرستار',
            'kmr' => 'سەرەدانا پەرستاری',
            'ar'  => 'زيارة ممرض',
            'en'  => 'Nurse Visit',
        ], $lang);
        $sep = in_array($lang, ['en'], true) ? ', ' : '، ';

        $records = collect();

        $cares = NursePatientCare::with(['nurse.user', 'appointment'])
            ->where('patient_id', $patientId)
            ->latest()
            ->get();

        foreach ($cares as $care) {
            $nurseModel = $care->nurse;
            $nurseUser = $nurseModel?->user;
            $careTime = $care->created_at?->timezone('Asia/Baghdad')->format('H:i');
            $dt = $care->date
                ? (is_string($care->date) ? $care->date : $care->date->format('Y-m-d'))
                : ($care->created_at?->timezone('Asia/Baghdad')->format('Y-m-d') ?? '');
            if ($dt !== '' && !preg_match('/\d{2}:\d{2}/', $dt) && $careTime) {
                $dt = $dt . ' ' . $careTime;
            }
            $apptServices = is_array($care->appointment?->services)
                ? array_values(array_filter(array_map('strval', $care->appointment->services)))
                : [];
            $fullCareTitle = !empty($apptServices) ? implode($sep, $apptServices) : $careDefaultTitle;
            $shortCareTitle = count($apptServices) > 1
                ? $apptServices[0] . ' (+' . (count($apptServices) - 1) . ')'
                : $fullCareTitle;
            $records->push([
                'id' => 'care_' . $care->id,
                'source' => 'care',
                'title' => $shortCareTitle,
                'full_title' => $fullCareTitle,
                'services' => $apptServices,
                'nurse_name' => $nurseUser ? \App\Support\ApiLocale::pickField($nurseUser, 'name', $lang, $mobileNurseLabel) : $mobileNurseLabel,
                'nurse_name_en' => $nurseUser?->name_en ?? null,
                'nurse_name_ar' => $nurseUser?->name_ar ?? null,
                'nurse_name_kmr' => $nurseUser?->name_kmr ?? null,
                'nurse_phone' => $nurseModel?->phone ?? ($nurseUser?->phone ?? null),
                'nurse_specialty' => $nurseModel ? \App\Support\ApiLocale::pickField($nurseModel, 'specialty', $lang, $nurseModel->specialty ?? '') : null,
                'service_type' => $care->appointment?->type ?? $nurseModel?->service_type ?? 'home_nursing',
                'address' => $care->appointment?->address ?? null,
                'fee' => $care->appointment?->fee !== null ? (float) $care->appointment->fee : null,
                'date' => $dt,
                'symptoms' => $care->symptoms,
                'vitals' => is_array($care->vitals) ? $care->vitals : null,
                'medication_given' => $care->medication_given,
                'notes' => trim((string) ($care->notes ?? '')) ?: null,
                'status' => $recordedStatusLabel,
                'created_at' => $care->created_at?->timezone('Asia/Baghdad')->format('Y-m-d H:i') ?? now('Asia/Baghdad')->format('Y-m-d H:i'),
                '_sort' => $care->created_at?->timestamp ?? 0,
            ]);
        }

        $nursingOrders = Order::with(['items', 'assignedNurse.nurse', 'assignedDriver'])
            ->where('patient_id', $patientId)
            ->forNursing()
            ->whereIn('status', ['completed', 'delivered', 'done'])
            ->latest()
            ->get();

        foreach ($nursingOrders as $order) {
            $names = $order->items?->pluck('item_name')->filter()->values() ?? collect();
            $itemDetails = $order->items?->map(fn ($it) => [
                'name' => $it->item_name,
                'quantity' => (int) ($it->quantity ?? 1),
                'price' => (float) ($it->price ?? 0),
            ])->values()->all() ?? [];
            $fullTitle = $names->isNotEmpty() ? $names->join($sep) : $nursingServiceTitle;
            $shortTitle = $names->count() > 1
                ? $names->first() . ' (+' . ($names->count() - 1) . ')'
                : $fullTitle;
            $nurseUser = $order->assignedNurse;
            $nurseModel = $nurseUser?->nurse;
            $driverUser = $order->assignedDriver;
            $nurseName = $nurseUser
                ? \App\Support\ApiLocale::pickField($nurseUser, 'name', $lang, $mobileNurseLabel)
                : (($order->patient_details['staff_name'] ?? null)
                    ?? ($driverUser ? \App\Support\ApiLocale::pickField($driverUser, 'name', $lang, $mobileNurseLabel) : null)
                    ?? $mobileNurseLabel);
            $nursePhone = $nurseModel?->phone
                ?? $nurseUser?->phone
                ?? ($order->patient_details['staff_phone'] ?? null);
            $driverName = ($driverUser && $driverUser->id !== $nurseUser?->id)
                ? \App\Support\ApiLocale::pickField($driverUser, 'name', $lang, $driverUser->name ?? '')
                : null;
            $driverPhone = ($driverUser && $driverUser->id !== $nurseUser?->id) ? $driverUser->phone : null;
            $resolvedLoc = $order->resolvePatientLocation();
            $address = trim((string) ($resolvedLoc['address'] ?? ''));
            $orderNotes = trim((string) ($resolvedLoc['notes'] ?? ''));
            $refDate = $order->scheduled_at ?? $order->updated_at ?? $order->created_at;

            $records->push([
                'id' => 'order_' . $order->id,
                'order_id' => $order->id,
                'source' => 'order',
                'title' => $shortTitle,
                'full_title' => $fullTitle,
                'services' => $names->all(),
                'items' => $itemDetails,
                'nurse_name' => $nurseName,
                'nurse_name_en' => $nurseUser?->name_en ?? null,
                'nurse_name_ar' => $nurseUser?->name_ar ?? null,
                'nurse_name_kmr' => $nurseUser?->name_kmr ?? null,
                'nurse_phone' => $nursePhone,
                'nurse_specialty' => $nurseModel ? \App\Support\ApiLocale::pickField($nurseModel, 'specialty', $lang, $nurseModel->specialty ?? '') : null,
                'driver_name' => $driverName,
                'driver_phone' => $driverPhone,
                'service_type' => $nurseModel?->service_type ?? ($order->service_type ?? 'home_nursing'),
                'address' => $address !== '' ? $address : null,
                'total_price' => (float) ($order->total_price ?? 0),
                'payment_method' => $order->payment_method,
                'date' => $refDate?->timezone('Asia/Baghdad')->format('Y-m-d H:i') ?? '',
                'symptoms' => null,
                'vitals' => null,
                'medication_given' => null,
                'notes' => $orderNotes !== '' ? $orderNotes : null,
                'status' => $completedStatusLabel,
                'created_at' => $order->created_at?->timezone('Asia/Baghdad')->format('Y-m-d H:i') ?? '',
                '_sort' => $order->created_at?->timestamp ?? 0,
            ]);
        }

        $linkedApptIds = $cares->pluck('appointment_id')->filter()->all();
        $nurseAppts = NurseAppointment::with(['nurse.user'])
            ->where('patient_id', $patientId)
            ->where('status', 'completed')
            ->when(!empty($linkedApptIds), fn ($q) => $q->whereNotIn('id', $linkedApptIds))
            ->latest()
            ->get();

        foreach ($nurseAppts as $appt) {
            $nurseModel = $appt->nurse;
            $nurseUser = $nurseModel?->user;
            $apptServices = is_array($appt->services)
                ? array_values(array_filter(array_map('strval', $appt->services)))
                : [];
            $fullApptTitle = !empty($apptServices) ? implode($sep, $apptServices) : $nurseVisitTitle;
            $shortApptTitle = count($apptServices) > 1
                ? $apptServices[0] . ' (+' . (count($apptServices) - 1) . ')'
                : $fullApptTitle;
            $records->push([
                'id' => 'appt_' . $appt->id,
                'source' => 'appointment',
                'title' => $shortApptTitle,
                'full_title' => $fullApptTitle,
                'services' => $apptServices,
                'nurse_name' => $nurseUser ? \App\Support\ApiLocale::pickField($nurseUser, 'name', $lang, $mobileNurseLabel) : $mobileNurseLabel,
                'nurse_name_en' => $nurseUser?->name_en ?? null,
                'nurse_name_ar' => $nurseUser?->name_ar ?? null,
                'nurse_name_kmr' => $nurseUser?->name_kmr ?? null,
                'nurse_phone' => $nurseModel?->phone ?? ($nurseUser?->phone ?? null),
                'nurse_specialty' => $nurseModel ? \App\Support\ApiLocale::pickField($nurseModel, 'specialty', $lang, $nurseModel->specialty ?? '') : null,
                'service_type' => $appt->type ?? $nurseModel?->service_type ?? 'home_nursing',
                'address' => trim((string) ($appt->address ?? '')) ?: null,
                'fee' => $appt->fee !== null ? (float) $appt->fee : null,
                'date' => $appt->appointment_date ? \Carbon\Carbon::parse($appt->appointment_date)->format('Y-m-d H:i') : '',
                'symptoms' => null,
                'vitals' => null,
                'medication_given' => null,
                'notes' => trim((string) ($appt->notes ?? '')) ?: null,
                'status' => $completedStatusLabel,
                'created_at' => $appt->created_at?->timezone('Asia/Baghdad')->format('Y-m-d H:i') ?? '',
                '_sort' => $appt->created_at?->timestamp ?? 0,
            ]);
        }

        $sorted = $records->sortByDesc('_sort')
            ->map(function ($r) {
                unset($r['_sort']);
                return $r;
            })
            ->values();

        return response()->json([
            'success' => true,
            'data' => $sorted,
        ]);
    }
}
