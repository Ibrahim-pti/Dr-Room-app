<?php

namespace App\Http\Controllers\Api\Concerns;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Http\JsonResponse;

trait UpsertsPatientReview
{
    /**
     * Create or update a patient's review while bypassing the public visibility
     * global scope on lookup, preventing unique-constraint 500 crashes and
     * stopping moderated users from un-hiding a hidden review by re-submitting.
     *
     * @param  class-string<Model>  $modelClass
     */
    protected function upsertVisiblePatientReview(
        string $modelClass,
        array $keys,
        array $values
    ): Model|JsonResponse {
        $existing = $modelClass::withoutGlobalScope('visible')
            ->where($keys)
            ->first();

        if ($existing && $existing->is_hidden) {
            return response()->json([
                'success' => false,
                'message' => 'هەڵسەنگاندنەکەت لەلایەن بەڕێوەبەرەوە شاردراوەتەوە و ناتوانرێت دەستکاری بکرێت.',
            ], 403);
        }

        if ($existing) {
            $existing->update($values);

            return $existing->fresh();
        }

        return $modelClass::create(array_merge($keys, $values));
    }
}
