<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class HrSalaryAdjustment extends Model
{
    use HasFactory;

    protected $fillable = [
        'hr_staff_id',
        'month',
        'type',
        'amount',
        'entry_date',
        'note',
        'created_by',
    ];

    protected $casts = [
        'amount' => 'float',
        'entry_date' => 'date:Y-m-d',
    ];

    public function staff()
    {
        return $this->belongsTo(HrStaffMember::class, 'hr_staff_id');
    }
}
