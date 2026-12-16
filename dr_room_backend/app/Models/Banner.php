<?php

namespace App\Models;

use App\Models\Concerns\LogsActivity;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Banner extends Model
{
    use HasFactory, LogsActivity;
    
    protected $fillable = ['title', 'title_en', 'title_ar', 'title_kmr', 'image_path', 'link_url', 'is_active', 'sort_order'];
    
    protected $casts = [
        'is_active' => 'boolean',
        'sort_order' => 'integer',
    ];
}
