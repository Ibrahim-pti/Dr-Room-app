<?php

namespace Tests\Feature;

use App\Models\AppNotification;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class NotificationDateAndArchiveTest extends TestCase
{
    use RefreshDatabase;

    private function createAdmin(): User
    {
        return User::create([
            'name' => 'Notif Admin',
            'email' => 'admin-notifs@drroom.krd',
            'phone' => '07501118888',
            'password' => bcrypt('Secret123!'),
            'role' => 'admin',
            'status' => 'approved',
        ]);
    }

    private function createPatient(): User
    {
        return User::create([
            'name' => 'Patient One',
            'email' => 'patient-notifs@drroom.krd',
            'phone' => '07502228888',
            'password' => bcrypt('Secret123!'),
            'role' => 'patient',
            'status' => 'approved',
        ]);
    }

    public function test_admin_can_create_notification_with_date_and_weekday_in_four_languages(): void
    {
        $admin = $this->createAdmin();

        // 2026-12-21 is Monday (ISO weekday 1)
        $res = $this->actingAs($admin, 'sanctum')->postJson('/api/admin/notifications', [
            'title' => 'داشکاندنی زستانە',
            'title_en' => 'Winter Discount',
            'title_ar' => 'خصم الشتاء',
            'title_kmr' => 'داشکاندنا زڤستانێ',
            'message' => 'داشکاندنی ٢٠٪ بۆ هەموو پشکنینەکان',
            'message_en' => '20% off on all lab tests',
            'message_ar' => 'خصم 20% على جميع الفحوصات',
            'message_kmr' => 'داشکاندنا ٢٠٪ بۆ هەمی پشکنینان',
            'type' => 'promo',
            'notification_date' => '2026-12-21',
            'end_date' => '2026-12-31',
        ]);

        $res->assertStatus(201)
            ->assertJsonPath('notification.notification_date', '2026-12-21')
            ->assertJsonPath('notification.end_date', '2026-12-31')
            ->assertJsonPath('notification.weekday', 1)
            ->assertJsonPath('notification.weekday_label', 'دووشەممە')
            ->assertJsonPath('notification.is_archived', false)
            ->assertJsonPath('notification.is_effectively_archived', false);

        foreach ([
            'ckb' => 'دووشەممە',
            'kmr' => 'دووشەم',
            'ar' => 'الإثنين',
            'en' => 'Monday',
        ] as $lang => $expectedWeekday) {
            $this->actingAs($admin, 'sanctum')
                ->getJson('/api/admin/notifications?scope=admin&date=2026-12-21&weekday=1', [
                    'Accept-Language' => $lang,
                ])
                ->assertOk()
                ->assertJsonCount(1)
                ->assertJsonPath('0.weekday_label', $expectedWeekday);
        }
    }

    public function test_archive_restore_and_patient_feed_visibility(): void
    {
        $admin = $this->createAdmin();
        $patient = $this->createPatient();

        $active = AppNotification::create([
            'title' => 'Active Broadcast',
            'title_en' => 'Active Broadcast',
            'title_ar' => 'إشعار نشط',
            'title_kmr' => 'ئاگادارکرنا چالاک',
            'message' => 'Active body',
            'message_en' => 'Active body',
            'message_ar' => 'محتوى نشط',
            'message_kmr' => 'ناڤەرۆکا چالاک',
            'type' => 'general',
            'notification_date' => '2026-12-21',
            'is_archived' => false,
            'created_by' => $admin->id,
        ]);

        $expired = AppNotification::create([
            'title' => 'Old Expired Broadcast',
            'title_en' => 'Old Expired Broadcast',
            'title_ar' => 'إشعار منتهي',
            'title_kmr' => 'ئاگادارکرنا کەڤن',
            'message' => 'Expired body',
            'message_en' => 'Expired body',
            'message_ar' => 'محتوى منتهي',
            'message_kmr' => 'ناڤەرۆکا کەڤن',
            'type' => 'alert',
            'notification_date' => '2025-01-10',
            'end_date' => '2025-01-20',
            'is_archived' => false,
            'created_by' => $admin->id,
        ]);

        // Only active appears in patient feed initially
        $this->app['auth']->forgetGuards();
        $this->actingAs($patient, 'sanctum')
            ->getJson('/api/notifications')
            ->assertOk()
            ->assertJsonCount(1)
            ->assertJsonPath('0.id', $active->id);

        // Admin filters active vs archived
        $this->app['auth']->forgetGuards();
        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/admin/notifications?scope=admin&status=active')
            ->assertOk()
            ->assertJsonCount(1)
            ->assertJsonPath('0.id', $active->id);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/admin/notifications?scope=admin&status=archived')
            ->assertOk()
            ->assertJsonCount(1)
            ->assertJsonPath('0.id', $expired->id);

        // Archive the active broadcast -> hidden from patient feed, visible in archived tab
        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/admin/notifications/{$active->id}/archive")
            ->assertOk()
            ->assertJsonPath('is_archived', true)
            ->assertJsonPath('is_effectively_archived', true);

        $this->app['auth']->forgetGuards();
        $this->actingAs($patient, 'sanctum')
            ->getJson('/api/notifications')
            ->assertOk()
            ->assertJsonCount(0);

        // Restore the archived broadcast -> returns to patient feed
        $this->app['auth']->forgetGuards();
        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/admin/notifications/{$active->id}/restore")
            ->assertOk()
            ->assertJsonPath('is_archived', false)
            ->assertJsonPath('is_effectively_archived', false);

        $this->app['auth']->forgetGuards();
        $this->actingAs($patient, 'sanctum')
            ->getJson('/api/notifications')
            ->assertOk()
            ->assertJsonCount(1)
            ->assertJsonPath('0.id', $active->id);
    }
}
