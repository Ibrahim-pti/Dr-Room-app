<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use App\Models\User;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\RateLimiter;

class AuthController extends Controller
{
    /**
     * Iraqi mobile numbers are stored locally as 11 digits starting with 0
     * (e.g. 07701234567). otpiq.com expects the international format
     * without a leading +, so the 0 is swapped for the 964 country code.
     */
    private function toIraqPhone(string $localPhone): string
    {
        $clean = preg_replace('/[^0-9]/', '', $localPhone);
        if (str_starts_with($clean, '964')) {
            return $clean;
        }
        if (str_starts_with($clean, '0')) {
            return '964' . substr($clean, 1);
        }
        if (str_starts_with($clean, '7')) {
            return '964' . $clean;
        }
        return $clean;
    }

    /**
     * Converts any incoming Iraqi mobile number format (+9647..., 9647..., 7..., 07...)
     * to the standard local 11-digit database format: 07xxxxxxxxx
     */
    private function toLocalPhone(string $phone): string
    {
        $clean = preg_replace('/[^0-9]/', '', $phone);
        if (str_starts_with($clean, '9640') && strlen($clean) === 14) {
            return substr($clean, 3);
        }
        if (str_starts_with($clean, '96407') && strlen($clean) === 13) {
            return substr($clean, 3);
        }
        if (str_starts_with($clean, '9647') && strlen($clean) === 12) {
            return '0' . substr($clean, 3);
        }
        if (str_starts_with($clean, '7') && strlen($clean) === 10) {
            return '0' . $clean;
        }
        return $clean;
    }

    /**
     * Generates a 4-digit OTP, stores it on the user, and sends it via otpiq.com SMS.
     * Uses customMessage: "فەرموون ئەوەش کۆدی ئۆتیپی {code}"
     *
     * When OTP_MANUAL_CODE is set the provider is skipped entirely and that
     * fixed code is stored instead.
     */
    private function sendOtp(User $user, string $provider = 'sms', ?string &$errorMessage = null): bool
    {
        $configuredCode = config('services.otpiq.manual_code');
        $isProduction = app()->environment('production');

        if ($configuredCode && $isProduction) {
            Log::warning('OTP_MANUAL_CODE is set on a production server and was ignored');
        }

        $manualCode = $isProduction ? null : $configuredCode;

        $otp = $manualCode ? (string) $manualCode : (string) random_int(1000, 9999);
        $user->otp_code = $otp;
        $user->otp_expires_at = now()->addMinutes($manualCode ? 60 : 5);
        $user->save();

        if ($manualCode) {
            return true;
        }

        $apiKey = config('services.otpiq.key');

        $validProviders = ['auto', 'sms', 'whatsapp', 'telegram'];
        $chosenProvider = in_array(strtolower($provider), $validProviders)
            ? strtolower($provider)
            : (config('services.otpiq.provider') ?: 'sms');

        $payload = [
            'phoneNumber' => $this->toIraqPhone($user->phone),
            'smsType' => 'verification',
            'provider' => $chosenProvider,
            'verificationCode' => (string) $otp,
            'customMessage' => 'فەرموون ئەوەش کۆدی ئۆتیپی ' . $otp,
        ];

        try {
            $response = Http::withToken($apiKey)
                ->timeout(15)
                ->post('https://api.otpiq.com/api/sms', $payload);

            if (!$response->successful()) {
                $rawError = $response->json('error') ?? $response->body();
                Log::error('OTPIQ SMS API error', [
                    'status' => $response->status(),
                    'response' => $response->json() ?? $response->body(),
                    'phone' => $this->toIraqPhone($user->phone),
                    'provider' => $chosenProvider,
                ]);

                if (is_string($rawError) && stripos($rawError, 'trial mode') !== false) {
                    $errorMessage = 'ئەکاونتی OTPIQ لە دۆخی تاقیکاری (Trial) دایە؛ پێویستە لە داشبۆردی otpiq.com باڵانس (Credit) زیاد بکرێت بۆ ئەوەی کۆد بۆ هەموو ژمارەیەک بنێردرێت.';
                } else {
                    $errorMessage = 'نەکرا کۆدی پشتڕاستکردنەوە بنێردرێت: ' . ($response->json('error') ?? 'هەڵەی سێرڤەری OTPIQ');
                }
                return false;
            }

            Log::info('OTPIQ OTP sent successfully', [
                'phone' => $this->toIraqPhone($user->phone),
                'provider' => $chosenProvider,
                'response' => $response->json(),
            ]);

            return true;
        } catch (\Throwable $e) {
            Log::error('OTPIQ request exception: ' . $e->getMessage(), [
                'phone' => $this->toIraqPhone($user->phone),
                'provider' => $chosenProvider,
            ]);
            $errorMessage = 'نەتوانرا پەیوەندی بە سێرڤەری ناردنی کۆد (OTPIQ) بکرێت.';
            return false;
        }
    }

    public function login(Request $request)
    {
        $request->validate([
            'phone' => 'required|string',
            'password' => 'required|string',
            'provider' => 'nullable|string|in:auto,sms,whatsapp,telegram',
        ]);

        $provider = $request->input('provider', $request->input('channel', config('services.otpiq.provider', 'auto')));

        // Special Google / App Store Reviewer test account (disabled in production)
        if (!app()->environment('production') && $request->phone === '07500000000' && $request->password === 'GoogleTest@2026') {
            $testUser = User::firstOrCreate(
                ['phone' => '07500000000'],
                [
                    'name' => 'Google Play Reviewer',
                    'password' => Hash::make('GoogleTest@2026'),
                    'role' => 'patient',
                    'status' => 'approved',
                ]
            );
            $testUser->otp_code = '1234';
            $testUser->otp_expires_at = now()->addYears(1);
            $testUser->save();

            return response()->json([
                'message' => 'کۆدەکە نێردرا بۆ مۆبایلەکەت',
                'phone' => '07500000000',
                'provider' => $provider,
            ]);
        }

        // Special Patient test account (disabled in production)
        if (!app()->environment('production') && $request->phone === '07501112222' && in_array($request->password, ['user123456', '123456', 'test123456'])) {
            $testUser = User::firstOrCreate(
                ['phone' => '07501112222'],
                [
                    'name' => 'نەخۆش / بەکارهێنەر',
                    'email' => 'user@drroom.com',
                    'password' => Hash::make('user123456'),
                    'role' => 'patient',
                    'status' => 'approved',
                ]
            );
            $testUser->status = 'approved';
            $testUser->otp_code = '1234';
            $testUser->otp_expires_at = now()->addYears(1);
            $testUser->save();

            return response()->json([
                'message' => 'کۆدەکە نێردرا بۆ مۆبایلەکەت',
                'phone' => '07501112222',
                'provider' => $provider,
            ]);
        }

        $normalizedPhone = $this->toLocalPhone($request->phone);
        $user = User::where('phone', $normalizedPhone)
            ->orWhere('phone', $request->phone)
            ->first();

        if (!$user || !Hash::check($request->password, $user->password)) {
            return response()->json([
                'message' => 'ژمارە مۆبایل یان وشەی تێپەڕ هەڵەیە'
            ], 401);
        }

        if ($user->status === 'pending') {
            return response()->json([
                'message' => 'هەژمارەکەت لەژێر پێداچوونەوەی ئەدمیندایە. تکایە چاوەڕێ بکە.'
            ], 403);
        }

        if ($user->status === 'blocked' || $user->status === 'rejected') {
            return response()->json([
                'message' => 'هەژمارەکەت بلۆک کراوە.'
            ], 403);
        }

        // Delivery drivers sign in directly using Phone + Password without OTP friction
        if ($user->role === 'driver') {
            $driverProfile = \App\Models\Driver::firstOrCreate(['user_id' => $user->id]);
            $user->forceFill(['last_login_at' => now()])->save();
            $token = $user->createToken('auth_token')->plainTextToken;

            return response()->json([
                'direct_login' => true,
                'access_token' => $token,
                'token_type' => 'Bearer',
                'user' => [
                    'id' => $user->id,
                    'name' => $user->name,
                    'phone' => $user->phone,
                    'role' => $user->role,
                    'status' => $user->status,
                    'is_admin' => false,
                    'driver' => $driverProfile,
                ],
            ]);
        }

        // Allow mobile client to validate credentials first before asking OTP channel
        if ($request->boolean('check_direct')) {
            return response()->json([
                'requires_otp' => true,
                'direct_login' => false,
                'phone' => $user->phone,
            ]);
        }

        $otpError = null;
        if (!$this->sendOtp($user, $provider, $otpError)) {
            return response()->json([
                'message' => $otpError ?: 'نەکرا کۆدەکە بنێردرێت، تکایە دووبارە هەوڵبدەرەوە'
            ], 502);
        }

        return response()->json([
            'message' => 'کۆدەکە نێردرا بۆ مۆبایلەکەت',
            'phone' => $user->phone,
            'provider' => $provider,
        ]);
    }

    public function loginWithOtp(Request $request)
    {
        $request->validate([
            'phone' => 'required|string',
            'provider' => 'nullable|string|in:auto,sms,whatsapp,telegram',
        ]);

        $phone = $request->phone;
        $provider = $request->input('provider', $request->input('channel', config('services.otpiq.provider', 'auto')));

        // Special Google / App Store Reviewer test account (disabled in production)
        if (!app()->environment('production') && $phone === '07500000000') {
            $testUser = User::firstOrCreate(
                ['phone' => '07500000000'],
                [
                    'name' => 'Google Play Reviewer',
                    'password' => Hash::make('GoogleTest@2026'),
                    'role' => 'patient',
                    'status' => 'approved',
                ]
            );
            $testUser->otp_code = '1234';
            $testUser->otp_expires_at = now()->addYears(1);
            $testUser->save();

            return response()->json([
                'message' => 'کۆدەکە نێردرا بۆ مۆبایلەکەت',
                'phone' => '07500000000',
                'provider' => $provider,
            ]);
        }

        // Special Patient test account (disabled in production)
        if (!app()->environment('production') && $phone === '07501112222') {
            $testUser = User::firstOrCreate(
                ['phone' => '07501112222'],
                [
                    'name' => 'نەخۆش / بەکارهێنەر',
                    'email' => 'user@drroom.com',
                    'password' => Hash::make('user123456'),
                    'role' => 'patient',
                    'status' => 'approved',
                ]
            );
            $testUser->status = 'approved';
            $testUser->otp_code = '1234';
            $testUser->otp_expires_at = now()->addYears(1);
            $testUser->save();

            return response()->json([
                'message' => 'کۆدەکە نێردرا بۆ مۆبایلەکەت',
                'phone' => '07501112222',
                'provider' => $provider,
            ]);
        }

        $normalizedPhone = $this->toLocalPhone($phone);
        $user = User::where('phone', $normalizedPhone)
            ->orWhere('phone', $phone)
            ->first();

        // If user doesn't exist, do NOT auto-create; require them to register first!
        if (!$user) {
            return response()->json([
                'message' => 'ئەم ژمارە مۆبایلە تۆمار نەکراوە، تکایە سەرەتا خۆت تۆمار بکە.',
                'not_registered' => true,
            ], 404);
        }

        if ($user->status === 'pending') {
            return response()->json([
                'message' => 'هەژمارەکەت لەژێر پێداچوونەوەی ئەدمیندایە. تکایە چاوەڕێ بکە.'
            ], 403);
        }

        if (in_array($user->status, ['blocked', 'rejected'], true)) {
            return response()->json([
                'message' => 'هەژمارەکەت بلۆک کراوە یان پەسەند نەکراوە.'
            ], 403);
        }

        $otpError = null;
        if (!$this->sendOtp($user, $provider, $otpError)) {
            return response()->json([
                'message' => $otpError ?: 'نەکرا کۆدەکە بنێردرێت، تکایە دووبارە هەوڵبدەرەوە'
            ], 502);
        }

        return response()->json([
            'message' => 'کۆدەکە نێردرا بۆ مۆبایلەکەت',
            'phone' => $user->phone,
            'provider' => $provider,
        ]);
    }

    public function register(Request $request)
    {
        $normalizedPhone = $this->toLocalPhone($request->phone);
        $request->merge(['phone' => $normalizedPhone]);

        $request->validate([
            'name' => 'required|string|max:255',
            'phone' => 'required|string|unique:users,phone',
            'password' => 'required|string|min:6',
            'role' => 'nullable|string|in:patient,doctor,nurse,lab,pharmacy,driver',
            'provider' => 'nullable|string|in:auto,sms,whatsapp,telegram',
        ]);

        $role = $request->role ?? 'patient';
        $status = ($role === 'patient') ? 'approved' : 'pending';
        $provider = $request->input('provider', $request->input('channel', config('services.otpiq.provider', 'auto')));

        $otpError = null;
        try {
            $user = \Illuminate\Support\Facades\DB::transaction(function () use ($request, $role, $status, $provider, &$otpError) {
                $createdUser = User::create([
                    'name' => $request->name,
                    'phone' => $request->phone,
                    'password' => Hash::make($request->password),
                    'role' => $role,
                    'status' => $status,
                ]);

                if (!$this->sendOtp($createdUser, $provider, $otpError)) {
                    throw new \Exception($otpError ?: 'نەکرا کۆدەکە بنێردرێت، تکایە دووبارە هەوڵبدەرەوە');
                }

                return $createdUser;
            });
        } catch (\Throwable $e) {
            return response()->json([
                'message' => $otpError ?: $e->getMessage()
            ], 502);
        }

        return response()->json([
            'message' => 'هەژمارەکەت دروستکرا، تکایە کۆدەکە بنووسە',
            'phone' => $user->phone,
            'provider' => $provider,
        ], 201);
    }

    public function verifyOtp(Request $request)
    {
        $request->validate([
            'phone' => 'required|string',
            'otp_code' => 'required|string'
        ]);

        $normalizedPhone = $this->toLocalPhone($request->phone);
        $rateKey = 'otp-verify:' . $normalizedPhone . '|' . $request->ip();
        if (RateLimiter::tooManyAttempts($rateKey, 5)) {
            return response()->json([
                'message' => 'هەوڵی هەڵەت زۆرە، تکایە دوای چەند خولەکێک دووبارە هەوڵبدەرەوە.'
            ], 429);
        }

        $user = User::where('phone', $normalizedPhone)
            ->orWhere('phone', $request->phone)
            ->first();

        if (!$user || !$user->otp_code || !hash_equals((string) $user->otp_code, (string) $request->otp_code) || ($user->otp_expires_at && now()->gt($user->otp_expires_at))) {
            RateLimiter::hit($rateKey, 600);
            return response()->json([
                'message' => 'کۆدەکە هەڵەیە یان بەسەرچووە'
            ], 400);
        }

        RateLimiter::clear($rateKey);

        if ($user->status === 'pending') {
            return response()->json([
                'message' => 'هەژمارەکەت لەژێر پێداچوونەوەی ئەدمیندایە. تکایە چاوەڕێ بکە.'
            ], 403);
        }

        if (in_array($user->status, ['blocked', 'rejected'], true)) {
            return response()->json([
                'message' => 'هەژمارەکەت بلۆک کراوە.'
            ], 403);
        }

        // Clear OTP
        $user->otp_code = null;
        $user->otp_expires_at = null;
        $user->save();

        $user->forceFill(['last_login_at' => now()])->save();

        $token = $user->createToken('auth_token')->plainTextToken;

        return response()->json([
            'access_token' => $token,
            'token_type' => 'Bearer',
            'user' => [
                'id' => $user->id,
                'name' => $user->name,
                'phone' => $user->phone,
                'role' => $user->role,
                'status' => $user->status,
                'is_admin' => $user->is_admin, // kept for backward compatibility if needed in UI
            ]
        ]);
    }

    public function resendOtp(Request $request)
    {
        $request->validate([
            'phone' => 'required|string',
            'provider' => 'nullable|string|in:auto,sms,whatsapp,telegram',
        ]);

        $normalizedPhone = $this->toLocalPhone($request->phone);
        $user = User::where('phone', $normalizedPhone)
            ->orWhere('phone', $request->phone)
            ->first();

        if (!$user) {
            return response()->json([
                'message' => 'بەکارهێنەر نەدۆزرایەوە'
            ], 404);
        }

        $provider = $request->input('provider', $request->input('channel', config('services.otpiq.provider', 'auto')));

        if (!$this->sendOtp($user, $provider)) {
            return response()->json([
                'message' => 'نەکرا کۆدەکە بنێردرێت، تکایە دووبارە هەوڵبدەرەوە'
            ], 502);
        }

        return response()->json([
            'message' => 'کۆدەکە دووبارە نێردرا',
            'phone' => $user->phone,
            'provider' => $provider,
        ]);
    }

    public function logout(Request $request)
    {
        $request->user()->currentAccessToken()->delete();

        return response()->json([
            'message' => 'Logged out successfully'
        ]);
    }

    public function user(Request $request)
    {
        $user = $request->user() ?: Auth::user();
        return response()->json([
            'user' => $user
        ]);
    }

    public function updateProfile(Request $request)
    {
        $user = $request->user() ?: Auth::user();
        if (!$user) {
            return response()->json(['message' => 'Unauthorized'], 401);
        }

        if ($request->filled('phone')) {
            $localPhone = \App\Services\OtpService::toLocalPhone((string) $request->input('phone'));
            $request->merge(['phone' => $localPhone]);
        }

        $request->validate([
            'name' => 'nullable|string|max:255',
            'email' => ['nullable', 'email', 'max:255', \Illuminate\Validation\Rule::unique('users', 'email')->ignore($user->id)],
            'phone' => ['nullable', 'string', 'max:30', \Illuminate\Validation\Rule::unique('users', 'phone')->ignore($user->id)],
            'current_password' => 'required_with:password|nullable|string',
            'password' => 'nullable|string|min:6|confirmed',
            'gender' => 'nullable|string|in:male,female,Male,Female',
            'dob' => 'nullable|string',
            'blood_type' => 'nullable|string',
            'locale' => 'nullable|string|max:16',
            'profile_image' => 'nullable|image|max:5120',
        ]);

        if ($request->filled('password')) {
            if (!$request->filled('current_password') || !Hash::check((string) $request->input('current_password'), (string) $user->password)) {
                return response()->json([
                    'message' => match (\App\Support\ApiLocale::current($request)) {
                        'en' => 'Current password is incorrect.',
                        'ar' => 'كلمة المرور الحالية غير صحيحة.',
                        'kmr' => 'پەیڤا نهێنی یا نها شاشە.',
                        default => 'وشەی تێپەڕی ئێستا هەڵەیە.',
                    },
                ], 422);
            }
            $user->password = Hash::make((string) $request->input('password'));
        }

        if ($request->filled('name')) $user->name = $request->name;
        if ($request->filled('phone')) $user->phone = $request->phone;
        if ($request->has('email')) $user->email = $request->email;
        if ($request->filled('locale') && \Illuminate\Support\Facades\Schema::hasColumn('users', 'locale')) {
            $normLoc = \App\Support\ApiLocale::normalize($request->locale);
            if ($normLoc !== null) {
                $user->locale = $normLoc;
            }
        }
        if ($request->filled('gender') && \Illuminate\Support\Facades\Schema::hasColumn('users', 'gender')) {
            $user->gender = $request->gender;
        }
        if ($request->filled('dob') && \Illuminate\Support\Facades\Schema::hasColumn('users', 'dob')) {
            $user->dob = $request->dob;
        }
        if ($request->filled('blood_type')) {
            if (\Illuminate\Support\Facades\Schema::hasColumn('users', 'blood_type')) {
                $user->blood_type = $request->blood_type;
            }
            if ($user->role === 'patient') {
                $emr = \App\Models\PatientEmrRecord::firstOrCreate(['patient_id' => $user->id]);
                $emr->blood_type = $request->blood_type;
                $emr->last_updated_by = $user->id;
                $emr->save();
            }
        }

        if ($request->hasFile('profile_image')) {
            $path = $request->file('profile_image')->store('profiles', 'public');
            $user->profile_image = $path;
        }

        $user->save();

        return response()->json([
            'message' => 'پڕۆفایلەکەت بە سەرکەوتوویی نوێکرایەوە',
            'user' => $user
        ]);
    }

    public function destroy(Request $request)
    {
        $user = $request->user() ?: Auth::user();
        if ($user) {
            $user->delete();
            return response()->json(['message' => 'هەژمارەکەت بە سەرکەوتوویی سڕایەوە']);
        }
        return response()->json(['message' => 'بەکارهێنەر نەدۆزرایەوە'], 404);
    }

    public function forgotPassword(Request $request)
    {
        $request->validate([
            'phone' => 'required|string',
        ]);

        $phone = $request->phone;
        $cleanPhone = preg_replace('/[^0-9]/', '', $phone);
        $user = User::where('phone', $phone)
            ->orWhere('phone', $cleanPhone)
            ->orWhere('phone', ltrim($cleanPhone, '0'))
            ->orWhere('phone', '0' . ltrim($cleanPhone, '0'))
            ->first();

        if (!$user) {
            return response()->json([
                'message' => 'هیچ هەژمارێک بەم ژمارە مۆبایلە نەدۆزرایەوە'
            ], 404);
        }

        if (in_array($user->status, ['blocked', 'rejected'], true)) {
            return response()->json([
                'message' => 'هەژمارەکەت بلۆک کراوە'
            ], 403);
        }

        // Special patient demo account only in non-production
        if ($user->phone === '07501112222' && !app()->environment('production')) {
            $user->otp_code = '1234';
            $user->otp_expires_at = now()->addMinutes(15);
            $user->save();
            return response()->json([
                'message' => 'کۆدەکە نێردرا بۆ مۆبایلەکەت',
                'phone' => $user->phone,
            ]);
        }

        $provider = $request->input('provider', $request->input('channel', 'sms'));
        $otpError = null;
        if (!$this->sendOtp($user, $provider, $otpError)) {
            return response()->json([
                'message' => $otpError ?: 'نەکرا کۆدەکە بنێردرێت، تکایە دووبارە هەوڵبدەرەوە'
            ], 502);
        }

        return response()->json([
            'message' => 'کۆدەکە نێردرا بۆ مۆبایلەکەت',
            'phone' => $user->phone,
            'provider' => $provider,
        ]);
    }

    public function resetPassword(Request $request)
    {
        $request->validate([
            'phone' => 'required|string',
            'otp_code' => 'required|string',
            'password' => 'required|string|min:6',
        ]);

        $phone = $request->phone;
        $normalizedPhone = $this->toLocalPhone($phone);
        $rateKey = 'otp-reset:' . $normalizedPhone . '|' . $request->ip();
        if (RateLimiter::tooManyAttempts($rateKey, 5)) {
            return response()->json([
                'message' => 'هەوڵی هەڵەت زۆرە، تکایە دوای چەند خولەکێک دووبارە هەوڵبدەرەوە.'
            ], 429);
        }

        $cleanPhone = preg_replace('/[^0-9]/', '', $phone);
        $user = User::where('phone', $phone)
            ->orWhere('phone', $cleanPhone)
            ->orWhere('phone', ltrim($cleanPhone, '0'))
            ->orWhere('phone', '0' . ltrim($cleanPhone, '0'))
            ->first();

        if (!$user) {
            RateLimiter::hit($rateKey, 600);
            return response()->json([
                'message' => 'بەکارهێنەر نەدۆزرایەوە'
            ], 404);
        }

        // Test patient demo account only in non-production
        $isTest = ($user->phone === '07501112222')
            && $request->otp_code === '1234'
            && !app()->environment('production');

        if (!$isTest) {
            if (!$user->otp_code || !hash_equals((string) $user->otp_code, (string) $request->otp_code) || ($user->otp_expires_at && now()->gt($user->otp_expires_at))) {
                RateLimiter::hit($rateKey, 600);
                return response()->json([
                    'message' => 'کۆدەکە هەڵەیە یان بەسەرچووە'
                ], 400);
            }
        }

        RateLimiter::clear($rateKey);

        $user->password = Hash::make($request->password);
        $user->otp_code = null;
        $user->otp_expires_at = null;
        $user->save();

        return response()->json([
            'message' => 'وشەی نهێنی بە سەرکەوتوویی نوێکرایەوە'
        ]);
    }
}
