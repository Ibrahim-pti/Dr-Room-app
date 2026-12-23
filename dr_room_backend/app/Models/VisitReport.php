<?php

namespace App\Models;

use App\Support\ApiLocale;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class VisitReport extends Model
{
    use HasFactory;

    public const STATUSES = ['success', 'partial', 'not_completed'];

    protected $fillable = [
        'order_id',
        'staff_user_id',
        'patient_id',
        'staff_name',
        'patient_name',
        'blood_pressure',
        'heart_rate',
        'temperature',
        'oxygen_saturation',
        'blood_glucose',
        'service_performed',
        'execution_status',
        'failure_reason',
        'nurse_notes',
        'attachments',
        'recorded_at',
    ];

    protected $casts = [
        'heart_rate' => 'integer',
        'temperature' => 'float',
        'oxygen_saturation' => 'integer',
        'blood_glucose' => 'float',
        'attachments' => 'array',
        'recorded_at' => 'datetime',
    ];

    public function order()
    {
        return $this->belongsTo(Order::class, 'order_id');
    }

    public function staffUser()
    {
        return $this->belongsTo(User::class, 'staff_user_id');
    }

    public function patient()
    {
        return $this->belongsTo(User::class, 'patient_id');
    }

    public static function executionStatusLabel(string $status, string $locale = 'ckb'): string
    {
        $map = [
            'success' => [
                'ckb' => 'بە سەرکەوتوویی و بێ کێشە تەواو بوو',
                'kmr' => 'ب سەرکەفتی و بێ ئاریشە تمام بوو',
                'ar' => 'اكتمل بنجاح ودون مشاكل',
                'en' => 'Completed successfully without issues',
            ],
            'partial' => [
                'ckb' => 'بە کێشە / نیوەچڵ تەواو بوو',
                'kmr' => 'ب ئاریشە / نیڤچەڵ تمام بوو',
                'ar' => 'اكتمل بشكل جزئي / مع مشاكل',
                'en' => 'Completed partially / with issues',
            ],
            'not_completed' => [
                'ckb' => 'تەواو نەکرا',
                'kmr' => 'تمام نەبوو',
                'ar' => 'لم يكتمل',
                'en' => 'Not completed',
            ],
        ];

        $lang = ApiLocale::normalize($locale) ?? 'ckb';
        return $map[$status][$lang] ?? $map[$status]['ckb'] ?? $status;
    }

    public function toApiArray(?string $locale = null): array
    {
        $lang = ApiLocale::normalize($locale) ?? ApiLocale::current();
        $localRecordedAt = $this->recorded_at?->copy()->timezone('Asia/Baghdad');

        $rawPaths = is_array($this->attachments) ? $this->attachments : [];
        $attachmentUrls = array_values(array_filter(array_map(
            fn ($p) => Order::resolveStorageUrl((string) $p),
            $rawPaths
        )));

        return [
            'id' => $this->id,
            'order_id' => $this->order_id,
            'order_number' => '#' . $this->order_id,
            'staff_user_id' => $this->staff_user_id,
            'staff_name' => $this->staff_name,
            'patient_id' => $this->patient_id,
            'patient_name' => $this->patient_name,
            'blood_pressure' => $this->blood_pressure,
            'heart_rate' => $this->heart_rate,
            'temperature' => $this->temperature,
            'oxygen_saturation' => $this->oxygen_saturation,
            'blood_glucose' => $this->blood_glucose,
            'service_performed' => $this->service_performed,
            'execution_status' => $this->execution_status,
            'execution_status_label' => self::executionStatusLabel($this->execution_status, $lang),
            'failure_reason' => $this->failure_reason,
            'nurse_notes' => $this->nurse_notes,
            'attachments' => $rawPaths,
            'attachment_urls' => $attachmentUrls,
            'recorded_at' => $this->recorded_at?->toIso8601String(),
            'recorded_at_display' => $localRecordedAt?->format('Y-m-d h:i A'),
        ];
    }
}
