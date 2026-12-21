<?php

namespace Tests\Feature;

use App\Models\AppNotification;
use App\Models\Driver;
use App\Models\StaffLeave;
use App\Models\User;
use App\Services\ProviderSlotService;
use Carbon\Carbon;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class StaffLeaveAndAttendanceTest extends TestCase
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

    private function createDriverUser(string $name, string $phone, string $dutyStatus = 'available'): User
    {
        $user = User::create([
            'name' => $name,
            'phone' => $phone,
            'role' => 'driver',
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);

        Driver::create([
            'user_id' => $user->id,
            'city' => 'هەولێر',
            'vehicle_type' => 'car',
            'service_scope' => 'both',
            'duty_status' => $dutyStatus,
            'applicant_role' => 'nurse',
            'availability_shift' => 'full_flex',
            'work_days' => 'daily',
        ]);

        return $user;
    }

    public function test_driver_leave_request_approval_and_slot_blocking(): void
    {
        $baghdadNoon = Carbon::create(2026, 12, 22, 12, 0, 0, ProviderSlotService::TIMEZONE);
        Carbon::setTestNow($baghdadNoon->copy()->setTimezone('UTC'));

        $admin = $this->createAdmin();
        $driver = $this->createDriverUser('Nurse Hawraz', '07502223344', 'offline');
        $todayStr = $baghdadNoon->toDateString();

        // Driver submits a leave request for today
        $res = $this->actingAs($driver)->postJson('/api/driver/leaves', [
            'leave_date' => $todayStr,
            'end_date' => $todayStr,
            'reason' => 'چاوپێکەوتنی خێزانی',
        ]);
        $res->assertCreated()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.status', 'pending')
            ->assertJsonPath('data.leave_type', 'leave');

        $leaveId = (int) $res->json('data.id');

        // Admin should receive notification
        $this->assertDatabaseHas('app_notifications', [
            'user_id' => $admin->id,
            'type' => 'system',
        ]);

        // Driver sees leave in /api/driver/leaves and /api/driver/schedule
        $this->actingAs($driver)->getJson('/api/driver/leaves')
            ->assertOk()
            ->assertJsonCount(1, 'data');

        $this->actingAs($driver)->getJson('/api/driver/schedule')
            ->assertOk()
            ->assertJsonPath('data.has_pending_leave', true)
            ->assertJsonPath('data.is_on_leave_today', false)
            ->assertJsonPath('data.attendance_status', 'pending_leave');

        // Admin sees has_pending_leave in /api/admin/schedules/providers
        $adminList = $this->actingAs($admin)->getJson('/api/admin/schedules/providers?type=driver');
        $adminList->assertOk()
            ->assertJsonPath('data.0.has_pending_leave', true)
            ->assertJsonPath('data.0.attendance_status', 'pending_leave')
            ->assertJsonCount(1, 'data.0.leave_requests');

        // Approve leave -> slot becomes unbookable for that driver on today
        $slotTime = $baghdadNoon->copy()->addHours(2)->setMinute(0)->setSecond(0);
        $this->assertTrue(ProviderSlotService::isBookable('driver', $driver->id, $slotTime));

        $this->actingAs($admin)->patchJson("/api/admin/schedules/leaves/{$leaveId}/approve", [
            'admin_note' => 'پەسەندکرا',
        ])->assertOk()
            ->assertJsonPath('data.status', 'approved');

        $afterApprove = $this->actingAs($admin)->getJson('/api/admin/schedules/providers?type=driver');
        $afterApprove->assertOk()
            ->assertJsonPath('data.0.is_on_leave_today', true)
            ->assertJsonPath('data.0.has_pending_leave', false)
            ->assertJsonPath('data.0.is_absent', false)
            ->assertJsonPath('data.0.attendance_status', 'on_leave');

        $this->assertFalse(ProviderSlotService::isBookable('driver', $driver->id, $slotTime));
        $this->assertFalse(ProviderSlotService::canDriverHandleAt($driver->id, $slotTime));
        $this->assertTrue(
            AppNotification::where('user_id', $driver->id)->where('type', 'system')->exists()
        );

        // Rejecting clears pending/active flags
        $this->actingAs($admin)->patchJson("/api/admin/schedules/leaves/{$leaveId}/reject")
            ->assertOk()
            ->assertJsonPath('data.status', 'rejected');

        $afterReject = $this->actingAs($admin)->getJson('/api/admin/schedules/providers?type=driver');
        $afterReject->assertOk()
            ->assertJsonPath('data.0.is_on_leave_today', false)
            ->assertJsonPath('data.0.has_pending_leave', false);
    }

    public function test_online_auto_absent_and_explicit_absent_classification(): void
    {
        $baghdadNoon = Carbon::create(2026, 12, 22, 12, 0, 0, ProviderSlotService::TIMEZONE);
        Carbon::setTestNow($baghdadNoon->copy()->setTimezone('UTC'));

        $admin = $this->createAdmin();
        $onlineStaff = $this->createDriverUser('Online Staff', '07503330001', 'available');
        $absentStaff = $this->createDriverUser('Absent Staff', '07503330002', 'offline');
        $explicitAbsent = $this->createDriverUser('Explicit Absent', '07503330003', 'available');

        // Explicit absent created by admin (overrides available duty status for attendance tracking)
        $this->actingAs($admin)->postJson('/api/admin/schedules/leaves', [
            'user_id' => $explicitAbsent->id,
            'leave_date' => $baghdadNoon->toDateString(),
            'end_date' => $baghdadNoon->toDateString(),
            'leave_type' => 'absent',
            'reason' => 'ئامادە نەبوو لە کاتی شەفت',
        ])->assertCreated()
            ->assertJsonPath('data.leave_type', 'absent')
            ->assertJsonPath('data.status', 'approved');

        $res = $this->actingAs($admin)->getJson('/api/admin/schedules/providers?type=driver');
        $res->assertOk();

        $byId = collect($res->json('data'))->keyBy('id');

        // Online staff
        $this->assertTrue($byId[$onlineStaff->id]['is_online']);
        $this->assertFalse($byId[$onlineStaff->id]['is_absent']);
        $this->assertSame('online', $byId[$onlineStaff->id]['attendance_status']);

        // Scheduled on-shift right now (08:00-22:00) + offline + no leave => automatically absent
        $this->assertTrue($byId[$absentStaff->id]['is_on_shift_now']);
        $this->assertFalse($byId[$absentStaff->id]['is_online']);
        $this->assertTrue($byId[$absentStaff->id]['is_absent']);
        $this->assertSame('absent', $byId[$absentStaff->id]['attendance_status']);

        // Explicitly marked absent
        $this->assertTrue($byId[$explicitAbsent->id]['is_absent']);
        $this->assertSame('absent', $byId[$explicitAbsent->id]['attendance_status']);

        // Listing /api/admin/schedules/leaves & deleting works
        $leavesList = $this->actingAs($admin)->getJson('/api/admin/schedules/leaves?leave_type=absent');
        $leavesList->assertOk()->assertJsonCount(1, 'data');
        $recordId = (int) $leavesList->json('data.0.id');

        $this->actingAs($admin)->deleteJson("/api/admin/schedules/leaves/{$recordId}")
            ->assertOk();
        $this->assertDatabaseMissing('staff_leaves', ['id' => $recordId]);
    }
}
