@extends('pharmacy.layouts.app')
@section('header_title', 'هەڵسەنگاندن و فیدباکەکان')

@section('content')
<div class="fade-up" style="display:flex;flex-direction:column;gap:24px;">
    <div style="background:#fff;border-radius:16px;border:1px solid #e2e8f0;padding:24px;display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:16px;">
        <div>
            <h2 style="font-size:1.25rem;font-weight:800;color:#0f172a;margin:0 0 6px;">هەڵسەنگاندن و فیدباکەکانی نەخۆش</h2>
            <p style="font-size:0.85rem;color:#64748b;margin:0;">هەموو ئەو ئەستێرە و سەرنجانەی نەخۆش لە ئەپڵیکەیشنەوە بۆ دەرمانخانەکەت ناردوویەتی.</p>
        </div>
        <div style="padding:8px 16px;background:#fef3c7;color:#b45309;border-radius:12px;font-weight:800;font-size:0.85rem;">
            تێکڕا: {{ number_format($rating, 1) }} ★ ({{ number_format($totalReviews) }})
        </div>
    </div>

    <div style="display:grid;grid-template-columns:1fr 2fr;gap:20px;">
        <div style="background:linear-gradient(135deg,#0d9488 0%,#0f766e 100%);border-radius:16px;padding:28px;color:#fff;text-align:center;display:flex;flex-direction:column;align-items:center;justify-content:center;">
            <div style="font-size:3rem;font-weight:900;line-height:1.1;" dir="ltr">{{ number_format($rating, 1) }}</div>
            <div style="margin:10px 0;font-size:1.25rem;letter-spacing:2px;">
                @for($i = 1; $i <= 5; $i++)
                    <span style="color:{{ $i <= round($rating) ? '#fde047' : 'rgba(255,255,255,0.35)' }};">★</span>
                @endfor
            </div>
            <div style="font-size:0.85rem;color:#ccfbf1;font-weight:600;">لە کۆی {{ number_format($totalReviews) }} هەڵسەنگاندن</div>
        </div>

        <div style="background:#fff;border-radius:16px;border:1px solid #e2e8f0;padding:24px;display:flex;flex-direction:column;justify-content:center;gap:10px;">
            @foreach(range(5, 1) as $star)
                @php $b = $breakdown[$star] ?? ['count' => 0, 'percentage' => 0]; @endphp
                <div style="display:flex;align-items:center;gap:12px;font-size:0.82rem;">
                    <span style="width:42px;font-weight:800;color:#334155;" dir="ltr">{{ $star }} ★</span>
                    <div style="flex:1;height:10px;background:#f1f5f9;border-radius:999px;overflow:hidden;">
                        <div style="height:100%;background:#f59e0b;border-radius:999px;width:{{ $b['percentage'] }}%;"></div>
                    </div>
                    <span style="width:70px;text-align:left;color:#64748b;font-weight:700;" dir="ltr">{{ $b['count'] }} ({{ $b['percentage'] }}%)</span>
                </div>
            @endforeach
        </div>
    </div>

    <div style="background:#fff;border-radius:16px;border:1px solid #e2e8f0;overflow:hidden;">
        <div style="padding:18px 24px;border-bottom:1px solid #f1f5f9;display:flex;justify-content:space-between;align-items:center;">
            <h3 style="margin:0;font-size:1rem;font-weight:800;color:#0f172a;">لیستی سەرنج و فیدباکەکان</h3>
            <span style="font-size:0.78rem;color:#94a3b8;">نوێترین لە سەرەوە</span>
        </div>
        @forelse($reviews as $review)
            <div style="padding:20px 24px;border-bottom:1px solid #f1f5f9;display:flex;flex-direction:column;gap:10px;">
                <div style="display:flex;justify-content:space-between;align-items:center;gap:12px;">
                    <div style="display:flex;align-items:center;gap:12px;">
                        <div style="width:40px;height:40px;border-radius:50%;background:#f0fdfa;color:#0d9488;display:flex;align-items:center;justify-content:center;font-weight:800;">
                            {{ mb_substr($review->user?->name ?? 'ن', 0, 1) }}
                        </div>
                        <div>
                            <div style="font-weight:700;color:#0f172a;font-size:0.9rem;">{{ $review->user?->name ?? 'نەخۆش' }}</div>
                            <div style="font-size:0.75rem;color:#94a3b8;">{{ $review->created_at?->diffForHumans() }}</div>
                        </div>
                    </div>
                    <div style="background:#fef3c7;color:#b45309;padding:4px 12px;border-radius:10px;font-weight:800;font-size:0.82rem;" dir="ltr">
                        {{ number_format((float) $review->rating, 1) }} ★
                    </div>
                </div>
                @if($review->comment)
                    <div style="background:#f8fafc;border:1px solid #f1f5f9;border-radius:12px;padding:12px 14px;font-size:0.85rem;color:#334155;line-height:1.6;">
                        {{ $review->comment }}
                    </div>
                @else
                    <div style="font-size:0.78rem;color:#94a3b8;">(تەنها ئەستێرەی داوە بە بێ نووسینی فیدباک)</div>
                @endif
            </div>
        @empty
            <div style="padding:48px 24px;text-align:center;color:#94a3b8;">
                <div style="font-weight:700;font-size:0.95rem;color:#475569;">هێشتا هیچ هەڵسەنگاندنێک تۆمار نەکراوە</div>
                <div style="font-size:0.8rem;margin-top:4px;">کاتێک نەخۆش لە ئەپڵیکەیشنەوە ئەستێرە یان سەرنج دەدات، لێرە دەردەکەوێت.</div>
            </div>
        @endforelse

        @if($reviews->hasPages())
            <div style="padding:16px 24px;background:#f8fafc;">{{ $reviews->links() }}</div>
        @endif
    </div>
</div>
@endsection
