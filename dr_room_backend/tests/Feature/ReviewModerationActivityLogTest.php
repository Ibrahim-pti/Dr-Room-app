<?php

namespace Tests\Feature;

use App\Models\ActivityLog;
use App\Models\Doctor;
use App\Models\DoctorReview;
use App\Models\Lab;
use App\Models\LabReview;
use App\Models\Nurse;
use App\Models\NurseReview;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class ReviewModerationActivityLogTest extends TestCase
{
    use RefreshDatabase;

    private function makeUser(string $role, string $phoneSuffix): User
    {
        return User::create([
            'name' => ucfirst($role) . ' ' . $phoneSuffix,
            'phone' => '0750' . $phoneSuffix,
            'email' => $role . $phoneSuffix . '@drroom.test',
            'role' => $role,
            'status' => 'approved',
            'password' => Hash::make('secret123'),
        ]);
    }

    public function test_hiding_restoring_and_deleting_reviews_logs_and_filters_properly(): void
    {
        $admin = $this->makeUser('admin', '9000001');
        $patient = $this->makeUser('patient', '9000002');
        $labUser = $this->makeUser('lab', '9000003');
        $nurseUser = $this->makeUser('nurse', '9000004');

        $lab = Lab::create([
            'user_id' => $labUser->id,
            'city' => 'هەولێر',
            'location' => 'شەقامی پزیشکان',
            'about_us' => 'Lab bio',
            'is_approved' => true,
        ]);
        $nurse = Nurse::create([
            'user_id' => $nurseUser->id,
            'specialty' => 'Home Nursing',
            'bio' => 'Nurse bio',
            'city' => 'هەولێر',
            'address' => 'عەنکاوە',
        ]);

        // Patient submits reviews for lab and nurse
        $this->actingAs($patient)->postJson("/api/labs/{$lab->id}/reviews", [
            'rating' => 5,
            'comment' => 'تاقیگەی باشە',
        ])->assertOk();

        $this->actingAs($patient)->postJson("/api/nurses/{$nurse->id}/reviews", [
            'rating' => 2,
            'comment' => 'کۆمێنتێکی نەگونجاو',
        ])->assertCreated();

        $labReview = LabReview::firstOrFail();
        $nurseReview = NurseReview::firstOrFail();

        // Hide validation: reason > 255 characters must return 422 instead of 500
        $this->actingAs($admin)->patchJson("/api/admin/reviews/nurse/{$nurseReview->id}/hide", [
            'reason' => str_repeat('a', 260),
        ])->assertUnprocessable();

        // Admin hides the nurse review with blank reason -> normalized to null
        $this->actingAs($admin)->patchJson("/api/admin/reviews/nurse/{$nurseReview->id}/hide", [
            'reason' => '   ',
        ])->assertOk();

        $this->assertTrue((bool) $nurseReview->fresh()->is_hidden);
        $this->assertNull($nurseReview->fresh()->hidden_reason);

        // Idempotent second hide must not emit a duplicate hid_review activity log
        $this->actingAs($admin)->patchJson("/api/admin/reviews/nurse/{$nurseReview->id}/hide", [
            'reason' => 'زمانی ناشیرین',
        ])->assertOk();
        $this->assertSame('زمانی ناشیرین', $nurseReview->fresh()->hidden_reason);

        // Public listing must exclude hidden review and update rating/count
        $this->getJson("/api/nurses/{$nurse->id}/reviews")
            ->assertOk()
            ->assertJsonPath('total_reviews', 0)
            ->assertJsonCount(0, 'reviews');

        // Also hide lab review
        $this->actingAs($admin)->patchJson("/api/admin/reviews/lab/{$labReview->id}/hide", [
            'reason' => 'سپام',
        ])->assertOk();

        $this->getJson("/api/labs/{$lab->id}/reviews")
            ->assertOk()
            ->assertJsonCount(0, 'reviews');

        // Filtering activity logs by action=hid_review returns exactly 2 entries (no duplicate)
        $logs = $this->actingAs($admin)
            ->getJson('/api/admin/activity-logs?action=hid_review')
            ->assertOk();
        $logs->assertJsonPath('summary.total', 2);
        $logs->assertJsonPath('summary.by_action.hid_review', 2);
        $this->assertCount(2, $logs->json('data'));

        // Export endpoint with action=hid_review matches
        $export = $this->actingAs($admin)
            ->getJson('/api/admin/activity-logs/export?action=hid_review')
            ->assertOk();
        $export->assertJsonPath('data.summary.by_action.hid_review', 2);
        $this->assertCount(2, $export->json('data.logs'));

        // Restore nurse review and verify restored_review log
        $this->actingAs($admin)->patchJson("/api/admin/reviews/nurse/{$nurseReview->id}/restore")
            ->assertOk();
        $this->assertFalse((bool) $nurseReview->fresh()->is_hidden);

        $this->actingAs($admin)
            ->getJson('/api/admin/activity-logs?action=restored_review')
            ->assertOk()
            ->assertJsonPath('summary.by_action.restored_review', 1);

        // Delete nurse review and verify deleted_review log
        $this->actingAs($admin)->deleteJson("/api/admin/reviews/nurse/{$nurseReview->id}")
            ->assertNoContent();

        $this->actingAs($admin)
            ->getJson('/api/admin/activity-logs?action=deleted_review')
            ->assertOk()
            ->assertJsonPath('summary.by_action.deleted_review', 1);
    }

    public function test_patient_cannot_crash_or_bypass_moderation_after_review_is_hidden(): void
    {
        $patient = $this->makeUser('patient', '9100001');
        $labUser = $this->makeUser('lab', '9100002');
        $nurseUser = $this->makeUser('nurse', '9100003');
        $docUser = $this->makeUser('doctor', '9100004');

        $lab = Lab::create([
            'user_id' => $labUser->id,
            'city' => 'هەولێر',
            'location' => 'شار',
            'about_us' => 'Bio',
            'is_approved' => true,
        ]);
        $nurse = Nurse::create([
            'user_id' => $nurseUser->id,
            'specialty' => 'Home Nursing',
            'bio' => 'Bio',
            'city' => 'هەولێر',
            'address' => 'Street',
        ]);
        $doctor = Doctor::create([
            'user_id' => $docUser->id,
            'specialty' => 'General',
            'bio' => 'Bio',
            'consultation_fee' => 25000,
            'address' => 'Street',
            'is_approved' => true,
        ]);

        LabReview::create([
            'lab_id' => $lab->id,
            'patient_id' => $patient->id,
            'rating' => 1,
            'comment' => 'Hidden',
            'is_hidden' => true,
        ]);
        NurseReview::create([
            'nurse_id' => $nurse->id,
            'patient_id' => $patient->id,
            'rating' => 1,
            'comment' => 'Hidden',
            'is_hidden' => true,
        ]);
        DoctorReview::create([
            'doctor_id' => $doctor->id,
            'patient_id' => $patient->id,
            'rating' => 1,
            'comment' => 'Hidden',
            'is_hidden' => true,
        ]);

        // Previously threw 500 UNIQUE constraint violation because HidesModeratedReviews
        // hid the existing row from updateOrCreate. Now cleanly returns 403.
        $this->actingAs($patient)->postJson("/api/labs/{$lab->id}/reviews", [
            'rating' => 5,
            'comment' => 'Retry',
        ])->assertForbidden();

        $this->actingAs($patient)->postJson("/api/nurses/{$nurse->id}/reviews", [
            'rating' => 5,
            'comment' => 'Retry',
        ])->assertForbidden();

        $this->actingAs($patient)->postJson("/api/doctors/{$doctor->id}/reviews", [
            'rating' => 5,
            'comment' => 'Retry',
        ])->assertForbidden();

        $this->assertTrue(ActivityLog::count() === 0);
    }
}
