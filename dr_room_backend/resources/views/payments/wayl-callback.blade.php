<!DOCTYPE html>
<html lang="ckb" dir="rtl">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>DrRoom — پشتڕاستکردنەوەی پارەدان</title>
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
        <h1>پارەدانەکەت بە سەرکەوتوویی پشتڕاستکرایەوە</h1>
        <p>دەتوانیت بگەڕێیتەوە ناو ئەپی DrRoom، داواکارییەکەت خۆکارانە تۆمار دەکرێت.</p>
    @elseif($status === 'failed')
        <h1>پرۆسەی پارەدان تەواو نەکرا</h1>
        <p>دەتوانیت بگەڕێیتەوە ناو ئەپەکە و دووبارە هەوڵ بدەیتەوە یان شێوازێکی تر هەڵبژێریت.</p>
    @else
        <h1>چاوەڕوانی پشتڕاستکردنەوەی پارەدانین...</h1>
        <p>تکایە چەند چرکەیەک چاوەڕوانبە تا ئەپی DrRoom دۆخی پارەدانەکە وەردەگرێت.</p>
    @endif

    @if(!empty($reference))
        <div class="ref" dir="ltr">{{ $reference }}</div>
    @endif
</div>
</body>
</html>
