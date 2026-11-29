<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class Transaction extends Model
{
    protected $guarded = [];

    protected $casts = [
        'amount'  => 'decimal:2',
        'meta'    => 'array',
        'paid_at' => 'datetime',
    ];

    public const STATUS_LABELS = [
        'pending'   => 'چاوەڕوان',
        'completed' => 'سەرکەوتوو',
        'failed'    => 'شکستخواردوو',
        'refunded'  => 'گەڕێندراوە',
    ];

    public const METHOD_LABELS = [
        'cash'     => 'کاش',
        'card'     => 'کارت',
        'wallet'   => 'جزدان',
        'fib'      => 'FIB',
        'fastpay'  => 'FastPay',
        'zaincash' => 'ZainCash',
        'qi_card'  => 'Qi Card',
        'wayl'     => 'Wayl Online',
    ];

    /**
     * Normalize UI/gateway payment method labels into canonical database method keys.
     */
    public static function normalizeMethod(?string $raw, string $default = 'cash'): string
    {
        $val = strtolower(trim((string) $raw));
        if ($val === '') {
            return $default;
        }
        if (str_contains($val, 'fib')) {
            return 'fib';
        }
        if (str_contains($val, 'fastpay')) {
            return 'fastpay';
        }
        if (str_contains($val, 'zain')) {
            return 'zaincash';
        }
        if (str_contains($val, 'qi')) {
            return 'qi_card';
        }
        if (str_contains($val, 'wayl') || str_contains($val, 'online')) {
            return 'wayl';
        }
        if (str_contains($val, 'card') || str_contains($val, 'visa') || str_contains($val, 'master')) {
            return 'card';
        }
        if (str_contains($val, 'wallet')) {
            return 'wallet';
        }

        return $default;
    }

    public function user()
    {
        return $this->belongsTo(User::class);
    }

    public function payable()
    {
        return $this->morphTo();
    }

    public function scopeCompleted($query)
    {
        return $query->where('status', 'completed');
    }
}
