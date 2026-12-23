<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Carbon;

class StaffLeave extends Model
{
    use HasFactory;

    public const CATEGORIES = ['regular', 'sick', 'emergency', 'shift_swap', 'absent'];

    protected $fillable = [
        'user_id',
        'provider_type',
        'leave_date',
        'start_time',
        'end_date',
        'end_time',
        'leave_type',
        'leave_category',
        'reason',
        'attachment_path',
        'status',
        'is_paid',
        'deduction_amount',
        'reviewed_by',
        'reviewed_at',
        'admin_note',
    ];

    protected $casts = [
        'leave_date' => 'date:Y-m-d',
        'end_date' => 'date:Y-m-d',
        'is_paid' => 'boolean',
        'deduction_amount' => 'float',
        'reviewed_at' => 'datetime',
    ];

    public function user()
    {
        return $this->belongsTo(User::class, 'user_id');
    }

    public function reviewer()
    {
        return $this->belongsTo(User::class, 'reviewed_by');
    }

    public function scopeCoveringDate(Builder $query, \Carbon\CarbonInterface|string $date): Builder
    {
        $day = $date instanceof \Carbon\CarbonInterface ? $date->toDateString() : trim($date);
        return $query->whereDate('leave_date', '<=', $day)
            ->whereDate('end_date', '>=', $day);
    }

    public function coversDateString(string $dateStr): bool
    {
        $start = $this->leave_date?->toDateString();
        $end = $this->end_date?->toDateString();
        if (!$start || !$end) {
            return false;
        }
        return $start <= $dateStr && $end >= $dateStr;
    }

    public function coversDateTime(\Carbon\CarbonInterface $localDt): bool
    {
        $startDate = $this->leave_date?->toDateString();
        $endDate = $this->end_date?->toDateString();
        if (!$startDate || !$endDate) {
            return false;
        }
        $sTime = substr(trim((string) ($this->start_time ?: '00:00')), 0, 5);
        $eTime = substr(trim((string) ($this->end_time ?: '23:59')), 0, 5);
        try {
            $startAt = \Carbon\Carbon::parse("{$startDate} {$sTime}:00", $localDt->getTimezone());
            $endAt = \Carbon\Carbon::parse("{$endDate} {$eTime}:59", $localDt->getTimezone());
            return $localDt->greaterThanOrEqualTo($startAt) && $localDt->lessThanOrEqualTo($endAt);
        } catch (\Throwable) {
            return $this->coversDateString($localDt->toDateString());
        }
    }

    public function toSummaryArray(bool $includeStaff = false): array
    {
        $attachmentUrl = $this->attachment_path
            ? Order::resolveStorageUrl((string) $this->attachment_path)
            : null;

        $data = [
            'id' => $this->id,
            'user_id' => $this->user_id,
            'provider_type' => $this->provider_type,
            'leave_date' => $this->leave_date?->toDateString(),
            'start_time' => $this->start_time ?: '00:00',
            'end_date' => $this->end_date?->toDateString(),
            'end_time' => $this->end_time ?: '23:59',
            'leave_type' => $this->leave_type,
            'leave_category' => $this->leave_category ?: ($this->leave_type === 'absent' ? 'absent' : 'regular'),
            'reason' => $this->reason,
            'attachment_path' => $this->attachment_path,
            'attachment_url' => $attachmentUrl,
            'status' => $this->status,
            'is_paid' => $this->is_paid ?? ($this->leave_type !== 'absent'),
            'deduction_amount' => (float) ($this->deduction_amount ?? 0),
            'admin_note' => $this->admin_note,
            'reviewed_at' => $this->reviewed_at?->toIso8601String(),
            'created_at' => $this->created_at?->toIso8601String(),
        ];

        if ($includeStaff) {
            $data['staff_name'] = $this->user?->name;
            $data['staff_phone'] = $this->user?->phone;
        }

        return $data;
    }
}
