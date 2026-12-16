<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class PharmacyOffer extends Model
{
    use HasFactory;

    protected $fillable = [
        'user_id',
        'title',
        'title_ar',
        'title_en',
        'title_kmr',
        'promo_code',
        'description',
        'description_ar',
        'description_en',
        'description_kmr',
        'discount_percentage',
        'image_path',
        'is_active',
        'start_date',
        'end_date',
    ];

    protected $casts = [
        'start_date' => 'date',
        'end_date' => 'date',
        'discount_percentage' => 'decimal:2',
        'is_active' => 'boolean',
    ];

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
