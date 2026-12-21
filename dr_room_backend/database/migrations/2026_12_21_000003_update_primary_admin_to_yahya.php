<?php

use App\Models\User;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\Hash;

return new class extends Migration
{
    public function up(): void
    {
        $targetPhone = '07506148003';
        $targetName = 'Yahya Admin';
        $targetPass = Hash::make('DrRoom@2026');

        // Locate existing primary admin (legacy 07500000000 or admin@drroom.com)
        $primaryAdmin = User::where('role', 'admin')
            ->where(function ($q) {
                $q->where('phone', '07500000000')
                  ->orWhere('email', 'admin@drroom.com')
                  ->orWhere('phone', '07506148003');
            })
            ->orderBy('id')
            ->first();

        $phoneTakenByOther = User::where('phone', $targetPhone)
            ->when($primaryAdmin, fn ($q) => $q->where('id', '!=', $primaryAdmin->id))
            ->exists();

        if ($primaryAdmin) {
            $updates = [
                'name' => $targetName,
                'name_en' => $targetName,
                'name_ar' => 'يحيى أدمن',
                'name_kmr' => $targetName,
                'password' => $targetPass,
                'status' => 'approved',
            ];
            if (!$phoneTakenByOther) {
                $updates['phone'] = $targetPhone;
            }
            $primaryAdmin->update($updates);
        }
    }

    public function down(): void
    {
        // Non-destructive: do not revert credentials on rollback.
    }
};
