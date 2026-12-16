<?php

namespace App\Models;

use App\Models\Concerns\LogsActivity;

use Illuminate\Database\Eloquent\Model;

class Lab extends Model
{
    use LogsActivity;

    protected $guarded = [];

    protected $appends = ['name', 'name_kmr', 'name_ar', 'name_en'];

    public function getNameAttribute()
    {
        return $this->user->name ?? null;
    }

    public function getNameKmrAttribute()
    {
        return $this->user->name_kmr ?? ($this->user->name ?? null);
    }

    public function getNameArAttribute()
    {
        return $this->user->name_ar ?? ($this->user->name ?? null);
    }

    public function getNameEnAttribute()
    {
        return $this->user->name_en ?? ($this->user->name ?? null);
    }

    protected $casts = [
        'available_days' => 'array',
        'rating' => 'decimal:1',
        'is_approved' => 'boolean',
        'home_sample_collection' => 'boolean',
    ];

    public function user()
    {
        return $this->belongsTo(User::class);
    }

    public function tests()
    {
        return $this->hasMany(LabTest::class);
    }

    public function packages()
    {
        return $this->hasMany(LabPackage::class);
    }

    public function reviews()
    {
        return $this->hasMany(LabReview::class);
    }

    public function recalculateRating()
    {
        $avg = $this->reviews()->avg('rating');
        $count = $this->reviews()->count();

        $this->update([
            'rating' => $avg ? round($avg, 1) : 5.0,
            'total_reviews' => $count,
        ]);
    }
}
