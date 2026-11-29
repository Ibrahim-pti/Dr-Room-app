<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use App\Models\Pharmacy;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Storage;

class PharmacyProfileController extends Controller
{
    public function index()
    {
        $user = Auth::user()->load('pharmacy');
        return view('pharmacy.profile.index', compact('user'));
    }

    public function update(Request $request)
    {
        $request->validate([
            'name' => 'required|string|max:255',
            'name_ar' => 'nullable|string|max:255',
            'name_en' => 'nullable|string|max:255',
            'name_kmr' => 'nullable|string|max:255',
            'phone' => 'required|string|max:30',
            'location' => 'nullable|string|max:255',
            'location_ar' => 'nullable|string|max:255',
            'location_en' => 'nullable|string|max:255',
            'location_kmr' => 'nullable|string|max:255',
            'city' => 'nullable|string|max:100',
            'delivery_fee' => 'nullable|numeric|min:0',
            'delivery_time' => 'nullable|string|max:100',
            'facebook_url' => 'nullable|string|max:255',
            'bio' => 'nullable|string',
            'bio_ar' => 'nullable|string',
            'bio_en' => 'nullable|string',
            'bio_kmr' => 'nullable|string',
            'latitude' => 'nullable|numeric',
            'longitude' => 'nullable|numeric',
            'profile_image' => 'nullable|image|max:4096',
            'gallery_images' => 'nullable|array',
            'gallery_images.*' => 'nullable|image|max:4096',
        ]);

        $user = Auth::user();
        $user->name = $request->name;
        $user->name_ar = $request->name_ar;
        $user->name_en = $request->name_en;
        $user->name_kmr = $request->name_kmr;
        $user->phone = $request->phone;
        $user->save();

        $pharmacy = Pharmacy::firstOrCreate(['user_id' => $user->id]);

        if ($request->hasFile('profile_image')) {
            if ($pharmacy->image_path && !str_starts_with($pharmacy->image_path, 'http')) {
                Storage::disk('public')->delete($pharmacy->image_path);
            }
            $pharmacy->image_path = $request->file('profile_image')->store('pharmacies', 'public');
        }
        
        $gallery = $pharmacy->gallery_images ?? [];
        if (!is_array($gallery)) {
            $gallery = json_decode($gallery, true) ?? [];
        }

        if ($request->hasFile('gallery_images')) {
            foreach ($request->file('gallery_images') as $imageFile) {
                $path = $imageFile->store('pharmacies/gallery', 'public');
                $gallery[] = $path;
            }
        }

        $locKmr = $request->location_kmr;
        $bioKmr = $request->bio_kmr;

        try {
            if ($request->name && !$user->name_kmr) {
                $user->name_kmr = \App\Services\TranslationService::translate($request->name, 'ku');
                $user->save();
            }
            if ($request->location && !$locKmr) {
                $locKmr = \App\Services\TranslationService::translate($request->location, 'ku');
            }
            if ($request->bio && !$bioKmr) {
                $bioKmr = \App\Services\TranslationService::translate($request->bio, 'ku');
            }
        } catch (\Exception $e) {
            \Illuminate\Support\Facades\Log::warning("Pharmacy profile kmr translation failed: " . $e->getMessage());
        }

        $pharmacy->update([
            'phone' => $request->phone,
            'image_path' => $pharmacy->image_path,
            'location' => $request->location ?? $pharmacy->location,
            'location_ar' => $request->location_ar ?? $pharmacy->location_ar,
            'location_en' => $request->location_en ?? $pharmacy->location_en,
            'location_kmr' => $locKmr ?? $pharmacy->location_kmr,
            'city' => $request->city ?? 'هەولێر',
            'delivery_fee' => $request->delivery_fee ?? 3000,
            'delivery_time' => $request->delivery_time ?? '۲۰-۳۰ خولەک',
            'facebook_url' => $request->facebook_url,
            'bio' => $request->bio,
            'bio_ar' => $request->bio_ar,
            'bio_en' => $request->bio_en,
            'bio_kmr' => $bioKmr ?? $pharmacy->bio_kmr,
            'latitude' => $request->latitude,
            'longitude' => $request->longitude,
            'gallery_images' => $gallery,
            'is_open' => $request->has('is_open'),
        ]);

        return back()->with('success', 'پرۆفایل بە سەرکەوتوویی تازەکرایەوە.');
    }

    public function deleteGalleryImage(Request $request)
    {
        $request->validate([
            'image' => 'required|string',
        ]);

        $pharmacy = Auth::user()->pharmacy;
        if (!$pharmacy) {
            return back()->with('error', 'دەرمانخانە نەدۆزرایەوە.');
        }

        $gallery = $pharmacy->gallery_images ?? [];
        if (!is_array($gallery)) {
            $gallery = json_decode($gallery, true) ?? [];
        }

        $imageToDelete = $request->image;
        if (!in_array($imageToDelete, $gallery, true)) {
            return back()->with('error', 'وێنەکە لە گەلەری ئەم دەرمانخانەیەدا نییە.');
        }

        $newGallery = array_values(array_filter($gallery, fn($img) => $img !== $imageToDelete));

        if (!str_starts_with($imageToDelete, 'http')) {
            Storage::disk('public')->delete($imageToDelete);
        }

        $pharmacy->gallery_images = $newGallery;
        $pharmacy->save();

        return back()->with('success', 'وێنەی کارسۆل بە سەرکەوتوویی سڕایەوە.');
    }
}
