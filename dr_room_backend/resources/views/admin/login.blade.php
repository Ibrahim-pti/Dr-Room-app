@php
    $loc = app()->getLocale();
    if (!in_array($loc, ['ckb', 'kmr', 'ar', 'en'], true)) {
        $loc = 'ckb';
    }
    $isRtl = in_array($loc, ['ckb', 'kmr', 'ar'], true);
    $tr = match ($loc) {
        'kmr' => [
            'title' => 'داشبۆردێ ڕێڤەبەران - DrRoom',
            'badge' => 'داشبۆردێ ڕێڤەبەران',
            'heading' => 'چوونەژوورا بەڕێوەبەران',
            'sub' => 'چوونەژوور بۆ ڕێڤەبرنا ناوەندێن تەندروستی، تاقیگە، ستافێ گەڕۆک، داخوازی و حیساباتێن گشتی',
            'phone' => 'ژمارا مۆبایلێ یان ئیمەیڵ',
            'phone_ph' => '0750 000 0000 یان admin@drroom.krd',
            'pass' => 'پەیڤا نهێنی',
            'remember' => 'چوونەژوورا خۆکار ل سەر ڤێ ئامێرێ',
            'submit' => 'چوونەژوور بۆ داشبۆردی',
            'back' => 'زڤڕین بۆ مالپەرێ سەرەکی',
        ],
        'ar' => [
            'title' => 'لوحة الإدارة - DrRoom',
            'badge' => 'لوحة الإدارة',
            'heading' => 'تسجيل دخول الإدارة',
            'sub' => 'إدارة المراكز الصحية، المختبرات، الكادر الجوال، الطلبات والحساب العام',
            'phone' => 'رقم الهاتف أو البريد الإلكتروني',
            'phone_ph' => '0750 000 0000 أو admin@drroom.krd',
            'pass' => 'كلمة المرور',
            'remember' => 'تذكر تسجيل دخولي على هذا الجهاز',
            'submit' => 'دخول إلى لوحة الإدارة',
            'back' => 'العودة إلى الموقع الرئيسي',
        ],
        'en' => [
            'title' => 'Management Dashboard - DrRoom',
            'badge' => 'Management Dashboard',
            'heading' => 'Admin Sign In',
            'sub' => 'Manage health centers, laboratories, mobile medical staff, orders, and general accounting',
            'phone' => 'Mobile Number or Email',
            'phone_ph' => '0750 000 0000 or admin@drroom.krd',
            'pass' => 'Password',
            'remember' => 'Keep me signed in',
            'submit' => 'Open Management Dashboard',
            'back' => 'Back to Main Website',
        ],
        default => [
            'title' => 'داشبۆردی بەڕێوەبەران - DrRoom',
            'badge' => 'داشبۆردی بەڕێوەبەران',
            'heading' => 'چوونەژوورەوەی بەڕێوەبەران',
            'sub' => 'بەڕێوەبردنی ناوەندە تەندروستییەکان، تاقیگەکان، ستافی گەڕۆک، داواکارییەکان و حیسابی گشتی',
            'phone' => 'ژمارەی مۆبایل یان ئیمەیڵ',
            'phone_ph' => '0750 000 0000 یان admin@drroom.krd',
            'pass' => 'وشەی تێپەڕ',
            'remember' => 'مانەوە بە چوونەژوورەوە لەسەر ئەم ئامێرە',
            'submit' => 'چوونەژوورەوە بۆ داشبۆرد',
            'back' => 'گەڕانەوە بۆ ماڵپەڕی سەرەکی',
        ],
    };
@endphp
<!DOCTYPE html>
<html lang="{{ $loc }}" dir="{{ $isRtl ? 'rtl' : 'ltr' }}">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>{{ $tr['title'] }}</title>
    <link rel="icon" type="image/x-icon" href="{{ asset('favicon.ico') }}">
    <link rel="icon" type="image/png" sizes="32x32" href="{{ asset('favicon.png') }}">
    <script src="https://cdn.tailwindcss.com"></script>
    <link rel="stylesheet" href="/css/kurdish-font.css">
    <link href="https://fonts.googleapis.com/css2?family=Noto+Kufi+Arabic:wght@400;500;600;700;800;900&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet">
    <style>
        body {
            font-family: {{ $isRtl ? "'Rabar', 'Noto Kufi Arabic', sans-serif" : "'Plus Jakarta Sans', sans-serif" }};
        }
    </style>
</head>
<body class="bg-slate-50 min-h-screen flex items-center justify-center p-4">
    <div class="w-full max-w-md bg-white rounded-3xl border border-slate-200 p-6 sm:p-8">
        <div class="flex items-center justify-between gap-3 mb-6">
            <a href="/{{ $loc }}" class="inline-flex items-center gap-2.5 text-decoration-none">
                <img src="{{ asset('images/logo.png') }}" alt="DrRoom" class="w-10 h-10 rounded-xl border border-slate-200 object-cover">
                <div>
                    <div class="font-black text-slate-900 text-base leading-none" style="direction:ltr">Dr<span class="text-blue-600">Room</span></div>
                    <div class="text-[11px] font-bold text-indigo-600 mt-1">{{ $tr['badge'] }}</div>
                </div>
            </a>

            <div class="flex items-center gap-1 bg-slate-100 p-1 rounded-xl border border-slate-200">
                @foreach(['ckb' => 'سۆرانی', 'kmr' => 'بادینی', 'ar' => 'ع', 'en' => 'EN'] as $code => $lbl)
                    <a href="?lang={{ $code }}" class="px-2 py-1 rounded-lg text-[11px] font-bold transition {{ $loc === $code ? 'bg-blue-600 text-white' : 'text-slate-600 hover:bg-white' }}">{{ $lbl }}</a>
                @endforeach
            </div>
        </div>

        <h1 class="text-xl font-black text-slate-900 mb-1.5">{{ $tr['heading'] }}</h1>
        <p class="text-xs text-slate-500 leading-relaxed mb-6">{{ $tr['sub'] }}</p>

        @if($errors->any())
            <div class="mb-5 p-3.5 rounded-2xl bg-red-50 border border-red-200 text-red-700 text-xs font-bold">
                {{ $errors->first() }}
            </div>
        @endif

        <form method="POST" action="{{ route('admin.login.post') }}" class="space-y-4">
            @csrf
            <div>
                <label class="block text-xs font-bold text-slate-700 mb-1.5">{{ $tr['phone'] }}</label>
                <input type="text" name="phone" value="{{ old('phone') }}" required autofocus placeholder="{{ $tr['phone_ph'] }}"
                       class="w-full h-12 px-4 rounded-xl bg-slate-50 border border-slate-200 focus:border-blue-500 focus:bg-white outline-none text-sm font-semibold text-slate-900">
            </div>

            <div>
                <label class="block text-xs font-bold text-slate-700 mb-1.5">{{ $tr['pass'] }}</label>
                <input type="password" name="password" required placeholder="••••••••"
                       class="w-full h-12 px-4 rounded-xl bg-slate-50 border border-slate-200 focus:border-blue-500 focus:bg-white outline-none text-sm font-semibold text-slate-900">
            </div>

            <label class="flex items-center gap-2 text-xs font-semibold text-slate-600 cursor-pointer select-none">
                <input type="checkbox" name="remember" value="1" checked class="w-4 h-4 rounded border-slate-300 text-blue-600">
                <span>{{ $tr['remember'] }}</span>
            </label>

            <button type="submit" class="w-full h-12 rounded-xl bg-blue-600 hover:bg-blue-700 text-white font-black text-sm transition border border-blue-600 cursor-pointer">
                {{ $tr['submit'] }}
            </button>
        </form>

        <div class="mt-6 pt-5 border-t border-slate-100 text-center">
            <a href="/{{ $loc }}" class="text-xs font-bold text-slate-500 hover:text-blue-600 transition">
                {{ $tr['back'] }}
            </a>
        </div>
    </div>
</body>
</html>
