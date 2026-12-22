@php
    $approvedLabs = $labs ?? \App\Models\User::where('role', 'lab')
        ->where('status', 'approved')
        ->with('lab')
        ->orderBy('created_at', 'desc')
        ->get();

    $approvedHealthCenters = $healthCenters ?? \App\Models\User::where('role', 'nurse')
        ->where('status', 'approved')
        ->with('nurse')
        ->orderBy('created_at', 'desc')
        ->get();

    $resolveAssetPath = function ($path) {
        if (!empty($path)) {
            if (str_starts_with($path, 'http://') || str_starts_with($path, 'https://')) {
                return $path;
            }
            if (file_exists(public_path($path))) {
                return asset($path);
            }
            if (file_exists(public_path('storage/' . $path))) {
                return asset('storage/' . $path);
            }
            if (file_exists(public_path('assets/' . $path))) {
                return asset('assets/' . $path);
            }
            if (file_exists(public_path('images/' . $path))) {
                return asset('images/' . $path);
            }
        }
        return asset('images/logo.png');
    };

    $resolveLabIcon = function($user) use ($resolveAssetPath) {
        $lab = $user->lab;
        $path = ($lab && !empty($lab->image_path)) ? $lab->image_path : $user->profile_image;
        return $resolveAssetPath($path);
    };

    $resolveHealthCenterIcon = function($user) use ($resolveAssetPath) {
        $nurse = $user->nurse;
        $path = ($nurse && !empty($nurse->image_path)) ? $nurse->image_path : $user->profile_image;
        return $resolveAssetPath($path);
    };

    $resolveLabName = function($user) {
        $loc = app()->getLocale();
        if ($loc === 'en' && !empty($user->name_en)) return $user->name_en;
        if ($loc === 'ar' && !empty($user->name_ar)) return $user->name_ar;
        if ($loc === 'kmr' && !empty($user->name_kmr)) return $user->name_kmr;
        return $user->name;
    };

    $resolveHealthCenterType = function($user) {
        $type = $user->nurse->service_type ?? 'home_nursing';
        return match ($type) {
            'clinic' => __('landing.center_type_clinic'),
            'hospital' => __('landing.center_type_hospital'),
            default => __('landing.center_type_home_nursing'),
        };
    };

    $showLabsTicker = $approvedLabs->count() >= 5;
    $showHealthCentersTicker = $approvedHealthCenters->isNotEmpty();
@endphp
<!DOCTYPE html>
<html lang="{{ app()->getLocale() }}" dir="{{ in_array(app()->getLocale(), ['ar', 'ckb', 'kmr']) ? 'rtl' : 'ltr' }}" class="scroll-smooth">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>{{ __('landing.app_name') }} - {{ __('landing.subtitle') }}</title>
    
    <link rel="icon" type="image/png" href="{{ asset('favicon.png') }}">
    <link rel="shortcut icon" href="{{ asset('favicon.ico') }}">
    <link rel="apple-touch-icon" href="{{ asset('images/logo.png') }}">

    <!-- SEO & Social Share Preview Meta Tags -->
    <meta name="description" content="{{ __('landing.hero_desc') }}">
    <meta name="keywords" content="دکتۆر رووم, DrRoom, پشکنینی تاقیگە لە ماڵەوە, پەرستاری لە ماڵەوە, پزیشک لە ماڵەوە, هەولێر, سلێمانی, دهۆک">
    <meta property="og:type" content="website">
    <meta property="og:url" content="{{ url()->current() }}">
    <meta property="og:title" content="{{ __('landing.app_name') }} - {{ __('landing.subtitle') }}">
    <meta property="og:description" content="{{ __('landing.hero_desc') }}">
    <meta property="og:image" content="{{ asset('images/logo.png') }}">
    <meta name="twitter:card" content="summary_large_image">
    <meta name="twitter:title" content="{{ __('landing.app_name') }} - {{ __('landing.subtitle') }}">
    <meta name="twitter:description" content="{{ __('landing.hero_desc') }}">
    <meta name="twitter:image" content="{{ asset('images/logo.png') }}">
    
    <!-- Alpine.js for interactivity -->
    <script defer src="https://cdn.jsdelivr.net/npm/alpinejs@3.13.3/dist/cdn.min.js"></script>
    
    <!-- Google Fonts: Noto Kufi Arabic for Kurdish/Arabic, Plus Jakarta Sans for English -->
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Noto+Kufi+Arabic:wght@300;400;500;600;700;800;900&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet">
    
    <!-- Tailwind CSS CDN -->
    <script src="https://cdn.tailwindcss.com"></script>
    <script>
        tailwind.config = {
            theme: {
                extend: {
                    fontFamily: {
                        sans: ['Noto Kufi Arabic', 'Plus Jakarta Sans', 'sans-serif'],
                    },
                    colors: {
                        brand: {
                            50: '#eff6ff',
                            100: '#dbeafe',
                            200: '#bfdbfe',
                            500: '#3b82f6',
                            600: '#1e60eb',
                            700: '#1652f0',
                            800: '#1e40af',
                            900: '#1e3a8a',
                            950: '#0f172a',
                        }
                    },
                    keyframes: {
                        float: {
                            '0%, 100%': { transform: 'translateY(0px)' },
                            '50%': { transform: 'translateY(-6px)' },
                        },
                        pulseGlow: {
                            '0%, 100%': { opacity: '0.4', transform: 'scale(1)' },
                            '50%': { opacity: '0.8', transform: 'scale(1.03)' },
                        }
                    },
                    animation: {
                        float: 'float 4s ease-in-out infinite',
                        'float-slow': 'float 6s ease-in-out infinite',
                        'pulse-glow': 'pulseGlow 5s ease-in-out infinite',
                    }
                }
            }
        }
    </script>
    
    <style>
        /* Strict No-Shadow Rule: Flat, Clean Modern UI */
        *, *::before, *::after {
            box-shadow: none !important;
            -webkit-box-shadow: none !important;
            text-shadow: none !important;
        }

        body {
            font-family: 'Noto Kufi Arabic', 'Plus Jakarta Sans', sans-serif;
            -webkit-font-smoothing: antialiased;
            line-height: 1.8;
        }

        /* Kurdish & Arabic Typography: Prevent letters from colliding and clipping */
        html[dir="rtl"], [dir="rtl"], [dir="rtl"] * {
            letter-spacing: 0 !important;
        }

        /* Prevent Kurdish descenders and dots (ڵ, پ, ێ, ۆ, ژ, چ, ڕ) from getting chopped off */
        h1, h2, h3, h4, h5, h6, p, span, a, button {
            overflow: visible;
        }

        /* Ample line height and padding for Kurdish/Arabic script */
        [dir="rtl"] h1 {
            line-height: 1.65 !important;
        }
        [dir="rtl"] h2 {
            line-height: 1.6 !important;
        }
        [dir="rtl"] h3, [dir="rtl"] h4 {
            line-height: 1.55 !important;
        }
        [dir="rtl"] p {
            line-height: 1.9 !important;
        }

        .gradient-text {
            color: #1e60eb !important;
            background: none !important;
            -webkit-text-fill-color: initial !important;
            -webkit-background-clip: initial !important;
            display: inline-block;
            overflow: visible !important;
            padding-bottom: 4px;
        }

        .phone-bezel {
            border: 8px solid #0f172a;
            background-color: #0f172a;
        }

        .hide-scrollbar::-webkit-scrollbar {
            display: none;
        }
        .hide-scrollbar {
            -ms-overflow-style: none;
            scrollbar-width: none;
        }

        @keyframes marquee-scroll {
            0% { transform: translateX(0); }
            100% { transform: translateX(-50%); }
        }
        .marquee-viewport {
            -webkit-mask-image: linear-gradient(to right, transparent 0%, #000 3%, #000 97%, transparent 100%);
            mask-image: linear-gradient(to right, transparent 0%, #000 3%, #000 97%, transparent 100%);
        }
        .marquee-track {
            display: flex;
            width: max-content;
            animation: marquee-scroll 115s linear infinite;
            will-change: transform;
        }
        .marquee-track--slow {
            animation-duration: 130s;
        }
        .marquee-track:hover {
            animation-play-state: paused;
        }
    </style>
</head>
<body x-data="{ showDownloadModal: false, searchQuery: '' }" class="text-slate-800 antialiased bg-white selection:bg-blue-100 selection:text-blue-900 overflow-x-hidden">

    <!-- Header Navigation (Flat, Crisp Border, Zero Overflow Across All Breakpoints) -->
    <nav class="fixed top-0 inset-x-0 bg-white/95 backdrop-blur-md z-50 border-b border-slate-200/80 transition-all duration-200" x-data="{ mobileMenuOpen: false }">
        <div class="max-w-7xl 2xl:max-w-[1440px] mx-auto px-3 sm:px-6 lg:px-8">
            <div class="flex justify-between items-center h-[68px] gap-2 lg:gap-4">

                <!-- Brand Logo -->
                <a href="/" class="flex-shrink-0 flex items-center gap-2.5 group">
                    <img src="{{ asset('images/logo.png') }}" alt="DrRoom" class="w-10 h-10 rounded-xl border border-slate-200 group-hover:scale-105 transition-transform duration-200 object-contain p-1 bg-white">
                    <div class="flex flex-col">
                        <span class="text-lg sm:text-xl font-black text-slate-900 leading-tight">Dr<span class="text-[#1e60eb]">Room</span></span>
                        <span class="text-[10px] text-slate-400 font-semibold mt-0.5 leading-normal hidden 2xl:block">{{ __('landing.subtitle') }}</span>
                    </div>
                </a>

                <!-- Desktop Menu (Center Floating Flat Pill Bar) -->
                <div class="hidden xl:flex items-center gap-1 bg-slate-100/90 p-1 rounded-full border border-slate-200/80">
                    <a href="#" class="text-white bg-[#1e60eb] font-bold px-3.5 py-1.5 rounded-full text-xs transition whitespace-nowrap">{{ __('landing.home') }}</a>
                    <a href="#services" class="text-slate-600 hover:text-blue-600 hover:bg-white font-semibold px-3 py-1.5 rounded-full text-xs transition whitespace-nowrap">{{ __('landing.services') }}</a>
                    <a href="#app-screens" class="text-slate-600 hover:text-blue-600 hover:bg-white font-semibold px-3 py-1.5 rounded-full text-xs transition whitespace-nowrap">{{ __('landing.features') }}</a>
                    <a href="#why-us" class="text-slate-600 hover:text-blue-600 hover:bg-white font-semibold px-3 py-1.5 rounded-full text-xs transition whitespace-nowrap">{{ __('landing.about_tag') }}</a>
                    <a href="#faq" class="text-slate-600 hover:text-blue-600 hover:bg-white font-semibold px-3 py-1.5 rounded-full text-xs transition whitespace-nowrap">{{ __('landing.faq') }}</a>
                </div>

                <!-- Right Actions (1024px+ Desktop, Zero Clipping) -->
                <div class="hidden lg:flex items-center gap-2 flex-shrink-0">
                    <!-- Centers Portal Button -->
                    <a href="/staff" class="inline-flex items-center gap-1.5 text-slate-700 hover:text-blue-600 font-bold text-xs px-3 py-2 rounded-xl bg-slate-50 hover:bg-blue-50 border border-slate-200 hover:border-blue-300 transition whitespace-nowrap group">
                        <span class="w-2 h-2 rounded-full bg-emerald-500"></span>
                        <span>{{ __('landing.staff_short') }}</span>
                        <svg class="w-3.5 h-3.5 text-slate-400 group-hover:text-blue-600 transition-colors" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M10 6H6a2 2 0 00-2 2v10a2 2 0 002 2h10a2 2 0 002-2v-4M14 4h6m0 0v6m0-6L10 14"></path></svg>
                    </a>

                    <!-- Mobile Medical Staff Button -->
                    <a href="/delivery/{{ app()->getLocale() }}" class="inline-flex items-center gap-1.5 text-emerald-700 hover:text-emerald-800 font-bold text-xs px-3 py-2 rounded-xl bg-emerald-50 hover:bg-emerald-100/80 border border-emerald-200 hover:border-emerald-300 transition whitespace-nowrap">
                        <svg class="w-3.5 h-3.5 text-emerald-600" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M13 16V6a1 1 0 00-1-1H4a1 1 0 00-1 1v10a1 1 0 001 1h1m8-1a1 1 0 01-1 1H9m4-1V8a1 1 0 011-1h2.586a1 1 0 01.707.293l3.414 3.414a1 1 0 01.293.707V16a1 1 0 01-1 1h-1m-6-1a1 1 0 001 1h1M5 17a2 2 0 104 0m-4 0a2 2 0 114 0m6 0a2 2 0 104 0m-4 0a2 2 0 114 0"></path></svg>
                        <span>{{ __('landing.delivery_short') }}</span>
                    </a>

                    <!-- Language Switcher -->
                    <div class="relative" x-data="{ langOpen: false }">
                        <button @click="langOpen = !langOpen" @click.away="langOpen = false" class="flex items-center gap-1.5 px-2.5 py-2 rounded-xl bg-slate-50 hover:bg-slate-100 text-slate-700 font-bold text-xs transition border border-slate-200 focus:outline-none">
                            <svg class="w-4 h-4 text-slate-500" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M3 5h12M9 3v2m1.048 9.5A18.022 18.022 0 016.412 9m6.088 9h7M11 21l5-10 5 10M12.751 5C11.783 10.77 8.07 15.61 3 18.129"></path></svg>
                            <span>{{ strtoupper(app()->getLocale() == "ckb" ? "KU" : app()->getLocale()) }}</span>
                            <svg class="w-3.5 h-3.5 text-slate-400" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 9l-7 7-7-7"></path></svg>
                        </button>

                        <div x-show="langOpen" x-transition class="absolute end-0 mt-2 w-44 bg-white rounded-2xl border border-slate-200 py-1.5 z-50" style="display: none;">
                            <a href="/ckb" class="flex items-center justify-between px-4 py-2 text-xs font-bold {{ app()->getLocale() == 'ckb' ? 'text-blue-600 bg-blue-50' : 'text-slate-700 hover:bg-slate-50' }} transition">
                                <span>کوردی (سۆرانی)</span>
                                @if(app()->getLocale() == 'ckb') <span class="w-1.5 h-1.5 rounded-full bg-blue-600"></span> @endif
                            </a>
                            <a href="/kmr" class="flex items-center justify-between px-4 py-2 text-xs font-bold {{ app()->getLocale() == 'kmr' ? 'text-blue-600 bg-blue-50' : 'text-slate-700 hover:bg-slate-50' }} transition">
                                <span>کوردی (بادینی)</span>
                                @if(app()->getLocale() == 'kmr') <span class="w-1.5 h-1.5 rounded-full bg-blue-600"></span> @endif
                            </a>
                            <a href="/en" class="flex items-center justify-between px-4 py-2 text-xs font-bold {{ app()->getLocale() == 'en' ? 'text-blue-600 bg-blue-50' : 'text-slate-700 hover:bg-slate-50' }} transition">
                                <span>English</span>
                                @if(app()->getLocale() == 'en') <span class="w-1.5 h-1.5 rounded-full bg-blue-600"></span> @endif
                            </a>
                            <a href="/ar" class="flex items-center justify-between px-4 py-2 text-xs font-bold {{ app()->getLocale() == 'ar' ? 'text-blue-600 bg-blue-50' : 'text-slate-700 hover:bg-slate-50' }} transition">
                                <span>العربية (Arabic)</span>
                                @if(app()->getLocale() == 'ar') <span class="w-1.5 h-1.5 rounded-full bg-blue-600"></span> @endif
                            </a>
                        </div>
                    </div>

                    <!-- Download App Button -->
                    <a href="#download" @click.prevent="showDownloadModal = true" class="bg-[#1e60eb] hover:bg-blue-700 text-white px-3.5 py-2 rounded-xl font-bold text-xs transition border border-blue-500 flex items-center gap-1.5 whitespace-nowrap active:scale-95">
                        <svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 16v1a3 3 0 003 3h10a3 3 0 003-3v-1m-4-4l-4 4m0 0l-4-4m4 4V4"></path></svg>
                        <span>{{ __('landing.download_app') }}</span>
                    </a>
                </div>

                <!-- Compact / Tablet & Mobile Actions (< 1024px) -->
                <div class="lg:hidden flex items-center gap-1.5 flex-shrink-0">
                    <a href="/staff" class="hidden sm:inline-flex items-center gap-1.5 text-slate-700 font-bold text-xs px-2.5 py-1.5 rounded-xl bg-slate-50 border border-slate-200 whitespace-nowrap">
                        <span class="w-1.5 h-1.5 rounded-full bg-emerald-500"></span>
                        <span>{{ __('landing.staff_short') }}</span>
                    </a>
                    <a href="/delivery/{{ app()->getLocale() }}" class="hidden sm:inline-flex items-center gap-1 text-emerald-700 font-bold text-xs px-2.5 py-1.5 rounded-xl bg-emerald-50 border border-emerald-200 whitespace-nowrap">
                        <span>{{ __('landing.delivery_short') }}</span>
                    </a>
                    <div class="relative" x-data="{ langMobileOpen: false }">
                        <button @click="langMobileOpen = !langMobileOpen" @click.away="langMobileOpen = false" class="flex items-center gap-1 px-2.5 py-1.5 rounded-xl bg-slate-50 text-slate-700 font-bold text-xs border border-slate-200 focus:outline-none">
                            <span>{{ strtoupper(app()->getLocale() == "ckb" ? "KU" : app()->getLocale()) }}</span>
                            <svg class="w-3 h-3 text-slate-400" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 9l-7 7-7-7"></path></svg>
                        </button>
                        <div x-show="langMobileOpen" x-transition class="absolute end-0 mt-2 w-40 bg-white rounded-2xl border border-slate-200 py-1.5 z-50" style="display: none;">
                            <a href="/ckb" class="block px-3.5 py-2 text-xs font-bold {{ app()->getLocale() == 'ckb' ? 'text-blue-600 bg-blue-50' : 'text-slate-700' }}">کوردی (سۆرانی)</a>
                            <a href="/kmr" class="block px-3.5 py-2 text-xs font-bold {{ app()->getLocale() == 'kmr' ? 'text-blue-600 bg-blue-50' : 'text-slate-700' }}">کوردی (بادینی)</a>
                            <a href="/en" class="block px-3.5 py-2 text-xs font-bold {{ app()->getLocale() == 'en' ? 'text-blue-600 bg-blue-50' : 'text-slate-700' }}">English</a>
                            <a href="/ar" class="block px-3.5 py-2 text-xs font-bold {{ app()->getLocale() == 'ar' ? 'text-blue-600 bg-blue-50' : 'text-slate-700' }}">العربية</a>
                        </div>
                    </div>
                    <button @click="mobileMenuOpen = !mobileMenuOpen" class="w-9 h-9 rounded-xl bg-slate-50 border border-slate-200 flex items-center justify-center text-slate-700 hover:text-slate-900 focus:outline-none">
                        <svg class="w-5 h-5" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                            <path x-show="!mobileMenuOpen" stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 6h16M4 12h16M4 18h16" />
                            <path x-show="mobileMenuOpen" stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
                        </svg>
                    </button>
                </div>
            </div>
        </div>

        <!-- Mobile & Tablet Menu Drawer -->
        <div x-show="mobileMenuOpen" x-transition class="lg:hidden bg-white border-t border-slate-200" style="display: none;">
            <div class="px-4 pt-3 pb-6 space-y-2">
                <a href="#" @click="mobileMenuOpen = false" class="block px-4 py-2.5 text-blue-600 font-bold bg-blue-50 rounded-xl text-sm">{{ __('landing.home') }}</a>
                <a href="#services" @click="mobileMenuOpen = false" class="block px-4 py-2.5 text-slate-700 hover:bg-slate-50 font-bold rounded-xl text-sm">{{ __('landing.services') }}</a>
                <a href="#app-screens" @click="mobileMenuOpen = false" class="block px-4 py-2.5 text-slate-700 hover:bg-slate-50 font-bold rounded-xl text-sm">{{ __('landing.features') }}</a>
                <a href="#why-us" @click="mobileMenuOpen = false" class="block px-4 py-2.5 text-slate-700 hover:bg-slate-50 font-bold rounded-xl text-sm">{{ __('landing.about_tag') }}</a>
                <a href="#faq" @click="mobileMenuOpen = false" class="block px-4 py-2.5 text-slate-700 hover:bg-slate-50 font-bold rounded-xl text-sm">{{ __('landing.faq') }}</a>
                <a href="/staff" class="block px-4 py-2.5 text-blue-700 font-extrabold bg-blue-50 rounded-xl text-sm border border-blue-200 flex items-center justify-between">
                    <span>{{ __('landing.staff_portal') }}</span>
                    <span class="text-xs bg-blue-600 text-white px-2 py-0.5 rounded-md">{{ __('landing.login') }}</span>
                </a>
                <a href="/delivery/{{ app()->getLocale() }}" class="block px-4 py-2.5 text-emerald-700 font-extrabold bg-emerald-50 rounded-xl text-sm border border-emerald-200 flex items-center justify-between">
                    <span>{{ __('landing.delivery_short') }}</span>
                    <span class="text-xs bg-emerald-600 text-white px-2 py-0.5 rounded-md">{{ __('delivery.nav_join') }}</span>
                </a>
                
                <!-- Mobile Language Selector -->
                <div class="border-t border-slate-100 mt-4 pt-3">
                    <p class="px-2 text-[11px] font-bold text-slate-400 uppercase tracking-wider mb-2">{{ __('landing.language') }}</p>
                    <div class="grid grid-cols-4 gap-2">
                        <a href="/ckb" class="text-center py-2 rounded-xl text-xs font-bold {{ app()->getLocale() == 'ckb' ? 'bg-blue-600 text-white' : 'bg-slate-100 text-slate-700 border border-slate-200' }}">سۆرانی</a>
                        <a href="/kmr" class="text-center py-2 rounded-xl text-xs font-bold {{ app()->getLocale() == 'kmr' ? 'bg-blue-600 text-white' : 'bg-slate-100 text-slate-700 border border-slate-200' }}">بادینی</a>
                        <a href="/en" class="text-center py-2 rounded-xl text-xs font-bold {{ app()->getLocale() == 'en' ? 'bg-blue-600 text-white' : 'bg-slate-100 text-slate-700 border border-slate-200' }}">EN</a>
                        <a href="/ar" class="text-center py-2 rounded-xl text-xs font-bold {{ app()->getLocale() == 'ar' ? 'bg-blue-600 text-white' : 'bg-slate-100 text-slate-700 border border-slate-200' }}">العربية</a>
                    </div>
                </div>
            </div>
        </div>
    </nav>

    @if($showLabsTicker || $showHealthCentersTicker)
    <div class="mt-[68px] bg-gradient-to-b from-slate-50/90 via-white to-slate-50/50 border-b border-slate-200/80 relative z-20 overflow-hidden">
        @if($showLabsTicker)
        <!-- Top Registered Labs Live Ticker -->
        <section class="py-2.5 sm:py-3">
            <div class="max-w-7xl 2xl:max-w-[1440px] mx-auto px-3 sm:px-6 lg:px-8 flex flex-col lg:flex-row lg:items-center gap-2 lg:gap-4">
                <div class="flex items-center gap-2 flex-shrink-0">
                    <span class="w-6 h-6 rounded-lg bg-emerald-50 border border-emerald-200/90 flex items-center justify-center text-emerald-600 flex-shrink-0">
                        <svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19.428 15.428a2 2 0 00-1.022-.547l-2.387-.477a6 6 0 00-3.86.517l-.318.158a6 6 0 01-3.86.517L6.05 15.21a2 2 0 00-1.806.547M8 4h8l-1 1v5.172a2 2 0 00.586 1.414l5 5c1.26 1.26.367 3.414-1.415 3.414H4.828c-1.782 0-2.674-2.154-1.414-3.414l5-5A2 2 0 009 10.172V5L8 4z"></path></svg>
                    </span>
                    <h3 class="text-xs font-black text-slate-800 whitespace-nowrap">
                        {{ __('landing.registered_labs') }}
                    </h3>
                    <span class="inline-flex items-center gap-1 text-[10.5px] font-extrabold text-emerald-700 bg-emerald-50 px-2 py-0.5 rounded-full border border-emerald-200/80 whitespace-nowrap">
                        <span class="w-1.5 h-1.5 rounded-full bg-emerald-500"></span>
                        {{ $approvedLabs->count() }} {{ __('landing.labs_count') }}
                    </span>
                </div>

                <div class="flex-1 min-w-0 overflow-hidden select-none marquee-viewport" dir="ltr">
                    <div class="marquee-track py-0.5">
                        @for($loopIndex = 0; $loopIndex < 4; $loopIndex++)
                            <div class="flex items-center gap-2.5 pr-2.5 flex-shrink-0">
                                @foreach($approvedLabs as $labUser)
                                    <div dir="{{ in_array(app()->getLocale(), ['ar', 'ckb', 'kmr']) ? 'rtl' : 'ltr' }}" class="inline-flex items-center gap-2 px-3 py-1.5 bg-white rounded-full border border-slate-200/90 hover:border-emerald-400 transition-colors whitespace-nowrap flex-shrink-0">
                                        <img src="{{ $resolveLabIcon($labUser) }}"
                                             alt="{{ $resolveLabName($labUser) }}"
                                             class="w-7 h-7 rounded-full object-cover border border-slate-200/80 bg-slate-50 flex-shrink-0"
                                             onerror="this.onerror=null; this.src='{{ asset('images/logo.png') }}';">
                                        <span class="text-xs font-extrabold text-slate-900">
                                            {{ $resolveLabName($labUser) }}
                                        </span>
                                        <span class="text-[10px] bg-emerald-50 text-emerald-700 font-bold px-2 py-0.5 rounded-full border border-emerald-200/70">
                                            {{ __('landing.verified_badge') }}
                                        </span>
                                    </div>
                                @endforeach
                            </div>
                        @endfor
                    </div>
                </div>
            </div>
        </section>
        @endif

        @if($showHealthCentersTicker)
        <!-- Registered Health Centers Live Ticker (Nurses, Clinics & Hospitals) -->
        <section class="py-2.5 sm:py-3 {{ $showLabsTicker ? 'border-t border-slate-200/65 bg-blue-50/25' : '' }}">
            <div class="max-w-7xl 2xl:max-w-[1440px] mx-auto px-3 sm:px-6 lg:px-8 flex flex-col lg:flex-row lg:items-center gap-2 lg:gap-4">
                <div class="flex items-center gap-2 flex-shrink-0">
                    <span class="w-6 h-6 rounded-lg bg-blue-50 border border-blue-200/90 flex items-center justify-center text-[#1e60eb] flex-shrink-0">
                        <svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 21V5a2 2 0 00-2-2H7a2 2 0 00-2 2v16m14 0h2m-2 0h-5m-9 0H3m2 0h5M9 7h1m-1 4h1m4-4h1m-1 4h1m-5 10v-5a1 1 0 011-1h2a1 1 0 011 1v5m-4 0h4"></path></svg>
                    </span>
                    <h3 class="text-xs font-black text-slate-800 whitespace-nowrap">
                        {{ __('landing.registered_health_centers') }}
                    </h3>
                    <span class="inline-flex items-center gap-1 text-[10.5px] font-extrabold text-blue-700 bg-blue-50 px-2 py-0.5 rounded-full border border-blue-200/80 whitespace-nowrap">
                        <span class="w-1.5 h-1.5 rounded-full bg-blue-600"></span>
                        {{ $approvedHealthCenters->count() }} {{ __('landing.centers_count') }}
                    </span>
                </div>

                <div class="flex-1 min-w-0 overflow-hidden select-none marquee-viewport" dir="ltr">
                    <div class="marquee-track marquee-track--slow py-0.5">
                        @for($loopIndex = 0; $loopIndex < 4; $loopIndex++)
                            <div class="flex items-center gap-2.5 pr-2.5 flex-shrink-0">
                                @foreach($approvedHealthCenters as $hcUser)
                                    <div dir="{{ in_array(app()->getLocale(), ['ar', 'ckb', 'kmr']) ? 'rtl' : 'ltr' }}" class="inline-flex items-center gap-2 px-3 py-1.5 bg-white rounded-full border border-slate-200/90 hover:border-blue-400 transition-colors whitespace-nowrap flex-shrink-0">
                                        <img src="{{ $resolveHealthCenterIcon($hcUser) }}"
                                             alt="{{ $resolveLabName($hcUser) }}"
                                             class="w-7 h-7 rounded-full object-cover border border-slate-200/80 bg-slate-50 flex-shrink-0"
                                             onerror="this.onerror=null; this.src='{{ asset('images/logo.png') }}';">
                                        <span class="text-xs font-extrabold text-slate-900">
                                            {{ $resolveLabName($hcUser) }}
                                        </span>
                                        <span class="text-[10px] bg-sky-50 text-sky-700 font-bold px-2 py-0.5 rounded-full border border-sky-200/70">
                                            {{ $resolveHealthCenterType($hcUser) }}
                                        </span>
                                        <span class="text-[10px] bg-blue-50 text-blue-600 font-bold px-2 py-0.5 rounded-full border border-blue-200/70">
                                            {{ __('landing.verified_badge') }}
                                        </span>
                                    </div>
                                @endforeach
                            </div>
                        @endfor
                    </div>
                </div>
            </div>
        </section>
        @endif
    </div>
    @endif

    <!-- Hero Section (Matches App's Crisp Aesthetic, Live Mobile Mockup, Zero Shadows) -->
    <section class="{{ ($showLabsTicker || $showHealthCentersTicker) ? 'pt-8 md:pt-12' : 'pt-24 md:pt-28' }} pb-14 md:pb-20 bg-white relative overflow-hidden border-b border-slate-100">
        <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 relative z-10">
            <div class="flex flex-col lg:flex-row items-center justify-between gap-12 lg:gap-16 xl:gap-20">
                
                <!-- Hero Left / Content -->
                <div class="w-full lg:w-1/2 flex flex-col items-center lg:items-start text-center lg:text-start">
                    
                    <!-- Headline with Kurdish Typography -->
                    <h1 class="text-3xl sm:text-4xl md:text-5xl lg:text-[44px] xl:text-[48px] font-black text-slate-900 flex flex-col gap-1 sm:gap-1.5 lg:gap-2 mb-8 lg:mb-10 leading-[1.5] lg:leading-[1.55]">
                        <span class="block">{{ __('landing.hero_title_1') }}</span>
                        <span class="block">
                            <span class="text-[#1e60eb] inline-block overflow-visible">{{ __('landing.hero_title_2') }}</span>
                        </span>
                        <span class="block text-slate-950">{{ __('landing.hero_title_3') }}</span>
                    </h1>
                    
                    <!-- Description -->
                    <p class="text-base sm:text-lg lg:text-xl text-slate-600 mb-8 lg:mb-10 max-w-xl leading-[1.9] lg:leading-[2.0] font-medium">
                        {{ __('landing.hero_desc') }}
                    </p>

                    <!-- App Store Action Buttons -->
                    <div class="flex flex-col sm:flex-row gap-4 w-full justify-center lg:justify-start max-w-md">
                        <!-- Google Play Button -->
                        <a href="#download" @click.prevent="showDownloadModal = true" class="flex-1 bg-slate-950 hover:bg-black text-white px-5 py-3.5 rounded-2xl font-medium transition flex items-center justify-center gap-3 group border border-slate-800">
                            <svg class="w-6 h-6 text-emerald-400 flex-shrink-0 group-hover:scale-110 transition-transform" fill="currentColor" viewBox="0 0 24 24"><path d="M3.609 1.814L13.792 12 3.61 22.186a2.023 2.023 0 01-.61-1.45V3.264c0-.56.22-1.07.609-1.45zm11.602 11.602L18.49 10.13a2.012 2.012 0 000-3.26l-3.279-3.286-4.526 4.526 4.526 4.526zm-9.336 9.336l9.336-9.336-3.818-3.818-9.845 9.845c.87.87 2.37.87 4.327 3.309zm9.336-18.672L5.875 3.416C3.918 5.855 2.418 5.855 1.548 6.725l9.845 9.845 3.818-3.818z"/></svg>
                            <div class="text-start flex flex-col gap-0.5">
                                <div class="text-[10px] text-slate-400 font-normal leading-normal">{{ __('landing.download_android') }}</div>
                                <div class="text-sm font-extrabold leading-normal">{{ __('landing.android') }}</div>
                            </div>
                        </a>
                        
                        <!-- iOS App Store Button -->
                        <a href="#download" @click.prevent="showDownloadModal = true" class="flex-1 bg-[#1e60eb] hover:bg-blue-700 text-white px-5 py-3.5 rounded-2xl font-medium transition border border-blue-500 flex items-center justify-center gap-3 group">
                            <svg class="w-6 h-6 flex-shrink-0 group-hover:scale-110 transition-transform" fill="currentColor" viewBox="0 0 24 24"><path d="M18.71 19.5c-.83 1.24-1.71 2.45-3.05 2.47-1.34.03-1.77-.79-3.29-.79-1.53 0-2 .77-3.27.82-1.31.05-2.3-1.32-3.14-2.53C4.25 17 2.94 12.45 4.7 9.39c.87-1.52 2.43-2.48 4.12-2.51 1.28-.02 2.5.87 3.29.87.78 0 2.26-1.07 3.81-.91.65.03 2.47.26 3.64 1.98-.09.06-2.17 1.28-2.15 3.81.03 3.02 2.65 4.03 2.68 4.04-.03.07-.42 1.44-1.38 2.83M15.97 6.37c.62-.75 1.04-1.8 1.01-2.85-.9.04-2.03.62-2.68 1.38-.58.67-.99 1.74-.96 2.81 1.01.08 2.01-.59 2.63-1.34z"/></svg>
                            <div class="text-start flex flex-col gap-0.5">
                                <div class="text-[10px] text-blue-200 font-normal leading-normal">{{ __('landing.download_ios') }}</div>
                                <div class="text-sm font-extrabold leading-normal">{{ __('landing.ios') }}</div>
                            </div>
                        </a>
                    </div>
                </div>

                <!-- Hero Right / Live iPhone 15 Pro Max Mockup Showcase -->
                <div class="w-full lg:w-1/2 relative flex justify-center lg:justify-end min-h-[580px] sm:min-h-[640px] select-none">
                    
                    <!-- Feature Pill 1: Special Offer (Virtual Consultation) -->
                    <div class="absolute -top-2 start-0 sm:start-6 z-30 bg-white rounded-2xl p-3 border border-slate-200 flex items-center gap-3 animate-float">
                        <div class="w-10 h-10 rounded-xl bg-blue-50 text-[#1e60eb] flex items-center justify-center text-lg font-bold border border-blue-100">
                            🩺
                        </div>
                        <div class="flex flex-col gap-1">
                            <div class="text-[11px] font-black text-slate-900 leading-normal">{{ __('landing.free_consultation') }}</div>
                            <div class="text-[10px] text-[#1e60eb] font-bold leading-normal">{{ __('landing.free_consultation_sub') }}</div>
                        </div>
                    </div>

                    <!-- Feature Pill 2: AI Medicine Scanner -->
                    <div class="absolute bottom-10 end-0 sm:end-4 z-30 bg-white rounded-2xl p-3 border border-purple-200 flex items-center gap-3 animate-float-slow">
                        <div class="w-10 h-10 rounded-xl bg-purple-50 text-purple-600 flex items-center justify-center text-lg font-bold border border-purple-100">
                            🤖
                        </div>
                        <div class="flex flex-col gap-1">
                            <div class="text-[11px] font-black text-slate-900 leading-normal">{{ __('landing.ai_scanner_pill') }}</div>
                            <div class="text-[10px] text-purple-600 font-bold leading-normal">{{ __('landing.ai_scanner_pill_acc') }}</div>
                        </div>
                    </div>

                    <!-- Front iPhone Frame with Authenticated App Home Screenshot -->
                    <div class="w-[280px] sm:w-[310px] h-[580px] sm:h-[630px] rounded-[3.4rem] phone-bezel z-20 overflow-hidden relative border-[10px] border-slate-900 bg-slate-900">
                        <!-- Dynamic Island -->
                        <div class="absolute top-2.5 left-1/2 -translate-x-1/2 w-24 h-5 bg-black rounded-full z-30 flex items-center justify-end px-2.5">
                            <div class="w-2.5 h-2.5 rounded-full bg-slate-900 border border-slate-800"></div>
                        </div>
                        <!-- Live App Screenshot -->
                        <img src="{{ asset('images/app_home.png') }}" alt="DrRoom App Live Interface" class="w-full h-full object-cover rounded-[2.6rem]">
                    </div>
                </div>
            </div>
        </div>
    </section>

    <!-- Core Services Section (Replicating Mobile App Categories, Zero Shadows) -->
    <section id="services" class="py-20 lg:py-28 bg-white border-b border-slate-100">
        <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
            
            <div class="mb-12 lg:mb-16">
                <span class="text-[#1e60eb] font-extrabold text-xs uppercase tracking-wider bg-blue-50 px-3.5 py-1.5 rounded-full border border-blue-200">{{ __('landing.our_services') }}</span>
                <h2 class="text-2xl sm:text-3xl md:text-4xl font-black text-slate-900 mt-4 leading-[1.5] pb-1">{{ __('landing.our_services') }}</h2>
            </div>

            <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6 lg:gap-8">
                
                <!-- Service 1: Lab Tests -->
                <div class="bg-white hover:bg-slate-50/70 rounded-3xl p-7 border border-slate-200 hover:border-blue-400 transition-all flex flex-col justify-between group">
                    <div>
                        <div class="w-14 h-14 rounded-2xl bg-sky-50 text-sky-600 border border-sky-100 flex items-center justify-center text-3xl mb-5 group-hover:scale-105 transition-transform">
                            🧪
                        </div>
                        <h3 class="text-lg font-black text-slate-900 mb-3 leading-normal overflow-visible pb-0.5">{{ __('landing.lab_tests') }}</h3>
                        <p class="text-slate-600 text-sm leading-[1.8] mb-6">{{ __('landing.lab_desc') }}</p>
                    </div>
                    <div class="pt-4 border-t border-slate-100 flex items-center">
                        <span class="bg-sky-50 text-sky-700 border border-sky-200 text-xs font-extrabold px-3 py-1 rounded-xl">{{ __('landing.available_home') }}</span>
                    </div>
                </div>
                
                <!-- Service 2: Home Nursing -->
                <div class="bg-white hover:bg-slate-50/70 rounded-3xl p-7 border border-slate-200 hover:border-blue-400 transition-all flex flex-col justify-between group">
                    <div>
                        <div class="w-14 h-14 rounded-2xl bg-teal-50 text-teal-600 border border-teal-100 flex items-center justify-center text-3xl mb-5 group-hover:scale-105 transition-transform">
                            👩‍⚕️
                        </div>
                        <h3 class="text-lg font-black text-slate-900 mb-3 leading-normal overflow-visible pb-0.5">{{ __('landing.nursing') }}</h3>
                        <p class="text-slate-600 text-sm leading-[1.8] mb-6">{{ __('landing.nursing_desc') }}</p>
                    </div>
                    <div class="pt-4 border-t border-slate-100 flex items-center">
                        <span class="bg-teal-50 text-teal-700 border border-teal-200 text-xs font-extrabold px-3 py-1 rounded-xl">{{ __('landing.fast_booking') }}</span>
                    </div>
                </div>
                
                <!-- Service 3: Doctor Consultation -->
                <div class="bg-white hover:bg-slate-50/70 rounded-3xl p-7 border border-slate-200 hover:border-blue-400 transition-all flex flex-col justify-between group">
                    <div>
                        <div class="w-14 h-14 rounded-2xl bg-blue-50 text-[#1e60eb] border border-blue-100 flex items-center justify-center text-3xl mb-5 group-hover:scale-105 transition-transform">
                            👨‍⚕️
                        </div>
                        <h3 class="text-lg font-black text-slate-900 mb-3 leading-normal overflow-visible pb-0.5">{{ __('landing.doctor') }}</h3>
                        <p class="text-slate-600 text-sm leading-[1.8] mb-6">{{ __('landing.doctor_desc') }}</p>
                    </div>
                    <div class="pt-4 border-t border-slate-100 flex items-center">
                        <span class="bg-blue-50 text-blue-700 border border-blue-200 text-xs font-extrabold px-3 py-1 rounded-xl">{{ __('landing.fast_booking') }}</span>
                    </div>
                </div>
                
                <!-- Service 4: Pharmacy -->
                <div class="bg-white hover:bg-slate-50/70 rounded-3xl p-7 border border-slate-200 hover:border-blue-400 transition-all flex flex-col justify-between group">
                    <div>
                        <div class="w-14 h-14 rounded-2xl bg-rose-50 text-rose-600 border border-rose-100 flex items-center justify-center text-3xl mb-5 group-hover:scale-105 transition-transform">
                            💊
                        </div>
                        <h3 class="text-lg font-black text-slate-900 mb-3 leading-normal overflow-visible pb-0.5">{{ __('landing.pharmacy') }}</h3>
                        <p class="text-slate-600 text-sm leading-[1.8] mb-6">{{ __('landing.pharmacy_desc') }}</p>
                    </div>
                    <div class="pt-4 border-t border-slate-100 flex items-center">
                        <span class="bg-rose-50 text-rose-700 border border-rose-200 text-xs font-extrabold px-3 py-1 rounded-xl">{{ __('landing.instant_delivery') }}</span>
                    </div>
                </div>
                
                <!-- Service 5: Sonar & X-Ray -->
                <div class="bg-white hover:bg-slate-50/70 rounded-3xl p-7 border border-slate-200 hover:border-blue-400 transition-all flex flex-col justify-between group">
                    <div>
                        <div class="w-14 h-14 rounded-2xl bg-cyan-50 text-cyan-600 border border-cyan-100 flex items-center justify-center text-3xl mb-5 group-hover:scale-105 transition-transform">
                            🩻
                        </div>
                        <h3 class="text-lg font-black text-slate-900 mb-3 leading-normal overflow-visible pb-0.5">{{ __('landing.xray') }}</h3>
                        <p class="text-slate-600 text-sm leading-[1.8] mb-6">{{ __('landing.xray_desc') }}</p>
                    </div>
                    <div class="pt-4 border-t border-slate-100 flex items-center">
                        <span class="bg-cyan-50 text-cyan-700 border border-cyan-200 text-xs font-extrabold px-3 py-1 rounded-xl">{{ __('landing.available_home') }}</span>
                    </div>
                </div>
                
                <!-- Service 6: Health News & Information -->
                <div class="bg-white hover:bg-slate-50/70 rounded-3xl p-7 border border-slate-200 hover:border-blue-400 transition-all flex flex-col justify-between group">
                    <div>
                        <div class="w-14 h-14 rounded-2xl bg-indigo-50 text-indigo-600 border border-indigo-100 flex items-center justify-center text-3xl mb-5 group-hover:scale-105 transition-transform">
                            📰
                        </div>
                        <h3 class="text-lg font-black text-slate-900 mb-3 leading-normal overflow-visible pb-0.5">{{ __('landing.health_news') }}</h3>
                        <p class="text-slate-600 text-sm leading-[1.8] mb-6">{{ __('landing.health_news_desc') }}</p>
                    </div>
                    <div class="pt-4 border-t border-slate-100 flex items-center">
                        <span class="bg-indigo-50 text-indigo-700 border border-indigo-200 text-xs font-extrabold px-3 py-1 rounded-xl">{{ __('landing.latest_articles') }}</span>
                    </div>
                </div>
            </div>
        </div>
    </section>

    <!-- In-App Interactive Screens Showcase (Tabs matching the Mobile App UI) -->
    <section id="app-screens" class="py-20 lg:py-28 bg-white border-b border-slate-100" x-data="{ activeTab: 'labs' }">
        <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
            
            <div class="text-center max-w-3xl mx-auto mb-12 lg:mb-16">
                <span class="text-[#1e60eb] font-extrabold text-xs uppercase tracking-wider bg-blue-50 px-4 py-1.5 rounded-full border border-blue-200">
                    {{ __('landing.app_showcase_tag') }}
                </span>
                <h2 class="text-2xl sm:text-3xl md:text-4xl font-black text-slate-900 mt-4 mb-4 leading-[1.5] pb-1">
                    <span>{{ __('landing.app_showcase_title') }}</span>
                    <span class="text-[#1e60eb] inline-block overflow-visible pb-0.5">{{ __('landing.app_showcase_title_2') }}</span>
                </h2>
                <p class="text-slate-600 text-sm sm:text-base font-medium leading-[1.85] lg:leading-[2.0]">
                    {{ __('landing.app_showcase_desc') }}
                </p>
            </div>

            <!-- Tab Switcher Navigation (Clean, Flat, Border-based) -->
            <div class="flex flex-wrap justify-center gap-2.5 sm:gap-4 mb-12 lg:mb-16">
                <!-- Tab 1: Labs -->
                <button @click="activeTab = 'labs'" :class="activeTab === 'labs' ? 'bg-[#1e60eb] text-white border-blue-600' : 'bg-slate-50 text-slate-700 hover:bg-slate-100 border-slate-200'" class="px-5 sm:px-6 py-3 sm:py-3.5 rounded-2xl font-black text-xs sm:text-sm transition-colors border flex items-center gap-2">
                    <span>🧪</span>
                    <span>{{ __('landing.screen_labs_tab') }}</span>
                </button>

                <!-- Tab 2: Nursing -->
                <button @click="activeTab = 'nursing'" :class="activeTab === 'nursing' ? 'bg-[#1e60eb] text-white border-blue-600' : 'bg-slate-50 text-slate-700 hover:bg-slate-100 border-slate-200'" class="px-5 sm:px-6 py-3 sm:py-3.5 rounded-2xl font-black text-xs sm:text-sm transition-colors border flex items-center gap-2">
                    <span>👩‍⚕️</span>
                    <span>{{ __('landing.screen_nursing_tab') }}</span>
                </button>

                <!-- Tab 3: Health News & Information -->
                <button @click="activeTab = 'firstaid'" :class="activeTab === 'firstaid' ? 'bg-[#1e60eb] text-white border-blue-600' : 'bg-slate-50 text-slate-700 hover:bg-slate-100 border-slate-200'" class="px-5 sm:px-6 py-3 sm:py-3.5 rounded-2xl font-black text-xs sm:text-sm transition-colors border flex items-center gap-2">
                    <span>📰</span>
                    <span>{{ __('landing.screen_firstaid_tab') }}</span>
                </button>

                <!-- Tab 4: AI Scanner -->
                <button @click="activeTab = 'aiscan'" :class="activeTab === 'aiscan' ? 'bg-purple-600 text-white border-purple-600' : 'bg-slate-50 text-slate-700 hover:bg-slate-100 border-slate-200'" class="px-5 sm:px-6 py-3 sm:py-3.5 rounded-2xl font-black text-xs sm:text-sm transition-colors border flex items-center gap-2">
                    <span>🤖</span>
                    <span>{{ __('landing.screen_aiscan_tab') }}</span>
                </button>
            </div>

            <!-- Tab Content Presentation (Card with Flat Border) -->
            <div class="bg-slate-50 rounded-3xl p-6 sm:p-10 lg:p-14 border border-slate-200">
                
                <!-- CONTENT 1: Medical Laboratories Screen -->
                <div x-show="activeTab === 'labs'" x-transition class="flex flex-col lg:flex-row items-center gap-10 lg:gap-16">
                    <div class="w-full lg:w-1/2 flex justify-center">
                        <div class="w-[260px] sm:w-[290px] h-[530px] sm:h-[580px] rounded-[3.2rem] phone-bezel overflow-hidden relative">
                            <div class="absolute top-2 left-1/2 -translate-x-1/2 w-24 h-4 bg-slate-900 rounded-full z-20"></div>
                            <img src="{{ asset('images/app_labs.png') }}" alt="DrRoom Medical Labs" class="w-full h-full object-cover rounded-[2.5rem]" onerror="this.onerror=null; this.src='{{ asset('images/app_home.png') }}';">
                        </div>
                    </div>
                    <div class="w-full lg:w-1/2">
                        <div class="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-xl bg-blue-50 text-[#1e60eb] text-xs font-black mb-4 border border-blue-200">
                            <span>🧪</span> {{ __('landing.screen_labs_tab') }}
                        </div>
                        <h3 class="text-2xl sm:text-3xl font-black text-slate-900 mb-4 leading-[1.6]">
                            {{ __('landing.screen_labs_title') }}
                        </h3>
                        <p class="text-slate-600 text-sm sm:text-base leading-[1.85] mb-6 font-medium">
                            {{ __('landing.screen_labs_desc') }}
                        </p>
                        <div class="space-y-3">
                            <div class="flex items-center gap-3 p-3 rounded-2xl bg-white border border-slate-200">
                                <div class="w-8 h-8 rounded-xl bg-blue-100 text-[#1e60eb] flex items-center justify-center font-bold flex-shrink-0 text-sm">★</div>
                                <span class="text-xs sm:text-sm font-bold text-slate-900">{{ __('landing.screen_labs_f1') }}</span>
                            </div>
                            <div class="flex items-center gap-3 p-3 rounded-2xl bg-white border border-slate-200">
                                <div class="w-8 h-8 rounded-xl bg-amber-100 text-amber-700 flex items-center justify-center font-bold flex-shrink-0 text-sm">🏷️</div>
                                <span class="text-xs sm:text-sm font-bold text-slate-900">{{ __('landing.screen_labs_f2') }}</span>
                            </div>
                            <div class="flex items-center gap-3 p-3 rounded-2xl bg-white border border-slate-200">
                                <div class="w-8 h-8 rounded-xl bg-emerald-100 text-emerald-700 flex items-center justify-center font-bold flex-shrink-0 text-sm">✓</div>
                                <span class="text-xs sm:text-sm font-bold text-slate-900">{{ __('landing.screen_labs_f3') }}</span>
                            </div>
                        </div>
                    </div>
                </div>

                <!-- CONTENT 2: Nursing Screen -->
                <div x-show="activeTab === 'nursing'" x-transition class="flex flex-col lg:flex-row items-center gap-10 lg:gap-14" style="display: none;">
                    <div class="w-full lg:w-1/2 flex justify-center">
                        <div class="w-[260px] sm:w-[290px] h-[530px] sm:h-[580px] rounded-[3.2rem] phone-bezel overflow-hidden relative">
                            <div class="absolute top-2 left-1/2 -translate-x-1/2 w-24 h-4 bg-slate-900 rounded-full z-20"></div>
                            <img src="{{ asset('images/app_home.png') }}" alt="DrRoom Nursing" class="w-full h-full object-cover rounded-[2.5rem]">
                        </div>
                    </div>
                    <div class="w-full lg:w-1/2">
                        <div class="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-xl bg-blue-50 text-[#1e60eb] text-xs font-black mb-4 border border-blue-200">
                            <span>👩‍⚕️</span> {{ __('landing.screen_nursing_tab') }}
                        </div>
                        <h3 class="text-2xl sm:text-3xl font-black text-slate-900 mb-4 leading-[1.6]">
                            {{ __('landing.screen_nursing_title') }}
                        </h3>
                        <p class="text-slate-600 text-sm sm:text-base leading-[1.85] mb-6 font-medium">
                            {{ __('landing.screen_nursing_desc') }}
                        </p>
                        <div class="space-y-3">
                            <div class="flex items-center gap-3 p-3 rounded-2xl bg-white border border-slate-200">
                                <div class="w-8 h-8 rounded-xl bg-blue-100 text-[#1e60eb] flex items-center justify-center font-bold flex-shrink-0 text-sm">✓</div>
                                <span class="text-xs sm:text-sm font-bold text-slate-900">{{ __('landing.screen_nursing_f1') }}</span>
                            </div>
                            <div class="flex items-center gap-3 p-3 rounded-2xl bg-white border border-slate-200">
                                <div class="w-8 h-8 rounded-xl bg-emerald-100 text-emerald-700 flex items-center justify-center font-bold flex-shrink-0 text-sm">🏥</div>
                                <span class="text-xs sm:text-sm font-bold text-slate-900">{{ __('landing.screen_nursing_f2') }}</span>
                            </div>
                            <div class="flex items-center gap-3 p-3 rounded-2xl bg-white border border-slate-200">
                                <div class="w-8 h-8 rounded-xl bg-blue-100 text-[#1e60eb] flex items-center justify-center font-bold flex-shrink-0 text-sm">⚡</div>
                                <span class="text-xs sm:text-sm font-bold text-slate-900">{{ __('landing.screen_nursing_f3') }}</span>
                            </div>
                        </div>
                    </div>
                </div>

                <!-- CONTENT 3: First Aid Screen -->
                <div x-show="activeTab === 'firstaid'" x-transition class="flex flex-col lg:flex-row items-center gap-10 lg:gap-14" style="display: none;">
                    <div class="w-full lg:w-1/2 flex justify-center">
                        <div class="w-[260px] sm:w-[290px] h-[530px] sm:h-[580px] rounded-[3.2rem] phone-bezel overflow-hidden relative">
                            <div class="absolute top-2 left-1/2 -translate-x-1/2 w-24 h-4 bg-slate-900 rounded-full z-20"></div>
                            <img src="{{ asset('images/app_first_aid.png') }}" alt="DrRoom First Aid" class="w-full h-full object-cover rounded-[2.5rem]">
                        </div>
                    </div>
                    <div class="w-full lg:w-1/2">
                        <div class="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-xl bg-blue-50 text-[#1e60eb] text-xs font-black mb-4 border border-blue-200">
                            <span>📰</span> {{ __('landing.screen_firstaid_tab') }}
                        </div>
                        <h3 class="text-2xl sm:text-3xl font-black text-slate-900 mb-4 leading-[1.6]">
                            {{ __('landing.screen_firstaid_title') }}
                        </h3>
                        <p class="text-slate-600 text-sm sm:text-base leading-[1.85] mb-6 font-medium">
                            {{ __('landing.screen_firstaid_desc') }}
                        </p>
                        <div class="space-y-3">
                            <div class="flex items-center gap-3 p-3 rounded-2xl bg-white border border-slate-200">
                                <div class="w-8 h-8 rounded-xl bg-blue-100 text-[#1e60eb] flex items-center justify-center font-bold flex-shrink-0 text-sm">✓</div>
                                <span class="text-xs sm:text-sm font-bold text-slate-900">{{ __('landing.screen_firstaid_f1') }}</span>
                            </div>
                            <div class="flex items-center gap-3 p-3 rounded-2xl bg-white border border-slate-200">
                                <div class="w-8 h-8 rounded-xl bg-emerald-100 text-emerald-700 flex items-center justify-center font-bold flex-shrink-0 text-sm">★</div>
                                <span class="text-xs sm:text-sm font-bold text-slate-900">{{ __('landing.screen_firstaid_f2') }}</span>
                            </div>
                            <div class="flex items-center gap-3 p-3 rounded-2xl bg-white border border-slate-200">
                                <div class="w-8 h-8 rounded-xl bg-amber-100 text-amber-700 flex items-center justify-center font-bold flex-shrink-0 text-sm">💡</div>
                                <span class="text-xs sm:text-sm font-bold text-slate-900">{{ __('landing.screen_firstaid_f3') }}</span>
                            </div>
                        </div>
                    </div>
                </div>

                <!-- CONTENT 4: AI Medicine Scanner Screen -->
                <div x-show="activeTab === 'aiscan'" x-transition class="flex flex-col lg:flex-row items-center gap-10 lg:gap-14" style="display: none;">
                    <div class="w-full lg:w-1/2 flex justify-center">
                        <div class="w-[260px] sm:w-[290px] h-[530px] sm:h-[580px] rounded-[3.2rem] phone-bezel overflow-hidden relative">
                            <div class="absolute top-2 left-1/2 -translate-x-1/2 w-24 h-4 bg-slate-900 rounded-full z-20"></div>
                            <img src="{{ asset('images/app_ai_scanner.png') }}" alt="DrRoom AI Scanner" class="w-full h-full object-cover rounded-[2.5rem]">
                        </div>
                    </div>
                    <div class="w-full lg:w-1/2">
                        <div class="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-xl bg-purple-50 text-purple-700 text-xs font-black mb-4 border border-purple-200">
                            <span>🤖</span> {{ __('landing.screen_aiscan_badge') }}
                        </div>
                        <h3 class="text-2xl sm:text-3xl font-black text-slate-900 mb-4 leading-[1.6]">
                            {{ __('landing.screen_aiscan_title') }}
                        </h3>
                        <p class="text-slate-600 text-sm sm:text-base leading-[1.85] mb-6 font-medium">
                            {{ __('landing.screen_aiscan_desc') }}
                        </p>
                        <div class="space-y-3">
                            <div class="flex items-center gap-3 p-3 rounded-2xl bg-purple-50/70 border border-purple-200">
                                <div class="w-8 h-8 rounded-xl bg-purple-500 text-white flex items-center justify-center font-bold flex-shrink-0 text-sm">📷</div>
                                <span class="text-xs sm:text-sm font-bold text-purple-950">{{ __('landing.screen_aiscan_f1') }}</span>
                            </div>
                            <div class="flex items-center gap-3 p-3 rounded-2xl bg-white border border-slate-200">
                                <div class="w-8 h-8 rounded-xl bg-blue-100 text-[#1e60eb] flex items-center justify-center font-bold flex-shrink-0 text-sm">💡</div>
                                <span class="text-xs sm:text-sm font-bold text-slate-900">{{ __('landing.screen_aiscan_f2') }}</span>
                            </div>
                            <div class="flex items-center gap-3 p-3 rounded-2xl bg-white border border-slate-200">
                                <div class="w-8 h-8 rounded-xl bg-emerald-100 text-emerald-700 flex items-center justify-center font-bold flex-shrink-0 text-sm">✓</div>
                                <span class="text-xs sm:text-sm font-bold text-slate-900">{{ __('landing.screen_aiscan_f3') }}</span>
                            </div>
                        </div>
                    </div>
                </div>

            </div>
        </div>
    </section>

    <!-- Why Choose Us Section (Pillars with Flat Borders) -->
    <section id="why-us" class="py-20 lg:py-28 bg-slate-50 border-b border-slate-200">
        <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
            <div class="flex flex-col lg:flex-row items-center gap-12 lg:gap-16 xl:gap-20">
                
                <!-- Phone Mockup Side -->
                <div class="w-full lg:w-1/2 flex justify-center select-none">
                    <div class="w-[270px] sm:w-[300px] h-[550px] sm:h-[600px] rounded-[3.4rem] phone-bezel overflow-hidden relative">
                        <div class="absolute top-2 w-24 h-4 bg-slate-900 rounded-full z-20 left-1/2 -translate-x-1/2"></div>
                        <img src="{{ asset('images/app_home.png') }}" alt="DrRoom Trust" class="w-full h-full object-cover rounded-[2.6rem]" onerror="this.onerror=null; this.src='{{ asset('images/app-screen-front.png') }}';">
                    </div>
                </div>

                <!-- Content & Trust Pillars -->
                <div class="w-full lg:w-1/2">
                    <div class="text-[#1e60eb] font-extrabold tracking-wider text-xs mb-3 uppercase bg-blue-50 px-3.5 py-1.5 rounded-full inline-block border border-blue-200">{{ __('landing.about_tag') }}</div>
                    
                    <h2 class="text-2xl sm:text-3xl md:text-4xl font-black text-slate-900 mb-5 leading-[1.5] pb-1">
                        <span>{{ __('landing.quality_care') }}</span>
                        <span class="text-[#1e60eb] inline-block overflow-visible pb-0.5">{{ __('landing.can_trust') }}</span>
                    </h2>
                    
                    <p class="text-slate-600 text-sm sm:text-base mb-8 leading-[1.85] lg:leading-[1.95] font-medium">
                        {{ __('landing.about_desc') }}
                    </p>

                    <div class="grid grid-cols-1 sm:grid-cols-2 gap-4 sm:gap-6">
                        <!-- Pillar 1 -->
                        <div class="bg-white rounded-3xl p-5 sm:p-6 lg:p-7 border border-slate-200 hover:border-blue-400 hover:bg-slate-50/60 transition-all flex flex-col justify-start h-full group">
                            <div class="w-12 h-12 bg-blue-50 text-[#1e60eb] rounded-2xl flex items-center justify-center text-2xl mb-4 border border-blue-100 group-hover:scale-105 transition-transform flex-shrink-0">
                                🛡️
                            </div>
                            <h4 class="font-black text-slate-900 text-sm sm:text-base mb-2.5 leading-normal overflow-visible pb-1">{{ __('landing.verified_prof') }}</h4>
                            <p class="text-slate-600 text-xs sm:text-sm leading-[1.85] font-medium">{{ __('landing.verified_desc') }}</p>
                        </div>

                        <!-- Pillar 2 -->
                        <div class="bg-white rounded-3xl p-5 sm:p-6 lg:p-7 border border-slate-200 hover:border-blue-400 hover:bg-slate-50/60 transition-all flex flex-col justify-start h-full group">
                            <div class="w-12 h-12 bg-emerald-50 text-emerald-600 rounded-2xl flex items-center justify-center text-2xl mb-4 border border-emerald-100 group-hover:scale-105 transition-transform flex-shrink-0">
                                ⚡
                            </div>
                            <h4 class="font-black text-slate-900 text-sm sm:text-base mb-2.5 leading-normal overflow-visible pb-1">{{ __('landing.fast_reliable') }}</h4>
                            <p class="text-slate-600 text-xs sm:text-sm leading-[1.85] font-medium">{{ __('landing.fast_desc') }}</p>
                        </div>

                        <!-- Pillar 3 -->
                        <div class="bg-white rounded-3xl p-5 sm:p-6 lg:p-7 border border-slate-200 hover:border-blue-400 hover:bg-slate-50/60 transition-all flex flex-col justify-start h-full group">
                            <div class="w-12 h-12 bg-purple-50 text-purple-600 rounded-2xl flex items-center justify-center text-2xl mb-4 border border-purple-100 group-hover:scale-105 transition-transform flex-shrink-0">
                                📱
                            </div>
                            <h4 class="font-black text-slate-900 text-sm sm:text-base mb-2.5 leading-normal overflow-visible pb-1">{{ __('landing.easy_booking') }}</h4>
                            <p class="text-slate-600 text-xs sm:text-sm leading-[1.85] font-medium">{{ __('landing.easy_desc') }}</p>
                        </div>

                        <!-- Pillar 4 -->
                        <div class="bg-white rounded-3xl p-5 sm:p-6 lg:p-7 border border-slate-200 hover:border-blue-400 hover:bg-slate-50/60 transition-all flex flex-col justify-start h-full group">
                            <div class="w-12 h-12 bg-amber-50 text-amber-600 rounded-2xl flex items-center justify-center text-2xl mb-4 border border-amber-100 group-hover:scale-105 transition-transform flex-shrink-0">
                                🔒
                            </div>
                            <h4 class="font-black text-slate-900 text-sm sm:text-base mb-2.5 leading-normal overflow-visible pb-1">{{ __('landing.secure_pay') }}</h4>
                            <p class="text-slate-600 text-xs sm:text-sm leading-[1.85] font-medium">{{ __('landing.secure_desc') }}</p>
                        </div>
                    </div>
                </div>
            </div>
        </div>
    </section>



    <!-- Staff & Healthcare Professionals Banner (Flat Navy, Crisp Border) -->
    <section class="py-12 bg-slate-950 text-white border-b border-slate-900">
        <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
            <div class="flex flex-col lg:flex-row items-center justify-between gap-6 py-4">
                <div>
                    <span class="text-blue-400 font-extrabold text-xs uppercase tracking-wider bg-blue-900/60 px-3 py-1 rounded-full border border-blue-500/30">{{ __('landing.staff_banner_tag') }}</span>
                    <h3 class="text-xl sm:text-2xl font-black mt-3 mb-3 leading-[1.5]">{{ __('landing.staff_banner_title') }}</h3>
                    <p class="text-slate-400 text-xs sm:text-sm max-w-2xl leading-[1.8]">{{ __('landing.staff_banner_desc') }}</p>
                </div>
                <a href="/staff" class="bg-[#1e60eb] hover:bg-blue-600 text-white font-extrabold text-xs sm:text-sm px-6 py-3.5 rounded-xl border border-blue-400 transition flex items-center gap-2 flex-shrink-0 active:scale-95">
                    <span>{{ __('landing.staff_banner_btn') }}</span>
                    <svg class="w-4 h-4 rtl:rotate-180" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M14 5l7 7m0 0l-7 7m7-7H3"></path></svg>
                </a>
            </div>
        </div>
    </section>

    <!-- App Download Section (Flat, Crisp Container, Zero Shadow) -->
    <section id="download" class="py-20 lg:py-28 bg-white border-b border-slate-100">
        <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
            <div class="bg-[#1e60eb] rounded-3xl overflow-hidden border border-blue-500">
                <div class="flex flex-col lg:flex-row items-center justify-between">
                    <!-- Download CTA Side -->
                    <div class="w-full lg:w-3/5 p-8 sm:p-12 lg:p-16 text-white">
                        <span class="text-blue-200 font-extrabold text-xs uppercase tracking-wider bg-white/10 px-3.5 py-1.5 rounded-full border border-white/20 mb-3.5 inline-block">{{ __('landing.download_app_tag') }}</span>
                        <h3 class="text-2xl sm:text-3xl lg:text-4xl font-black mb-4 leading-[1.5] pb-1">{{ __('landing.download_drroom') }}</h3>
                        <p class="text-blue-100 text-sm sm:text-base max-w-md mb-8 leading-[1.85] lg:leading-[1.95] font-medium">{{ __('landing.get_best_exp') }}</p>
                        
                        <div class="flex flex-wrap gap-3">
                            <button @click="showDownloadModal = true" class="bg-black text-white px-5 py-3 rounded-2xl flex items-center gap-3 hover:bg-slate-900 transition border border-slate-800 active:scale-95">
                                <svg class="w-6 h-6 text-emerald-400 flex-shrink-0" fill="currentColor" viewBox="0 0 24 24"><path d="M3.609 1.814L13.792 12 3.61 22.186a2.023 2.023 0 01-.61-1.45V3.264c0-.56.22-1.07.609-1.45zm11.602 11.602L18.49 10.13a2.012 2.012 0 000-3.26l-3.279-3.286-4.526 4.526 4.526 4.526zm-9.336 9.336l9.336-9.336-3.818-3.818-9.845 9.845c.87.87 2.37.87 4.327 3.309zm9.336-18.672L5.875 3.416C3.918 5.855 2.418 5.855 1.548 6.725l9.845 9.845 3.818-3.818z"/></svg>
                                <div class="text-start flex flex-col gap-0.5">
                                    <div class="text-[9px] text-slate-400 font-normal leading-normal">{{ __('landing.get_on') }}</div>
                                    <div class="text-xs font-extrabold leading-normal">{{ __('landing.google_play') }}</div>
                                </div>
                            </button>
                            
                            <button @click="showDownloadModal = true" class="bg-black text-white px-5 py-3 rounded-2xl flex items-center gap-3 hover:bg-slate-900 transition border border-slate-800 active:scale-95">
                                <svg class="w-6 h-6 flex-shrink-0" fill="currentColor" viewBox="0 0 24 24"><path d="M18.71 19.5c-.83 1.24-1.71 2.45-3.05 2.47-1.34.03-1.77-.79-3.29-.79-1.53 0-2 .77-3.27.82-1.31.05-2.3-1.32-3.14-2.53C4.25 17 2.94 12.45 4.7 9.39c.87-1.52 2.43-2.48 4.12-2.51 1.28-.02 2.5.87 3.29.87.78 0 2.26-1.07 3.81-.91.65.03 2.47.26 3.64 1.98-.09.06-2.17 1.28-2.15 3.81.03 3.02 2.65 4.03 2.68 4.04-.03.07-.42 1.44-1.38 2.83M15.97 6.37c.62-.75 1.04-1.8 1.01-2.85-.9.04-2.03.62-2.68 1.38-.58.67-.99 1.74-.96 2.81 1.01.08 2.01-.59 2.63-1.34z"/></svg>
                                <div class="text-start flex flex-col gap-0.5">
                                    <div class="text-[9px] text-slate-400 font-normal leading-normal">{{ __('landing.download_on') }}</div>
                                    <div class="text-xs font-extrabold leading-normal">{{ __('landing.app_store') }}</div>
                                </div>
                            </button>
                        </div>
                    </div>

                    <!-- App Visual Mockup Side -->
                    <div class="w-full lg:w-2/5 p-6 sm:p-10 flex items-center justify-center">
                        <div class="w-56 sm:w-64 h-80 sm:h-96 rounded-t-[2.8rem] border-8 border-slate-900 overflow-hidden bg-slate-900">
                            <img src="{{ asset('images/app_home.png') }}" alt="DrRoom App" class="w-full h-full object-cover">
                        </div>
                    </div>
                </div>
            </div>
        </div>
    </section>

    <!-- How It Works Section (Flat Step Cards) -->
    <section id="how-it-works" class="py-20 lg:py-28 bg-slate-50 border-b border-slate-200">
        <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 text-center">
            
            <div class="max-w-3xl mx-auto mb-14 lg:mb-18">
                <span class="text-[#1e60eb] font-extrabold text-xs uppercase tracking-wider bg-blue-50 px-3.5 py-1.5 rounded-full border border-blue-200">{{ __('landing.how_works_title') }}</span>
                <h2 class="text-2xl sm:text-3xl md:text-4xl font-black text-slate-900 mt-4 mb-4 leading-[1.5] pb-1">{{ __('landing.how_works_title') }}</h2>
                <p class="text-slate-600 text-sm sm:text-base font-medium leading-[1.85] lg:leading-[1.95]">{{ __('landing.how_works_desc') }}</p>
            </div>

            <div class="grid grid-cols-1 md:grid-cols-3 gap-6 lg:gap-8">
                <!-- Step 1 -->
                <div class="bg-white rounded-3xl p-7 lg:p-8 border border-slate-200 flex flex-col items-center">
                    <div class="w-14 h-14 rounded-2xl bg-blue-50 text-[#1e60eb] font-black text-xl flex items-center justify-center mb-5 border border-blue-100">1</div>
                    <h4 class="font-black text-slate-900 text-base mb-2.5 leading-normal overflow-visible pb-1">{{ __('landing.step_1') }}</h4>
                    <p class="text-slate-500 text-xs sm:text-sm leading-[1.85]">{{ __('landing.step_1_desc') }}</p>
                </div>
                
                <!-- Step 2 -->
                <div class="bg-white rounded-3xl p-7 lg:p-8 border border-slate-200 flex flex-col items-center">
                    <div class="w-14 h-14 rounded-2xl bg-[#1e60eb] text-white font-black text-xl flex items-center justify-center mb-5 border border-blue-600">2</div>
                    <h4 class="font-black text-slate-900 text-base mb-2.5 leading-normal overflow-visible pb-1">{{ __('landing.step_2') }}</h4>
                    <p class="text-slate-500 text-xs sm:text-sm leading-[1.85]">{{ __('landing.step_2_desc') }}</p>
                </div>
                
                <!-- Step 3 -->
                <div class="bg-white rounded-3xl p-7 lg:p-8 border border-slate-200 flex flex-col items-center">
                    <div class="w-14 h-14 rounded-2xl bg-emerald-50 text-emerald-700 font-black text-xl flex items-center justify-center mb-5 border border-emerald-100">3</div>
                    <h4 class="font-black text-slate-900 text-base mb-2.5 leading-normal overflow-visible pb-1">{{ __('landing.step_3') }}</h4>
                    <p class="text-slate-500 text-xs sm:text-sm leading-[1.85]">{{ __('landing.step_3_desc') }}</p>
                </div>
            </div>
        </div>
    </section>

    <!-- FAQ Section (Flat Expandable Accordions) -->
    <section id="faq" class="py-20 lg:py-28 bg-white border-b border-slate-100">
        <div class="max-w-3xl mx-auto px-4 sm:px-6 lg:px-8">
            <div class="text-center mb-12 lg:mb-16">
                <span class="text-[#1e60eb] font-extrabold text-xs uppercase tracking-wider bg-blue-50 px-3.5 py-1.5 rounded-full border border-blue-200">{{ __('landing.faq_title') }}</span>
                <h2 class="text-2xl sm:text-3xl md:text-4xl font-black text-slate-900 mt-4 mb-4 leading-[1.5] pb-1">{{ __('landing.faq_title') }}</h2>
                <p class="text-slate-600 text-sm sm:text-base font-medium leading-[1.85] lg:leading-[1.95]">{{ __('landing.faq_desc') }}</p>
            </div>
            
            <div class="space-y-4">
                <!-- FAQ Item 1 -->
                <div class="bg-slate-50 rounded-2xl p-5 border border-slate-200" x-data="{ expanded: true }">
                    <button @click="expanded = !expanded" class="flex justify-between items-center w-full text-start font-black text-slate-900 text-sm sm:text-base focus:outline-none">
                        <span>{{ __('landing.faq_1_q') }}</span>
                        <svg class="w-5 h-5 text-blue-600 transform transition-transform" :class="{'rotate-180': expanded}" fill="none" viewBox="0 0 24 24" stroke="currentColor"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 9l-7 7-7-7" /></svg>
                    </button>
                    <p x-show="expanded" x-transition class="mt-3 text-slate-600 text-xs sm:text-sm leading-[1.85] border-t border-slate-200/70 pt-3">{{ __('landing.faq_1_a') }}</p>
                </div>

                <!-- FAQ Item 2 -->
                <div class="bg-slate-50 rounded-2xl p-5 border border-slate-200" x-data="{ expanded: false }">
                    <button @click="expanded = !expanded" class="flex justify-between items-center w-full text-start font-black text-slate-900 text-sm sm:text-base focus:outline-none">
                        <span>{{ __('landing.faq_2_q') }}</span>
                        <svg class="w-5 h-5 text-blue-600 transform transition-transform" :class="{'rotate-180': expanded}" fill="none" viewBox="0 0 24 24" stroke="currentColor"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 9l-7 7-7-7" /></svg>
                    </button>
                    <p x-show="expanded" x-transition class="mt-3 text-slate-600 text-xs sm:text-sm leading-[1.85] border-t border-slate-200/70 pt-3" style="display: none;">{{ __('landing.faq_2_a') }}</p>
                </div>

                <!-- FAQ Item 3 -->
                <div class="bg-slate-50 rounded-2xl p-5 border border-slate-200" x-data="{ expanded: false }">
                    <button @click="expanded = !expanded" class="flex justify-between items-center w-full text-start font-black text-slate-900 text-sm sm:text-base focus:outline-none">
                        <span>{{ __('landing.faq_3_q') }}</span>
                        <svg class="w-5 h-5 text-blue-600 transform transition-transform" :class="{'rotate-180': expanded}" fill="none" viewBox="0 0 24 24" stroke="currentColor"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 9l-7 7-7-7" /></svg>
                    </button>
                    <p x-show="expanded" x-transition class="mt-3 text-slate-600 text-xs sm:text-sm leading-[1.85] border-t border-slate-200/70 pt-3" style="display: none;">{{ __('landing.faq_3_a') }}</p>
                </div>

                <!-- FAQ Item 4 -->
                <div class="bg-slate-50 rounded-2xl p-5 border border-slate-200" x-data="{ expanded: false }">
                    <button @click="expanded = !expanded" class="flex justify-between items-center w-full text-start font-black text-slate-900 text-sm sm:text-base focus:outline-none">
                        <span>{{ __('landing.faq_4_q') }}</span>
                        <svg class="w-5 h-5 text-blue-600 transform transition-transform" :class="{'rotate-180': expanded}" fill="none" viewBox="0 0 24 24" stroke="currentColor"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 9l-7 7-7-7" /></svg>
                    </button>
                    <p x-show="expanded" x-transition class="mt-3 text-slate-600 text-xs sm:text-sm leading-[1.85] border-t border-slate-200/70 pt-3" style="display: none;">{{ __('landing.faq_4_a') }}</p>
                </div>
            </div>
        </div>
    </section>

    <!-- Footer (Flat, Minimalist, Complete) -->
    <footer id="contact" class="bg-white pt-16 pb-12 border-t border-slate-200">
        <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
            <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-5 gap-8 mb-14">
                
                <!-- Brand Info -->
                <div class="lg:col-span-2">
                    <div class="flex items-center gap-3 mb-4">
                        <img src="{{ asset('images/logo.png') }}" alt="DrRoom" class="w-10 h-10 rounded-2xl border border-slate-200 p-1 object-contain">
                        <div>
                            <div class="text-xl font-black text-slate-900 leading-tight">Dr<span class="text-[#1e60eb]">Room</span></div>
                            <p class="text-[10px] font-semibold text-slate-400 mt-1 leading-normal">{{ __('landing.subtitle') }}</p>
                        </div>
                    </div>
                    
                    <p class="text-xs sm:text-sm text-slate-500 mb-6 leading-relaxed max-w-sm">
                        {{ __('landing.footer_desc') }}
                    </p>
                    
                    <div class="flex items-center gap-2.5">
                        <a href="https://instagram.com" target="_blank" rel="noopener noreferrer" class="w-9 h-9 rounded-xl bg-slate-50 hover:bg-rose-50 hover:text-rose-600 text-slate-600 flex items-center justify-center transition border border-slate-200" aria-label="Instagram"><svg class="w-4 h-4" fill="currentColor" viewBox="0 0 24 24"><path d="M12 2.163c3.204 0 3.584.012 4.85.07 3.252.148 4.771 1.691 4.919 4.919.058 1.265.069 1.645.069 4.849 0 3.205-.012 3.584-.069 4.849-.149 3.225-1.664 4.771-4.919 4.919-1.266.058-1.644.07-4.85.07-3.204 0-3.584-.012-4.849-.07-3.26-.149-4.771-1.699-4.919-4.92-.058-1.265-.07-1.644-.07-4.849 0-3.204.013-3.583.07-4.849.149-3.227 1.664-4.771 4.919-4.919 1.266-.057 1.645-.069 4.849-.069zm0-2.163c-3.259 0-3.667.014-4.947.072-4.358.2-6.78 2.618-6.98 6.98-.059 1.281-.073 1.689-.073 4.948 0 3.259.014 3.668.072 4.948.2 4.358 2.618 6.78 6.98 6.98 1.281.058 1.689.072 4.948.072 3.259 0 3.668-.014 4.948-.072 4.354-.2 6.782-2.618 6.979-6.98.059-1.28.073-1.689.073-4.948 0-3.259-.014-3.667-.072-4.947-.196-4.354-2.617-6.78-6.979-6.98-1.281-.059-1.69-.073-4.949-.073zm0 5.838c-3.403 0-6.162 2.759-6.162 6.162s2.759 6.163 6.162 6.163 6.162-2.759 6.162-6.163c0-3.403-2.759-6.162-6.162-6.162zm0 10.162c-2.209 0-4-1.79-4-4 0-2.209 1.791-4 4-4s4 1.791 4 4c0 2.21-1.791 4-4 4zm6.406-11.845c-.796 0-1.441.645-1.441 1.44s.645 1.44 1.441 1.44c.795 0 1.439-.645 1.439-1.44s-.644-1.44-1.439-1.44z"/></svg></a>
                        <a href="https://tiktok.com" target="_blank" rel="noopener noreferrer" class="w-9 h-9 rounded-xl bg-slate-50 hover:bg-slate-900 hover:text-white text-slate-600 flex items-center justify-center transition border border-slate-200" aria-label="TikTok"><svg class="w-4 h-4" fill="currentColor" viewBox="0 0 24 24"><path d="M12.525.02c1.31-.02 2.61-.01 3.91-.02.08 1.53.63 3.09 1.75 4.17 1.12 1.11 2.7 1.62 4.24 1.79v4.03c-1.44-.05-2.89-.35-4.2-.97-.57-.26-1.1-.59-1.62-.93-.01 2.92.01 5.84-.02 8.75-.08 1.4-.54 2.79-1.35 3.94-1.31 1.92-3.58 3.17-5.91 3.21-1.43.08-2.86-.31-4.08-1.03-2.02-1.19-3.44-3.37-3.65-5.71-.02-.5-.03-1-.01-1.49.18-1.9 1.12-3.72 2.58-4.96 1.66-1.44 3.98-2.13 6.15-1.72.02 1.48-.04 2.96-.04 4.44-.99-.32-2.15-.23-3.02.37-.63.41-1.11 1.04-1.36 1.75-.21.51-.24 1.07-.14 1.61.24 1.64 1.82 3.02 3.5 2.87 1.12-.01 2.19-.66 2.77-1.61.19-.33.4-.67.41-1.06.1-1.79.06-3.57.07-5.36.01-4.03-.01-8.05.02-12.07z"/></svg></a>
                        <a href="https://facebook.com" target="_blank" rel="noopener noreferrer" class="w-9 h-9 rounded-xl bg-slate-50 hover:bg-blue-50 hover:text-blue-600 text-slate-600 flex items-center justify-center transition border border-slate-200" aria-label="Facebook"><svg class="w-4 h-4" fill="currentColor" viewBox="0 0 24 24"><path d="M24 12.073c0-6.627-5.373-12-12-12s-12 5.373-12 12c0 5.99 4.388 10.954 10.125 11.854v-8.385H7.078v-3.47h3.047V9.43c0-3.007 1.792-4.669 4.533-4.669 1.312 0 2.686.235 2.686.235v2.953H15.83c-1.491 0-1.956.925-1.956 1.874v2.25h3.328l-.532 3.47h-2.796v8.385C19.612 23.027 24 18.062 24 12.073z"/></svg></a>
                    </div>
                </div>

                <!-- Quick Links -->
                <div>
                    <h4 class="font-black text-slate-900 text-xs sm:text-sm mb-4">{{ __('landing.quick_links') }}</h4>
                    <ul class="space-y-2.5 text-xs sm:text-sm text-slate-600 font-medium">
                        <li><a href="#" class="hover:text-blue-600 transition">{{ __('landing.home') }}</a></li>
                        <li><a href="#services" class="hover:text-blue-600 transition">{{ __('landing.services') }}</a></li>
                        <li><a href="#app-screens" class="hover:text-blue-600 transition">{{ __('landing.app_showcase_tag') }}</a></li>
                        <li><a href="#why-us" class="hover:text-blue-600 transition">{{ __('landing.about_tag') }}</a></li>
                        <li><a href="#how-it-works" class="hover:text-blue-600 transition">{{ __('landing.how_it_works') }}</a></li>
                        <li><a href="/staff" class="text-blue-600 font-bold hover:underline transition">{{ __('landing.staff_portal') }}</a></li>
                    </ul>
                </div>

                <!-- Services Links -->
                <div>
                    <h4 class="font-black text-slate-900 text-xs sm:text-sm mb-4">{{ __('landing.services') }}</h4>
                    <ul class="space-y-2.5 text-xs sm:text-sm text-slate-600 font-medium">
                        <li><a href="#services" class="hover:text-blue-600 transition">{{ __('landing.lab_tests') }}</a></li>
                        <li><a href="#services" class="hover:text-blue-600 transition">{{ __('landing.nursing') }}</a></li>
                        <li><a href="#services" class="hover:text-blue-600 transition">{{ __('landing.doctor') }}</a></li>
                        <li><a href="#services" class="hover:text-blue-600 transition">{{ __('landing.pharmacy') }}</a></li>
                        <li><a href="#services" class="hover:text-blue-600 transition">{{ __('landing.xray') }}</a></li>
                        <li><a href="#services" class="hover:text-blue-600 transition">{{ __('landing.health_news') }}</a></li>
                    </ul>
                </div>

                <!-- Contact Details -->
                <div>
                    <h4 class="font-black text-slate-900 text-xs sm:text-sm mb-4">{{ __('landing.contact_us') }}</h4>
                    <ul class="space-y-3 text-xs sm:text-sm text-slate-600 font-medium">
                        <li class="flex items-start gap-2.5">
                            <svg class="w-4 h-4 text-blue-600 flex-shrink-0 mt-0.5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M3 5a2 2 0 012-2h3.28a1 1 0 01.948.684l1.498 4.493a1 1 0 01-.502 1.21l-2.257 1.13a11.042 11.042 0 005.516 5.516l1.13-2.257a1 1 0 011.21-.502l4.493 1.498a1 1 0 01.684.949V19a2 2 0 01-2 2h-1C9.716 21 3 14.284 3 6V5z"></path></svg>
                            <a href="tel:+9647506148003" class="hover:text-blue-600 transition" dir="ltr">+964 750 614 8003</a>
                        </li>
                        <li class="flex items-start gap-2.5">
                            <svg class="w-4 h-4 text-blue-600 flex-shrink-0 mt-0.5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M3 5a2 2 0 012-2h3.28a1 1 0 01.948.684l1.498 4.493a1 1 0 01-.502 1.21l-2.257 1.13a11.042 11.042 0 005.516 5.516l1.13-2.257a1 1 0 011.21-.502l4.493 1.498a1 1 0 01.684.949V19a2 2 0 01-2 2h-1C9.716 21 3 14.284 3 6V5z"></path></svg>
                            <a href="tel:+9647764114040" class="hover:text-blue-600 transition" dir="ltr">+964 776 411 4040</a>
                        </li>
                        <li class="flex items-start gap-2.5">
                            <svg class="w-4 h-4 text-blue-600 flex-shrink-0 mt-0.5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M3 8l7.89 5.26a2 2 0 002.22 0L21 8M5 19h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v10a2 2 0 002 2z"></path></svg>
                            <a href="mailto:drrroomapp@gmail.com" class="hover:text-blue-600 transition">drrroomapp@gmail.com</a>
                        </li>
                        <li class="flex items-start gap-2.5">
                            <svg class="w-4 h-4 text-blue-600 flex-shrink-0 mt-0.5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M17.657 16.657L13.414 20.9a1.998 1.998 0 01-2.827 0l-4.244-4.243a8 8 0 1111.314 0z"></path><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M15 11a3 3 0 11-6 0 3 3 0 016 0z"></path></svg>
                            <span>{{ __('landing.address') }}</span>
                        </li>
                    </ul>
                </div>
            </div>

            <div class="flex flex-col sm:flex-row items-center justify-between pt-6 border-t border-slate-200 text-xs text-slate-400 font-medium gap-4">
                <div>
                    &copy; {{ date('Y') }} DrRoom. {{ __('landing.rights_reserved') }}.
                </div>
                <div class="flex flex-wrap items-center justify-center gap-6">
                    <a href="/privacy-policy" class="text-blue-600 font-bold hover:underline transition">{{ __('landing.privacy') }}</a>
                    <a href="/privacy-policy" class="hover:text-slate-600 transition">{{ __('landing.terms') }}</a>
                    <a href="/staff/login" class="text-blue-600 font-bold hover:underline transition">{{ __('landing.staff_login') }}</a>
                    <a href="/news/ibrahim-software" class="text-slate-500 hover:text-blue-600 transition" dir="ltr">Platform Engineering: IBRAHIM SOFTWARE</a>
                </div>
            </div>
        </div>
    </footer>

    <!-- Floating WhatsApp Widget (Flat, Crisp Border, Live Beacon) -->
    <a href="https://wa.me/9647506148003?text={{ rawurlencode('سڵاو، دەربارەی خزمەتگوزارییەکانی دکتۆر رووم پرسیارم هەیە') }}" 
       target="_blank" 
       rel="noopener noreferrer"
       class="fixed bottom-4 start-4 lg:bottom-6 lg:start-6 z-40 flex items-center gap-2 bg-[#25D366] hover:bg-[#20bd5a] text-white p-3 lg:px-4 lg:py-2.5 rounded-full border border-white hover:scale-105 active:scale-95 transition-all duration-200 group"
       aria-label="WhatsApp Contact">
        <span class="hidden lg:inline-flex relative h-2 w-2">
            <span class="animate-ping absolute inline-flex h-full w-full rounded-full bg-white opacity-75"></span>
            <span class="relative inline-flex rounded-full h-2 w-2 bg-white"></span>
        </span>
        <svg class="w-5 h-5 fill-current flex-shrink-0" viewBox="0 0 24 24"><path d="M.057 24l1.687-6.163c-1.041-1.804-1.588-3.849-1.587-5.946.003-6.556 5.338-11.891 11.893-11.891 3.181.001 6.167 1.24 8.413 3.488 2.245 2.248 3.481 5.236 3.48 8.414-.003 6.557-5.338 11.892-11.893 11.892-1.99-.001-3.951-.5-5.688-1.448l-6.305 1.654zm6.597-3.807c1.676.995 3.276 1.591 5.392 1.592 5.448 0 9.886-4.434 9.889-9.885.002-5.462-4.415-9.89-9.881-9.892-5.452 0-9.887 4.434-9.889 9.884-.001 2.225.651 3.891 1.746 5.634l-.999 3.648 3.742-.981zm11.387-5.464c-.074-.124-.272-.198-.57-.347-.297-.149-1.758-.868-2.031-.967-.272-.099-.47-.149-.669.149-.198.297-.768.967-.941 1.165-.173.198-.347.223-.644.074-.297-.149-1.255-.462-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.297-.347.446-.521.151-.172.2-.296.3-.495.099-.198.05-.372-.025-.521-.075-.148-.669-1.611-.916-2.206-.242-.579-.487-.501-.669-.51l-.57-.01c-.198 0-.52.074-.792.372s-1.04 1.016-1.04 2.479 1.065 2.876 1.213 3.074c.149.198 2.095 3.2 5.076 4.487.709.306 1.263.489 1.694.626.712.226 1.36.194 1.872.118.571-.085 1.758-.719 2.006-1.413.248-.695.248-1.29.173-1.414z"/></svg>
        <span class="text-xs font-extrabold hidden lg:inline-block">{{ __('landing.whatsapp_contact') }}</span>
    </a>

    <!-- Download Modal (Flat, Clean, Zero Shadow) -->
    <div x-show="showDownloadModal" 
         x-cloak
         class="fixed inset-0 z-50 overflow-y-auto"
         aria-labelledby="modal-title" 
         role="dialog" 
         aria-modal="true">
        <!-- Backdrop -->
        <div x-show="showDownloadModal" 
             x-transition:enter="ease-out duration-300"
             x-transition:enter-start="opacity-0"
             x-transition:enter-end="opacity-100"
             x-transition:leave="ease-in duration-200"
             x-transition:leave-start="opacity-100"
             x-transition:leave-end="opacity-0"
             @click="showDownloadModal = false"
             class="fixed inset-0 bg-slate-900/60 backdrop-blur-sm transition-opacity"></div>

        <div class="flex min-h-full items-center justify-center p-4 text-center sm:p-0">
            <div x-show="showDownloadModal" 
                 x-transition:enter="ease-out duration-300"
                 x-transition:enter-start="opacity-0 scale-95"
                 x-transition:enter-end="opacity-100 scale-100"
                 x-transition:leave="ease-in duration-200"
                 x-transition:leave-start="opacity-100 scale-100"
                 x-transition:leave-end="opacity-0 scale-95"
                 class="relative transform overflow-hidden rounded-3xl bg-white p-6 sm:p-8 text-start transition-all w-full max-w-lg border border-slate-200">
                
                <div class="flex items-center gap-3 mb-5">
                    <img src="{{ asset('images/logo.png') }}" alt="DrRoom" class="w-11 h-11 rounded-2xl border border-slate-200 p-1 object-contain">
                    <div>
                        <h3 class="text-base sm:text-lg font-black text-slate-900" id="modal-title">{{ __('landing.app_coming_soon_title') }}</h3>
                        <p class="text-xs text-blue-600 font-bold mt-0.5">Google Play & App Store</p>
                    </div>
                </div>

                <p class="text-xs sm:text-sm text-slate-600 leading-relaxed mb-6 font-medium">
                    {{ __('landing.app_coming_soon_desc') }}
                </p>

                <div class="space-y-3">
                    <a href="https://wa.me/9647506148003?text={{ rawurlencode('سڵاو، دەمەوێت لە ڕێگەی دکتۆر روومەوە خزمەتگوزاری پزیشکی داوا بکەم') }}"
                       target="_blank"
                       rel="noopener noreferrer"
                       class="w-full flex items-center justify-center gap-3 bg-[#25D366] hover:bg-[#20bd5a] text-white py-3.5 px-5 rounded-2xl font-bold text-sm border border-emerald-400 transition active:scale-95">
                        <svg class="w-5 h-5 fill-current flex-shrink-0" viewBox="0 0 24 24"><path d="M.057 24l1.687-6.163c-1.041-1.804-1.588-3.849-1.587-5.946.003-6.556 5.338-11.891 11.893-11.891 3.181.001 6.167 1.24 8.413 3.488 2.245 2.248 3.481 5.236 3.48 8.414-.003 6.557-5.338 11.892-11.893 11.892-1.99-.001-3.951-.5-5.688-1.448l-6.305 1.654zm6.597-3.807c1.676.995 3.276 1.591 5.392 1.592 5.448 0 9.886-4.434 9.889-9.885.002-5.462-4.415-9.89-9.881-9.892-5.452 0-9.887 4.434-9.889 9.884-.001 2.225.651 3.891 1.746 5.634l-.999 3.648 3.742-.981zm11.387-5.464c-.074-.124-.272-.198-.57-.347-.297-.149-1.758-.868-2.031-.967-.272-.099-.47-.149-.669.149-.198.297-.768.967-.941 1.165-.173.198-.347.223-.644.074-.297-.149-1.255-.462-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.297-.347.446-.521.151-.172.2-.296.3-.495.099-.198.05-.372-.025-.521-.075-.148-.669-1.611-.916-2.206-.242-.579-.487-.501-.669-.51l-.57-.01c-.198 0-.52.074-.792.372s-1.04 1.016-1.04 2.479 1.065 2.876 1.213 3.074c.149.198 2.095 3.2 5.076 4.487.709.306 1.263.489 1.694.626.712.226 1.36.194 1.872.118.571-.085 1.758-.719 2.006-1.413.248-.695.248-1.29.173-1.414z"/></svg>
                        <span>{{ __('landing.notify_whatsapp') }}</span>
                    </a>

                    <button @click="showDownloadModal = false"
                            type="button"
                            class="w-full py-2.5 px-4 text-xs font-semibold text-slate-500 hover:text-slate-800 transition text-center">
                        {{ __('landing.close') }}
                    </button>
                </div>
            </div>
        </div>
    </div>

</body>
</html>