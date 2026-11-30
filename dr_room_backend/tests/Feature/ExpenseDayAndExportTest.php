<?php

namespace Tests\Feature;

use App\Models\Expense;
use App\Models\Order;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class ExpenseDayAndExportTest extends TestCase
{
    use RefreshDatabase;

    private function createUser(string $role, ?array $permissions = null): User
    {
        return User::create([
            'name' => ucfirst($role) . ' User',
            'phone' => '0750' . rand(1000000, 9999999),
            'email' => $role . rand(100, 9999) . '@drroom.com',
            'role' => $role,
            'status' => 'approved',
            'permissions' => $permissions,
            'password' => Hash::make('password123'),
        ]);
    }

    private function createCompletedOrder(User $patient, float $totalPrice, float $commissionAmount, string $utcTimestamp): Order
    {
        $order = Order::create([
            'patient_id' => $patient->id,
            'service_type' => 'lab',
            'subtotal' => $totalPrice,
            'extra_fee' => 0,
            'total_price' => $totalPrice,
            'commission_rate' => $totalPrice > 0 ? round(($commissionAmount / $totalPrice) * 100, 2) : 0,
            'commission_amount' => $commissionAmount,
            'provider_net_amount' => $totalPrice - $commissionAmount,
            'status' => 'completed',
            'payment_method' => 'cash',
        ]);
        $order->forceFill(['created_at' => $utcTimestamp, 'updated_at' => $utcTimestamp])->save();
        return $order;
    }

    public function test_expenses_summary_index_and_export_support_day_range_and_budget_context(): void
    {
        $admin = $this->createUser('admin');
        $patient = $this->createUser('patient');
        $staffDenied = $this->createUser('staff', ['manage_orders']);
        $staffAllowed = $this->createUser('staff', ['view_payments']);

        // Set November 2026 monthly budget = 1,000,000 IQD
        $this->actingAs($admin)->postJson('/api/admin/expenses/budget', [
            'year' => 2026,
            'month' => 11,
            'amount' => 1000000,
        ])->assertOk();

        // Expenses across Oct & Nov 2026
        Expense::create([
            'title' => 'October Rent',
            'category' => 'rent',
            'amount' => 400000,
            'currency' => 'IQD',
            'expense_date' => '2026-10-20',
            'created_by' => $admin->id,
        ]);
        Expense::create([
            'title' => 'Nov Early Transport',
            'category' => 'transport',
            'amount' => 150000,
            'currency' => 'IQD',
            'expense_date' => '2026-11-10',
            'created_by' => $admin->id,
        ]);
        Expense::create([
            'title' => 'Daily Fuel',
            'category' => 'transport',
            'amount' => 25000,
            'currency' => 'IQD',
            'expense_date' => '2026-11-15',
            'notes' => 'Ambulance shift',
            'created_by' => $admin->id,
        ]);
        Expense::create([
            'title' => 'Daily Lab Kits',
            'category' => 'lab_supplies',
            'amount' => 75000,
            'currency' => 'IQD',
            'expense_date' => '2026-11-15',
            'notes' => 'Blood tubes',
            'created_by' => $admin->id,
        ]);
        Expense::create([
            'title' => 'Nov Late Marketing',
            'category' => 'marketing',
            'amount' => 50000,
            'currency' => 'IQD',
            'expense_date' => '2026-11-25',
            'created_by' => $admin->id,
        ]);

        // Baghdad is UTC+3:
        // 2026-11-14 20:59:59 UTC = 2026-11-14 23:59:59 Baghdad (excluded from Nov 15)
        // 2026-11-14 21:00:00 UTC = 2026-11-15 00:00:00 Baghdad (included in Nov 15)
        // 2026-11-15 20:59:59 UTC = 2026-11-15 23:59:59 Baghdad (included in Nov 15)
        $this->createCompletedOrder($patient, 200000, 80000, '2026-11-14 20:59:59');
        $this->createCompletedOrder($patient, 100000, 40000, '2026-11-14 21:00:00');
        $this->createCompletedOrder($patient, 150000, 90000, '2026-11-15 20:59:59');

        // 1. Single-day filtering (`from=to=2026-11-15`)
        $dayIndex = $this->actingAs($admin)
            ->getJson('/api/admin/expenses?from=2026-11-15&to=2026-11-15')
            ->assertOk();
        $this->assertCount(2, $dayIndex->json('data.data'));

        $daySummary = $this->actingAs($admin)
            ->getJson('/api/admin/expenses/summary?date=2026-11-15')
            ->assertOk()
            ->assertJsonPath('data.period_mode', 'day')
            ->assertJsonPath('data.from', '2026-11-15')
            ->assertJsonPath('data.to', '2026-11-15')
            ->assertJsonPath('data.expenses_count', 2)
            ->assertJsonPath('data.completed_orders_count', 2);

        $this->assertEquals(100000.0, (float) $daySummary->json('data.total_expenses'));
        $this->assertEquals(300000.0, (float) $daySummary->json('data.month_expenses'));
        $this->assertEquals(1000000.0, (float) $daySummary->json('data.monthly_budget'));
        $this->assertEquals(700000.0, (float) $daySummary->json('data.budget_remaining'));
        $this->assertEquals(30.0, (float) $daySummary->json('data.budget_used_percent'));
        $this->assertEquals(250000.0, (float) $daySummary->json('data.total_gross_volume'));
        $this->assertEquals(130000.0, (float) $daySummary->json('data.total_commission_revenue'));
        $this->assertEquals(30000.0, (float) $daySummary->json('data.net_profit'));

        // 2. Date range filtering (reversed params automatically normalized)
        $rangeSummary = $this->actingAs($staffAllowed)
            ->getJson('/api/admin/expenses/summary?from=2026-11-15&to=2026-11-10')
            ->assertOk()
            ->assertJsonPath('data.period_mode', 'range')
            ->assertJsonPath('data.from', '2026-11-10')
            ->assertJsonPath('data.to', '2026-11-15')
            ->assertJsonPath('data.expenses_count', 3)
            ->assertJsonPath('data.completed_orders_count', 3);

        $this->assertEquals(250000.0, (float) $rangeSummary->json('data.total_expenses'));
        $this->assertEquals(210000.0, (float) $rangeSummary->json('data.total_commission_revenue'));
        $this->assertEquals(-40000.0, (float) $rangeSummary->json('data.net_profit'));

        // 3. Multi-month range hides single-month budget cap
        $multiMonth = $this->actingAs($admin)
            ->getJson('/api/admin/expenses/summary?from=2026-10-15&to=2026-11-15')
            ->assertOk()
            ->assertJsonPath('data.period_mode', 'range')
            ->assertJsonPath('data.expenses_count', 4);
        $this->assertEquals(0.0, (float) $multiMonth->json('data.monthly_budget'));

        // 4. Export endpoint with category + search + date filters
        $exportRes = $this->actingAs($admin)
            ->getJson('/api/admin/expenses/export?from=2026-11-15&to=2026-11-15&category=lab_supplies&search=Blood')
            ->assertOk()
            ->assertJsonPath('data.filters.period_mode', 'day')
            ->assertJsonPath('data.filters.category', 'lab_supplies')
            ->assertJsonPath('data.filters.search', 'Blood')
            ->assertJsonPath('data.truncated', false);
        $this->assertCount(1, $exportRes->json('data.expenses'));
        $this->assertSame('Daily Lab Kits', $exportRes->json('data.expenses.0.title'));
        $this->assertIsArray($exportRes->json('data.branding'));

        // 5. All-time export includes all 5 records
        $allExport = $this->actingAs($admin)
            ->getJson('/api/admin/expenses/export?period=all')
            ->assertOk()
            ->assertJsonPath('data.summary.period_mode', 'all')
            ->assertJsonPath('data.summary.expenses_count', 5);
        $this->assertCount(5, $allExport->json('data.expenses'));

        // 6. Unauthorized roles blocked
        $this->actingAs($staffDenied)->getJson('/api/admin/expenses/export')->assertForbidden();
        $this->actingAs($patient)->getJson('/api/admin/expenses/summary?date=2026-11-15')->assertForbidden();
    }
}
