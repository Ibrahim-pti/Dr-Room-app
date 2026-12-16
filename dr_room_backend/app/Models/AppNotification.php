<?php

namespace App\Models;

use App\Models\Concerns\LogsActivity;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class AppNotification extends Model
{
    use HasFactory, LogsActivity;
    
    protected $fillable = [
        'title',
        'title_en',
        'title_ar',
        'title_kmr',
        'message',
        'message_en',
        'message_ar',
        'message_kmr',
        'type',
        'data',
        'user_id',
        'is_read',
        'image_path',
    ];
    
    protected $casts = [
        'is_read' => 'boolean',
        'data' => 'array',
    ];
    
    public function user()
    {
        return $this->belongsTo(User::class);
    }
}
