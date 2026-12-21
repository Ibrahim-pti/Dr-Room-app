<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use App\Services\OtpService;
use App\Support\Permissions;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Hash;

class AdminWebController extends Controller
{
    public function showLogin()
    {
        if (Auth::guard('web')->check()) {
            $user = Auth::guard('web')->user();
            if ($user && $user->is_staff && $user->status === 'approved') {
                return redirect()->route('admin.dashboard');
            }
            Auth::guard('web')->logout();
        }

        return view('admin.login');
    }

    public function login(Request $request)
    {
        $request->validate([
            'phone' => ['required', 'string'],
            'password' => ['required', 'string'],
        ]);

        $user = OtpService::findUserByPhoneOrEmail($request->input('phone'));

        if (!$user || !Hash::check($request->input('password'), $user->password)) {
            return back()->withErrors([
                'phone' => match (app()->getLocale()) {
                    'en' => 'Invalid phone/email or password.',
                    'ar' => 'رقم الهاتف أو البريد الإلكتروني أو كلمة المرور غير صحيحة.',
                    'kmr' => 'ژمارا مۆبایلێ یان پەیڤا نهێنی شاشە.',
                    default => 'ژمارەی مۆبایل یان ئیمەیڵ یان وشەی تێپەڕ هەڵەیە.',
                },
            ])->withInput($request->except('password'));
        }

        if (!$user->is_staff) {
            return back()->withErrors([
                'phone' => match (app()->getLocale()) {
                    'en' => 'This account does not have management dashboard access.',
                    'ar' => 'هذا الحساب لا يملك صلاحية الدخول إلى لوحة الإدارة.',
                    'kmr' => 'ڤی هەژماری دەستهەڵاتا داشبۆردێ ڕێڤەبەران نینە.',
                    default => 'ئەم هەژمارە دەسەڵاتی چوونەناو داشبۆردی بەڕێوەبەرانی نییە.',
                },
            ])->withInput($request->except('password'));
        }

        if ($user->status !== 'approved') {
            return back()->withErrors([
                'phone' => match (app()->getLocale()) {
                    'en' => 'This admin account is not active.',
                    'ar' => 'حساب الإدارة غير مفعل حالياً.',
                    'kmr' => 'ئەڤ هەژمارە نها چالاک نینە.',
                    default => 'ئەم هەژمارە لە ئێستادا چالاک نییە.',
                },
            ])->withInput($request->except('password'));
        }

        Auth::guard('web')->login($user, $request->boolean('remember', true));
        $request->session()->regenerate();

        $user->tokens()->where('name', 'web-admin-panel')->delete();
        $token = $user->createToken('web-admin-panel')->plainTextToken;
        $request->session()->put('admin_api_token', $token);
        $user->forceFill(['last_login_at' => now()])->saveQuietly();

        return redirect()->route('admin.dashboard');
    }

    public function dashboard(Request $request)
    {
        $user = Auth::guard('web')->user();
        $apiToken = (string) $request->session()->get('admin_api_token', '');

        if ($apiToken === '') {
            $user->tokens()->where('name', 'web-admin-panel')->delete();
            $apiToken = $user->createToken('web-admin-panel')->plainTextToken;
            $request->session()->put('admin_api_token', $apiToken);
        }

        $lang = app()->getLocale();
        $roleLabels = Permissions::localizedRoleLabels($lang);

        return view('admin.dashboard', [
            'adminUser' => $user,
            'roleLabel' => $roleLabels[$user->role] ?? ($user->role ?? 'admin'),
            'permissions' => $user->permission_list,
            'apiToken' => $apiToken,
            'locale' => $lang,
        ]);
    }

    public function logout(Request $request)
    {
        $user = Auth::guard('web')->user();
        if ($user) {
            $user->tokens()->where('name', 'web-admin-panel')->delete();
        }
        $request->session()->forget('admin_api_token');
        Auth::guard('web')->logout();
        $request->session()->invalidate();
        $request->session()->regenerateToken();

        return redirect()->route('admin.login');
    }
}
