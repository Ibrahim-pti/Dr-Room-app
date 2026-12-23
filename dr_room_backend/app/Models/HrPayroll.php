<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class HrPayroll extends Model
{
    use HasFactory;

    protected $fillable = [
        'hr_staff_id',
        'month',
        'base_salary',
        'overtime_minutes',
        'overtime_hours',
        'overtime_amount',
        'bonus_amount',
        'advance_amount',
        'absence_days',
        'absence_deduction',
        'net_salary',
        'status',
        'paid_at',
        'expense_id',
        'paid_by',
        'notes',
    ];

    protected $casts = [
        'base_salary' => 'float',
        'overtime_minutes' => 'integer',
        'overtime_hours' => 'float',
        'overtime_amount' => 'float',
        'bonus_amount' => 'float',
        'advance_amount' => 'float',
        'absence_days' => 'integer',
        'absence_deduction' => 'float',
        'net_salary' => 'float',
        'paid_at' => 'datetime',
    ];

    public function staff()
    {
        return $this->belongsTo(HrStaffMember::class, 'hr_staff_id');
    }

    public function expense()
    {
        return $this->belongsTo(Expense::class, 'expense_id');
    }
}
