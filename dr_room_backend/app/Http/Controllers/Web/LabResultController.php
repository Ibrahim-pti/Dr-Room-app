<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use App\Models\LabResult;
use App\Models\LabTest;
use App\Models\Order;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class LabResultController extends Controller
{
    public function index()
    {
        $lab = Auth::user()->lab;
        $results = LabResult::where('lab_id', $lab->id)->with(['patient', 'test'])->latest()->paginate(15);
        return view('lab.results.index', compact('results'));
    }

    public function create(Request $request)
    {
        $lab = Auth::user()->lab;
        $tests = LabTest::where('lab_id', $lab->id)->where('is_active', true)->get();

        $selectedOrderId = $request->get('order_id');
        $selectedPatientId = $request->get('patient_id');
        $selectedTestId = $request->get('test_id');
        $order = null;

        if ($selectedOrderId) {
            $order = Order::with(['items', 'patient'])->find($selectedOrderId);
            if ($order && $order->assigned_lab_id !== null && (int) $order->assigned_lab_id !== (int) Auth::id()) {
                abort(403);
            }
            if ($order && !$selectedPatientId) {
                $selectedPatientId = $order->patient_id ?? $order->user_id;
            }
        }

        // Only expose patients who actually have orders with this lab (or the selected order's patient)
        $orderPatientIds = Order::where('assigned_lab_id', Auth::id())
            ->whereNotNull('patient_id')
            ->distinct()
            ->pluck('patient_id');
        if ($selectedPatientId && !$orderPatientIds->contains((int) $selectedPatientId)) {
            $orderPatientIds->push((int) $selectedPatientId);
        }
        $patients = User::where('role', 'patient')
            ->whereIn('id', $orderPatientIds)
            ->get();

        return view('lab.results.create', compact('tests', 'patients', 'selectedPatientId', 'selectedOrderId', 'selectedTestId', 'order'));
    }

    public function store(Request $request)
    {
        $lab = Auth::user()->lab;
        $request->validate([
            'patient_id' => 'required|exists:users,id',
            'status' => 'required|string|in:pending,completed',
            'file' => 'nullable|file|mimes:pdf,jpg,jpeg,png|max:10240',
            'notes' => 'nullable|string',
        ]);

        $filePath = null;
        if ($request->hasFile('file')) {
            $filePath = $request->file('file')->store('lab_results', 'public');
        }

        $order = $request->order_id ? Order::with('items')->find($request->order_id) : null;
        $userId = (int) Auth::id();

        if ($order && $order->assigned_lab_id !== null && (int) $order->assigned_lab_id !== $userId) {
            abort(403);
        }

        if ($order && (int) $order->patient_id !== (int) $request->patient_id) {
            abort(403);
        }

        // Validate submitted test_id(s) belong to this lab
        $validLabTestIds = LabTest::where('lab_id', $lab->id)->pluck('id')->all();
        if ($request->filled('test_id') && !in_array((int) $request->test_id, $validLabTestIds, true)) {
            abort(403);
        }
        if ($request->has('test_results') && is_array($request->test_results)) {
            foreach (array_keys($request->test_results) as $testId) {
                if (!in_array((int) $testId, $validLabTestIds, true)) {
                    abort(403);
                }
            }
        }

        \Illuminate\Support\Facades\DB::transaction(function () use ($request, $lab, $filePath, $order, $userId) {
            // If multiple tests submitted from order items
            if ($request->has('test_results') && is_array($request->test_results)) {
                foreach ($request->test_results as $testId => $val) {
                    LabResult::create([
                        'lab_id' => $lab->id,
                        'patient_id' => $request->patient_id,
                        'test_id' => $testId,
                        'result_value' => $val,
                        'status' => $request->status,
                        'file_path' => $filePath,
                        'notes' => $request->notes,
                    ]);
                }
            } elseif ($request->filled('test_id')) {
                LabResult::create([
                    'lab_id' => $lab->id,
                    'patient_id' => $request->patient_id,
                    'test_id' => $request->test_id,
                    'result_value' => $request->result_value,
                    'status' => $request->status,
                    'file_path' => $filePath,
                    'notes' => $request->notes,
                ]);
            } else {
                $firstTest = LabTest::where('lab_id', $lab->id)->first();
                LabResult::create([
                    'lab_id' => $lab->id,
                    'patient_id' => $request->patient_id,
                    'test_id' => $firstTest?->id,
                    'result_value' => $request->result_value ?? 'تەواوکراو',
                    'status' => $request->status,
                    'file_path' => $filePath,
                    'notes' => $request->notes,
                ]);
            }

            if ($order) {
                $newlyAssignedLab = false;
                if ($order->assigned_lab_id === null && $order->isLabService()) {
                    $order->assigned_lab_id = $userId;
                    $newlyAssignedLab = true;
                }
                if ($request->status === 'completed') {
                    $order->markCompletedWithFinancials();
                } else {
                    $order->save();
                }
                if ($newlyAssignedLab) {
                    \App\Services\CommissionService::applyRateToOrder($order);
                }
            }
        });

        // Send In-App notification to patient
        \App\Models\AppNotification::create([
            'user_id' => $request->patient_id,
            'title' => 'ئەنجامی پشکنین ئامادەیە',
            'title_en' => 'Lab Test Result Ready',
            'title_ar' => 'نتيجة الفحص جاهزة',
            'message' => 'ئەنجامی پشکنینەکەت لەلایەن ' . (Auth::user()->name ?? 'تاقیگە') . ' تۆمارکرا و فایلی ڕاپۆرت بەردەستە.',
            'message_en' => 'Your lab test result has been completed. Official report file is available.',
            'message_ar' => 'تم إكمال نتيجة الفحص المخبري وتوفير تقرير التحليل.',
            'type' => 'lab_result',
            'data' => [
                'target' => 'lab_result',
                'category' => 'lab',
                'order_id' => $order?->id,
                'lab_id' => $lab->id,
            ],
            'is_read' => false,
        ]);

        try {
            app(\App\Services\FcmService::class)->sendToUsers(
                [(int) $request->patient_id],
                'ئەنجامی پشکنین ئامادەیە',
                'ئەنجامی پشکنینەکەت لەلایەن ' . (Auth::user()->name ?? 'تاقیگە') . ' تۆمارکرا و فایلی ڕاپۆرت بەردەستە.',
                [
                    'target' => 'lab_result',
                    'category' => 'lab',
                    'order_id' => $order ? (string) $order->id : '',
                    'type' => 'lab_result',
                ]
            );
        } catch (\Throwable $e) {}

        return redirect()->route('lab.patients.index')->with('success', 'ئەنجامی پشکنین بە سەرکەوتوویی تۆمارکرا و ڕاستەوخۆ بۆ نەخۆش نێردرا.');
    }

    public function edit(LabResult $result)
    {
        $lab = Auth::user()->lab;
        if ($result->lab_id !== $lab->id) { abort(403); }
        $tests = LabTest::where('lab_id', $lab->id)->where('is_active', true)->get();
        return view('lab.results.edit', compact('result', 'tests'));
    }

    public function update(Request $request, LabResult $result)
    {
        if ($result->lab_id !== Auth::user()->lab->id) { abort(403); }
        
        $validated = $request->validate([
            'test_id' => 'required|exists:lab_tests,id',
            'result_value' => 'nullable|string',
            'status' => 'required|string|in:pending,completed',
            'file' => 'nullable|file|mimes:pdf,jpg,jpeg,png|max:10240',
            'notes' => 'nullable|string',
        ]);

        if ($request->hasFile('file')) {
            $validated['file_path'] = $request->file('file')->store('lab_results', 'public');
        }

        $result->update($validated);
        return redirect()->route('lab.results.index')->with('success', 'ئەنجام نوێکرایەوە.');
    }

    public function destroy(LabResult $result)
    {
        if ($result->lab_id !== Auth::user()->lab->id) { abort(403); }
        $result->delete();
        return redirect()->route('lab.results.index')->with('success', 'ئەنجام سڕایەوە.');
    }

    public function officialReport(LabResult $result)
    {
        // When accessed via authenticated lab route, ensure lab owns this result
        if (Auth::check() && Auth::user()->role === 'lab' && Auth::user()->lab && $result->lab_id !== Auth::user()->lab->id) {
            abort(403);
        }

        $result->load(['lab.user', 'patient', 'test']);
        $branding = \App\Services\ReportBrandingService::get();

        return view('lab.results.official_report', compact('result', 'branding'));
    }
}
