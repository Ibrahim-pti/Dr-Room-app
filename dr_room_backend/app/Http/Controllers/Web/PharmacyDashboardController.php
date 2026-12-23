<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use App\Models\Medication;
use App\Models\Order;
use App\Models\PharmacyReview;
use Illuminate\Support\Facades\Auth;

class PharmacyDashboardController extends Controller
{
    /** Stock at or below this is surfaced as needing a reorder. */
    private const LOW_STOCK_THRESHOLD = 10;

    public function index()
    {
        $user = Auth::user();
        $pharmacy = $user->pharmacy;

        // Same scope PharmacyOrderController uses: unclaimed pharmacy orders
        // plus everything already assigned to this pharmacy.
        $visibleOrders = fn() => Order::forPharmacy()
            ->where(function ($query) {
                $query->where('assigned_pharmacy_id', Auth::id())
                    ->orWhere(function ($unassigned) {
                        $unassigned->whereNull('assigned_pharmacy_id')
                            ->where('status', 'pending');
                    });
            });

        $todayOrders = $visibleOrders()->whereDate('created_at', today())->count();

        $pendingOrders = $visibleOrders()->where('status', 'pending')->count();
        $totalMedications = Medication::where('user_id', $user->id)->count();

        $lowStockItems = Medication::where('user_id', $user->id)
            ->where('is_active', true)
            ->where('stock', '<=', self::LOW_STOCK_THRESHOLD)
            ->count();

        $totalReviews = PharmacyReview::where('pharmacy_id', $user->id)->count();
        $avgRating = $totalReviews > 0 ? PharmacyReview::where('pharmacy_id', $user->id)->avg('rating') : null;
        $rating = $avgRating ? round((float) $avgRating, 1) : (float) ($pharmacy?->rating ?? 5.0);
        $recentReviews = PharmacyReview::where('pharmacy_id', $user->id)
            ->with('user:id,name')
            ->latest()
            ->take(4)
            ->get();

        return view('pharmacy.dashboard.index', compact(
            'user',
            'todayOrders',
            'pendingOrders',
            'totalMedications',
            'lowStockItems',
            'rating',
            'totalReviews',
            'recentReviews'
        ));
    }
}
