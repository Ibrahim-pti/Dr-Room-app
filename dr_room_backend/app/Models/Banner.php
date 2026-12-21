<?php

namespace App\Models;

use App\Models\Concerns\LogsActivity;
use Carbon\Carbon;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Banner extends Model
{
    use HasFactory, LogsActivity;

    protected $fillable = [
        'title',
        'title_en',
        'title_ar',
        'title_kmr',
        'image_path',
        'link_url',
        'is_active',
        'is_archived',
        'archived_at',
        'sort_order',
        'ad_date',
        'end_date',
        'price',
        'payment_method',
        'advertiser_name',
        'notes',
        'created_by',
    ];

    protected $casts = [
        'is_active' => 'boolean',
        'is_archived' => 'boolean',
        'archived_at' => 'datetime',
        'sort_order' => 'integer',
        'ad_date' => 'date:Y-m-d',
        'end_date' => 'date:Y-m-d',
        'price' => 'float',
    ];

    public function creator()
    {
        return $this->belongsTo(User::class, 'created_by');
    }

    public function transaction()
    {
        return $this->morphOne(Transaction::class, 'payable');
    }

    public function scopeActiveVisible(Builder $query): Builder
    {
        $today = now('Asia/Baghdad')->toDateString();

        return $query
            ->where('is_active', true)
            ->where(function (Builder $q) {
                $q->where('is_archived', false)->orWhereNull('is_archived');
            })
            ->where(function (Builder $q) use ($today) {
                $q->whereNull('end_date')->orWhereDate('end_date', '>=', $today);
            });
    }

    public function isEffectivelyArchived(): bool
    {
        if ($this->is_archived || !$this->is_active) {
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
        if ($this->ad_date !== null) {
            return Carbon::parse($this->ad_date->format('Y-m-d'), 'Asia/Baghdad');
        }
        if ($this->created_at !== null) {
            return Carbon::parse($this->created_at)->timezone('Asia/Baghdad');
        }
        return now('Asia/Baghdad');
    }

    /**
     * Create, update, or remove the completed general-accounting Transaction for this banner's price.
     */
    public function syncRevenueTransaction(?int $actorUserId = null): ?Transaction
    {
        $amount = round((float) ($this->price ?? 0), 2);
        $existing = Transaction::where('payable_type', self::class)
            ->where('payable_id', $this->id)
            ->first();

        if ($amount <= 0) {
            if ($existing) {
                $existing->delete();
            }
            return null;
        }

        $method = Transaction::normalizeMethod($this->payment_method, 'cash');
        $adDate = $this->ad_date ? $this->ad_date->format('Y-m-d') : ($this->created_at?->timezone('Asia/Baghdad')->format('Y-m-d') ?? now('Asia/Baghdad')->format('Y-m-d'));
        $paidAt = $this->ad_date
            ? Carbon::parse($adDate . ' ' . ($this->created_at?->timezone('Asia/Baghdad')->format('H:i:s') ?? '12:00:00'), 'Asia/Baghdad')->utc()
            : ($this->created_at ?? now());

        $titleText = trim((string) ($this->advertiser_name ?: $this->title ?: ('#' . $this->id)));
        $desc = 'داهاتی ڕیکلام: ' . $titleText;
        $meta = [
            'type' => 'banner_ad',
            'banner_id' => $this->id,
            'ad_date' => $adDate,
            'end_date' => $this->end_date?->format('Y-m-d'),
            'advertiser_name' => $this->advertiser_name,
        ];

        if ($existing) {
            $existing->update([
                'user_id' => $existing->user_id ?? $actorUserId ?? $this->created_by,
                'amount' => $amount,
                'currency' => 'IQD',
                'status' => 'completed',
                'method' => $method,
                'description' => $desc,
                'paid_at' => $paidAt,
                'meta' => array_merge($existing->meta ?? [], $meta),
            ]);
            return $existing;
        }

        $ref = 'ADV-' . str_replace('-', '', $adDate) . '-' . str_pad((string) $this->id, 4, '0', STR_PAD_LEFT);

        return Transaction::create([
            'reference' => $ref,
            'user_id' => $actorUserId ?? $this->created_by,
            'amount' => $amount,
            'currency' => 'IQD',
            'status' => 'completed',
            'method' => $method,
            'description' => $desc,
            'payable_type' => self::class,
            'payable_id' => $this->id,
            'paid_at' => $paidAt,
            'meta' => $meta,
        ]);
    }
}
