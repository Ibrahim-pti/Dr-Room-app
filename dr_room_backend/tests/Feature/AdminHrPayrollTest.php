<?php

namespace Tests\Feature;

use App\Models\Expense;
use App\Models\HrStaffMember;
use App\Models\User;
use Carbon\Carbon;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AdminHrPayrollTest extends TestCase
{
    use RefreshDatabase;

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    private function createAdmin(): User
    {
        return User::create([
            'name' => 'Yahya Admin',
            'phone' => '07506148003',
            'role' => 'admin',
            'status' => 'approved',
            'password' => Hash::make('DrRoom@2026'),
        ]);
    }

    public function test_hr_staff_gps_ip_attendance_overtime_and_payroll_to_expense(): void
    {
        $baghdadStart = Carbon::create(2026, 12, 23, 8, 25, 0, 'Asia/Baghdad');
        Carbon::setTestNow($baghdadStart->copy()->setTimezone('UTC'));

        $admin = $this->createAdmin();
        $staffLogin = User::create([
            'name' => 'Kardo Azad Ali',
            'phone' => '07509001122',
            'role' => 'staff',
            'status' => 'approved',
            'password' => Hash::make('Secret123!'),
        ]);

        // 1. Create HR staff member (Department Head)
        $createRes = $this->actingAs($admin)->postJson('/api/admin/hr/staff', [
            'user_id' => $staffLogin->id,
            'full_name' => 'کاردۆ ئازاد عەلی',
            'phone' => '07509001122',
            'job_title' => 'department_head',
            'department' => 'تاقیگە و نموونەوەرگرتن',
            'base_salary' => 1000000,
            'overtime_hourly_rate' => 15000,
            'monthly_bonus_default' => 50000,
            'shift_start' => '08:30',
            'shift_end' => '16:30',
            'late_grace_minutes' => 15,
        ]);
        $createRes->assertCreated()->assertJsonPath('success', true);
        $staffId = (int) $createRes->json('data.id');

        // 2. Configure office GPS & IP with strict verification
        $this->actingAs($admin)->postJson('/api/admin/hr/office-config', [
            'office_name' => 'DrRoom Erbil HQ',
            'office_lat' => 36.1911,
            'office_lng' => 44.0092,
            'office_radius_meters' => 200,
            'allowed_ips' => ['10.20.30.40'],
            'enforce_verification' => true,
        ])->assertOk();

        // 3. Reject self check-in from outside GPS & wrong IP
        $this->actingAs($staffLogin)->withServerVariables(['REMOTE_ADDR' => '8.8.8.8'])
            ->postJson('/api/admin/hr/attendance/check-in', [
                'lat' => 36.3000,
                'lng' => 44.2000,
            ])->assertStatus(422);

        // 4. Valid GPS check-in at 08:25 (on time -> online)
        $this->actingAs($staffLogin)->withServerVariables(['REMOTE_ADDR' => '8.8.8.8'])
            ->postJson('/api/admin/hr/attendance/check-in', [
                'lat' => 36.1912,
                'lng' => 44.0093,
            ])->assertOk()
            ->assertJsonPath('data.status', 'online')
            ->assertJsonPath('data.verification_method', 'gps');

        // Dashboard shows 1 total HR staff & 1 online
        $this->actingAs($admin)->getJson('/api/admin/dashboard')
            ->assertOk()
            ->assertJsonPath('total_hr_staff', 1)
            ->assertJsonPath('online_hr_staff', 1);

        // 5. Check out 10 hours after 08:25 (shift is 8 hours -> 2 hours overtime = 120 mins)
        Carbon::setTestNow($baghdadStart->copy()->addHours(10)->setTimezone('UTC'));
        $this->actingAs($staffLogin)->postJson('/api/admin/hr/attendance/check-out', [
            'lat' => 36.1911,
            'lng' => 44.0092,
        ])->assertOk()
            ->assertJsonPath('data.overtime_minutes', 120);

        // 6. Add mid-month Bonus (+100,000) & Advance/Loan (-200,000)
        $this->actingAs($admin)->postJson('/api/admin/hr/adjustments', [
            'hr_staff_id' => $staffId,
            'month' => '2026-12',
            'type' => 'bonus',
            'amount' => 100000,
            'note' => 'کۆمیشنی مانگانە',
        ])->assertCreated();

        $this->actingAs($admin)->postJson('/api/admin/hr/adjustments', [
            'hr_staff_id' => $staffId,
            'month' => '2026-12',
            'type' => 'advance',
            'amount' => 200000,
            'note' => 'پێشینەی ناوەڕاستی مانگ',
        ])->assertCreated();

        // Expected Net:
        // Base (1,000,000) + OT (2h * 15,000 = 30,000) + Bonus (50,000 default + 100,000 = 150,000) - Advance (200,000) = 980,000
        $overview = $this->actingAs($admin)->getJson('/api/admin/hr/overview?month=2026-12');
        $overview->assertOk()
            ->assertJsonPath('data.staff.0.payroll.base_salary', 1000000)
            ->assertJsonPath('data.staff.0.payroll.overtime_hours', 2)
            ->assertJsonPath('data.staff.0.payroll.overtime_amount', 30000)
            ->assertJsonPath('data.staff.0.payroll.bonus_amount', 150000)
            ->assertJsonPath('data.staff.0.payroll.advance_amount', 200000)
            ->assertJsonPath('data.staff.0.payroll.net_salary', 980000)
            ->assertJsonPath('data.staff.0.payroll.status', 'pending');

        // 7. Click "Paid" -> updates payroll AND records Expense into expenses table automatically
        $payRes = $this->actingAs($admin)->postJson('/api/admin/hr/payroll/pay', [
            'hr_staff_id' => $staffId,
            'month' => '2026-12',
        ]);
        $payRes->assertOk()
            ->assertJsonPath('data.payroll.status', 'paid')
            ->assertJsonPath('data.payroll.net_salary', 980000);

        $this->assertDatabaseHas('expenses', [
            'category' => 'salaries',
            'amount' => 980000,
        ]);
        $this->assertSame(1, Expense::count());

        // Duplicate pay for same staff+month is rejected
        $this->actingAs($admin)->postJson('/api/admin/hr/payroll/pay', [
            'hr_staff_id' => $staffId,
            'month' => '2026-12',
        ])->assertStatus(422);
    }

    public function test_ip_checkin_late_detection_and_manual_status_switches(): void
    {
        // 09:10 AM Baghdad time (shift_start 08:30 + 15m grace = 08:45 => Late!)
        $baghdadLate = Carbon::create(2026, 12, 23, 9, 10, 0, 'Asia/Baghdad');
        Carbon::setTestNow($baghdadLate->copy()->setTimezone('UTC'));

        $admin = $this->createAdmin();
        $supervisor = HrStaffMember::create([
            'full_name' => 'سەرپەرشتیار ئاریان',
            'phone' => '07504445566',
            'job_title' => 'supervisor',
            'department' => 'گەیاندن و لۆجستیک',
            'base_salary' => 750000,
            'overtime_hourly_rate' => 10000,
            'shift_start' => '08:30',
            'shift_end' => '16:30',
            'late_grace_minutes' => 15,
        ]);

        $this->actingAs($admin)->postJson('/api/admin/hr/office-config', [
            'allowed_ips' => ['192.168.50.10'],
            'enforce_verification' => true,
        ])->assertOk();

        // Check in using matching office IP -> marked 'late' with verification_method = 'ip'
        $this->actingAs($admin)->withServerVariables(['REMOTE_ADDR' => '192.168.50.10'])
            ->postJson('/api/admin/hr/attendance/check-in', [
                'hr_staff_id' => $supervisor->id,
            ])->assertOk()
            ->assertJsonPath('data.status', 'late')
            ->assertJsonPath('data.verification_method', 'ip');

        // Admin marks employee On Leave
        $this->actingAs($admin)->postJson('/api/admin/hr/attendance/status', [
            'hr_staff_id' => $supervisor->id,
            'status' => 'on_leave',
            'notes' => 'مۆڵەتی فەرمی',
        ])->assertOk()
            ->assertJsonPath('data.status', 'on_leave');

        $this->actingAs($admin)->getJson('/api/admin/hr/overview?month=2026-12')
            ->assertOk()
            ->assertJsonPath('data.summary.on_leave_count', 1);
    }
}
