<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class HrAttendance extends Model
{
    use HasFactory;

    protected $fillable = [
        'hr_staff_id',
        'work_date',
        'check_in_at',
        'check_out_at',
        'status',
        'verification_method',
        'check_in_lat',
        'check_in_lng',
        'check_out_lat',
        'check_out_lng',
        'check_in_ip',
        'check_out_ip',
        'overtime_minutes',
        'notes',
        'recorded_by',
    ];

    protected $casts = [
        'work_date' => 'date:Y-m-d',
        'check_in_at' => 'datetime',
        'check_out_at' => 'datetime',
        'check_in_lat' => 'float',
        'check_in_lng' => 'float',
        'check_out_lat' => 'float',
        'check_out_lng' => 'float',
        'overtime_minutes' => 'integer',
    ];

    public function staff()
    {
        return $this->belongsTo(HrStaffMember::class, 'hr_staff_id');
    }
}
