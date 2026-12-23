@extends('pharmacy.layouts.app')

@section('content')
<div class="fade-up">
    <!-- Welcome Section -->
    <div style="background: linear-gradient(135deg, #0d9488 0%, #0f766e 100%); border-radius: 20px; padding: 28px 24px; color: white; display: flex; align-items: center; justify-content: space-between; flex-wrap: wrap; gap: 16px; margin-bottom: 24px; box-shadow: 0 10px 25px -5px rgba(13, 148, 136, 0.4);">
        <div>
            <h1 style="font-size: 1.5rem; font-weight: 800; margin-bottom: 6px;">بەخێربێیت، سەیدەلە {{ explode(' ', $user->name)[0] }}!</h1>
            <p style="color: #ccfbf1; font-size: 0.95rem; margin: 0;">ئەمڕۆ {{ $todayOrders }} داواکاری نوێمان هەیە.</p>
        </div>
        <div style="background: rgba(255,255,255,0.2); padding: 12px; border-radius: 14px; backdrop-filter: blur(10px);">
            <svg fill="none" stroke="currentColor" viewBox="0 0 24 24" width="36" height="36" style="opacity: 0.9"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="1.5" d="M19.428 15.428a2 2 0 00-1.022-.547l-2.387-.477a6 6 0 00-3.86.517l-.318.158a6 6 0 01-3.86.517L6.05 15.21a2 2 0 00-1.806.547M8 4h8l-1 1v5.172a2 2 0 00.586 1.414l5 5c1.26 1.26.367 3.414-1.415 3.414H4.828c-1.782 0-2.674-2.154-1.414-3.414l5-5A2 2 0 009 10.172V5L8 4z"/></svg>
        </div>
    </div>

    <!-- Quick Stats -->
    <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 20px; margin-bottom: 32px;">
        <div style="background: white; padding: 24px; border-radius: 16px; border: 1px solid #f1f5f9; display: flex; align-items: center; gap: 16px;">
            <div style="width: 54px; height: 54px; border-radius: 14px; background: #f0fdfa; display: flex; align-items: center; justify-content: center; color: #0d9488;">
                <svg fill="none" stroke="currentColor" viewBox="0 0 24 24" width="28" height="28"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M20 7l-8-4-8 4m16 0l-8 4m8-4v10l-8 4m0-10L4 7m8 4v10M4 7v10l8 4"/></svg>
            </div>
            <div>
                <div style="color: #64748b; font-size: 0.85rem; font-weight: 600;">داواکارییە چاوەڕێکراوەکان</div>
                <div style="color: #1e293b; font-size: 1.4rem; font-weight: 700; margin-top: 4px;">{{ $pendingOrders }}</div>
            </div>
        </div>

        <div style="background: white; padding: 24px; border-radius: 16px; border: 1px solid #f1f5f9; display: flex; align-items: center; gap: 16px;">
            <div style="width: 54px; height: 54px; border-radius: 14px; background: #fffbeb; display: flex; align-items: center; justify-content: center; color: #d97706;">
                <svg fill="none" stroke="currentColor" viewBox="0 0 24 24" width="28" height="28"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 8v4l3 3m6-3a9 9 0 11-18 0 9 9 0 0118 0z"/></svg>
            </div>
            <div>
                <div style="color: #64748b; font-size: 0.85rem; font-weight: 600;">داواکارییەکانی ئەمڕۆ</div>
                <div style="color: #1e293b; font-size: 1.4rem; font-weight: 700; margin-top: 4px;">{{ $todayOrders }}</div>
            </div>
        </div>

        <div style="background: white; padding: 24px; border-radius: 16px; border: 1px solid #f1f5f9; display: flex; align-items: center; gap: 16px;">
            <div style="width: 54px; height: 54px; border-radius: 14px; background: #eff6ff; display: flex; align-items: center; justify-content: center; color: #3b82f6;">
                <svg fill="none" stroke="currentColor" viewBox="0 0 24 24" width="28" height="28"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19.428 15.428a2 2 0 00-1.022-.547l-2.387-.477a6 6 0 00-3.86.517l-.318.158a6 6 0 01-3.86.517L6.05 15.21a2 2 0 00-1.806.547M8 4h8l-1 1v5.172a2 2 0 00.586 1.414l5 5c1.26 1.26.367 3.414-1.415 3.414H4.828c-1.782 0-2.674-2.154-1.414-3.414l5-5A2 2 0 009 10.172V5L8 4z"/></svg>
            </div>
            <div>
                <div style="color: #64748b; font-size: 0.85rem; font-weight: 600;">کۆی دەرمانەکان</div>
                <div style="color: #1e293b; font-size: 1.4rem; font-weight: 700; margin-top: 4px;">{{ $totalMedications }}</div>
            </div>
        </div>

        <div style="background: white; padding: 24px; border-radius: 16px; border: 1px solid #f1f5f9; display: flex; align-items: center; gap: 16px;">
            <div style="width: 54px; height: 54px; border-radius: 14px; background: #fef2f2; display: flex; align-items: center; justify-content: center; color: #ef4444;">
                <svg fill="none" stroke="currentColor" viewBox="0 0 24 24" width="28" height="28"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 9v2m0 4h.01m-6.938 4h13.856c1.54 0 2.502-1.667 1.732-3L13.732 4c-.77-1.333-2.694-1.333-3.464 0L3.34 16c-.77 1.333.192 3 1.732 3z"/></svg>
            </div>
            <div>
                <div style="color: #64748b; font-size: 0.85rem; font-weight: 600;">دەرمانی کەمبووەوە</div>
                <div style="color: #1e293b; font-size: 1.4rem; font-weight: 700; margin-top: 4px;">{{ $lowStockItems }}</div>
            </div>
        </div>

        <a href="{{ route('pharmacy.reviews.index') }}" style="text-decoration: none; background: white; padding: 24px; border-radius: 16px; border: 1px solid #f1f5f9; display: flex; align-items: center; gap: 16px;">
            <div style="width: 54px; height: 54px; border-radius: 14px; background: #fef3c7; display: flex; align-items: center; justify-content: center; color: #d97706;">
                <svg fill="none" stroke="currentColor" viewBox="0 0 24 24" width="28" height="28"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M11.049 2.927c.3-.921 1.603-.921 1.902 0l1.519 4.674a1 1 0 00.95.69h4.915c.969 0 1.371 1.24.588 1.81l-3.976 2.888a1 1 0 00-.363 1.118l1.518 4.674c.3.922-.755 1.688-1.538 1.118l-3.976-2.888a1 1 0 00-1.176 0l-3.976 2.888c-.783.57-1.838-.197-1.538-1.118l1.518-4.674a1 1 0 00-.363-1.118l-3.976-2.888c-.784-.57-.38-1.81.588-1.81h4.914a1 1 0 00.951-.69l1.519-4.674z"/></svg>
            </div>
            <div>
                <div style="color: #64748b; font-size: 0.85rem; font-weight: 600;">هەڵسەنگاندن و فیدباک</div>
                <div style="color: #1e293b; font-size: 1.4rem; font-weight: 700; margin-top: 4px;" dir="ltr">{{ number_format($rating ?? 5.0, 1) }} ★ ({{ $totalReviews ?? 0 }})</div>
            </div>
        </a>
    </div>
</div>
@endsection
