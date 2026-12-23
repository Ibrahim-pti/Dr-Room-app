<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class HrStaffMember extends Model
{
    use HasFactory;

    protected $fillable = [
        'user_id',
        'full_name',
        'phone',
        'job_title',
        'department',
        'base_salary',
        'overtime_hourly_rate',
        'monthly_bonus_default',
        'shift_start',
        'shift_end',
        'late_grace_minutes',
        'is_active',
        'notes',
        'created_by',
    ];

    protected $casts = [
        'base_salary' => 'float',
        'overtime_hourly_rate' => 'float',
        'monthly_bonus_default' => 'float',
        'late_grace_minutes' => 'integer',
        'is_active' => 'boolean',
    ];

    public function user()
    {
        return $this->belongsTo(User::class, 'user_id');
    }

    public function attendances()
    {
        return $this->hasMany(HrAttendance::class, 'hr_staff_id');
    }

    public function adjustments()
    {
        return $this->hasMany(HrSalaryAdjustment::class, 'hr_staff_id');
    }

    public function payrolls()
    {
        return $this->hasMany(HrPayroll::class, 'hr_staff_id');
    }
}
