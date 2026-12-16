<!DOCTYPE html>
@php
    $appLocale = \App\Support\ApiLocale::normalize(request()->query('lang') ?? app()->getLocale());
    $isRtl = $appLocale !== 'en';
    $t = [
        'title' => \App\Support\ApiLocale::pick([
            'ckb' => 'DrRoom — پشتڕاستکردنەوەی پارەدان',
            'kmr' => 'DrRoom — پشتڕاستکرنا پارەدانێ',
            'ar' => 'DrRoom — تأكيد الدفع',
            'en' => 'DrRoom — Payment Verification',
        ], $appLocale),
        'ok_h1' => \App\Support\ApiLocale::pick([
            'ckb' => 'پارەدانەکەت بە سەرکەوتوویی پشتڕاستکرایەوە',
            'kmr' => 'پارەدانا تە ب سەرکەفتی هاتە پشتڕاستکرن',
            'ar' => 'تم تأكيد عملية الدفع بنجاح',
            'en' => 'Payment Verified Successfully',
        ], $appLocale),
        'ok_p' => \App\Support\ApiLocale::pick([
            'ckb' => 'دەتوانیت بگەڕێیتەوە ناو ئەپی DrRoom، داواکارییەکەت خۆکارانە تۆمار دەکرێت.',
            'kmr' => 'دشێی بزڤڕی ناڤ ئەپا DrRoom، داخوازا تە خۆکار دهێتە تۆمارکرن.',
            'ar' => 'يمكنك العودة إلى تطبيق DrRoom، وسيتم تسجيل طلبك تلقائياً.',
            'en' => 'You can return to the DrRoom app; your order will be recorded automatically.',
        ], $appLocale),
        'fail_h1' => \App\Support\ApiLocale::pick([
            'ckb' => 'پرۆسەی پارەدان تەواو نەکرا',
            'kmr' => 'پرۆسا پارەدانێ ب دویماهی نەهات',
            'ar' => 'لم تكتمل عملية الدفع',
            'en' => 'Payment Was Not Completed',
        ], $appLocale),
        'fail_p' => \App\Support\ApiLocale::pick([
            'ckb' => 'دەتوانیت بگەڕێیتەوە ناو ئەپەکە و دووبارە هەوڵ بدەیتەوە یان شێوازێکی تر هەڵبژێریت.',
            'kmr' => 'دشێی بزڤڕی ناڤ ئەپێ و دووبارە هەول بدەی یان شێوازەکێ دی هەلبژێری.',
            'ar' => 'يمكنك العودة إلى التطبيق والمحاولة مرة أخرى أو اختيار طريقة دفع أخرى.',
            'en' => 'You can return to the app and try again or choose another payment method.',
        ], $appLocale),
        'wait_h1' => \App\Support\ApiLocale::pick([
            'ckb' => 'چاوەڕوانی پشتڕاستکردنەوەی پارەدانین...',
            'kmr' => 'ل هێڤیا پشتڕاستکرنا پارەدانێین...',
            'ar' => 'بانتظار تأكيد الدفع...',
            'en' => 'Waiting for payment confirmation...',
        ], $appLocale),
        'wait_p' => \App\Support\ApiLocale::pick([
            'ckb' => 'تکایە چەند چرکەیەک چاوەڕوانبە تا ئەپی DrRoom دۆخی پارەدانەکە وەردەگرێت.',
            'kmr' => 'هیڤیە چەند چرکەیان چاڤەڕێ بە هەتا ئەپا DrRoom ڕەوشا پارەدانێ وەردگریت.',
            'ar' => 'يرجى الانتظار بضع ثوانٍ حتى يستلم تطبيق DrRoom حالة الدفع.',
            'en' => 'Please wait a few seconds while the DrRoom app receives the payment status.',
        ], $appLocale),
    ];
@endphp
<html lang="{{ $appLocale }}" dir="{{ $isRtl ? 'rtl' : 'ltr' }}">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>{{ $t['title'] }}</title>
    <style>
        body {
            margin: 0;
            min-height: 100vh;
            display: flex;
            align-items: center;
            justify-content: center;
            padding: 20px;
            background: #F6F8FC;
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
            color: #0F172A;
        }
        .card {
            width: 100%;
            max-width: 420px;
            background: #FFFFFF;
            border: 1px solid #E2E8F0;
            border-radius: 24px;
            padding: 28px 24px;
            text-align: center;
            box-shadow: 0 12px 32px rgba(15, 23, 42, 0.06);
        }
        .badge {
            width: 64px;
            height: 64px;
            margin: 0 auto 16px;
            border-radius: 9999px;
            background: #EFF6FF;
            color: #2563EB;
            display: flex;
            align-items: center;
            justify-content: center;
            font-size: 30px;
            font-weight: 800;
        }
        .badge.ok {
            background: #DCFCE7;
            color: #16A34A;
        }
        .badge.fail {
            background: #FEE2E2;
            color: #DC2626;
        }
        h1 {
            margin: 0 0 8px;
            font-size: 19px;
            font-weight: 800;
        }
        p {
            margin: 0;
            font-size: 13.5px;
            line-height: 1.75;
            color: #475569;
        }
        .ref {
            margin-top: 14px;
            padding: 8px 12px;
            border-radius: 10px;
            background: #F8FAFC;
            border: 1px dashed #CBD5E1;
            font-family: monospace;
            font-size: 12px;
            color: #334155;
            word-break: break-all;
        }
    </style>
</head>
<body>
<div class="card">
    <div class="badge {{ $status === 'completed' ? 'ok' : ($status === 'failed' ? 'fail' : '') }}">
        @if($status === 'completed')
            ✓
        @elseif($status === 'failed')
            ×
        @else
            •
        @endif
    </div>

    @if($status === 'completed')
        <h1>{{ $t['ok_h1'] }}</h1>
        <p>{{ $t['ok_p'] }}</p>
    @elseif($status === 'failed')
        <h1>{{ $t['fail_h1'] }}</h1>
        <p>{{ $t['fail_p'] }}</p>
    @else
        <h1>{{ $t['wait_h1'] }}</h1>
        <p>{{ $t['wait_p'] }}</p>
    @endif

    @if(!empty($reference))
        <div class="ref" dir="ltr">{{ $reference }}</div>
    @endif
</div>
</body>
</html>
