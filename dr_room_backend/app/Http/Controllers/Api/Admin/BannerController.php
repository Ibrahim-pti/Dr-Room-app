<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\Banner;
use App\Models\Transaction;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Stichoza\GoogleTranslate\GoogleTranslate;

class BannerController extends Controller
{
    public function index(Request $request)
    {
        $lang = \App\Support\ApiLocale::current($request);
        $statusFilter = trim((string) $request->input('status', 'all')); // all|active|archived
        $dateFilter = trim((string) $request->input('date', ''));
        $weekdayFilter = $request->filled('weekday') ? (int) $request->input('weekday') : null; // 1=Mon .. 7=Sun (ISO-8601)

        $banners = Banner::with('transaction')
            ->orderByDesc('ad_date')
            ->orderByDesc('id')
            ->get()
            ->filter(function (Banner $banner) use ($statusFilter, $dateFilter, $weekdayFilter) {
                $isArchived = $banner->isEffectivelyArchived();
                if ($statusFilter === 'active' && $isArchived) {
                    return false;
                }
                if ($statusFilter === 'archived' && !$isArchived) {
                    return false;
                }

                $eff = $banner->effectiveCarbon();
                if ($dateFilter !== '' && $eff->format('Y-m-d') !== $dateFilter) {
                    return false;
                }
                if ($weekdayFilter !== null && $eff->dayOfWeekIso !== $weekdayFilter) {
                    return false;
                }
                return true;
            })
            ->map(fn (Banner $b) => $this->formatBanner($b, $lang))
            ->values();

        return response()->json($banners);
    }

    public function store(Request $request)
    {
        $request->validate([
            'title' => 'nullable|string|max:255',
            'image' => 'required|image|max:10240',
            'link_url' => 'nullable|url',
            'is_active' => 'boolean',
            'is_archived' => 'boolean',
            'sort_order' => 'integer',
            'ad_date' => 'nullable|date',
            'end_date' => 'nullable|date|after_or_equal:ad_date',
            'price' => 'nullable|numeric|min:0|max:999999999',
            'payment_method' => 'nullable|string|max:50',
            'advertiser_name' => 'nullable|string|max:255',
            'notes' => 'nullable|string|max:1000',
        ]);

        $path = $request->file('image')->store('banners', 'public');

        $title_en = $request->title_en;
        $title_ar = $request->title_ar;
        $title_kmr = $request->title_kmr;
        if ($request->title) {
            try {
                $tr = new GoogleTranslate();
                if (!$title_en) {
                    $title_en = $tr->setTarget('en')->translate($request->title);
                }
                $tr2 = new GoogleTranslate();
                if (!$title_ar) {
                    $title_ar = $tr2->setTarget('ar')->translate($request->title);
                }
                if (!$title_kmr) {
                    $title_kmr = \App\Services\TranslationService::translate($request->title, 'kmr', 'ckb');
                }
            } catch (\Exception $e) {
                \Log::error('Translation error: ' . $e->getMessage());
            }
        }

        $adDate = $request->filled('ad_date')
            ? Carbon::parse((string) $request->input('ad_date'))->format('Y-m-d')
            : now('Asia/Baghdad')->format('Y-m-d');
        $endDate = $request->filled('end_date')
            ? Carbon::parse((string) $request->input('end_date'))->format('Y-m-d')
            : null;
        $price = round((float) ($request->input('price', 0) ?? 0), 2);
        $paymentMethod = Transaction::normalizeMethod($request->input('payment_method'), 'cash');
        $isArchived = $request->boolean('is_archived', false);

        $banner = DB::transaction(function () use (
            $request,
            $path,
            $title_en,
            $title_ar,
            $title_kmr,
            $adDate,
            $endDate,
            $price,
            $paymentMethod,
            $isArchived
        ) {
            $banner = Banner::create([
                'title' => $request->title,
                'title_en' => $title_en,
                'title_ar' => $title_ar,
                'title_kmr' => $title_kmr,
                'image_path' => $path,
                'link_url' => $request->link_url,
                'is_active' => $isArchived ? false : ($request->has('is_active') ? $request->boolean('is_active') : true),
                'is_archived' => $isArchived,
                'archived_at' => $isArchived ? now() : null,
                'sort_order' => (int) ($request->sort_order ?? 0),
                'ad_date' => $adDate,
                'end_date' => $endDate,
                'price' => $price,
                'payment_method' => $paymentMethod,
                'advertiser_name' => $request->filled('advertiser_name') ? trim((string) $request->input('advertiser_name')) : null,
                'notes' => $request->filled('notes') ? trim((string) $request->input('notes')) : null,
                'created_by' => $request->user()?->id,
            ]);

            $banner->syncRevenueTransaction($request->user()?->id);

            return $banner;
        });

        ActivityLog::record('created', $banner, 'ڕیکلام #' . $banner->id . ($price > 0 ? ' (' . number_format($price, 0) . ' د.ع)' : ''));

        return response()->json($this->formatBanner($banner->fresh('transaction'), \App\Support\ApiLocale::current($request)), 201);
    }

    public function show(Request $request, string $id)
    {
        $banner = Banner::with('transaction')->findOrFail($id);
        return response()->json($this->formatBanner($banner, \App\Support\ApiLocale::current($request)));
    }

    public function update(Request $request, string $id)
    {
        $banner = Banner::findOrFail($id);

        $request->validate([
            'title' => 'nullable|string|max:255',
            'image' => 'nullable|image|max:10240',
            'link_url' => 'nullable|url',
            'is_active' => 'boolean',
            'is_archived' => 'boolean',
            'sort_order' => 'integer',
            'ad_date' => 'nullable|date',
            'end_date' => 'nullable|date|after_or_equal:ad_date',
            'price' => 'nullable|numeric|min:0|max:999999999',
            'payment_method' => 'nullable|string|max:50',
            'advertiser_name' => 'nullable|string|max:255',
            'notes' => 'nullable|string|max:1000',
        ]);

        if ($request->hasFile('image')) {
            if ($banner->image_path) {
                Storage::disk('public')->delete($banner->image_path);
            }
            $banner->image_path = $request->file('image')->store('banners', 'public');
        }

        $data = $request->except('image');

        if ($request->has('title') && $request->title && $request->title != $banner->title) {
            try {
                $tr = new GoogleTranslate();
                $data['title_en'] = $request->title_en ?: $tr->setTarget('en')->translate($request->title);
                $tr2 = new GoogleTranslate();
                $data['title_ar'] = $request->title_ar ?: $tr2->setTarget('ar')->translate($request->title);
                $data['title_kmr'] = $request->title_kmr ?: \App\Services\TranslationService::translate($request->title, 'kmr', 'ckb');
            } catch (\Exception $e) {
                \Log::error('Translation error: ' . $e->getMessage());
            }
        }

        if ($request->has('is_archived')) {
            $arch = $request->boolean('is_archived');
            $data['is_archived'] = $arch;
            $data['archived_at'] = $arch ? ($banner->archived_at ?? now()) : null;
            if (!$request->has('is_active')) {
                $data['is_active'] = !$arch;
            }
        }
        if ($request->filled('payment_method')) {
            $data['payment_method'] = Transaction::normalizeMethod($request->input('payment_method'), 'cash');
        }

        DB::transaction(function () use ($banner, $data, $request) {
            $banner->update($data);
            $banner->syncRevenueTransaction($request->user()?->id);
        });

        return response()->json($this->formatBanner($banner->fresh('transaction'), \App\Support\ApiLocale::current($request)));
    }

    public function archive(Request $request, string $id)
    {
        $banner = Banner::findOrFail($id);
        $banner->update([
            'is_archived' => true,
            'is_active' => false,
            'archived_at' => now(),
        ]);

        ActivityLog::record('updated', $banner, 'ئەرشیفکردنی ڕیکلام #' . $banner->id);

        return response()->json($this->formatBanner($banner->fresh('transaction'), \App\Support\ApiLocale::current($request)));
    }

    public function restore(Request $request, string $id)
    {
        $banner = Banner::findOrFail($id);
        $today = now('Asia/Baghdad')->toDateString();
        $updates = [
            'is_archived' => false,
            'is_active' => true,
            'archived_at' => null,
        ];
        if ($banner->end_date !== null && $banner->end_date->format('Y-m-d') < $today) {
            $updates['end_date'] = null;
        }
        $banner->update($updates);

        ActivityLog::record('updated', $banner, 'گەڕاندنەوەی ڕیکلام #' . $banner->id);

        return response()->json($this->formatBanner($banner->fresh('transaction'), \App\Support\ApiLocale::current($request)));
    }

    public function destroy(string $id)
    {
        $banner = Banner::findOrFail($id);

        DB::transaction(function () use ($banner) {
            if ($banner->image_path) {
                Storage::disk('public')->delete($banner->image_path);
            }
            Transaction::where('payable_type', Banner::class)
                ->where('payable_id', $banner->id)
                ->delete();
            $banner->delete();
        });

        return response()->json(null, 204);
    }

    private function formatBanner(Banner $banner, string $lang): array
    {
        $eff = $banner->effectiveCarbon();
        $weekdayNames = match ($lang) {
            'kmr' => [1 => 'دووشەم', 2 => 'سێشەم', 3 => 'چوارشەم', 4 => 'پێنجشەم', 5 => 'ئەینی', 6 => 'شەم', 7 => 'ئێکشەم'],
            'ar' => [1 => 'الإثنين', 2 => 'الثلاثاء', 3 => 'الأربعاء', 4 => 'الخميس', 5 => 'الجمعة', 6 => 'السبت', 7 => 'الأحد'],
            'en' => [1 => 'Monday', 2 => 'Tuesday', 3 => 'Wednesday', 4 => 'Thursday', 5 => 'Friday', 6 => 'Saturday', 7 => 'Sunday'],
            default => [1 => 'دووشەممە', 2 => 'سێشەممە', 3 => 'چوارشەممە', 4 => 'پێنجشەممە', 5 => 'هەینی', 6 => 'شەممە', 7 => 'یەکشەممە'],
        };

        $tx = $banner->transaction;

        return [
            'id' => $banner->id,
            'title' => $banner->title,
            'title_en' => $banner->title_en,
            'title_ar' => $banner->title_ar,
            'title_kmr' => $banner->title_kmr,
            'image_path' => $banner->image_path,
            'image_url' => \App\Models\Order::resolveStorageUrl($banner->image_path),
            'link_url' => $banner->link_url,
            'is_active' => (bool) $banner->is_active,
            'is_archived' => (bool) $banner->is_archived,
            'is_effectively_archived' => $banner->isEffectivelyArchived(),
            'archived_at' => $banner->archived_at?->toIso8601String(),
            'sort_order' => (int) ($banner->sort_order ?? 0),
            'ad_date' => $banner->ad_date?->format('Y-m-d') ?? $eff->format('Y-m-d'),
            'end_date' => $banner->end_date?->format('Y-m-d'),
            'weekday' => $eff->dayOfWeekIso,
            'weekday_label' => $weekdayNames[$eff->dayOfWeekIso] ?? '',
            'price' => (float) ($banner->price ?? 0),
            'payment_method' => (string) ($banner->payment_method ?? 'cash'),
            'advertiser_name' => $banner->advertiser_name,
            'notes' => $banner->notes,
            'transaction_id' => $tx?->id,
            'transaction_reference' => $tx?->reference,
            'created_at' => $banner->created_at?->toIso8601String(),
            'updated_at' => $banner->updated_at?->toIso8601String(),
        ];
    }
}
