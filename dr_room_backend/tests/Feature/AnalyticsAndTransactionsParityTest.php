<?php

namespace Tests\Feature;

use App\Models\Order;
use App\Models\Transaction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AnalyticsAndTransactionsParityTest extends TestCase
{
    use RefreshDatabase;

    public function test_analytics_and_transactions_report_exact_same_cash_and_online_revenue_for_localized_cash_orders(): void
    {
        $admin = User::create([
            'name' => 'Yahya Admin',
            'phone' => '07506148003',
            'password' => bcrypt('DrRoom@2026'),
            'role' => 'admin',
            'status' => 'approved',
        ]);

        $patient = User::create([
            'name' => 'Patient A',
            'phone' => '07503331111',
            'password' => bcrypt('Secret123!'),
            'role' => 'patient',
            'status' => 'approved',
        ]);

        $monthStart = now('Asia/Baghdad')->startOfMonth()->addHours(12);

        // Localized Kurdish/Arabic cash orders matching what mobile checkout sends
        foreach ([
            ['pm' => 'کاش', 'amount' => 50000],
            ['pm' => 'پارەی کاش', 'amount' => 40400],
            ['pm' => 'Cash on Delivery', 'amount' => 60000],
            ['pm' => 'كاش', 'amount' => 40000],
        ] as $idx => $spec) {
            $order = Order::create([
                'patient_id' => $patient->id,
                'service_type' => 'nursing',
                'subtotal' => $spec['amount'],
                'total_price' => $spec['amount'],
                'payment_method' => $spec['pm'],
                'status' => 'completed',
            ]);
            $order->forceFill(['created_at' => $monthStart, 'updated_at' => $monthStart])->saveQuietly();

            $tx = Transaction::create([
                'user_id' => $patient->id,
                'payable_type' => Order::class,
                'payable_id' => $order->id,
                'amount' => $spec['amount'],
                'method' => Transaction::normalizeMethod($spec['pm'], 'cash'),
                'status' => 'completed',
                'reference' => 'ORD-CASH-' . $idx,
                'paid_at' => $monthStart,
            ]);
            $tx->forceFill(['created_at' => $monthStart])->saveQuietly();
        }

        // One FIB online order
        $onlineOrder = Order::create([
            'patient_id' => $patient->id,
            'service_type' => 'lab',
            'subtotal' => 25000,
            'total_price' => 25000,
            'payment_method' => 'FIB',
            'status' => 'completed',
        ]);
        $onlineOrder->forceFill(['created_at' => $monthStart, 'updated_at' => $monthStart])->saveQuietly();

        $onlineTx = Transaction::create([
            'user_id' => $patient->id,
            'payable_type' => Order::class,
            'payable_id' => $onlineOrder->id,
            'amount' => 25000,
            'method' => Transaction::normalizeMethod('FIB', 'cash'),
            'status' => 'completed',
            'reference' => 'ORD-FIB-1',
            'paid_at' => $monthStart,
        ]);
        $onlineTx->forceFill(['created_at' => $monthStart])->saveQuietly();

        $month = now('Asia/Baghdad')->format('Y-m');
        $analyticsRes = $this->actingAs($admin, 'sanctum')
            ->getJson("/api/admin/analytics/overview?month={$month}")
            ->assertOk();

        $summary = $analyticsRes->json('data.summary');
        $this->assertEqualsWithDelta(215400.0, (float) $summary['gross_revenue'], 0.01);
        $this->assertEqualsWithDelta(190400.0, (float) $summary['cash_revenue'], 0.01);
        $this->assertEqualsWithDelta(25000.0, (float) $summary['online_revenue'], 0.01);

        $txSummaryRes = $this->actingAs($admin, 'sanctum')
            ->getJson('/api/admin/transactions/summary')
            ->assertOk();

        $byMethod = collect($txSummaryRes->json('by_method'))->keyBy('method');
        $this->assertEqualsWithDelta(190400.0, (float) ($byMethod['cash']['total'] ?? 0), 0.01);
        $this->assertEqualsWithDelta(25000.0, (float) ($byMethod['fib']['total'] ?? 0), 0.01);
    }
}
