<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('orders', function (Blueprint $table) {
            $table->decimal('commission_rate', 12, 2)->default(0)->change();
            $table->string('commission_type', 20)->default('fixed')->after('commission_rate');
        });

        // Keep legacy orders created before the fixed-IQD rollout marked as percent.
        DB::table('orders')
            ->where('commission_rate', '>', 0)
            ->update(['commission_type' => 'percent']);
    }

    public function down(): void
    {
        Schema::table('orders', function (Blueprint $table) {
            if (Schema::hasColumn('orders', 'commission_type')) {
                $table->dropColumn('commission_type');
            }
            $table->decimal('commission_rate', 5, 2)->default(0)->change();
        });
    }
};
