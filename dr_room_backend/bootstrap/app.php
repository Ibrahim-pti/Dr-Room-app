<?php

require_once __DIR__.'/../app/Support/FileInfoPolyfill.php';

use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Request;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        $middleware->trustProxies(at: '*');

        $middleware->web(append: [
            \App\Http\Middleware\SetLocale::class,
        ]);
        $middleware->api(append: [
            \App\Http\Middleware\SetLocale::class,
        ]);

        $middleware->alias([
            'doctor.profile.complete' => \App\Http\Middleware\EnsureDoctorProfileComplete::class,
            'lab.profile.complete' => \App\Http\Middleware\EnsureLabProfileComplete::class,
            'staff' => \App\Http\Middleware\IsStaff::class,
            'permission' => \App\Http\Middleware\HasPermission::class,
            'driver' => \App\Http\Middleware\IsDriver::class,
            'web.admin' => \App\Http\Middleware\IsWebAdmin::class,
        ]);
        $middleware->redirectGuestsTo(fn (Request $request) => $request->expectsJson() ? null : route('staff.login'));
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        $exceptions->shouldRenderJsonWhen(
            fn (Request $request) => $request->is('api/*'),
        );
    })->create();
