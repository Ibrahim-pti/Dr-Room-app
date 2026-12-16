<?php

namespace App\Models;

use App\Models\Concerns\LogsActivity;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Medication extends Model
{
    use HasFactory, LogsActivity;

    protected $fillable = [
        'user_id',
        'name',
        'name_ar',
        'name_en',
        'name_kmr',
        'category',
        'category_ar',
        'category_en',
        'category_kmr',
        'description',
        'description_ar',
        'description_en',
        'description_kmr',
        'price',
        'original_price',
        'discount_percent',
        'badge',
        'badge_ar',
        'badge_en',
        'badge_kmr',
        'dosage_form',
        'dosage_form_ar',
        'dosage_form_en',
        'dosage_form_kmr',
        'stock',
        'image_path',
        'requires_prescription',
        'is_active',
    ];

    protected $casts = [
        'price' => 'decimal:2',
        'original_price' => 'decimal:2',
        'discount_percent' => 'integer',
        'stock' => 'integer',
        'requires_prescription' => 'boolean',
        'is_active' => 'boolean',
    ];

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
