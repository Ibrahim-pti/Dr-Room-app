<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use App\Models\AppNotification;
use App\Models\Driver;
use App\Models\RecruitmentOption;
use App\Models\User;
use App\Services\FcmService;
use App\Services\OtpService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Facades\Validator;

class DeliveryWebController extends Controller
{
    private function applyLocale(?string $locale = null, ?Request $request = null): string
    {
        $raw = $locale
            ?? ($request && $request->filled('lang') ? $request->query('lang') : null)
            ?? (session()->has('locale') ? session()->get('locale') : 'ckb');

        $normalized = strtolower(trim((string) $raw));
        if ($normalized === 'ku') {
            $normalized = 'ckb';
        }
        if (!in_array($normalized, ['ckb', 'ar', 'en', 'kmr'], true)) {
            $normalized = 'ckb';
        }

        session()->put('locale', $normalized);
        app()->setLocale($normalized);
        return $normalized;
    }

    public function landing(Request $request, ?string $locale = null)
    {
        $activeLocale = $this->applyLocale($locale, $request);

        return view('delivery.landing', [
            'locale' => $activeLocale,
            'educationOptions' => RecruitmentOption::optionsMapForLocale(RecruitmentOption::TYPE_EDUCATION, $activeLocale),
            'skillsOptions' => RecruitmentOption::optionsMapForLocale(RecruitmentOption::TYPE_SKILL, $activeLocale),
            'educationItems' => RecruitmentOption::optionsListForLocale(RecruitmentOption::TYPE_EDUCATION, $activeLocale),
            'skillItems' => RecruitmentOption::optionsListForLocale(RecruitmentOption::TYPE_SKILL, $activeLocale),
        ]);
    }

    public function register(Request $request)
    {
        $this->applyLocale($request->input('locale'), $request);

        $localPhone = OtpService::toLocalPhone((string) $request->phone);

        if (trim((string) $request->name) === '') {
            return back()
                ->withErrors(['name' => __('delivery.err_name')])
                ->withInput($request->except('password', 'password_confirmation'));
        }

        if (!preg_match('/^07[0-9]{9}$/', $localPhone)) {
            return back()
                ->withErrors(['phone' => __('delivery.err_phone')])
                ->withInput($request->except('password', 'password_confirmation'));
        }

        if (OtpService::findUserByPhoneOrEmail($localPhone)) {
            return back()
                ->withErrors(['phone' => __('delivery.err_phone_exists')])
                ->withInput($request->except('password', 'password_confirmation'));
        }

        if (strlen((string) $request->password) < 6) {
            return back()
                ->withErrors(['password' => __('delivery.err_password')])
                ->withInput($request->except('password', 'password_confirmation'));
        }

        if ((string) $request->password !== (string) $request->password_confirmation) {
            return back()
                ->withErrors(['password_confirmation' => __('delivery.err_password_confirm')])
                ->withInput($request->except('password', 'password_confirmation'));
        }

        if (!$request->boolean('agree_terms')) {
            return back()
                ->withErrors(['agree_terms' => __('delivery.err_terms')])
                ->withInput($request->except('password', 'password_confirmation'));
        }

        $fileValidator = Validator::make($request->all(), [
            'personal_photo' => ['nullable', 'image', 'mimes:jpg,jpeg,png,webp', 'max:10240'],
            'vehicle_photo' => ['nullable', 'image', 'mimes:jpg,jpeg,png,webp', 'max:10240'],
            'id_document' => ['nullable', 'file', 'mimes:jpg,jpeg,png,pdf', 'max:20480'],
            'certificate' => ['nullable', 'file', 'mimes:jpg,jpeg,png,pdf', 'max:20480'],
            'license' => ['nullable', 'file', 'mimes:jpg,jpeg,png,pdf', 'max:20480'],
            'cv' => ['nullable', 'file', 'mimes:jpg,jpeg,png,pdf', 'max:20480'],
            'age' => ['nullable', 'integer', 'min:16', 'max:80'],
            'neighborhood' => ['nullable', 'string', 'max:150'],
        ]);

        if ($fileValidator->fails()) {
            $errKey = $fileValidator->errors()->has('personal_photo')
                ? 'personal_photo'
                : ($fileValidator->errors()->has('age') ? 'age' : 'files');
            $errMsg = $fileValidator->errors()->has('personal_photo')
                ? __('delivery.err_personal_photo')
                : ($fileValidator->errors()->has('age') ? __('delivery.err_age') : __('delivery.err_file'));
            return back()
                ->withErrors([$errKey => $errMsg])
                ->withInput($request->except('password', 'password_confirmation'));
        }

        $applicantRole = in_array($request->applicant_role, ['phlebotomist', 'mobile_nurse', 'both', 'courier'], true)
            ? $request->applicant_role
            : 'phlebotomist';

        $gender = in_array($request->gender, ['male', 'female'], true)
            ? $request->gender
            : null;

        $age = is_numeric($request->age)
            ? max(16, min(80, (int) $request->age))
            : null;

        $neighborhood = trim((string) $request->neighborhood);
        $neighborhood = $neighborhood !== '' ? $neighborhood : null;

        $educationLevel = trim((string) $request->education_level);
        $educationLevel = $educationLevel !== '' ? $educationLevel : null;

        $experienceYears = is_numeric($request->experience_years)
            ? max(0, min(60, (int) $request->experience_years))
            : 0;

        if (Schema::hasTable('recruitment_options')) {
            $allowedSkills = RecruitmentOption::where('type', RecruitmentOption::TYPE_SKILL)
                ->where('is_active', true)
                ->get()
                ->filter(fn (RecruitmentOption $opt) => $opt->matchesApplicantRole($applicantRole))
                ->pluck('option_key')
                ->all();
        } else {
            $allowedSkills = [
                'venipuncture', 'pediatric_draw', 'deep_vein_draw', 'cannula_iv', 'injections',
                'wound_care', 'vital_signs', 'cold_chain', 'pharma_handling',
            ];
        }
        $clinicalSkills = collect((array) $request->input('clinical_skills', []))
            ->map(fn ($s) => (string) $s)
            ->filter(fn ($s) => in_array($s, $allowedSkills, true))
            ->values()
            ->all();

        $allowedLevels = ['native', 'very_good', 'good', 'basic'];
        $languages = collect((array) $request->input('languages', []))
            ->filter(fn ($row) => is_array($row))
            ->map(function (array $row) use ($allowedLevels) {
                $langName = trim((string) ($row['language'] ?? ''));
                $lvl = strtolower(trim((string) ($row['level'] ?? 'good')));
                if (!in_array($lvl, $allowedLevels, true)) {
                    $lvl = 'good';
                }
                if ($langName === '') {
                    return null;
                }
                return [
                    'language' => mb_substr($langName, 0, 80),
                    'level' => $lvl,
                ];
            })
            ->filter()
            ->values()
            ->take(10)
            ->all();

        $workHistory = collect((array) $request->input('work_history', []))
            ->filter(fn ($row) => is_array($row))
            ->map(function (array $row) {
                $place = trim((string) ($row['place_name'] ?? ''));
                $loc = trim((string) ($row['location'] ?? ''));
                $rolePeriod = trim((string) ($row['role_or_period'] ?? ''));
                if ($place === '' && $loc === '' && $rolePeriod === '') {
                    return null;
                }
                return [
                    'place_name' => mb_substr($place, 0, 150),
                    'location' => mb_substr($loc, 0, 150),
                    'role_or_period' => mb_substr($rolePeriod, 0, 150),
                ];
            })
            ->filter()
            ->values()
            ->take(10)
            ->all();

        $serviceAreas = trim((string) $request->service_areas);
        $serviceAreas = $serviceAreas !== '' ? $serviceAreas : null;

        $city = trim((string) ($request->city ?: 'هەولێر'));
        $workCity = trim((string) ($request->work_city ?: $city));

        $availabilityShift = in_array($request->availability_shift, ['night', 'morning', 'evening', 'full_flex'], true)
            ? $request->availability_shift
            : 'morning';

        $workDays = in_array($request->work_days, ['daily', 'weekdays', 'part_time'], true)
            ? $request->work_days
            : 'daily';

        $willingToTravel = $request->input('willing_to_travel', '1') === '1';
        $hasPrivateCar = $request->input('has_private_car', '0') === '1';

        if ($applicantRole === 'courier') {
            $vehicleType = in_array($request->vehicle_type, ['motorcycle', 'car', 'refrigerated_van'], true)
                ? $request->vehicle_type
                : 'motorcycle';
            $serviceScope = in_array($request->service_scope, ['pharmacy', 'lab_sample', 'both'], true)
                ? $request->service_scope
                : 'pharmacy';
        } else {
            $vehicleType = $hasPrivateCar ? 'car' : 'motorcycle';
            $serviceScope = $applicantRole === 'phlebotomist' ? 'lab_sample' : 'both';
        }

        $plateNumber = trim((string) ($request->plate_number ?? ''));

        $user = DB::transaction(function () use (
            $request,
            $localPhone,
            $city,
            $workCity,
            $neighborhood,
            $vehicleType,
            $serviceScope,
            $plateNumber,
            $applicantRole,
            $gender,
            $age,
            $educationLevel,
            $experienceYears,
            $clinicalSkills,
            $languages,
            $workHistory,
            $serviceAreas,
            $availabilityShift,
            $workDays,
            $willingToTravel,
            $hasPrivateCar
        ) {
            $created = User::create([
                'name' => trim((string) $request->name),
                'phone' => $localPhone,
                'password' => Hash::make((string) $request->password),
                'role' => 'driver',
                'status' => 'pending',
            ]);

            $personalPhotoPath = null;
            if ($request->hasFile('personal_photo') && $request->file('personal_photo')->isValid()) {
                $personalPhotoPath = $request->file('personal_photo')->store(
                    "driver_photos/{$created->id}",
                    'public'
                );
                $created->update(['profile_image' => $personalPhotoPath]);
            }

            $vehiclePhotoPath = null;
            if ($request->hasFile('vehicle_photo') && $request->file('vehicle_photo')->isValid()) {
                $vehiclePhotoPath = $request->file('vehicle_photo')->store(
                    "driver_photos/{$created->id}",
                    'public'
                );
            }

            $docPaths = [];
            foreach (['id_document', 'certificate', 'license', 'cv'] as $fileField) {
                if ($request->hasFile($fileField) && $request->file($fileField)->isValid()) {
                    $docPaths[$fileField . '_path'] = $request->file($fileField)->store(
                        "driver_docs/{$created->id}",
                        'public'
                    );
                }
            }

            $fieldProfile = [
                'applicant_role' => $applicantRole,
                'gender' => $gender,
                'age' => $age,
                'neighborhood' => $neighborhood,
                'education_level' => $educationLevel,
                'experience_years' => $experienceYears,
                'clinical_skills' => $clinicalSkills,
                'languages' => $languages,
                'work_history' => $workHistory,
                'work_city' => $workCity,
                'service_areas' => $serviceAreas,
                'availability_shift' => $availabilityShift,
                'work_days' => $workDays,
                'willing_to_travel' => $willingToTravel,
                'has_private_car' => $hasPrivateCar,
                'profile_photo_path' => $personalPhotoPath,
                'vehicle_photo_path' => $vehiclePhotoPath,
                'id_document_path' => $docPaths['id_document_path'] ?? null,
                'certificate_path' => $docPaths['certificate_path'] ?? null,
                'license_path' => $docPaths['license_path'] ?? null,
                'cv_path' => $docPaths['cv_path'] ?? null,
            ];

            $driverData = [
                'user_id' => $created->id,
                'city' => $city,
                'vehicle_type' => $vehicleType,
                'plate_number' => $plateNumber !== '' ? $plateNumber : null,
                'service_scope' => $serviceScope,
                'duty_status' => 'offline',
                'notes' => json_encode($fieldProfile, JSON_UNESCAPED_UNICODE),
            ];

            $optionalColumns = [
                'applicant_role' => $applicantRole,
                'gender' => $gender,
                'age' => $age,
                'neighborhood' => $neighborhood,
                'education_level' => $educationLevel,
                'experience_years' => $experienceYears,
                'clinical_skills' => $clinicalSkills,
                'languages' => $languages,
                'work_history' => $workHistory,
                'work_city' => $workCity,
                'service_areas' => $serviceAreas,
                'availability_shift' => $availabilityShift,
                'work_days' => $workDays,
                'willing_to_travel' => $willingToTravel,
                'has_private_car' => $hasPrivateCar,
                'profile_photo_path' => $personalPhotoPath,
                'vehicle_photo_path' => $vehiclePhotoPath,
                'id_document_path' => $docPaths['id_document_path'] ?? null,
                'certificate_path' => $docPaths['certificate_path'] ?? null,
                'license_path' => $docPaths['license_path'] ?? null,
                'cv_path' => $docPaths['cv_path'] ?? null,
            ];

            foreach ($optionalColumns as $col => $val) {
                if (Schema::hasColumn('drivers', $col)) {
                    $driverData[$col] = $val;
                }
            }

            Driver::create($driverData);

            if (\Illuminate\Support\Facades\Schema::hasTable('provider_schedules')) {
                \App\Services\ProviderSlotService::seedFromDriverProfile(
                    $created->id,
                    $availabilityShift,
                    $workDays
                );
            }

            return $created;
        });

        // Notify admins about the new field/medical team application
        try {
            $adminIds = User::whereIn('role', ['admin', 'staff'])->pluck('id')->all();
            $roleTitleKu = match ($applicantRole) {
                'phlebotomist' => 'وەرگرتنی نموونەی خوێن و تاقیگە',
                'mobile_nurse' => 'پەرستاری ماڵان',
                'both' => 'پەرستاری + وەرگرتنی نموونەی خوێن',
                default => 'گەیاندنی دەرمان و پێداویستی تەندروستی',
            };
            $roleTitleAr = match ($applicantRole) {
                'phlebotomist' => 'أخصائي سحب عينات ومختبر',
                'mobile_nurse' => 'ممرض رعاية منزلية',
                'both' => 'تمريض + سحب عينات',
                default => 'توصيل أدوية ومستلزمات طبية',
            };
            $roleTitleEn = match ($applicantRole) {
                'phlebotomist' => 'Home Phlebotomist',
                'mobile_nurse' => 'Mobile Nurse',
                'both' => 'Nurse + Phlebotomist',
                default => 'Medicine Courier',
            };

            $title = 'داواکاری نوێی تیمی پزیشکی گەڕۆک 🩺';
            $msg = "{$user->name} ({$localPhone}) داواکاری پەیوەندیکردن ({$roleTitleKu}) لە شاری {$city} تۆمارکرد.";

            foreach ($adminIds as $adminId) {
                AppNotification::create([
                    'user_id' => $adminId,
                    'title' => $title,
                    'title_ar' => 'طلب انضمام جديد للفريق الميداني 🩺',
                    'title_en' => 'New Field Team Application 🩺',
                    'message' => $msg,
                    'message_ar' => "تقدم {$user->name} ({$localPhone}) بطلب ({$roleTitleAr}) في {$city}.",
                    'message_en' => "{$user->name} ({$localPhone}) applied as {$roleTitleEn} in {$city}.",
                    'type' => 'admin_notice',
                    'data' => [
                        'target' => 'admin_drivers',
                        'driver_user_id' => $user->id,
                    ],
                ]);
            }

            if (!empty($adminIds)) {
                app(FcmService::class)->sendToUsers(
                    $adminIds,
                    $title,
                    $msg,
                    ['type' => 'new_driver_application', 'driver_user_id' => (string) $user->id]
                );
            }
        } catch (\Throwable $e) {
            // Non-blocking notification
        }

        Auth::guard('web')->login($user, true);
        session()->put('delivery_applicant_id', $user->id);

        return redirect()->route('delivery.waiting');
    }

    public function waiting(Request $request)
    {
        $activeLocale = $this->applyLocale(null, $request);
        $user = Auth::user();
        if (!$user && session()->has('delivery_applicant_id')) {
            $user = User::where('id', session('delivery_applicant_id'))
                ->where('role', 'driver')
                ->first();
        }

        if (!$user || $user->role !== 'driver') {
            return redirect()->route('delivery.landing');
        }

        return view('delivery.waiting', [
            'user' => $user->load('driver'),
            'locale' => $activeLocale,
        ]);
    }

    public function status()
    {
        $user = Auth::user();
        if (!$user && session()->has('delivery_applicant_id')) {
            $user = User::where('id', session('delivery_applicant_id'))
                ->where('role', 'driver')
                ->first();
        }

        if (!$user || $user->role !== 'driver') {
            return response()->json(['status' => 'unauthenticated'], 401);
        }

        return response()->json(['status' => $user->status]);
    }

    public function logout(Request $request)
    {
        session()->forget('delivery_applicant_id');
        if (Auth::check() && Auth::user()->role === 'driver') {
            Auth::guard('web')->logout();
            $request->session()->invalidate();
            $request->session()->regenerateToken();
        }

        return redirect()->route('delivery.landing');
    }
}

