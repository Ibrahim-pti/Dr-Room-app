<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use App\Models\Doctor;
use App\Models\DoctorReview;
use App\Models\LabReview;
use App\Models\NurseReview;
use App\Models\Pharmacy;
use App\Models\PharmacyReview;
use Illuminate\Http\Request;

class AdminReviewController extends Controller
{
    /** type => [model, provider relation, foreign key on the review, author relation] */
    private const TYPES = [
        'lab'      => [LabReview::class,      'lab',      'lab_id',      'patient'],
        'nurse'    => [NurseReview::class,    'nurse',    'nurse_id',    'patient'],
        'doctor'   => [DoctorReview::class,   'doctor',   'doctor_id',   'patient'],
        'pharmacy' => [PharmacyReview::class, 'pharmacy', 'pharmacy_id', 'user'],
    ];

    /**
     * One merged, newest-first feed across lab and nurse review tables, so a
     * moderator does not have to check separate screens.
     */
    public function index(Request $request)
    {
        $wanted = $request->filled('type') && isset(self::TYPES[$request->type])
            ? [$request->type]
            : array_keys(self::TYPES);

        $rows = collect();

        foreach ($wanted as $type) {
            [$model, , $foreignKey, $author] = self::TYPES[$type];

            $query = $model::withoutGlobalScope('visible')->with("$author:id,name,phone")->latest();

            if ($request->input('status') === 'hidden') {
                $query->where('is_hidden', true);
            } elseif ($request->input('status') === 'visible') {
                $query->where('is_hidden', false);
            }

            if ($request->filled('min_rating')) {
                $query->where('rating', '<=', (int)$request->min_rating);
            }

            if ($request->filled('search')) {
                $query->where('comment', 'like', '%' . $request->search . '%');
            }

            foreach ($query->limit(200)->get() as $review) {
                $rows->push([
                    'id'            => $review->id,
                    'type'          => $type,
                    'type_label'    => $this->typeLabel($type),
                    'provider_id'   => $review->{$foreignKey},
                    'provider_name' => $this->providerName($type, $review->{$foreignKey}),
                    'patient_name'  => $review->{$author}?->name ?? 'نەناسراو',
                    'patient_phone' => $review->{$author}?->phone,
                    'rating'        => $review->rating,
                    'comment'       => $review->comment,
                    'is_hidden'     => (bool)$review->is_hidden,
                    'hidden_reason' => $review->hidden_reason,
                    'created_at'    => $review->created_at,
                ]);
            }
        }

        return response()->json(
            $rows->sortByDesc('created_at')->values()
        );
    }

    public function hide(Request $request, string $type, string $id)
    {
        $data = $request->validate([
            'reason' => 'nullable|string|max:255',
        ]);

        $review = $this->find($type, $id);
        $reason = isset($data['reason']) && trim($data['reason']) !== ''
            ? trim($data['reason'])
            : null;

        if ($review->is_hidden) {
            if ($reason !== null && $review->hidden_reason !== $reason) {
                $review->update(['hidden_reason' => $reason]);
            }

            return response()->json(['message' => 'هەڵسەنگاندنەکە پێشتر شاردراوەتەوە.']);
        }

        $review->update([
            'is_hidden'     => true,
            'hidden_reason' => $reason,
            'hidden_at'     => now(),
        ]);

        $this->recalculateRating($type, $review);
        ActivityLog::record('hid_review', $review, $this->label($review), [
            'reason' => $reason,
        ]);

        return response()->json(['message' => 'هەڵسەنگاندنەکە شاردرایەوە.']);
    }

    public function restore(string $type, string $id)
    {
        $review = $this->find($type, $id);

        if (!$review->is_hidden) {
            return response()->json(['message' => 'هەڵسەنگاندنەکە پێشتر دیار بووە.']);
        }

        $review->update(['is_hidden' => false, 'hidden_reason' => null, 'hidden_at' => null]);

        $this->recalculateRating($type, $review);
        ActivityLog::record('restored_review', $review, $this->label($review));

        return response()->json(['message' => 'هەڵسەنگاندنەکە گەڕایەوە.']);
    }

    public function destroy(string $type, string $id)
    {
        $review = $this->find($type, $id);
        $label = $this->label($review);

        $review->delete();
        $this->recalculateRating($type, $review);
        ActivityLog::record('deleted_review', null, $label);

        return response()->json(null, 204);
    }

    private function find(string $type, string $id)
    {
        abort_unless(isset(self::TYPES[$type]), 404, 'جۆری هەڵسەنگاندن نەناسراوە.');

        [$model] = self::TYPES[$type];

        return $model::withoutGlobalScope('visible')->findOrFail($id);
    }

    /**
     * Hidden reviews must stop counting toward the provider's public average.
     */
    private function recalculateRating(string $type, $review): void
    {
        [$model, , $foreignKey] = self::TYPES[$type];

        $providerId = $review->{$foreignKey};
        if (!$providerId) {
            return;
        }

        $provider = $this->resolveProvider($type, $providerId);
        if (!$provider) {
            return;
        }

        $visible = $model::where($foreignKey, $providerId);
        $count = (clone $visible)->count();

        $provider->forceFill([
            'rating'        => $count > 0 ? round((float) (clone $visible)->avg('rating'), 1) : 5.0,
            'total_reviews' => $count,
        ])->save();
    }

    /**
     * The record that carries `rating` / `total_reviews`.
     */
    private function resolveProvider(string $type, $providerId)
    {
        return match ($type) {
            'lab'      => \App\Models\Lab::find($providerId),
            'nurse'    => \App\Models\Nurse::find($providerId),
            'doctor'   => Doctor::find($providerId),
            'pharmacy' => Pharmacy::where('user_id', $providerId)->first(),
            default    => null,
        };
    }

    private function label($review): string
    {
        return 'هەڵسەنگاندن #' . $review->id . ' (' . $review->rating . '★)';
    }

    private function providerName(string $type, $providerId): string
    {
        if (!$providerId) {
            return 'نەناسراو';
        }

        if ($type === 'pharmacy') {
            $pharmacy = Pharmacy::with('user')->where('user_id', $providerId)->first();
            return $pharmacy?->name ?: ($pharmacy?->user?->name ?? 'نەناسراو');
        }

        return $this->resolveProvider($type, $providerId)?->user?->name ?? 'نەناسراو';
    }

    private function typeLabel(string $type): string
    {
        return [
            'lab'      => 'تاقیگە',
            'nurse'    => 'پەرستار',
            'doctor'   => 'پزیشک',
            'pharmacy' => 'دەرمانخانە',
        ][$type] ?? $type;
    }
}
