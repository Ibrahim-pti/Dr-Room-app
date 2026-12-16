<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('users') && !Schema::hasColumn('users', 'locale')) {
            Schema::table('users', function (Blueprint $table) {
                $table->string('locale', 10)->nullable()->default('ckb')->after('status');
            });
        }

        if (Schema::hasTable('app_notifications')) {
            Schema::table('app_notifications', function (Blueprint $table) {
                if (!Schema::hasColumn('app_notifications', 'title_kmr')) {
                    $table->string('title_kmr')->nullable()->after('title_ar');
                }
                if (!Schema::hasColumn('app_notifications', 'message_kmr')) {
                    $table->text('message_kmr')->nullable()->after('message_ar');
                }
            });
        }

        if (Schema::hasTable('banners') && !Schema::hasColumn('banners', 'title_kmr')) {
            Schema::table('banners', function (Blueprint $table) {
                $table->string('title_kmr')->nullable()->after('title_ar');
            });
        }

        if (Schema::hasTable('articles')) {
            Schema::table('articles', function (Blueprint $table) {
                if (!Schema::hasColumn('articles', 'title_kmr')) {
                    $table->string('title_kmr')->nullable()->after('title_ar');
                }
                if (!Schema::hasColumn('articles', 'category_kmr')) {
                    $table->string('category_kmr')->nullable()->after('category_ar');
                }
                if (!Schema::hasColumn('articles', 'short_desc_kmr')) {
                    $table->text('short_desc_kmr')->nullable()->after('short_desc_ar');
                }
                if (!Schema::hasColumn('articles', 'content_kmr')) {
                    $table->longText('content_kmr')->nullable()->after('content_ar');
                }
                if (!Schema::hasColumn('articles', 'when_to_call_ambulance_ar')) {
                    $table->text('when_to_call_ambulance_ar')->nullable()->after('when_to_call_ambulance');
                }
                if (!Schema::hasColumn('articles', 'when_to_call_ambulance_en')) {
                    $table->text('when_to_call_ambulance_en')->nullable()->after('when_to_call_ambulance_ar');
                }
                if (!Schema::hasColumn('articles', 'when_to_call_ambulance_kmr')) {
                    $table->text('when_to_call_ambulance_kmr')->nullable()->after('when_to_call_ambulance_en');
                }
            });
        }

        if (Schema::hasTable('categories') && !Schema::hasColumn('categories', 'name_kmr')) {
            Schema::table('categories', function (Blueprint $table) {
                $table->string('name_kmr')->nullable()->after('name_ar');
            });
        }

        if (Schema::hasTable('medication_categories') && !Schema::hasColumn('medication_categories', 'name_kmr')) {
            Schema::table('medication_categories', function (Blueprint $table) {
                $table->string('name_kmr')->nullable()->after('name_ar');
            });
        }

        if (Schema::hasTable('medications')) {
            Schema::table('medications', function (Blueprint $table) {
                if (!Schema::hasColumn('medications', 'category_kmr')) {
                    $table->string('category_kmr')->nullable()->after('category_en');
                }
                if (!Schema::hasColumn('medications', 'badge_ar')) {
                    $table->string('badge_ar')->nullable()->after('badge');
                }
                if (!Schema::hasColumn('medications', 'badge_en')) {
                    $table->string('badge_en')->nullable()->after('badge_ar');
                }
                if (!Schema::hasColumn('medications', 'badge_kmr')) {
                    $table->string('badge_kmr')->nullable()->after('badge_en');
                }
                if (!Schema::hasColumn('medications', 'dosage_form_ar')) {
                    $table->string('dosage_form_ar')->nullable()->after('dosage_form');
                }
                if (!Schema::hasColumn('medications', 'dosage_form_en')) {
                    $table->string('dosage_form_en')->nullable()->after('dosage_form_ar');
                }
                if (!Schema::hasColumn('medications', 'dosage_form_kmr')) {
                    $table->string('dosage_form_kmr')->nullable()->after('dosage_form_en');
                }
            });
        }

        if (Schema::hasTable('labs') && !Schema::hasColumn('labs', 'bio_kmr')) {
            Schema::table('labs', function (Blueprint $table) {
                $table->text('bio_kmr')->nullable()->after('bio_ar');
            });
        }

        if (Schema::hasTable('x_rays')) {
            Schema::table('x_rays', function (Blueprint $table) {
                if (!Schema::hasColumn('x_rays', 'bio_kmr')) {
                    $table->text('bio_kmr')->nullable()->after('bio_ar');
                }
                if (!Schema::hasColumn('x_rays', 'location_kmr')) {
                    $table->string('location_kmr')->nullable()->after('location_ar');
                }
            });
        }

        if (Schema::hasTable('service_categories')) {
            Schema::table('service_categories', function (Blueprint $table) {
                if (!Schema::hasColumn('service_categories', 'description_ar')) {
                    $table->text('description_ar')->nullable()->after('description');
                }
                if (!Schema::hasColumn('service_categories', 'description_en')) {
                    $table->text('description_en')->nullable()->after('description_ar');
                }
                if (!Schema::hasColumn('service_categories', 'description_kmr')) {
                    $table->text('description_kmr')->nullable()->after('description_en');
                }
            });
        }

        if (Schema::hasTable('doctor_services')) {
            Schema::table('doctor_services', function (Blueprint $table) {
                if (!Schema::hasColumn('doctor_services', 'description')) {
                    $table->text('description')->nullable();
                }
                if (!Schema::hasColumn('doctor_services', 'description_ar')) {
                    $table->text('description_ar')->nullable();
                }
                if (!Schema::hasColumn('doctor_services', 'description_en')) {
                    $table->text('description_en')->nullable();
                }
            });
        }

        foreach (['emergency_contacts', 'coupons', 'pharmacy_offers'] as $tbl) {
            if (!Schema::hasTable($tbl)) {
                continue;
            }
            Schema::table($tbl, function (Blueprint $table) use ($tbl) {
                if (!Schema::hasColumn($tbl, 'title_ar')) {
                    $table->string('title_ar')->nullable();
                }
                if (!Schema::hasColumn($tbl, 'title_en')) {
                    $table->string('title_en')->nullable();
                }
                if (!Schema::hasColumn($tbl, 'title_kmr')) {
                    $table->string('title_kmr')->nullable();
                }
                $subCol = $tbl === 'emergency_contacts' ? 'subtitle' : 'description';
                if (Schema::hasColumn($tbl, $subCol)) {
                    foreach (['ar', 'en', 'kmr'] as $loc) {
                        $col = "{$subCol}_{$loc}";
                        if (!Schema::hasColumn($tbl, $col)) {
                            $table->text($col)->nullable();
                        }
                    }
                }
            });
        }
    }

    public function down(): void
    {
        // Additive localization columns
    }
};
