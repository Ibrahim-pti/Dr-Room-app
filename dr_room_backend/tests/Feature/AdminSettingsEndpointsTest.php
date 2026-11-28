<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AdminSettingsEndpointsTest extends TestCase
{
    use RefreshDatabase;

    private function createUser(string $role, ?array $permissions = null): User
    {
        return User::create([
            'name' => ucfirst($role) . ' User',
            'phone' => '0750' . rand(1000000, 9999999),
            'email' => $role . rand(100, 999) . '@drroom.com',
            'role' => $role,
            'status' => 'approved',
            'permissions' => $permissions,
            'password' => Hash::make('password123'),
        ]);
    }

    public function test_all_admin_settings_menu_endpoints_respond_properly(): void
    {
        $admin = $this->createUser('admin');

        // 1. Report Settings
        $this->actingAs($admin)->getJson('/api/admin/report-settings')->assertOk();
        $this->actingAs($admin)->postJson('/api/admin/report-settings', [
            'header_title' => 'Dr Room Test Header',
            'show_watermark' => true,
            'show_stamp' => true,
            'show_signature' => false,
        ])->assertOk();

        // 2. Service Fee (Admin write + Public read sync)
        $this->actingAs($admin)->postJson('/api/admin/service-fee', [
            'is_enabled' => true,
            'is_free' => false,
            'amount' => 2500,
            'has_discount' => true,
            'discount_percent' => 20,
            'discount_amount' => 0,
            'note' => 'Updated fee',
        ])->assertOk();

        $this->getJson('/api/service-fee')
            ->assertOk()
            ->assertJsonPath('data.amount', 2500)
            ->assertJsonPath('data.discount_percent', 20);

        // 3. Commission
        $this->actingAs($admin)->getJson('/api/admin/commission/settings')->assertOk();
        $this->actingAs($admin)->getJson('/api/admin/commission/summary')->assertOk();

        // 4. Lab Results Monitor
        $this->actingAs($admin)->getJson('/api/admin/lab-results')->assertOk();

        // 5. Reviews
        $this->actingAs($admin)->getJson('/api/admin/reviews')->assertOk();
        $this->actingAs($admin)->getJson('/api/admin/reviews?min_rating=2')->assertOk();

        // 6. Emergency Contacts
        $createEmergency = $this->actingAs($admin)->postJson('/api/admin/emergency-contacts', [
            'title' => 'West Emergency',
            'phone' => '122',
            'icon_type' => 'ambulance',
            'is_primary' => true,
            'is_active' => true,
        ])->assertCreated();
        $emId = $createEmergency->json('contact.id') ?? $createEmergency->json('data.id') ?? $createEmergency->json('id');
        $this->actingAs($admin)->getJson('/api/admin/emergency-contacts')->assertOk();
        if ($emId) {
            $this->actingAs($admin)->patchJson("/api/admin/emergency-contacts/{$emId}/toggle")->assertOk();
            $this->actingAs($admin)->deleteJson("/api/admin/emergency-contacts/{$emId}")->assertOk();
        }

        // 7. Budget & Expenses
        $expRes = $this->actingAs($admin)->postJson('/api/admin/expenses', [
            'title' => 'Lab Kits',
            'category' => 'lab_supplies',
            'amount' => 50000,
            'expense_date' => '2026-11-25',
            'notes' => 'Monthly stock',
        ])->assertCreated();
        $expId = $expRes->json('data.id');
        $this->actingAs($admin)->postJson('/api/admin/expenses/budget', [
            'amount' => 300000,
            'year' => 2026,
            'month' => 11,
        ])->assertOk();
        $this->actingAs($admin)->getJson('/api/admin/expenses?year=2026&month=11')->assertOk();
        $this->actingAs($admin)->getJson('/api/admin/expenses/summary?year=2026&month=11')
            ->assertOk()
            ->assertJsonPath('data.monthly_budget', 300000);
        $this->actingAs($admin)->putJson("/api/admin/expenses/{$expId}", [
            'title' => 'Lab Kits Updated',
            'category' => 'lab_supplies',
            'amount' => 55000,
            'expense_date' => '2026-11-25',
        ])->assertOk();
        $this->actingAs($admin)->deleteJson("/api/admin/expenses/{$expId}")->assertOk();

        // 8. Patients, Recruitment Options, Staff, Activity Logs
        $this->actingAs($admin)->getJson('/api/admin/patients')->assertOk();
        $this->actingAs($admin)->getJson('/api/admin/recruitment-options')->assertOk();
        $this->actingAs($admin)->getJson('/api/admin/staff')->assertOk();
        $this->actingAs($admin)->getJson('/api/admin/staff/meta')->assertOk();
        $this->actingAs($admin)->getJson('/api/admin/activity-logs')->assertOk();
    }

    public function test_staff_permissions_enforced_for_activity_logs_and_content(): void
    {
        $logOnlyStaff = $this->createUser('staff', ['view_logs']);
        $noLogStaff = $this->createUser('staff', ['manage_staff']);

        $this->actingAs($logOnlyStaff)->getJson('/api/admin/activity-logs')->assertOk();
        $this->actingAs($noLogStaff)->getJson('/api/admin/activity-logs')->assertForbidden();
        $this->actingAs($noLogStaff)->getJson('/api/admin/staff')->assertOk();
        $this->actingAs($noLogStaff)->getJson('/api/admin/activity-logs/export')->assertForbidden();
    }

    public function test_activity_logs_support_date_filters_summary_and_export(): void
    {
        $admin = $this->createUser('admin');

        $old = \App\Models\ActivityLog::create([
            'user_id' => $admin->id,
            'user_name' => 'Admin User',
            'user_role' => 'admin',
            'action' => 'created',
            'subject_label' => 'Order #1',
        ]);
        $old->forceFill(['created_at' => '2026-10-01 10:00:00', 'updated_at' => '2026-10-01 10:00:00'])->save();

        $recent = \App\Models\ActivityLog::create([
            'user_id' => $admin->id,
            'user_name' => 'Admin User',
            'user_role' => 'admin',
            'action' => 'updated',
            'subject_label' => 'Order #2',
        ]);
        $recent->forceFill(['created_at' => '2026-11-20 10:00:00', 'updated_at' => '2026-11-20 10:00:00'])->save();

        // Unfiltered: both rows, summary covers both.
        $all = $this->actingAs($admin)->getJson('/api/admin/activity-logs')->assertOk();
        $this->assertSame(2, $all->json('summary.total'));
        $this->assertSame(1, $all->json('summary.staff'));
        $this->assertCount(2, $all->json('data'));

        // Date window: only November. The summary follows the filter, not the whole table.
        $nov = $this->actingAs($admin)
            ->getJson('/api/admin/activity-logs?from=2026-11-01&to=2026-11-30')
            ->assertOk();
        $this->assertCount(1, $nov->json('data'));
        $this->assertSame('Order #2', $nov->json('data.0.subject_label'));
        $this->assertSame(1, $nov->json('summary.total'));
        $this->assertSame(1, $nov->json('summary.by_action.updated'));
        $this->assertArrayNotHasKey('created', $nov->json('summary.by_action'));

        // A malformed date is ignored instead of breaking the page.
        $this->actingAs($admin)->getJson('/api/admin/activity-logs?from=garbage')->assertOk();

        // Export returns rows + summary + branding for the PDF.
        $export = $this->actingAs($admin)
            ->getJson('/api/admin/activity-logs/export?action=created')
            ->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.summary.total', 1)
            ->assertJsonPath('data.truncated', false);
        $this->assertCount(1, $export->json('data.logs'));
        $this->assertArrayHasKey('branding', $export->json('data'));
    }
}
