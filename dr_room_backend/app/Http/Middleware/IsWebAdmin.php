<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Symfony\Component\HttpFoundation\Response;

class IsWebAdmin
{
    public function handle(Request $request, Closure $next): Response
    {
        if (!Auth::guard('web')->check()) {
            return redirect()->route('admin.login');
        }

        $user = Auth::guard('web')->user();
        if (!$user || !$user->is_staff || $user->status !== 'approved') {
            Auth::guard('web')->logout();
            return redirect()->route('admin.login')->withErrors([
                'phone' => __('landing.admin_dashboard_title'),
            ]);
        }

        return $next($request);
    }
}
