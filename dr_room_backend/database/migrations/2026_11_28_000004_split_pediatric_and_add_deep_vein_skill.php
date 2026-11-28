<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('recruitment_options')) {
            return;
        }

        $now = now();

        DB::table('recruitment_options')
            ->where('type', 'skill')
            ->where('option_key', 'pediatric_draw')
            ->update([
                'label_ckb' => 'وەرگرتنی خوێن بۆ منداڵان',
                'label_kmr' => 'وەرگرتنا خوینێ بۆ زارۆکان',
                'label_ar'  => 'سحب الدم للأطفال',
                'label_en'  => 'Pediatric Blood Sample Collection',
                'updated_at' => $now,
            ]);

        $exists = DB::table('recruitment_options')
            ->where('type', 'skill')
            ->where('option_key', 'deep_vein_draw')
            ->exists();

        if (!$exists) {
            DB::table('recruitment_options')->insert([
                'type' => 'skill',
                'option_key' => 'deep_vein_draw',
                'role_scope' => 'all',
                'label_ckb' => 'دۆزینەوەی خوێنهێنەر و دەماری دیپ (سەخت)',
                'label_kmr' => 'دیتنا رەهـ و دەمارێن کوور (زەحمەت)',
                'label_ar'  => 'إيجاد الأوردة العميقة والصعبة',
                'label_en'  => 'Deep & Difficult Vein Detection',
                'sort_order' => 3,
                'is_active' => true,
                'created_at' => $now,
                'updated_at' => $now,
            ]);
        }
    }

    public function down(): void
    {
        if (!Schema::hasTable('recruitment_options')) {
            return;
        }

        DB::table('recruitment_options')
            ->where('type', 'skill')
            ->where('option_key', 'deep_vein_draw')
            ->delete();
    }
};
