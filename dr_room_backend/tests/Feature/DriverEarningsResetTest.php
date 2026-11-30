<?php

namespace Tests\Feature;

use App\Models\Driver;
use App\Models\Order;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class DriverEarningsResetTest extends TestCase
{
    use RefreshDatabase;

    public function test_admin_driver_profile_and_earnings_reset_syncs_with_driver_dashboard(): void
    {
        $admin = User::create([
            'name' => 'Admin',
            'phone' => '07500000000',
            'email' => 'admin@drroom.com',
            'role' => 'admin',
            'status' => 'approved',
            'password' => Hash::make('admin123456'),
        ]);

        $patient = User::create([
            'name' => 'Patient A',
            'phone' => '07501112222',
            'role' => 'patient',
            'status' => 'approved',
            'password' => Hash::make('user123456'),
        ]);

        $driverUser = User::create([
            'name' => 'Driver One',
            'phone' => '07509998877',
            'role' => 'driver',
            'status' => 'approved',
            'password' => Hash::make('driver123456'),
        ]);

        $driver = Driver::create([
            'user_id' => $driverUser->id,
            'city' => 'هەولێر',
            'duty_status' => 'available',
            'completed_deliveries' => 2,
            'total_earnings' => 5500,
        ]);

        Order::create([
            'patient_id' => $patient->id,
            'assigned_driver_id' => $driverUser->id,
            'service_type' => 'lab_test',
            'subtotal' => 10900,
            'extra_fee' => 2500,
            'total_price' => 13400,
            'delivery_fee' => 2500,
            'payment_method' => 'cash',
            'status' => 'in_progress',
            'delivery_status' => 'delivered',
            'driver_delivered_at' => now()->subMinutes(10),
        ]);

        Order::create([
            'patient_id' => $patient->id,
            'assigned_driver_id' => $driverUser->id,
            'service_type' => 'pharmacy',
            'subtotal' => 20000,
            'extra_fee' => 3000,
            'total_price' => 23000,
            'delivery_fee' => 3000,
            'payment_method' => 'fib',
            'status' => 'completed',
            'delivery_status' => 'delivered',
            'driver_delivered_at' => now()->subMinutes(5),
        ]);

        $adminToken = $admin->createToken('admin')->plainTextToken;
        $driverToken = $driverUser->createToken('driver')->plainTextToken;

        // 1. Admin views driver profile before reset
        $this->withToken($adminToken)
            ->getJson("/api/admin/drivers/{$driverUser->id}/profile")
            ->assertOk()
            ->assertJsonPath('data.finance.total_deliveries', 2)
            ->assertJsonPath('data.finance.total_earnings', 5500)
            ->assertJsonPath('data.finance.cash_total_count', 1)
            ->assertJsonPath('data.finance.cash_total_collected', 13400)
            ->assertJsonPath('data.finance.online_total_count', 1);

        // 2. Driver dashboard sees the same pre-reset figures
        $this->app['auth']->forgetGuards();
        $this->withToken($driverToken)
            ->getJson('/api/driver/dashboard')
            ->assertOk()
            ->assertJsonPath('data.stats.total_deliveries', 2)
            ->assertJsonPath('data.stats.total_earnings', 5500)
            ->assertJsonPath('data.stats.cash_total_collected', 13400)
            ->assertJsonPath('data.completed_orders.0.is_settled', false);

        // 3. Admin settles cash (earnings & delivery counts never reset; only uncollected cash resets)
        $this->app['auth']->forgetGuards();
        $this->withToken($adminToken)
            ->postJson("/api/admin/drivers/{$driverUser->id}/reset-earnings")
            ->assertOk()
            ->assertJsonPath('reset_before.cash_total_collected', 13400)
            ->assertJsonPath('finance.total_deliveries', 2)
            ->assertJsonPath('finance.total_earnings', 5500)
            ->assertJsonPath('finance.cash_total_collected', 0)
            ->assertJsonPath('finance.lifetime_deliveries', 2)
            ->assertJsonPath('finance.lifetime_cash_collected', 13400);

        // 4. Driver dashboard immediately shows settled cash = 0 while preserving deliveries & earnings
        $this->app['auth']->forgetGuards();
        $this->withToken($driverToken)
            ->getJson('/api/driver/dashboard')
            ->assertOk()
            ->assertJsonPath('data.stats.total_deliveries', 2)
            ->assertJsonPath('data.stats.total_earnings', 5500)
            ->assertJsonPath('data.stats.cash_total_collected', 0)
            ->assertJsonPath('data.completed_orders.0.is_settled', true);

        // 5. A new cash order delivered after settlement accumulates cleanly
        Carbon::setTestNow(now()->addSeconds(5));
        Order::create([
            'patient_id' => $patient->id,
            'assigned_driver_id' => $driverUser->id,
            'service_type' => 'lab_test',
            'subtotal' => 15000,
            'extra_fee' => 2500,
            'total_price' => 17500,
            'delivery_fee' => 2500,
            'payment_method' => 'cash',
            'status' => 'in_progress',
            'delivery_status' => 'delivered',
            'driver_delivered_at' => now(),
        ]);
        Carbon::setTestNow();

        $this->app['auth']->forgetGuards();
        $this->withToken($driverToken)
            ->getJson('/api/driver/dashboard')
            ->assertOk()
            ->assertJsonPath('data.stats.total_deliveries', 3)
            ->assertJsonPath('data.stats.total_earnings', 8000)
            ->assertJsonPath('data.stats.cash_total_collected', 17500);
    }

    public function test_driver_dashboard_and_admin_profile_support_daily_breakdown_and_day_filter(): void
    {
        $admin = User::create([
            'name' => 'Admin Daily',
            'phone' => '07500000001',
            'email' => 'admin-daily@drroom.com',
            'role' => 'admin',
            'status' => 'approved',
            'password' => Hash::make('admin123456'),
        ]);

        $patient = User::create([
            'name' => 'Patient Daily',
            'phone' => '07501112223',
            'role' => 'patient',
            'status' => 'approved',
            'password' => Hash::make('user123456'),
        ]);

        $driverUser = User::create([
            'name' => 'Driver Daily',
            'phone' => '07509998878',
            'role' => 'driver',
            'status' => 'approved',
            'password' => Hash::make('driver123456'),
        ]);

        Driver::create([
            'user_id' => $driverUser->id,
            'city' => 'هەولێر',
            'duty_status' => 'available',
        ]);

        $nowBaghdad = now('Asia/Baghdad')->startOfDay()->addHours(12);
        $yesterdayBaghdad = $nowBaghdad->copy()->subDay();
        $todayYmd = $nowBaghdad->format('Y-m-d');
        $yesterdayYmd = $yesterdayBaghdad->format('Y-m-d');

        // Today: 1 Lab (cash) + 1 Nursing (online)
        Order::create([
            'patient_id' => $patient->id,
            'assigned_driver_id' => $driverUser->id,
            'service_type' => 'lab_test',
            'subtotal' => 10000,
            'extra_fee' => 2500,
            'total_price' => 12500,
            'delivery_fee' => 2500,
            'payment_method' => 'cash',
            'status' => 'in_progress',
            'delivery_status' => 'delivered',
            'driver_delivered_at' => $nowBaghdad->copy()->timezone('UTC'),
        ]);

        Order::create([
            'patient_id' => $patient->id,
            'assigned_driver_id' => $driverUser->id,
            'service_type' => 'home_nursing',
            'subtotal' => 15000,
            'extra_fee' => 5000,
            'total_price' => 20000,
            'delivery_fee' => 5000,
            'payment_method' => 'fib',
            'status' => 'completed',
            'delivery_status' => 'delivered',
            'driver_delivered_at' => $nowBaghdad->copy()->addHour()->timezone('UTC'),
        ]);

        // Yesterday: 1 Pharmacy (cash)
        Order::create([
            'patient_id' => $patient->id,
            'assigned_driver_id' => $driverUser->id,
            'service_type' => 'pharmacy',
            'subtotal' => 8000,
            'extra_fee' => 3000,
            'total_price' => 11000,
            'delivery_fee' => 3000,
            'payment_method' => 'cash',
            'status' => 'completed',
            'delivery_status' => 'delivered',
            'driver_delivered_at' => $yesterdayBaghdad->copy()->timezone('UTC'),
        ]);

        $adminToken = $admin->createToken('admin')->plainTextToken;
        $driverToken = $driverUser->createToken('driver')->plainTextToken;

        // Monthly/default view returns daily breakdown for all worked days in the month
        $this->withToken($driverToken)
            ->getJson('/api/driver/dashboard')
            ->assertOk()
            ->assertJsonPath('data.stats.today_date', $todayYmd)
            ->assertJsonPath('data.stats.yesterday_date', $yesterdayYmd)
            ->assertJsonPath('data.stats.yesterday_deliveries', 1)
            ->assertJsonPath('data.stats.yesterday_earnings', 3000)
            ->assertJsonPath('data.stats.period_summary.active_days_count', 2)
            ->assertJsonPath('data.stats.period_summary.deliveries', 3)
            ->assertJsonPath('data.stats.period_summary.lab_count', 1)
            ->assertJsonPath('data.stats.period_summary.nursing_count', 1)
            ->assertJsonPath('data.stats.period_summary.pharmacy_count', 1)
            ->assertJsonPath('data.stats.daily_breakdown.0.date', $todayYmd)
            ->assertJsonPath('data.stats.daily_breakdown.0.is_today', true)
            ->assertJsonPath('data.stats.daily_breakdown.0.deliveries', 2)
            ->assertJsonPath('data.stats.daily_breakdown.0.earnings', 7500)
            ->assertJsonPath('data.stats.daily_breakdown.0.cash_collected', 12500)
            ->assertJsonPath('data.stats.daily_breakdown.1.date', $yesterdayYmd)
            ->assertJsonPath('data.stats.daily_breakdown.1.is_yesterday', true)
            ->assertJsonPath('data.stats.daily_breakdown.1.deliveries', 1)
            ->assertJsonPath('data.stats.daily_breakdown.1.earnings', 3000);

        // Day filter (?day=yesterday) scopes period_summary and completed_orders strictly to yesterday
        $this->app['auth']->forgetGuards();
        $this->withToken($driverToken)
            ->getJson("/api/driver/dashboard?day={$yesterdayYmd}")
            ->assertOk()
            ->assertJsonPath('data.stats.period_mode', 'day')
            ->assertJsonPath('data.stats.selected_day', $yesterdayYmd)
            ->assertJsonPath('data.stats.period_summary.period_mode', 'day')
            ->assertJsonPath('data.stats.period_summary.deliveries', 1)
            ->assertJsonPath('data.stats.period_summary.earnings', 3000)
            ->assertJsonPath('data.stats.period_summary.cash_count', 1)
            ->assertJsonPath('data.stats.period_summary.cash_collected', 11000)
            ->assertJsonCount(1, 'data.completed_orders')
            ->assertJsonPath('data.completed_orders.0.delivered_date', $yesterdayYmd);

        // Admin driver profile endpoint supports the same ?day= filter
        $this->app['auth']->forgetGuards();
        $this->withToken($adminToken)
            ->getJson("/api/admin/drivers/{$driverUser->id}/profile?day={$todayYmd}")
            ->assertOk()
            ->assertJsonPath('data.finance.period_mode', 'day')
            ->assertJsonPath('data.finance.period_summary.deliveries', 2)
            ->assertJsonPath('data.finance.period_summary.earnings', 7500)
            ->assertJsonPath('data.finance.period_summary.lab_count', 1)
            ->assertJsonPath('data.finance.period_summary.nursing_count', 1)
            ->assertJsonCount(2, 'data.orders');
    }
}
