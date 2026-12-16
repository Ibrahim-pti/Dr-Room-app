<?php

namespace App\Http\Middleware;

use App\Support\ApiLocale;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class SetLocale
{
    /**
     * Handle an incoming request.
     *
     * @param  Closure(Request): (Response)  $next
     */
    public function handle(Request $request, Closure $next): Response
    {
        $target = null;

        foreach ([
            $request->query('lang'),
            $request->query('locale'),
            $request->hasSession() && session()->has('locale') ? session()->get('locale') : null,
            $request->header('Accept-Language'),
        ] as $candidate) {
            $norm = ApiLocale::normalize(is_string($candidate) ? $candidate : null);
            if ($norm !== null) {
                $target = $norm;
                break;
            }
        }

        if ($target !== null) {
            app()->setLocale($target);
            if ($request->hasSession()) {
                session()->put('locale', $target);
            }
        }

        return $next($request);
    }
}
