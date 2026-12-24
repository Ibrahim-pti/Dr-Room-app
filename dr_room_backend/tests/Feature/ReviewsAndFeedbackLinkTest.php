<?php

namespace Tests\Feature;

use App\Models\Doctor;
use App\Models\FeedbackSurvey;
use App\Models\Lab;
use App\Models\Nurse;
use App\Models\Pharmacy;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class ReviewsAndFeedbackLinkTest extends TestCase
{
    use RefreshDatabase;

    private function makeUser(string $role, string $name, string $phone): User
    {
        return User::create([
            'name' => $name,
            'phone' => $phone,
            'role' => $role,
            'status' => 'approved',
            'password' => Hash::make('Secret123!'),
        ]);
    }

    public function test_mobile_lab_reviews_avoid_id_collision_and_appear_in_lab_web_portal(): void
    {
        $patient = $this->makeUser('patient', 'Patient Ali', '07501110001');
        $labUserA = $this->makeUser('lab', 'Lab Alpha', '07501110002');
        $labUserB = $this->makeUser('lab', 'Lab Beta', '07501110003');

        // Lab A has lower labs.id; force a colliding labs.id == $labUserB->id scenario if present
        $labA = Lab::create([
            'id' => $labUserB->id,
            'user_id' => $labUserA->id,
            'city' => 'Erbil',
            'about_us' => 'Lab A',
            'location' => 'Erbil Center',
            'is_approved' => true,
            'rating' => 5.0,
            'total_reviews' => 0,
        ]);
        $labB = Lab::create([
            'user_id' => $labUserB->id,
            'city' => 'Duhok',
            'about_us' => 'Lab B',
            'location' => 'Duhok Center',
            'is_approved' => true,
            'rating' => 5.0,
            'total_reviews' => 0,
        ]);

        // Mobile /api/labs returns Lab B with id = $labUserB->id and lab_id = $labB->id
        $this->getJson('/api/labs')
            ->assertOk()
            ->assertJsonFragment([
                'id' => $labUserB->id,
                'lab_id' => $labB->id,
            ]);

        // Patient submits review for Lab B using Lab B's user_id (even though $labA->id == $labUserB->id!)
        $this->actingAs($patient)->postJson("/api/labs/{$labUserB->id}/reviews?lab_id={$labB->id}", [
            'rating' => 4,
            'comment' => 'تاقیگەی زۆر خاوێن و خێرا بوو',
        ])->assertOk()
            ->assertJsonPath('data.lab_rating', 4);

        // Without ?lab_id=, user_id lookup still beats colliding labs.id!
        $this->actingAs($patient)->postJson("/api/labs/{$labUserB->id}/reviews", [
            'rating' => 5,
            'comment' => 'نوێکرایەوە بۆ زۆر نایاب',
        ])->assertOk()
            ->assertJsonPath('data.lab_rating', 5);

        $this->assertSame(0, $labA->reviews()->count());
        $this->assertSame(1, $labB->reviews()->count());

        // Appears in Lab B's Web Portal reviews page & dashboard with refined Sapphire Blue theme
        $this->actingAs($labUserB)->get('/lab/dashboard')
            ->assertOk()
            ->assertSee('#1e40af')
            ->assertSee('#f3f7fc');

        $this->actingAs($labUserB)->get('/lab/reviews')
            ->assertOk()
            ->assertSee('نوێکرایەوە بۆ زۆر نایاب');
    }

    public function test_mobile_nurse_and_doctor_and_pharmacy_reviews_connect_to_portals_and_admin(): void
    {
        $admin = $this->makeUser('admin', 'Yahya Admin', '07506148003');
        $patient = $this->makeUser('patient', 'Sara Patient', '07502220001');

        $nurseUser = $this->makeUser('nurse', 'Nurse Hana', '07502220002');
        $nurse = Nurse::create([
            'user_id' => $nurseUser->id,
            'city' => 'Erbil',
            'specialty' => 'General Care',
            'is_approved' => true,
            'is_available' => true,
            'rating' => 5.0,
            'total_reviews' => 0,
        ]);

        $doctorUser = $this->makeUser('doctor', 'Dr Azad', '07502220003');
        $doctor = Doctor::create([
            'user_id' => $doctorUser->id,
            'specialty' => 'Cardiology',
            'bio' => 'Experienced Cardiologist',
            'is_approved' => true,
            'rating' => 5.0,
            'total_reviews' => 0,
        ]);
        \App\Models\DoctorService::create([
            'doctor_id' => $doctor->id,
            'name_ckb' => 'پشکنین',
            'price' => 25000,
        ]);
        \App\Models\DoctorSchedule::create([
            'doctor_id' => $doctor->id,
            'day_of_week' => 'Saturday',
            'start_time' => '09:00',
            'end_time' => '17:00',
        ]);

        $pharmacyUser = $this->makeUser('pharmacy', 'Shifa Pharmacy', '07502220004');
        $pharmacy = Pharmacy::create([
            'user_id' => $pharmacyUser->id,
            'city' => 'Erbil',
            'is_approved' => true,
            'is_open' => true,
            'rating' => 5.0,
            'total_reviews' => 0,
        ]);

        // Nurse accepts review via user_id (like /labs/staff returns)
        $this->actingAs($patient)->postJson("/api/nurses/{$nurseUser->id}/reviews", [
            'rating' => 4,
            'comment' => 'پەرستاری دەستسووک و ڕێکوپێک',
        ])->assertCreated()
            ->assertJsonPath('total_reviews', 1);

        $this->actingAs($nurseUser)->get('/nurse/dashboard')
            ->assertOk()
            ->assertSee('#0f766e')
            ->assertSee('#f3f9f8');

        $this->actingAs($nurseUser)->get('/nurse/reviews')
            ->assertOk()
            ->assertSee('پەرستاری دەستسووک و ڕێکوپێک');

        // Doctor review appears on Doctor dashboard link & reviews portal
        $this->actingAs($patient)->postJson("/api/doctors/{$doctor->id}/reviews", [
            'rating' => 5,
            'comment' => 'دکتۆرێکی زۆر لێهاتوو',
        ])->assertCreated();

        $this->actingAs($doctorUser)->get('/doctor/dashboard')
            ->assertOk()
            ->assertSee(route('doctor.reviews.index'), false);

        $this->actingAs($doctorUser)->get('/doctor/reviews')
            ->assertOk()
            ->assertSee('دکتۆرێکی زۆر لێهاتوو');

        // Pharmacy review updates Pharmacy model, appears in GET breakdown and Pharmacy Web Portal
        $this->actingAs($patient)->postJson("/api/pharmacies/{$pharmacyUser->id}/reviews", [
            'rating' => 4,
            'comment' => 'دەرمانخانەیەکی تەواو و خێرا',
        ])->assertCreated()
            ->assertJsonPath('total_reviews', 1);

        $this->getJson("/api/pharmacies/{$pharmacyUser->id}/reviews")
            ->assertOk()
            ->assertJsonPath('total_reviews', 1)
            ->assertJsonPath('breakdown.4', 1);

        $this->actingAs($pharmacyUser)->get('/pharmacy/dashboard')
            ->assertOk()
            ->assertSee(route('pharmacy.reviews.index'), false);

        $this->actingAs($pharmacyUser)->get('/pharmacy/reviews')
            ->assertOk()
            ->assertSee('دەرمانخانەیەکی تەواو و خێرا');

        // Admin reviews endpoint includes all types (nurse, doctor, pharmacy) and hides/restores Pharmacy cleanly
        $adminFeed = $this->actingAs($admin)->getJson('/api/admin/reviews')->assertOk()->json();
        $types = collect($adminFeed)->pluck('type')->unique()->values()->all();
        $this->assertContains('nurse', $types);
        $this->assertContains('doctor', $types);
        $this->assertContains('pharmacy', $types);

        $pharmacyReviewRow = collect($adminFeed)->firstWhere('type', 'pharmacy');
        $this->actingAs($admin)->patchJson("/api/admin/reviews/pharmacy/{$pharmacyReviewRow['id']}/hide", [
            'reason' => 'تێست',
        ])->assertOk();

        $pharmacy->refresh();
        $this->assertSame(0, (int) $pharmacy->total_reviews);

        // Hidden review cannot be overwritten by patient (403)
        $this->actingAs($patient)->postJson("/api/pharmacies/{$pharmacyUser->id}/reviews", [
            'rating' => 5,
            'comment' => 'هەوڵدانەوە',
        ])->assertForbidden();
    }

    public function test_admin_feedback_survey_reaches_mobile_and_returns_response(): void
    {
        $admin = $this->makeUser('admin', 'Yahya Admin', '07506148003');
        $patient = $this->makeUser('patient', 'Rebaz Patient', '07503330001');

        $created = $this->actingAs($admin)->postJson('/api/admin/feedback-surveys', [
            'title' => 'ڕاپرسی ڕازیبوون',
            'rating_question' => 'لە خزمەتگوزاری دکتۆر ڕووم ڕازیت؟',
            'suggestion_question' => 'چ پێشنیارێکت هەیە؟',
            'is_active' => true,
        ])->assertCreated();

        $surveyId = $created->json('data.id');

        $this->actingAs($patient)->getJson('/api/feedback-surveys/active')
            ->assertOk()
            ->assertJsonPath('data.id', $surveyId);

        $this->actingAs($patient)->postJson("/api/feedback-surveys/{$surveyId}/respond", [
            'rating' => 5,
            'is_satisfied' => 'satisfied',
            'suggestion' => 'ئەپەکە زۆر خێرایە!',
            'locale' => 'ckb',
        ])->assertCreated()
            ->assertJsonPath('success', true);

        $this->actingAs($admin)->getJson('/api/admin/feedback-surveys')
            ->assertOk()
            ->assertJsonPath('stats.total_responses', 1)
            ->assertJsonPath('data.0.responses.0.suggestion', 'ئەپەکە زۆر خێرایە!');
    }
}
