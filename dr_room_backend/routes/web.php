<?php

use Illuminate\Support\Facades\Route;

// Locale route moved to bottom

use App\Http\Controllers\Web\StaffAuthController;
use App\Http\Controllers\Web\StaffPasswordResetController;
use App\Http\Controllers\Web\DoctorDashboardController;
use App\Http\Controllers\Web\DoctorAppointmentController;
use App\Http\Controllers\Web\DoctorPatientController;
use App\Http\Controllers\Web\DoctorEarningsController;
use App\Http\Controllers\Web\DoctorProfileController;
use App\Http\Middleware\IsDoctor;

use App\Http\Controllers\Web\NurseDashboardController;
use App\Http\Controllers\Web\NurseAppointmentController;
use App\Http\Controllers\Web\NursePatientController;
use App\Http\Controllers\Web\NurseEarningsController;
use App\Http\Controllers\Web\NurseProfileController;
use App\Http\Middleware\IsNurse;

// Unified Staff Auth Routes
Route::prefix('staff')->group(function () {
    Route::get('/login', [StaffAuthController::class, 'showLogin'])->name('staff.login');
    Route::post('/login', [StaffAuthController::class, 'login'])->middleware('throttle:20,1');
    
    Route::get('/register', [StaffAuthController::class, 'showRegister'])->name('staff.register');
    Route::post('/register', [StaffAuthController::class, 'register'])->middleware('throttle:20,1');

    // Password reset with Phone OTP
    Route::get('/forgot-password', [StaffPasswordResetController::class, 'showForgotForm'])->name('password.request');
    Route::post('/forgot-password', [StaffPasswordResetController::class, 'sendOtp'])->name('password.email')->middleware('throttle:20,1');
    Route::get('/reset-password', [StaffPasswordResetController::class, 'showForgotForm'])->name('password.reset');
    Route::post('/reset-password', [StaffPasswordResetController::class, 'resetPassword'])->name('password.update')->middleware('throttle:10,1');

    Route::post('/logout', [StaffAuthController::class, 'logout'])->name('staff.logout')->middleware('auth');
    
    Route::get('/waiting', [StaffAuthController::class, 'waiting'])->name('staff.waiting')->middleware('auth');
    Route::get('/status', [StaffAuthController::class, 'status'])->name('staff.status')->middleware('auth');

    Route::get('/{locale?}', function ($locale = null) {
        $chosen = $locale
            ?? (request()->has('lang') ? request('lang') : null)
            ?? (session()->has('locale') ? session('locale') : 'ckb');

        if (in_array($chosen, ['en', 'ar', 'ckb', 'kmr'])) {
            session()->put('locale', $chosen);
            app()->setLocale($chosen);
        } else {
            app()->setLocale('ckb');
        }
        return view('auth.landing');
    })->name('staff.landing')->where('locale', 'en|ar|ckb|kmr');
});

// Doctor Dashboard Routes
Route::prefix('doctor')->middleware(['auth', IsDoctor::class])->group(function () {
    Route::middleware('doctor.profile.complete')->group(function () {
        Route::get('/dashboard', [DoctorDashboardController::class, 'index'])->name('doctor.dashboard');
        
        // Appointments
        Route::get('/appointments', [DoctorAppointmentController::class, 'index'])->name('doctor.appointments.index');
        Route::patch('/appointments/{appointment}/status', [DoctorAppointmentController::class, 'updateStatus'])->name('doctor.appointments.update_status');
        
        // Patients
        Route::get('/patients', [DoctorPatientController::class, 'index'])->name('doctor.patients.index');
        
        // Earnings
        Route::get('/earnings', [DoctorEarningsController::class, 'index'])->name('doctor.earnings.index');

        // Reviews
        Route::get('/reviews', [\App\Http\Controllers\Web\DoctorReviewController::class, 'index'])->name('doctor.reviews.index');
    });
    
    // Profile
    Route::get('/profile', [DoctorProfileController::class, 'index'])->name('doctor.profile.index');
    Route::put('/profile', [DoctorProfileController::class, 'update'])->name('doctor.profile.update');
    
    // Services
    Route::get('/services', [\App\Http\Controllers\Web\DoctorServiceController::class, 'index'])->name('doctor.services.index');
    Route::post('/services', [\App\Http\Controllers\Web\DoctorServiceController::class, 'store'])->name('doctor.services.store');
    Route::put('/services/{id}', [\App\Http\Controllers\Web\DoctorServiceController::class, 'update'])->name('doctor.services.update');
    Route::patch('/services/{id}/toggle', [\App\Http\Controllers\Web\DoctorServiceController::class, 'toggle'])->name('doctor.services.toggle');
    Route::delete('/services/{id}', [\App\Http\Controllers\Web\DoctorServiceController::class, 'destroy'])->name('doctor.services.destroy');

    // Schedules
    Route::get('/schedules', [\App\Http\Controllers\Web\DoctorScheduleController::class, 'index'])->name('doctor.schedules.index');
    Route::post('/schedules', [\App\Http\Controllers\Web\DoctorScheduleController::class, 'store'])->name('doctor.schedules.store');
    Route::put('/schedules/{id}', [\App\Http\Controllers\Web\DoctorScheduleController::class, 'update'])->name('doctor.schedules.update');
    Route::delete('/schedules/{id}', [\App\Http\Controllers\Web\DoctorScheduleController::class, 'destroy'])->name('doctor.schedules.destroy');

});

// Nurse Dashboard Routes
Route::prefix('nurse')->middleware(['auth', IsNurse::class])->group(function () {
    Route::get('/dashboard', [NurseDashboardController::class, 'index'])->name('nurse.dashboard');
    
    // Appointments
    Route::get('/appointments', [NurseAppointmentController::class, 'index'])->name('nurse.appointments.index');
    Route::patch('/appointments/{appointment}/status', [NurseAppointmentController::class, 'updateStatus'])->name('nurse.appointments.update_status');
    Route::post('/appointments/{appointment}/accept', [NurseAppointmentController::class, 'acceptRequest'])->name('nurse.appointments.accept');
    Route::post('/appointments/{appointment}/reply', [NurseAppointmentController::class, 'reply'])->name('nurse.appointments.reply');
    
    // New Feature Placeholders (Nurse)
    $nursePlaceholder = function ($title) {
        return view('shared.placeholder', ['layout' => 'nurse.layouts.app', 'title' => $title]);
    };
    
    Route::get('/appointments/confirm', fn() => $nursePlaceholder('دڵنیابوونەوە لە کات'))->name('nurse.appointments.confirm');
    Route::get('/appointments/prepare', fn() => $nursePlaceholder('ئامادەکردنی نەخۆش'))->name('nurse.appointments.prepare');

    // Patients (Patient Care)
    Route::get('/patients', [NursePatientController::class, 'index'])->name('nurse.patients.index');
    Route::get('/patients/symptoms', fn() => view('shared.placeholder', ['layout' => 'nurse.layouts.app', 'title' => 'تۆمارکردنی نیشانەکان']))->name('nurse.patients.symptoms');
    Route::get('/patients/monitoring', fn() => view('shared.placeholder', ['layout' => 'nurse.layouts.app', 'title' => 'چاودێریکردنی نەخۆش']))->name('nurse.patients.monitoring');
    Route::get('/patients/notes', fn() => view('shared.placeholder', ['layout' => 'nurse.layouts.app', 'title' => 'تێبینی ڕۆژانە']))->name('nurse.patients.notes');
    Route::get('/patients/medication', fn() => view('shared.placeholder', ['layout' => 'nurse.layouts.app', 'title' => 'پێدانی دەرمان']))->name('nurse.patients.medication');
    
    // Earnings (Disabled for nurses per requirements)
    Route::get('/earnings', fn() => redirect()->route('nurse.appointments.index'))->name('nurse.earnings.index');
    
    // Profile
    Route::get('/profile', [NurseProfileController::class, 'index'])->name('nurse.profile.index');
    Route::put('/profile', [NurseProfileController::class, 'update'])->name('nurse.profile.update');
    Route::post('/profile/translate', [NurseProfileController::class, 'translateAll'])->name('nurse.profile.translate');

    // Services & Pricing
    Route::get('/services', [\App\Http\Controllers\Web\NurseServiceController::class, 'index'])->name('nurse.services.index');
    Route::put('/services', [\App\Http\Controllers\Web\NurseServiceController::class, 'update'])->name('nurse.services.update');
    Route::post('/services/translate', [\App\Http\Controllers\Web\NurseServiceController::class, 'translate'])->name('nurse.services.translate');
    
    // New Feature Placeholders (Nurse)
    $nursePlaceholder = function ($title) {
        return view('shared.placeholder', ['layout' => 'nurse.layouts.app', 'title' => $title]);
    };
    
    // Patient Care sub-routes (converted to resource)
    Route::resource('/patient_cares', \App\Http\Controllers\Web\NursePatientCareController::class, ['as' => 'nurse']);
    
    // Appointments are defined above
    
    // Communication
    Route::get('/communication', fn() => $nursePlaceholder('پەیوەندی'))->name('nurse.communication.index');
    Route::get('/communication/doctor', fn() => $nursePlaceholder('چات لەگەڵ دکتۆر'))->name('nurse.communication.doctor');
    Route::get('/communication/patient', fn() => $nursePlaceholder('چات لەگەڵ نەخۆش'))->name('nurse.communication.patient');
    
    // Reports
    Route::get('/reports', [\App\Http\Controllers\Web\NurseReportController::class, 'index'])->name('nurse.reports.index');
    Route::get('/reports/progress', fn() => $nursePlaceholder('بەرەوپێشچوونی نەخۆش'))->name('nurse.reports.progress');
    
    // Reviews & Ratings
    Route::get('/reviews', [\App\Http\Controllers\Web\NurseReviewController::class, 'index'])->name('nurse.reviews.index');

    // Profile sub-routes
    Route::get('/profile/schedule', [\App\Http\Controllers\Web\NurseScheduleController::class, 'index'])->name('nurse.profile.schedule');
});

// Lab Dashboard Routes
Route::prefix('lab')->middleware(['auth', \App\Http\Middleware\IsLab::class])->group(function () {
    
    // Profile
    Route::get('/profile', [\App\Http\Controllers\Web\LabProfileController::class, 'index'])->name('lab.profile.index');
    Route::put('/profile', [\App\Http\Controllers\Web\LabProfileController::class, 'update'])->name('lab.profile.update');

    Route::middleware('lab.profile.complete')->group(function () {
        Route::get('/dashboard', [\App\Http\Controllers\Web\LabDashboardController::class, 'index'])->name('lab.dashboard');
        
        // Patients / Orders
        Route::get('/patients', [\App\Http\Controllers\Web\LabPatientController::class, 'index'])->name('lab.patients.index');
        Route::patch('/orders/{order}/status', [\App\Http\Controllers\Web\LabPatientController::class, 'updateStatus'])->name('lab.orders.update_status');
        
        // Tests
        Route::resource('/tests', \App\Http\Controllers\Web\LabTestController::class, ['as' => 'lab', 'except' => ['show']]);
        
        // Packages & Offers
        Route::resource('/packages', \App\Http\Controllers\Web\LabPackageController::class, ['as' => 'lab', 'except' => ['show']]);
        
        // Results
        Route::get('/results/{result}/official', [\App\Http\Controllers\Web\LabResultController::class, 'officialReport'])->name('lab.results.official');
        Route::resource('/results', \App\Http\Controllers\Web\LabResultController::class, ['as' => 'lab', 'except' => ['show']]);
        
        // Reviews & Feedback
        Route::get('/reviews', [\App\Http\Controllers\Web\LabReviewController::class, 'index'])->name('lab.reviews.index');
        
        // Management
        Route::get('/management/approve', [\App\Http\Controllers\Web\LabManagementController::class, 'approve'])->name('lab.management.approve');
        Route::get('/management/complete', [\App\Http\Controllers\Web\LabManagementController::class, 'complete'])->name('lab.management.complete');
        Route::patch('/management/{result}/status', [\App\Http\Controllers\Web\LabManagementController::class, 'updateStatus'])->name('lab.management.status');

        $labPlaceholder = function ($title) {
            return view('shared.placeholder', ['layout' => 'lab.layouts.app', 'title' => $title]);
        };
        
        // Reports
        Route::get('/reports', [\App\Http\Controllers\Web\LabReportController::class, 'index'])->name('lab.reports.index');
        
        // Communication
        Route::get('/communication', fn() => $labPlaceholder('پەیوەندی'))->name('lab.communication.index');
        
        // Profile sub-routes
        Route::get('/profile/staff', fn() => $labPlaceholder('ستافی تاقیگە'))->name('lab.profile.staff');
    });
});

// Pharmacy Dashboard Routes
Route::prefix('pharmacy')->middleware(['auth', \App\Http\Middleware\IsPharmacy::class])->group(function () {
    Route::get('/dashboard', [\App\Http\Controllers\Web\PharmacyDashboardController::class, 'index'])->name('pharmacy.dashboard');

    // Medications CRUD
    Route::resource('/medications', \App\Http\Controllers\Web\PharmacyMedicationController::class, [
        'as' => 'pharmacy',
        'except' => ['show'],
    ]);
    
    // Offers CRUD
    Route::resource('/offers', \App\Http\Controllers\Web\PharmacyOfferController::class, [
        'as' => 'pharmacy',
        'except' => ['show'],
    ]);
    
    // Orders
    Route::get('/orders', [\App\Http\Controllers\Web\PharmacyOrderController::class, 'index'])->name('pharmacy.orders.index');
    Route::get('/orders/{id}', [\App\Http\Controllers\Web\PharmacyOrderController::class, 'show'])->name('pharmacy.orders.show');
    Route::post('/orders/{id}/status', [\App\Http\Controllers\Web\PharmacyOrderController::class, 'updateStatus'])->name('pharmacy.orders.status');
    
    // Prescriptions
    Route::get('/prescriptions', [\App\Http\Controllers\Web\PharmacyPrescriptionController::class, 'index'])->name('pharmacy.prescriptions.index');
    Route::post('/prescriptions/{id}/dispense', [\App\Http\Controllers\Web\PharmacyPrescriptionController::class, 'dispense'])->name('pharmacy.prescriptions.dispense');
    
    // Customers
    Route::get('/customers', [\App\Http\Controllers\Web\PharmacyCustomerController::class, 'index'])->name('pharmacy.customers.index');
    
    // Earnings
    Route::get('/earnings', [\App\Http\Controllers\Web\PharmacyEarningsController::class, 'index'])->name('pharmacy.earnings.index');
    
    // Notifications
    Route::get('/notifications', [\App\Http\Controllers\Web\PharmacyNotificationController::class, 'index'])->name('pharmacy.notifications.index');

    // Reviews & Feedback
    Route::get('/reviews', [\App\Http\Controllers\Web\PharmacyReviewController::class, 'index'])->name('pharmacy.reviews.index');
    
    // Profile
    Route::get('/profile', [\App\Http\Controllers\Web\PharmacyProfileController::class, 'index'])->name('pharmacy.profile.index');
    Route::post('/profile', [\App\Http\Controllers\Web\PharmacyProfileController::class, 'update'])->name('pharmacy.profile.update');
    Route::post('/profile/gallery/delete', [\App\Http\Controllers\Web\PharmacyProfileController::class, 'deleteGalleryImage'])->name('pharmacy.profile.gallery.delete');
    
    // Settings
    Route::get('/settings', [\App\Http\Controllers\Web\PharmacySettingsController::class, 'index'])->name('pharmacy.settings.index');
    Route::post('/settings', [\App\Http\Controllers\Web\PharmacySettingsController::class, 'update'])->name('pharmacy.settings.update');
});

// Delivery Driver Recruitment & Registration Portal (/delivery and delivery.* subdomain)
Route::prefix('delivery')->group(function () {
    Route::post('/register', [\App\Http\Controllers\Web\DeliveryWebController::class, 'register'])->name('delivery.register');
    Route::get('/waiting', [\App\Http\Controllers\Web\DeliveryWebController::class, 'waiting'])->name('delivery.waiting');
    Route::get('/status', [\App\Http\Controllers\Web\DeliveryWebController::class, 'status'])->name('delivery.status');
    Route::post('/logout', [\App\Http\Controllers\Web\DeliveryWebController::class, 'logout'])->name('delivery.logout');
    Route::get('/{locale?}', [\App\Http\Controllers\Web\DeliveryWebController::class, 'landing'])
        ->name('delivery.landing')
        ->where('locale', 'en|ar|ckb|kmr');
});

// Privacy Policy & Compliance
Route::get('/privacy-policy', function () {
    return view('privacy');
})->name('privacy.policy');

// Wayl Payment Checkout Redirect Page
Route::get('/payment/wayl/callback', [\App\Http\Controllers\Api\PaymentController::class, 'waylCallback'])
    ->name('payment.wayl.callback');

// Signed Official Branded Lab Report (viewable/printable with logo, stamp, watermark & signature)
Route::get('/reports/lab/{result}/official', [\App\Http\Controllers\Web\LabResultController::class, 'officialReport'])
    ->name('reports.lab.official')
    ->middleware('signed');

// Public Platform Engineering & Infrastructure News Page
Route::get('/news/ibrahim-software', function () {
    return view('news.ibrahim-software');
})->name('news.ibrahim-software');

// Web Management Dashboard (Admin Panel Mirror)
Route::prefix('admin')->group(function () {
    Route::get('/login', [\App\Http\Controllers\Web\AdminWebController::class, 'showLogin'])->name('admin.login');
    Route::post('/login', [\App\Http\Controllers\Web\AdminWebController::class, 'login'])->middleware('throttle:20,1')->name('admin.login.post');
    Route::post('/logout', [\App\Http\Controllers\Web\AdminWebController::class, 'logout'])->middleware('auth')->name('admin.logout');
    Route::get('/', [\App\Http\Controllers\Web\AdminWebController::class, 'dashboard'])->middleware('web.admin')->name('admin.dashboard');
});

Route::get('/{locale?}', function (\Illuminate\Http\Request $request, $locale = 'ckb') {
    if (!in_array($locale, ['en', 'ar', 'ckb', 'kmr'])) {
        abort(404);
    }

    // Serve Delivery portal automatically if accessed via delivery.* subdomain (e.g. delivery.sys.shaqamonline.org)
    if (str_starts_with(strtolower($request->getHost()), 'delivery.')) {
        return app(\App\Http\Controllers\Web\DeliveryWebController::class)->landing($request, $locale);
    }

    app()->setLocale($locale);

    $labs = \App\Models\User::where('role', 'lab')
        ->where('status', 'approved')
        ->with('lab')
        ->orderBy('created_at', 'desc')
        ->get();

    $healthCenters = \App\Models\User::where('role', 'nurse')
        ->where('status', 'approved')
        ->with('nurse')
        ->orderBy('created_at', 'desc')
        ->get();

    return view('welcome', [
        'locale' => $locale,
        'labs' => $labs,
        'healthCenters' => $healthCenters,
    ]);
});

