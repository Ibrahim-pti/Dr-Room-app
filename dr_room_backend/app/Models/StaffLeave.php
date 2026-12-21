<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Carbon;

class StaffLeave extends Model
{
    use HasFactory;

    protected $fillable = [
        'user_id',
        'provider_type',
        'leave_date',
        'end_date',
        'leave_type',
        'reason',
        'status',
        'reviewed_by',
        'reviewed_at',
        'admin_note',
    ];

    protected $casts = [
        'leave_date' => 'date:Y-m-d',
        'end_date' => 'date:Y-m-d',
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

    public function toSummaryArray(bool $includeStaff = false): array
    {
        $data = [
            'id' => $this->id,
            'user_id' => $this->user_id,
            'provider_type' => $this->provider_type,
            'leave_date' => $this->leave_date?->toDateString(),
            'end_date' => $this->end_date?->toDateString(),
            'leave_type' => $this->leave_type,
            'reason' => $this->reason,
            'status' => $this->status,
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
