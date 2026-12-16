<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Coupon extends Model
{
    use HasFactory;

    protected $fillable = [
        'code',
        'title',
        'title_ar',
        'title_en',
        'title_kmr',
        'description',
        'description_ar',
        'description_en',
        'description_kmr',
        'discount_type',
        'discount_value',
        'min_order_amount',
        'max_discount_amount',
        'usage_limit',
        'used_count',
        'starts_at',
        'expires_at',
        'is_active',
    ];

    protected $casts = [
        'discount_value' => 'decimal:2',
        'min_order_amount' => 'decimal:2',
        'max_discount_amount' => 'decimal:2',
        'usage_limit' => 'integer',
        'used_count' => 'integer',
        'starts_at' => 'datetime',
        'expires_at' => 'datetime',
        'is_active' => 'boolean',
    ];

    public function isValidFor(float $orderAmount, ?string $locale = null): array
    {
        $lang = \App\Support\ApiLocale::normalize($locale) ?? \App\Support\ApiLocale::current();

        if (!$this->is_active) {
            return [
                'valid' => false,
                'message' => \App\Support\ApiLocale::pick([
                    'ckb' => 'کۆدەکە چالاک نییە',
                    'kmr' => 'کۆد چالاک نینە',
                    'ar'  => 'الرمز غير مفعل',
                    'en'  => 'Promo code is inactive',
                ], $lang),
            ];
        }

        if ($this->starts_at && $this->starts_at->isFuture()) {
            return [
                'valid' => false,
                'message' => \App\Support\ApiLocale::pick([
                    'ckb' => 'کاتی بەکارهێنانی ئەم کۆدە هێشتا دەستی پێنەکردووە',
                    'kmr' => 'دەمێ بکارئینانا ڤێ کۆدێ هێشتا دەستپێنەکریە',
                    'ar'  => 'لم يبدأ وقت استخدام هذا الرمز بعد',
                    'en'  => 'This promo code is not active yet',
                ], $lang),
            ];
        }

        if ($this->expires_at && $this->expires_at->isPast()) {
            return [
                'valid' => false,
                'message' => \App\Support\ApiLocale::pick([
                    'ckb' => 'بەرواری ئەم کۆدە بەسەرچووە',
                    'kmr' => 'مێژووا ڤێ کۆدێ ب سەرڤەچوویە',
                    'ar'  => 'انتهت صلاحية هذا الرمز',
                    'en'  => 'This promo code has expired',
                ], $lang),
            ];
        }

        if ($this->usage_limit !== null && $this->used_count >= $this->usage_limit) {
            return [
                'valid' => false,
                'message' => \App\Support\ApiLocale::pick([
                    'ckb' => 'ژمارەی ڕێگەپێدراوی بەکارهێنانی ئەم کۆدە تەواو بووە',
                    'kmr' => 'ژمارا ڕێپێدای یا بکارئینانا ڤێ کۆدێ تەمام بوو',
                    'ar'  => 'تم الوصول إلى الحد الأقصى لاستخدام هذا الرمز',
                    'en'  => 'This promo code has reached its usage limit',
                ], $lang),
            ];
        }

        if ($orderAmount < $this->min_order_amount) {
            $formattedMin = number_format($this->min_order_amount);
            return [
                'valid' => false,
                'message' => \App\Support\ApiLocale::pick([
                    'ckb' => "کەمترین بڕی داواکاری بۆ ئەم کۆدە بریتییە لە {$formattedMin} دینار",
                    'kmr' => "کێمترین کوژمێ داخازیێ بۆ ڤێ کۆدێ {$formattedMin} دینارە",
                    'ar'  => "الحد الأدنى للطلب لاستخدام هذا الرمز هو {$formattedMin} دينار",
                    'en'  => "Minimum order amount for this code is {$formattedMin} IQD",
                ], $lang),
            ];
        }

        // Calculate discount
        $discount = 0.0;
        if ($this->discount_type === 'percentage') {
            $discount = ($orderAmount * $this->discount_value) / 100.0;
            if ($this->max_discount_amount !== null && $discount > $this->max_discount_amount) {
                $discount = (float) $this->max_discount_amount;
            }
        } else {
            $discount = (float) $this->discount_value;
        }

        if ($discount > $orderAmount) {
            $discount = $orderAmount;
        }

        return [
            'valid' => true,
            'discount' => round($discount, 2),
            'final_amount' => round(max(0, $orderAmount - $discount), 2),
        ];
    }
}

