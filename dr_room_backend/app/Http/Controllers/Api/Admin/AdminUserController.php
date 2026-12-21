<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use App\Models\User;

class AdminUserController extends Controller
{
    public function index()
    {
        $users = User::latest()->get()->map(function ($u) {
            $u->is_blocked = ($u->status === 'blocked');
            return $u;
        });
        return response()->json($users);
    }

    public function update(Request $request, $id)
    {
        $actor = $request->user();
        $user = User::findOrFail($id);

        if (in_array($user->role, \App\Support\Permissions::STAFF_ROLES, true) && ($actor?->role !== 'admin') && !$actor?->hasPermission(\App\Support\Permissions::MANAGE_STAFF)) {
            return response()->json(['message' => 'تەنها ئەدمینی سەرەکی یان خاوەن دەسەڵاتی ستاف دەتوانێت ئەکاونتی ستاف بگۆڕێت'], 403);
        }

        $request->validate([
            'name' => 'required|string|max:255',
            'phone' => 'required|string|unique:users,phone,' . $user->id,
            'role' => 'nullable|string|in:patient,doctor,nurse,lab,pharmacy,driver,staff,moderator,admin',
            'status' => 'nullable|string|in:approved,pending,blocked,rejected',
            'password' => 'nullable|string|min:6',
        ]);

        if ($request->filled('role')) {
            if ($request->role === 'admin' && ($actor?->role !== 'admin')) {
                return response()->json(['message' => 'ناتوانیت پلەی ئەدمین بدەیت بە بەکارهێنەر'], 403);
            }
            if (in_array($request->role, \App\Support\Permissions::STAFF_ROLES, true) && ($actor?->role !== 'admin') && !$actor?->hasPermission(\App\Support\Permissions::MANAGE_STAFF)) {
                return response()->json(['message' => 'دەسەڵاتت نییە بۆ دیاریکردنی ڕۆڵی ستاف یان چاودێر'], 403);
            }
        }

        $user->name = $request->name;
        $user->phone = $request->phone;

        if ($request->filled('role')) {
            $user->role = $request->role;
        }

        if ($request->filled('status')) {
            $user->status = $request->status;
        }

        if ($request->filled('password')) {
            $user->password = \Illuminate\Support\Facades\Hash::make($request->password);
        }

        $user->save();

        $user->is_blocked = ($user->status === 'blocked');

        return response()->json([
            'message' => 'بەکارهێنەر بە سەرکەوتوویی نوێکرایەوە',
            'user' => $user
        ]);
    }

    public function destroy($id)
    {
        $actor = request()->user();
        $user = User::findOrFail($id);

        // Protect primary admin, self-deletion, or non-admin deleting an admin
        if (in_array($user->phone, ['07506148003', '07500000000'], true) || (int) $user->id === (int) $actor?->id || ($user->role === 'admin' && $actor?->role !== 'admin')) {
            return response()->json([
                'message' => 'ناتوانیت ئەم ئەکاونتە بسڕیتەوە'
            ], 403);
        }

        $user->delete();

        return response()->json([
            'message' => 'بەکارهێنەر بە سەرکەوتوویی سڕایەوە'
        ]);
    }

    public function block($id)
    {
        $actor = request()->user();
        $user = User::findOrFail($id);

        if (in_array($user->phone, ['07506148003', '07500000000'], true) || (int) $user->id === (int) $actor?->id || ($user->role === 'admin' && $actor?->role !== 'admin')) {
            return response()->json(['message' => 'ناتوانیت ئەم ئەکاونتە بلۆک بکەیت'], 403);
        }

        $user->update(['status' => 'blocked']);

        return response()->json(['message' => 'User blocked successfully', 'user' => $user]);
    }

    public function unblock($id)
    {
        $actor = request()->user();
        $user = User::findOrFail($id);

        if (in_array($user->phone, ['07506148003', '07500000000'], true) || (int) $user->id === (int) $actor?->id || (in_array($user->role, \App\Support\Permissions::STAFF_ROLES, true) && $actor?->role !== 'admin')) {
            return response()->json(['message' => 'ناتوانیت دۆخی ئەم ئەکاونتە بگۆڕیت'], 403);
        }

        $user->update(['status' => 'approved']);

        return response()->json(['message' => 'User unblocked successfully', 'user' => $user]);
    }

    public function storeAdmin(Request $request)
    {
        $request->validate([
            'name' => 'required|string|max:255',
            'phone' => 'required|string|unique:users',
            'password' => 'required|string|min:6',
        ]);

        $admin = User::create([
            'name' => $request->name,
            'phone' => $request->phone,
            'password' => \Illuminate\Support\Facades\Hash::make($request->password),
            'role' => 'admin',
            'status' => 'approved',
        ]);

        return response()->json([
            'message' => 'ئەدمین بە سەرکەوتوویی زیادکرا',
            'admin' => $admin
        ], 201);
    }
}
