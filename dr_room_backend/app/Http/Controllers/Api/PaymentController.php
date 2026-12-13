<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Appointment;
use App\Models\Order;
use App\Models\Transaction;
use App\Services\WaylPaymentService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class PaymentController extends Controller
{
    /**
     * Create payment intent
     */
    public function createIntent(Request $request)
    {
        $request->validate([
            'amount' => 'required|numeric|min:1',
            'currency' => 'nullable|string|max:8',
            'title' => 'nullable|string|max:120',
            'description' => 'nullable|string|max:255',
            'payable_type' => 'nullable|string|in:' . Order::class . ',' . Appointment::class,
            'payable_id' => 'nullable|integer',
        ]);

        if ($request->input('payable_type') === Order::class && $request->filled('payable_id')) {
            $order = Order::findOrFail((int) $request->input('payable_id'));
            if ((int) $order->patient_id !== (int) Auth::id()) {
                return response()->json(['message' => 'دەسەڵاتت نییە بۆ پارەدانی ئەم داواکارییە'], 403);
            }
        }

        $id = 'pi_' . Str::random(20);
        $clientSecret = 'seti_' . Str::random(24);

        Transaction::create([
            'reference'   => 'txn_' . Str::random(16),
            'intent_id'   => $id,
            'user_id'     => Auth::id(),
            'amount'      => (float)$request->amount,
            'currency'    => $request->currency ?? 'IQD',
            'status'      => 'pending',
            'method'      => $request->input('method', 'cash'),
            'description' => $request->description,
            'payable_type' => $request->input('payable_type'),
            'payable_id'   => $request->input('payable_id'),
        ]);

        return response()->json([
            'id' => $id,
            'clientSecret' => $clientSecret,
            'amount' => (float)$request->amount,
            'currency' => $request->currency ?? 'IQD',
            'status' => 'requires_payment_method',
            'created' => now()->toIso8601String(),
        ], 201);
    }

    /**
     * Confirm payment (never bypasses Wayl verification for online gateways).
     */
    public function confirm(Request $request, WaylPaymentService $wayl)
    {
        $request->validate([
            'paymentIntentId' => 'required|string',
            'paymentMethodId' => 'nullable|string',
        ]);

        $record = Transaction::where('intent_id', $request->paymentIntentId)
            ->orWhere('reference', $request->paymentIntentId)
            ->first();

        if (!$record) {
            return response()->json(['message' => 'Payment transaction not found.'], 404);
        }

        if ($record->user_id !== null && (int) $record->user_id !== (int) Auth::id() && (Auth::user()?->role ?? '') !== 'admin') {
            return response()->json(['message' => 'Forbidden.'], 403);
        }

        $isWaylOrOnline = ($record->meta['provider'] ?? null) === 'wayl'
            || (bool) ($record->meta['is_online'] ?? false)
            || $record->method !== 'cash';

        if ($isWaylOrOnline) {
            if ($record->status !== 'completed') {
                if (!$wayl->isConfigured()) {
                    return response()->json(['message' => 'Wayl gateway verification required.'], 422);
                }

                $res = $wayl->getLink($record->reference);
                if ($res['ok']) {
                    $record = $this->syncWaylTransaction(
                        $record,
                        (string) $res['wayl_status'],
                        $res['payment_method'] ?? null,
                        (array) ($res['raw'] ?? []),
                        $res['completed_at'] ?? null,
                        $wayl
                    );
                }

                if ($record->status !== 'completed') {
                    return response()->json([
                        'message' => 'پارەدان هێشتا لە لایەن دەروازەی Wayl پشتڕاست نەکراوەتەوە.',
                        'status' => $record->status,
                    ], 422);
                }
            }
        } else {
            $actorRole = (string) (Auth::user()?->role ?? '');
            if (!in_array($actorRole, ['admin', 'staff', 'driver'], true)) {
                return response()->json([
                    'message' => 'تەنها ئەدمین یان شۆفێر دەتوانێت پارەدانی کاش پشتڕاست بکاتەوە.',
                ], 403);
            }
            $record->update([
                'status'  => 'completed',
                'method'  => $request->input('method', $record->method),
                'paid_at' => $record->paid_at ?? now(),
                'meta'    => array_merge($record->meta ?? [], [
                    'payment_method_id' => $request->paymentMethodId,
                ]),
            ]);
        }

        return response()->json([
            'id' => $record->reference,
            'amount' => (float)$record->amount,
            'currency' => $record->currency,
            'status' => $record->status,
            'description' => $record->description ?? 'Medical Service Payment',
            'date' => $record->paid_at?->toIso8601String() ?? now()->toIso8601String(),
            'paymentMethod' => [
                'id' => $request->paymentMethodId ?? ('pm_' . $record->method),
                'type' => $record->method,
                'last4' => $record->method === 'cash' ? 'COD' : 'ONL',
                'brand' => $record->method,
            ],
            'receiptUrl' => url('/api/payments/receipt/' . $record->reference),
        ]);
    }

    /**
     * Get transaction history (deduplicated across Transactions and Orders).
     */
    public function history(Request $request)
    {
        $user = Auth::user();
        $recordedModels = Transaction::where('user_id', $user?->id)
            ->latest()
            ->get();

        $linkedOrderIds = $recordedModels
            ->where('payable_type', Order::class)
            ->pluck('payable_id')
            ->filter()
            ->map(fn ($id) => (int) $id)
            ->all();

        $orders = Order::where('patient_id', $user?->id)
            ->when(!empty($linkedOrderIds), fn ($q) => $q->whereNotIn('id', $linkedOrderIds))
            ->orderBy('created_at', 'desc')
            ->get();

        $recorded = $recordedModels->map(fn (Transaction $t) => [
            'id' => $t->reference,
            'amount' => (float)$t->amount,
            'currency' => $t->currency,
            'status' => $t->status,
            'description' => $t->description ?? 'Medical Service',
            'date' => ($t->paid_at ?? $t->created_at)->toIso8601String(),
            'paymentMethod' => [
                'id' => 'pm_' . $t->method,
                'type' => $t->method,
                'last4' => $t->method === 'cash' ? 'COD' : 'ONL',
                'brand' => $t->method,
            ],
            'receiptUrl' => url('/api/payments/receipt/' . $t->reference),
        ]);

        $transactions = $orders->map(function ($order) {
            $orderStatus = ($order->payment_status === 'paid' || $order->status === 'completed')
                ? 'completed'
                : ($order->status === 'cancelled' || $order->status === 'rejected' ? 'failed' : 'pending');
            $method = $order->payment_method ?: 'cash';

            return [
                'id' => 'txn_ord_' . $order->id,
                'amount' => (float)$order->total_price,
                'currency' => 'IQD',
                'status' => $orderStatus,
                'description' => ucfirst($order->service_type) . ' Order #' . $order->id,
                'date' => $order->created_at ? $order->created_at->toIso8601String() : now()->toIso8601String(),
                'paymentMethod' => [
                    'id' => 'pm_' . $method,
                    'type' => $method,
                    'last4' => $method === 'cash' ? 'COD' : 'ONL',
                    'brand' => $method,
                ],
                'receiptUrl' => url('/api/payments/receipt/txn_ord_' . $order->id),
            ];
        });

        return response()->json([
            'success' => true,
            'data' => $recorded->concat($transactions)->sortByDesc('date')->values(),
        ]);
    }

    /**
     * Get single transaction (enforces ownership or admin access).
     */
    public function show($id)
    {
        $user = Auth::user();
        $tx = Transaction::where('reference', $id)
            ->orWhere('intent_id', $id)
            ->orWhere(function ($q) use ($id) {
                if (ctype_digit((string) $id)) {
                    $q->where('id', (int) $id);
                }
            })
            ->first();

        if (!$tx) {
            return response()->json(['message' => 'Transaction not found.'], 404);
        }

        if ($tx->user_id !== null && (int) $tx->user_id !== (int) $user?->id && ($user?->role ?? '') !== 'admin') {
            return response()->json(['message' => 'Forbidden.'], 403);
        }

        return response()->json([
            'id' => $tx->reference,
            'amount' => (float) $tx->amount,
            'currency' => $tx->currency,
            'status' => $tx->status,
            'description' => $tx->description ?? 'Medical Service',
            'date' => ($tx->paid_at ?? $tx->created_at)->toIso8601String(),
            'paymentMethod' => [
                'id' => 'pm_' . $tx->method,
                'type' => $tx->method,
                'last4' => $tx->method === 'cash' ? 'COD' : 'ONL',
                'brand' => $tx->method,
            ],
            'receiptUrl' => url('/api/payments/receipt/' . $tx->reference),
        ]);
    }

    /**
     * Get saved payment methods
     */
    public function methods(Request $request)
    {
        return response()->json([
            'success' => true,
            'data' => [
                [
                    'id' => 'pm_cash',
                    'type' => 'cash',
                    'title' => 'Cash on Delivery',
                    'isDefault' => true,
                ],
                [
                    'id' => 'pm_fib',
                    'type' => 'fib',
                    'title' => 'First Iraqi Bank (FIB)',
                    'isDefault' => false,
                ],
                [
                    'id' => 'pm_fastpay',
                    'type' => 'fastpay',
                    'title' => 'FastPay',
                    'isDefault' => false,
                ],
                [
                    'id' => 'pm_zaincash',
                    'type' => 'zaincash',
                    'title' => 'ZainCash',
                    'isDefault' => false,
                ],
                [
                    'id' => 'pm_qicard',
                    'type' => 'qi_card',
                    'title' => 'Qi Card (کی کارد)',
                    'isDefault' => false,
                ],
            ]
        ]);
    }

    /**
     * Store payment method
     */
    public function storeMethod(Request $request)
    {
        return response()->json([
            'success' => true,
            'message' => 'Payment method saved successfully',
            'data' => [
                'id' => 'pm_' . Str::random(10),
                'type' => $request->type ?? 'card',
                'title' => $request->title ?? 'New Payment Method',
            ]
        ], 201);
    }

    /**
     * Delete payment method
     */
    public function deleteMethod($id)
    {
        return response()->json([
            'success' => true,
            'message' => 'Payment method deleted successfully'
        ]);
    }

    /**
     * Get payment receipt (enforces ownership or admin access).
     */
    public function receipt($id)
    {
        $user = Auth::user();
        $tx = Transaction::where('reference', $id)
            ->orWhere('intent_id', $id)
            ->first();

        if (!$tx && str_starts_with((string) $id, 'txn_ord_')) {
            $orderId = (int) substr((string) $id, 8);
            $order = Order::find($orderId);
            if ($order) {
                if ((int) $order->patient_id !== (int) $user?->id && ($user?->role ?? '') !== 'admin') {
                    return response()->json(['message' => 'Forbidden.'], 403);
                }

                return response()->json([
                    'receiptId' => $id,
                    'receipt_url' => url('/api/payments/receipt/' . $id),
                    'amount' => (float) $order->total_price,
                    'currency' => 'IQD',
                    'date' => $order->created_at?->toIso8601String() ?? now()->toIso8601String(),
                    'status' => $order->payment_status === 'paid' || $order->status === 'completed' ? 'Paid' : 'Pending',
                    'issuedTo' => $user ? $user->name : 'Patient',
                ]);
            }
        }

        if (!$tx) {
            return response()->json(['message' => 'Receipt not found.'], 404);
        }

        if ($tx->user_id !== null && (int) $tx->user_id !== (int) $user?->id && ($user?->role ?? '') !== 'admin') {
            return response()->json(['message' => 'Forbidden.'], 403);
        }

        return response()->json([
            'receiptId' => $tx->reference,
            'receipt_url' => url('/api/payments/receipt/' . $tx->reference),
            'amount' => (float) $tx->amount,
            'currency' => $tx->currency,
            'date' => ($tx->paid_at ?? $tx->created_at)->toIso8601String(),
            'status' => $tx->status === 'completed' ? 'Paid' : ucfirst($tx->status),
            'issuedTo' => $tx->user?->name ?? ($user ? $user->name : 'Patient'),
        ]);
    }

    /**
     * Health check for Wayl gateway integration.
     */
    public function waylHealth(WaylPaymentService $wayl)
    {
        $res = $wayl->verifyAuthKey();

        return response()->json([
            'success'     => $res['ok'],
            'configured'  => $wayl->isConfigured(),
            'environment' => $wayl->environment(),
            'message'     => $res['message'],
        ], $res['ok'] ? 200 : ($res['status'] >= 400 ? $res['status'] : 502));
    }

    /**
     * Create a hosted Wayl checkout session and persist a pending Transaction.
     */
    public function waylCreateLink(Request $request, WaylPaymentService $wayl)
    {
        $validated = $request->validate([
            'amount'         => 'required|numeric|min:1',
            'currency'       => 'nullable|string|max:8',
            'title'          => 'nullable|string|max:120',
            'description'    => 'nullable|string|max:255',
            'payment_method' => 'nullable|string|max:64',
            'order_id'       => 'nullable|integer|exists:orders,id',
            'items'          => 'nullable|array',
            'customer_phone' => 'nullable|string|max:32',
        ]);

        if (! $wayl->isConfigured()) {
            return response()->json([
                'success' => false,
                'message' => 'خزمەتگوزاری پارەدانی ئۆنلاینی Wayl لەسەر سێرڤەر ڕێکنەخراوە',
            ], 503);
        }

        $user = Auth::user();
        $totalIqd = max(1, (int) round((float) $validated['amount']));

        if (! empty($validated['order_id'])) {
            $order = Order::findOrFail((int) $validated['order_id']);
            if ((int) $order->patient_id !== (int) $user?->id) {
                return response()->json([
                    'success' => false,
                    'message' => 'دەسەڵاتت نییە بۆ پارەدانی ئەم داواکارییە',
                ], 403);
            }
            if ($totalIqd < (int) round((float) $order->total_price)) {
                return response()->json([
                    'success' => false,
                    'message' => 'بڕی پارەی دیاریکراو کەمترە لە کۆی گشتی داواکارییەکە',
                ], 422);
            }
        }

        $referenceId = 'drroom_' . ($user?->id ?? 0) . '_' . now()->format('YmdHis') . '_' . Str::lower(Str::random(6));
        $method = Transaction::normalizeMethod($validated['payment_method'] ?? 'wayl', 'wayl');
        if ($method === 'cash') {
            $method = 'wayl';
        }
        $title = trim((string) ($validated['title'] ?? $validated['description'] ?? 'DrRoom Medical Service'));
        $webhookSecret = $wayl->webhookSecret();

        $tx = Transaction::create([
            'reference'    => $referenceId,
            'intent_id'    => $referenceId,
            'user_id'      => $user?->id,
            'amount'       => $totalIqd,
            'currency'     => strtoupper((string) ($validated['currency'] ?? 'IQD')),
            'status'       => 'pending',
            'method'       => $method,
            'description'  => mb_substr($title, 0, 255),
            'payable_type' => ! empty($validated['order_id']) ? Order::class : null,
            'payable_id'   => $validated['order_id'] ?? null,
            'meta'         => [
                'provider'       => 'wayl',
                'gateway_choice' => $validated['payment_method'] ?? $method,
                'customer_phone' => $validated['customer_phone'] ?? $user?->phone,
                'webhook_secret' => $webhookSecret,
                'is_online'      => true,
            ],
        ]);

        $res = $wayl->createLink([
            'reference_id'     => $referenceId,
            'amount'           => $totalIqd,
            'title'            => $title,
            'currency'         => $tx->currency,
            'items'            => $validated['items'] ?? [],
            'custom_parameter' => 'user:' . ($user?->id ?? 0) . '|method:' . $method,
            'redirection_url'  => $this->waylPublicUrl('/payment/wayl/callback'),
            'webhook_url'      => $this->waylPublicUrl('/api/payments/wayl/webhook'),
            'webhook_secret'   => $webhookSecret,
        ]);

        if (! $res['ok']) {
            $tx->update([
                'status' => 'failed',
                'meta'   => array_merge($tx->meta ?? [], [
                    'wayl_error' => $res['message'],
                    'wayl_raw'   => $res['raw'] ?? null,
                ]),
            ]);

            return response()->json([
                'success' => false,
                'message' => $res['message'],
            ], $res['status'] >= 400 && $res['status'] < 600 ? $res['status'] : 502);
        }

        $tx->update([
            'meta' => array_merge($tx->meta ?? [], [
                'wayl_id'     => $res['wayl_id'],
                'wayl_code'   => $res['code'],
                'wayl_url'    => $res['url'],
                'wayl_status' => $res['wayl_status'],
            ]),
        ]);

        return response()->json([
            'success'      => true,
            'reference_id' => $referenceId,
            'payment_url'  => $res['url'],
            'wayl_id'      => $res['wayl_id'],
            'status'       => $tx->status,
            'wayl_status'  => $res['wayl_status'],
            'amount'       => (int) $tx->amount,
            'currency'     => $tx->currency,
        ], 201);
    }

    /**
     * Poll Wayl for link status and synchronize local Transaction + Order.
     */
    public function waylStatus(Request $request, string $referenceId, WaylPaymentService $wayl)
    {
        $tx = $this->findWaylTransaction($referenceId);
        if (! $tx) {
            return response()->json(['success' => false, 'message' => 'Transaction not found.'], 404);
        }

        $user = Auth::user();
        if ((int) $tx->user_id !== (int) $user?->id && ($user?->role ?? '') !== 'admin') {
            return response()->json(['success' => false, 'message' => 'Forbidden.'], 403);
        }

        if ($tx->status !== 'completed') {
            $res = $wayl->getLink($referenceId);
            if (! $res['ok']) {
                return response()->json([
                    'success'      => false,
                    'reference_id' => $referenceId,
                    'status'       => $tx->status,
                    'paid'         => false,
                    'failed'       => $tx->status === 'failed',
                    'message'      => $res['message'],
                ], $res['status'] >= 400 ? $res['status'] : 502);
            }

            $tx = $this->syncWaylTransaction(
                $tx,
                (string) $res['wayl_status'],
                $res['payment_method'] ?? null,
                (array) ($res['raw'] ?? []),
                $res['completed_at'] ?? null,
                $wayl
            );
        }

        return response()->json([
            'success'        => true,
            'reference_id'   => $tx->reference,
            'status'         => $tx->status,
            'wayl_status'    => $tx->meta['wayl_status'] ?? $tx->status,
            'paid'           => $tx->status === 'completed',
            'failed'         => $tx->status === 'failed',
            'payment_method' => $tx->meta['wayl_payment_method'] ?? $tx->method,
            'amount'         => (float) $tx->amount,
            'currency'       => $tx->currency,
            'completed_at'   => $tx->paid_at?->toIso8601String(),
        ]);
    }

    /**
     * Mark a pending Wayl checkout attempt as cancelled when closed by the user.
     */
    public function waylCancel(Request $request, string $referenceId)
    {
        $tx = $this->findWaylTransaction($referenceId);
        if (! $tx) {
            return response()->json(['success' => false, 'message' => 'Transaction not found.'], 404);
        }

        $user = Auth::user();
        if ((int) $tx->user_id !== (int) $user?->id && ($user?->role ?? '') !== 'admin') {
            return response()->json(['success' => false, 'message' => 'Forbidden.'], 403);
        }

        if ($tx->status !== 'completed') {
            $tx->update([
                'status' => 'failed',
                'meta'   => array_merge($tx->meta ?? [], [
                    'wayl_status'       => 'Cancelled',
                    'cancelled_by_user' => true,
                ]),
            ]);
        }

        return response()->json([
            'success'      => true,
            'reference_id' => $tx->reference,
            'status'       => $tx->status,
        ]);
    }

    /**
     * Receive signed Wayl webhook callbacks (x-wayl-signature-256).
     */
    public function waylWebhook(Request $request, WaylPaymentService $wayl)
    {
        $rawBody = $request->getContent();
        $signature = $request->header('x-wayl-signature-256') ?? $request->header('X-WAYL-SIGNATURE-256');
        $payload = json_decode($rawBody, true);
        if (! is_array($payload)) {
            $payload = $request->all();
        }

        $data = is_array($payload['data'] ?? null) ? $payload['data'] : $payload;
        $referenceId = (string) ($data['referenceId'] ?? $payload['referenceId'] ?? '');
        $tx = $referenceId !== '' ? $this->findWaylTransaction($referenceId) : null;
        $secretOverride = $tx?->meta['webhook_secret'] ?? null;

        if (! $wayl->verifyWebhookSignature($rawBody, $signature, is_string($secretOverride) ? $secretOverride : null)) {
            return response()->json(['success' => false, 'message' => 'Invalid webhook signature.'], 401);
        }

        if (! $tx) {
            return response()->json(['received' => true, 'matched' => false]);
        }

        $waylStatus = (string) ($data['status'] ?? $payload['status'] ?? '');
        $waylMethod = $data['paymentMethod'] ?? $payload['paymentMethod'] ?? null;
        $completedAt = $data['completedAt'] ?? $payload['completedAt'] ?? null;

        $tx = $this->syncWaylTransaction($tx, $waylStatus, $waylMethod, $payload, $completedAt, $wayl);

        return response()->json([
            'received'     => true,
            'matched'      => true,
            'reference_id' => $tx->reference,
            'status'       => $tx->status,
        ]);
    }

    /**
     * Render Wayl browser/WebView redirection landing page.
     */
    public function waylCallback(Request $request, WaylPaymentService $wayl)
    {
        $rawRef = trim((string) ($request->query('referenceId') ?? $request->query('reference') ?? ''));
        $reference = $rawRef !== '' ? (strtok($rawRef, '/?') ?: $rawRef) : '';
        $status = 'pending';

        if ($reference !== '') {
            $tx = $this->findWaylTransaction($reference);
            if ($tx) {
                if ($tx->status !== 'completed' && $wayl->isConfigured()) {
                    $res = $wayl->getLink($reference);
                    if ($res['ok']) {
                        $tx = $this->syncWaylTransaction(
                            $tx,
                            (string) $res['wayl_status'],
                            $res['payment_method'] ?? null,
                            (array) ($res['raw'] ?? []),
                            $res['completed_at'] ?? null,
                            $wayl
                        );
                    }
                }
                $status = $tx->status;
            }
        }

        return response()->view('payments.wayl-callback', [
            'reference' => $reference,
            'status'    => $status,
        ]);
    }

    private function waylPublicUrl(string $path): string
    {
        $generated = url($path);
        $host = (string) parse_url($generated, PHP_URL_HOST);

        if ($host !== '' && !in_array($host, ['localhost', '127.0.0.1'], true) && str_starts_with($generated, 'http://')) {
            return 'https://' . substr($generated, 7);
        }

        return $generated;
    }

    private function findWaylTransaction(string $referenceId): ?Transaction
    {
        return Transaction::where('reference', $referenceId)
            ->orWhere('intent_id', $referenceId)
            ->first();
    }

    private function syncWaylTransaction(
        Transaction $tx,
        string $waylStatus,
        ?string $waylPaymentMethod,
        array $rawPayload,
        ?string $completedAt,
        WaylPaymentService $wayl
    ): Transaction {
        [$updatedTx, $justCompleted, $linkedOrder] = DB::transaction(function () use ($tx, $waylStatus, $waylPaymentMethod, $rawPayload, $completedAt, $wayl) {
            $locked = Transaction::whereKey($tx->id)->lockForUpdate()->firstOrFail();
            $wasCompleted = $locked->status === 'completed';
            $mapped = $wayl->mapStatus($waylStatus);

            $nextStatus = $wasCompleted ? 'completed' : $mapped;
            $paidAt = $locked->paid_at;
            if ($nextStatus === 'completed' && ! $paidAt) {
                $paidAt = $completedAt ? \Illuminate\Support\Carbon::parse($completedAt) : now();
            }

            $locked->update([
                'status'  => $nextStatus,
                'paid_at' => $paidAt,
                'meta'    => array_merge($locked->meta ?? [], [
                    'wayl_status'         => $waylStatus,
                    'wayl_payment_method' => $waylPaymentMethod ?? ($locked->meta['wayl_payment_method'] ?? null),
                    'wayl_completed_at'   => $completedAt ?? ($locked->meta['wayl_completed_at'] ?? null),
                    'wayl_last_payload'   => $rawPayload,
                ]),
            ]);

            $order = null;
            if ($nextStatus === 'completed' && $locked->payable_type === Order::class && $locked->payable_id) {
                $order = Order::find($locked->payable_id);
                if ($order && \Illuminate\Support\Facades\Schema::hasColumn('orders', 'payment_status')) {
                    $order->update(['payment_status' => 'paid']);
                }
            }

            return [$locked->fresh(), ! $wasCompleted && $nextStatus === 'completed', $order];
        });

        if ($justCompleted) {
            \App\Services\OrderNotificationService::notifyPaymentCompleted($updatedTx, $linkedOrder);
        }

        return $updatedTx;
    }
}
