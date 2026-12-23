<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use App\Models\PharmacyReview;
use Illuminate\Support\Facades\Auth;

class PharmacyReviewController extends Controller
{
    public function index()
    {
        $user = Auth::user();
        $pharmacy = $user->pharmacy;

        $base = PharmacyReview::where('pharmacy_id', $user->id);

        $reviews = (clone $base)
            ->with('user:id,name,profile_image,phone')
            ->latest()
            ->paginate(15);

        $totalReviews = (clone $base)->count();
        $avgRating = $totalReviews > 0 ? (clone $base)->avg('rating') : null;
        $rating = $avgRating ? round((float) $avgRating, 1) : (float) ($pharmacy?->rating ?? 5.0);

        $breakdown = [];
        foreach (range(5, 1) as $star) {
            $count = (clone $base)->whereRaw('ROUND(rating) = ?', [$star])->count();
            $percentage = $totalReviews > 0 ? round(($count / $totalReviews) * 100) : 0;
            $breakdown[$star] = [
                'count' => $count,
                'percentage' => $percentage,
            ];
        }

        return view('pharmacy.reviews.index', compact(
            'user',
            'pharmacy',
            'reviews',
            'breakdown',
            'rating',
            'totalReviews'
        ));
    }
}
