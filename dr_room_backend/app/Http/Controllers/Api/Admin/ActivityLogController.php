<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use Carbon\Carbon;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\Request;

class ActivityLogController extends Controller
{
    /** The business operates in Iraq; "a day" means a Baghdad calendar day. */
    private const TIMEZONE = 'Asia/Baghdad';

    /** Hard cap on rows in one PDF export so a huge trail cannot exhaust memory. */
    private const EXPORT_LIMIT = 1500;

    public function index(Request $request)
    {
        $page = $this->filtered($request)
            ->latest()
            ->latest('id')
            ->paginate(max(1, min(200, (int) $request->input('per_page', 50))));

        return response()->json(array_merge($page->toArray(), [
            'summary' => $this->summary($this->filtered($request)),
        ]));
    }

    /**
     * Everything a PDF needs in one call: the filtered rows (newest first),
     * the same summary the screen shows, and the report branding.
     */
    public function export(Request $request)
    {
        $query = $this->filtered($request);
        $summary = $this->summary(clone $query);

        $rows = $query->latest()->latest('id')->limit(self::EXPORT_LIMIT)->get();

        return response()->json([
            'success' => true,
            'data' => [
                'logs' => $rows,
                'summary' => $summary,
                'truncated' => $summary['total'] > $rows->count(),
                'filters' => [
                    'action' => $request->input('action'),
                    'search' => $request->input('search'),
                    'from' => $request->input('from'),
                    'to' => $request->input('to'),
                ],
                'branding' => \App\Services\ReportBrandingService::get(),
                'generated_at' => now(self::TIMEZONE)->format('Y-m-d H:i'),
            ],
        ]);
    }

    private function filtered(Request $request): Builder
    {
        $query = ActivityLog::query();

        if ($request->filled('action')) {
            $query->where('action', $request->action);
        }

        if ($request->filled('user_id')) {
            $query->where('user_id', $request->user_id);
        }

        if ($request->filled('search')) {
            $term = '%' . $request->search . '%';
            $query->where(fn ($q) => $q
                ->where('user_name', 'like', $term)
                ->orWhere('subject_label', 'like', $term));
        }

        if ($from = $this->parseDay($request->input('from'))) {
            $query->where('created_at', '>=', $from->copy()->startOfDay()->utc());
        }

        if ($to = $this->parseDay($request->input('to'))) {
            $query->where('created_at', '<=', $to->copy()->endOfDay()->utc());
        }

        return $query;
    }

    private function parseDay(mixed $value): ?Carbon
    {
        if (!is_string($value) || !preg_match('/^\d{4}-\d{2}-\d{2}$/', $value)) {
            return null;
        }

        try {
            return Carbon::createFromFormat('Y-m-d', $value, self::TIMEZONE);
        } catch (\Throwable) {
            return null;
        }
    }

    /** @return array{total:int, staff:int, by_action: array<string,int>} */
    private function summary(Builder $query): array
    {
        $byAction = (clone $query)
            ->selectRaw('action, COUNT(*) as aggregate')
            ->groupBy('action')
            ->pluck('aggregate', 'action')
            ->map(fn ($n) => (int) $n)
            ->all();

        $staff = (clone $query)
            ->whereNotNull('user_name')
            ->distinct()
            ->count('user_name');

        return [
            'total' => (int) array_sum($byAction),
            'staff' => (int) $staff,
            'by_action' => $byAction,
        ];
    }
}
