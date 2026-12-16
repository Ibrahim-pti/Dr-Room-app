<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use App\Models\Lab;
use App\Models\User;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;

class AdminLabController extends Controller
{
    public function index()
    {
        $labs = User::where('role', 'lab')
            ->with(['lab.tests', 'lab.packages'])
            ->orderBy('created_at', 'desc')
            ->get();
            
        return response()->json($labs);
    }

    public function store(Request $request)
    {
        $request->validate([
            'name' => 'required|string|max:255',
            'phone' => 'nullable|string|max:50|unique:users,phone',
            'city' => 'nullable|string|max:100',
            'lab_type' => 'nullable|string|max:100',
            'email' => 'nullable|email|unique:users,email',
            'location' => 'nullable|string|max:255',
            'license_number' => 'nullable|string|max:120',
            'opening_hours' => 'nullable|string|max:120',
            'about_us' => 'nullable|string|max:2000',
            'equipment_level' => 'nullable|string|max:255',
            'home_sample_collection' => 'nullable|boolean',
            'available_days' => 'nullable|array',
            'discount' => 'nullable|integer|min:0|max:100',
            'youtube_url' => 'nullable|string|max:255',
            'latitude' => 'nullable|string|max:50',
            'longitude' => 'nullable|string|max:50',
        ]);

        $email = $request->email ?: null;

        $user = User::create([
            'name' => $request->name,
            'name_ar' => $request->name_ar ?? $request->name,
            'name_en' => $request->name_en ?? $request->name,
            'name_kmr' => $request->name_kmr ?? $request->name,
            'email' => $email,
            'phone' => $request->phone,
            'password' => Hash::make('password123'),
            'role' => 'lab',
            'status' => $request->status ?? 'approved',
        ]);

        $lab = Lab::create([
            'user_id' => $user->id,
            'city' => $request->city ?? 'Erbil',
            'phone' => $request->phone,
            'location' => $request->location ?? $request->city,
            'license_number' => $request->license_number,
            'opening_hours' => $request->opening_hours ?: '08:00 AM - 10:00 PM',
            'about_us' => $request->about_us,
            'equipment_level' => $request->equipment_level,
            'home_sample_collection' => $request->boolean('home_sample_collection'),
            'available_days' => $request->available_days,
            'discount' => $request->discount,
            'youtube_url' => $request->youtube_url,
            'latitude' => $request->latitude,
            'longitude' => $request->longitude,
            'rating' => $request->rating !== null ? (float)$request->rating : 5.0,
            'total_reviews' => $request->total_reviews !== null ? (int)$request->total_reviews : 0,
            'is_approved' => ($user->status === 'approved'),
        ]);

        return response()->json([
            'message' => 'Lab created successfully',
            'user' => $user->load(['lab.tests', 'lab.packages'])
        ], 201);
    }

    public function update(Request $request, $id)
    {
        $user = User::where('role', 'lab')->findOrFail($id);
        
        $request->validate([
            'name' => 'sometimes|required|string|max:255',
            'phone' => 'nullable|string|max:50',
            'city' => 'nullable|string|max:100',
            'location' => 'nullable|string|max:255',
            'license_number' => 'nullable|string|max:120',
            'opening_hours' => 'nullable|string|max:120',
            'about_us' => 'nullable|string|max:2000',
            'equipment_level' => 'nullable|string|max:255',
            'home_sample_collection' => 'nullable|boolean',
            'available_days' => 'nullable|array',
            'discount' => 'nullable|integer|min:0|max:100',
            'youtube_url' => 'nullable|string|max:255',
            'latitude' => 'nullable|string|max:50',
            'longitude' => 'nullable|string|max:50',
        ]);

        $userData = $request->only(['name', 'name_ar', 'name_en', 'name_kmr', 'email', 'phone', 'status']);
        $user->update($userData);

        if ($user->lab) {
            $user->lab->update([
                'city' => $request->city ?? $user->lab->city,
                'phone' => $request->phone ?? $user->lab->phone,
                'location' => $request->location ?? $user->lab->location,
                'license_number' => $request->has('license_number') ? $request->license_number : $user->lab->license_number,
                'opening_hours' => $request->has('opening_hours') ? $request->opening_hours : $user->lab->opening_hours,
                'about_us' => $request->has('about_us') ? $request->about_us : $user->lab->about_us,
                'equipment_level' => $request->has('equipment_level') ? $request->equipment_level : $user->lab->equipment_level,
                'home_sample_collection' => $request->has('home_sample_collection') ? $request->boolean('home_sample_collection') : $user->lab->home_sample_collection,
                'available_days' => $request->has('available_days') ? $request->available_days : $user->lab->available_days,
                'discount' => $request->has('discount') ? $request->discount : $user->lab->discount,
                'youtube_url' => $request->has('youtube_url') ? $request->youtube_url : $user->lab->youtube_url,
                'latitude' => $request->has('latitude') ? $request->latitude : $user->lab->latitude,
                'longitude' => $request->has('longitude') ? $request->longitude : $user->lab->longitude,
            ]);
        }

        return response()->json([
            'message' => 'Lab updated successfully',
            'user' => $user->load(['lab.tests', 'lab.packages'])
        ]);
    }

    public function approve($id)
    {
        $user = User::where('role', 'lab')->findOrFail($id);
        $user->update(['status' => 'approved']);
        
        if (!$user->lab) {
            $user->lab()->create([
                'city' => 'Erbil',
                'rating' => 5.0,
                'is_approved' => true,
            ]);
        } else {
            $user->lab->update(['is_approved' => true]);
        }

        \App\Models\AppNotification::create([
            'user_id' => $user->id,
            'title' => 'هەژمارەکەت پەسەندکرا',
            'title_kmr' => 'هەژمارێ تە هاتە پەسەندکرن',
            'title_en' => 'Account Approved',
            'title_ar' => 'تمت الموافقة على حسابك',
            'message' => 'پیرۆزە! هەژماری تاقیگەکەت لەلایەن ئەدمینەوە پەسەندکرا.',
            'message_kmr' => 'پیرۆزە! هەژمارێ تاقیگەها تە ژ لایێ ئەدمینی ڤە هاتە پەسەندکرن.',
            'message_en' => 'Congratulations! Your laboratory account has been approved by admin.',
            'message_ar' => 'مبروك! تمت الموافقة على حساب المختبر الخاص بك.',
            'type' => 'system',
            'is_read' => false
        ]);

        return response()->json(['message' => 'Lab approved successfully', 'user' => $user->load(['lab.tests', 'lab.packages'])]);
    }

    public function reject($id)
    {
        $user = User::where('role', 'lab')->findOrFail($id);
        $user->update(['status' => 'rejected']);
        
        if ($user->lab) {
            $user->lab->update(['is_approved' => false]);
        }

        return response()->json(['message' => 'Lab rejected successfully', 'user' => $user]);
    }

    public function destroy($id)
    {
        $user = User::where('role', 'lab')->findOrFail($id);
        if ($user->lab) {
            $user->lab->delete();
        }
        $user->delete();

        return response()->json(null, 204);
    }
}
