<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Doctor;
use App\Models\Lab;
use App\Models\Medication;
use App\Models\Nurse;
use App\Models\Pharmacy;
use App\Support\ApiLocale;
use Illuminate\Http\Request;

class GlobalSearchController extends Controller
{
    public function search(Request $request)
    {
        $query = trim((string) $request->input('q', ''));
        $lang = ApiLocale::current($request);

        $mapDoctor = function ($doc) use ($lang) {
            $user = $doc->user;
            return [
                'id' => $doc->id,
                'name' => ApiLocale::pickField($user, 'name', $lang, 'Doctor'),
                'name_ku' => $user?->name ?? '',
                'name_kmr' => $user?->name_kmr ?? ($user?->name ?? ''),
                'name_ar' => $user?->name_ar ?? ($user?->name ?? ''),
                'name_en' => $user?->name_en ?? ($user?->name ?? ''),
                'specialization' => ApiLocale::pickField($doc, 'specialty', $lang, $doc->specialty ?? ''),
                'specialty' => ApiLocale::pickField($doc, 'specialty', $lang, $doc->specialty ?? ''),
                'specialty_ku' => $doc->specialty ?? '',
                'specialty_kmr' => $doc->specialty_kmr ?? ($doc->specialty ?? ''),
                'specialty_ar' => $doc->specialty_ar ?? ($doc->specialty ?? ''),
                'specialty_en' => $doc->specialty_en ?? ($doc->specialty ?? ''),
                'image' => $doc->image_path,
                'experience_years' => $doc->experience_years,
                'rating' => $doc->rating,
                'fee' => $doc->consultation_fee,
            ];
        };

        $mapPharmacy = function ($ph) use ($lang) {
            $user = $ph->user;
            return [
                'id' => $ph->id,
                'name' => ApiLocale::pickField($user, 'name', $lang, 'Pharmacy'),
                'name_ku' => $user?->name ?? '',
                'name_kmr' => $user?->name_kmr ?? ($user?->name ?? ''),
                'name_ar' => $user?->name_ar ?? ($user?->name ?? ''),
                'name_en' => $user?->name_en ?? ($user?->name ?? ''),
                'address' => ApiLocale::pickField($ph, 'location', $lang, $ph->location ?? ''),
                'location_kmr' => $ph->location_kmr ?? ($ph->location ?? ''),
                'location_ar' => $ph->location_ar ?? ($ph->location ?? ''),
                'location_en' => $ph->location_en ?? ($ph->location ?? ''),
                'image' => $ph->image_path,
                'rating' => $ph->rating,
                'delivery_time' => $ph->delivery_time ?? '20-30 min',
                'delivery_fee' => $ph->delivery_fee !== null ? (float) $ph->delivery_fee : 2000,
                'is_open' => $ph->is_approved ? 1 : 0,
            ];
        };

        $mapLab = function ($lab) use ($lang) {
            $user = $lab->user;
            return [
                'id' => $lab->id,
                'name' => ApiLocale::pickField($user, 'name', $lang, 'Lab'),
                'name_ku' => $user?->name ?? '',
                'name_kmr' => $user?->name_kmr ?? ($user?->name ?? ''),
                'name_ar' => $user?->name_ar ?? ($user?->name ?? ''),
                'name_en' => $user?->name_en ?? ($user?->name ?? ''),
                'address' => ApiLocale::pickField($lab, 'location', $lang, $lab->location ?? ''),
                'location_kmr' => $lab->location_kmr ?? ($lab->location ?? ''),
                'location_ar' => $lab->location_ar ?? ($lab->location ?? ''),
                'location_en' => $lab->location_en ?? ($lab->location ?? ''),
                'city' => ApiLocale::cityName($lab->city ?? 'Erbil', $lang),
                'image' => $lab->image_path,
                'rating' => $lab->rating,
                'is_open' => $lab->is_approved ? 1 : 0,
            ];
        };

        $mapNurse = function ($nurse) use ($lang) {
            $user = $nurse->user;
            $rawName = trim((string) ($user ? $user->name : ($nurse->name ?? 'Nurse')));
            $isAesha = strtolower($rawName) === 'aesha fatih';
            $nameKu = $isAesha ? 'عائشە فاتیح' : $rawName;
            $nameKmr = trim((string) ($user?->name_kmr ?? '')) ?: ($isAesha ? 'عایشە فاتیح' : $nameKu);
            $nameEn = trim((string) ($user?->name_en ?? '')) ?: $rawName;
            $nameAr = trim((string) ($user?->name_ar ?? '')) ?: ($isAesha ? 'عائشة فاتح' : $rawName);

            $rawSpec = trim((string) ($nurse->specialty ?? ''));
            $isGeneral = str_contains(strtolower($rawSpec), 'general care');
            $specKu = $isGeneral ? 'چاودێری گشتی' : $rawSpec;
            $specKmr = trim((string) ($nurse->specialty_kmr ?? '')) ?: ($isGeneral ? 'چاڤدێریا گشتی' : $specKu);
            $specEn = trim((string) ($nurse->specialty_en ?? '')) ?: ($isGeneral ? 'General Care' : $rawSpec);
            $specAr = trim((string) ($nurse->specialty_ar ?? '')) ?: ($isGeneral ? 'رعاية عامة' : $rawSpec);

            return [
                'id' => $nurse->id,
                'name' => ApiLocale::pick(['ckb' => $nameKu, 'kmr' => $nameKmr, 'ar' => $nameAr, 'en' => $nameEn], $lang, $nameKu),
                'name_ku' => $nameKu,
                'name_kmr' => $nameKmr,
                'name_en' => $nameEn,
                'name_ar' => $nameAr,
                'specialty' => ApiLocale::pick(['ckb' => $specKu, 'kmr' => $specKmr, 'ar' => $specAr, 'en' => $specEn], $lang, $specKu),
                'specialty_ku' => $specKu,
                'specialty_kmr' => $specKmr,
                'specialty_en' => $specEn,
                'specialty_ar' => $specAr,
                'city' => ApiLocale::cityName($nurse->city ?? '', $lang),
                'address' => ApiLocale::pickField($nurse, 'address', $lang, $nurse->address ?? ''),
                'image' => $nurse->image_path
                    ? (str_starts_with($nurse->image_path, 'http') ? $nurse->image_path : asset('storage/' . $nurse->image_path))
                    : ($user && $user->profile_image ? asset('storage/' . $user->profile_image) : null),
                'rating' => (float) ($nurse->rating ?? 4.8),
                'total_reviews' => (int) ($nurse->total_reviews ?? 0),
                'experience_years' => (int) ($nurse->experience_years ?? 1),
                'is_available' => (bool) ($nurse->is_available ?? true),
                'fee' => $nurse->fee ?? 15000,
                'service_type' => $nurse->service_type ?: 'home_nursing',
            ];
        };

        $mapMedication = function ($med) use ($lang) {
            $phUser = $med->user;
            return [
                'id' => $med->id,
                'pharmacy_id' => $med->user_id,
                'name' => ApiLocale::pickField($med, 'name', $lang, $med->name ?? ''),
                'name_ku' => $med->name ?? '',
                'name_kmr' => $med->name_kmr ?? ($med->name ?? ''),
                'name_ar' => $med->name_ar ?? ($med->name ?? ''),
                'name_en' => $med->name_en ?? ($med->name ?? ''),
                'description' => ApiLocale::pickField($med, 'description', $lang, $med->description ?? ''),
                'price' => $med->price,
                'image' => $med->image_path,
                'pharmacy' => [
                    'name' => ApiLocale::pickField($phUser, 'name', $lang, 'Pharmacy'),
                    'name_kmr' => $phUser?->name_kmr ?? ($phUser?->name ?? ''),
                    'name_ar' => $phUser?->name_ar ?? ($phUser?->name ?? ''),
                    'name_en' => $phUser?->name_en ?? ($phUser?->name ?? ''),
                ],
            ];
        };

        $userCols = 'user:id,name,name_kmr,name_ar,name_en,profile_image';

        if ($query === '') {
            $doctors = Doctor::whereHas('user', fn ($u) => $u->where('status', 'approved'))
                ->with($userCols)->limit(10)->get()->map($mapDoctor);
            $pharmacies = Pharmacy::where('is_approved', true)
                ->whereHas('user', fn ($u) => $u->where('status', 'approved'))
                ->with($userCols)->limit(10)->get()->map($mapPharmacy);
            $labs = Lab::where('is_approved', true)
                ->whereHas('user', fn ($u) => $u->where('status', 'approved'))
                ->with($userCols)->limit(10)->get()->map($mapLab);
            $nurses = Nurse::where('is_approved', true)
                ->whereHas('user', fn ($u) => $u->where('status', 'approved'))
                ->with($userCols)->limit(15)->get()->map($mapNurse);
            $medications = Medication::where('is_active', true)
                ->whereHas('user', fn ($u) => $u->where('status', 'approved'))
                ->with($userCols)->limit(10)->get()->map($mapMedication);
        } else {
            $term = "%{$query}%";
            $matchUserNames = static function ($u) use ($term) {
                $u->where('name', 'LIKE', $term)
                    ->orWhere('name_kmr', 'LIKE', $term)
                    ->orWhere('name_ar', 'LIKE', $term)
                    ->orWhere('name_en', 'LIKE', $term);
            };

            $doctors = Doctor::whereHas('user', fn ($u) => $u->where('status', 'approved'))
                ->where(function ($q) use ($term, $matchUserNames) {
                    $q->whereHas('user', $matchUserNames)
                        ->orWhere('specialty', 'LIKE', $term)
                        ->orWhere('specialty_kmr', 'LIKE', $term)
                        ->orWhere('specialty_ar', 'LIKE', $term)
                        ->orWhere('specialty_en', 'LIKE', $term);
                })
                ->with($userCols)->limit(10)->get()->map($mapDoctor);

            $pharmacies = Pharmacy::where('is_approved', true)
                ->whereHas('user', fn ($u) => $u->where('status', 'approved'))
                ->where(function ($q) use ($term, $matchUserNames) {
                    $q->whereHas('user', $matchUserNames)
                        ->orWhere('location', 'LIKE', $term)
                        ->orWhere('location_kmr', 'LIKE', $term)
                        ->orWhere('location_ar', 'LIKE', $term)
                        ->orWhere('location_en', 'LIKE', $term);
                })
                ->with($userCols)->limit(10)->get()->map($mapPharmacy);

            $labs = Lab::where('is_approved', true)
                ->whereHas('user', fn ($u) => $u->where('status', 'approved'))
                ->where(function ($q) use ($term, $matchUserNames) {
                    $q->whereHas('user', $matchUserNames)
                        ->orWhere('location', 'LIKE', $term)
                        ->orWhere('location_kmr', 'LIKE', $term)
                        ->orWhere('location_ar', 'LIKE', $term)
                        ->orWhere('location_en', 'LIKE', $term);
                })
                ->with($userCols)->limit(10)->get()->map($mapLab);

            $nurses = Nurse::where('is_approved', true)
                ->whereHas('user', fn ($u) => $u->where('status', 'approved'))
                ->where(function ($q) use ($term, $matchUserNames) {
                    $q->whereHas('user', $matchUserNames)
                        ->orWhere('specialty', 'LIKE', $term)
                        ->orWhere('specialty_kmr', 'LIKE', $term)
                        ->orWhere('specialty_ar', 'LIKE', $term)
                        ->orWhere('specialty_en', 'LIKE', $term)
                        ->orWhere('city', 'LIKE', $term);
                })
                ->with($userCols)->limit(15)->get()->map($mapNurse);

            $medications = Medication::where('is_active', true)
                ->whereHas('user', fn ($u) => $u->where('status', 'approved'))
                ->where(function ($q) use ($term) {
                    $q->where('name', 'LIKE', $term)
                        ->orWhere('name_kmr', 'LIKE', $term)
                        ->orWhere('name_ar', 'LIKE', $term)
                        ->orWhere('name_en', 'LIKE', $term)
                        ->orWhere('description', 'LIKE', $term)
                        ->orWhere('description_kmr', 'LIKE', $term)
                        ->orWhere('description_ar', 'LIKE', $term)
                        ->orWhere('description_en', 'LIKE', $term);
                })
                ->with($userCols)->limit(10)->get()->map($mapMedication);
        }

        return response()->json([
            'status' => 'success',
            'data' => [
                'doctors' => $doctors,
                'pharmacies' => $pharmacies,
                'medications' => $medications,
                'labs' => $labs,
                'nurses' => $nurses
            ]
        ]);
    }
}
