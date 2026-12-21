<?php

namespace App\Models;

use App\Models\Concerns\LogsActivity;
use Carbon\Carbon;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class AppNotification extends Model
{
    use HasFactory, LogsActivity;

    protected $fillable = [
        'title',
        'title_en',
        'title_ar',
        'title_kmr',
        'message',
        'message_en',
        'message_ar',
        'message_kmr',
        'type',
        'notification_date',
        'end_date',
        'data',
        'user_id',
        'is_read',
        'is_archived',
        'archived_at',
        'created_by',
        'image_path',
    ];

    protected $casts = [
        'is_read' => 'boolean',
        'is_archived' => 'boolean',
        'archived_at' => 'datetime',
        'notification_date' => 'date:Y-m-d',
        'end_date' => 'date:Y-m-d',
        'data' => 'array',
    ];

    public function user()
    {
        return $this->belongsTo(User::class);
    }

    public function creator()
    {
        return $this->belongsTo(User::class, 'created_by');
    }

    public function scopeActiveVisible(Builder $query): Builder
    {
        $today = now('Asia/Baghdad')->toDateString();

        return $query
            ->where(function (Builder $q) {
                $q->where('is_archived', false)->orWhereNull('is_archived');
            })
            ->where(function (Builder $q) use ($today) {
                $q->whereNull('end_date')->orWhereDate('end_date', '>=', $today);
            });
    }

    public function isEffectivelyArchived(): bool
    {
        if ($this->is_archived) {
            return true;
        }
        if ($this->end_date !== null) {
            $today = now('Asia/Baghdad')->startOfDay();
            return Carbon::parse($this->end_date)->startOfDay()->lt($today);
        }
        return false;
    }

    public function effectiveCarbon(): Carbon
    {
        if ($this->notification_date !== null) {
            return Carbon::parse($this->notification_date->format('Y-m-d'), 'Asia/Baghdad');
        }
        if ($this->created_at !== null) {
            return Carbon::parse($this->created_at)->timezone('Asia/Baghdad');
        }
        return now('Asia/Baghdad');
    }
}
