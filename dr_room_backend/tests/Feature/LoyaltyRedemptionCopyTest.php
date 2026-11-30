<?php

namespace Tests\Feature;

use App\Models\LoyaltyTransaction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class LoyaltyRedemptionCopyTest extends TestCase
{
    use RefreshDatabase;

    public function test_loyalty_history_exposes_coupon_code_only_on_redemptions(): void
    {
        $patient = User::create([
            'name' => 'Patient Dana',
            'phone' => '07509998877',
            'role' => 'patient',
            'status' => 'approved',
            'loyalty_points' => 450,
            'password' => Hash::make('password123'),
        ]);

        LoyaltyTransaction::create([
            'user_id' => $patient->id,
            'points' => 150,
            'type' => 'earned_order',
            'description' => 'پاداشتی خاڵەکان بۆ داواکاری #29',
        ]);

        $redeemRes = $this->actingAs($patient, 'sanctum')
            ->postJson('/api/loyalty/redeem', ['points' => 300]);

        $redeemRes->assertOk()
            ->assertJsonPath('success', true);

        $couponCode = $redeemRes->json('data.coupon_code');
        $this->assertStringStartsWith('LOYAL-', $couponCode);

        $historyRes = $this->actingAs($patient, 'sanctum')
            ->getJson('/api/loyalty/history');

        $historyRes->assertOk()
            ->assertJsonPath('success', true);

        $items = collect($historyRes->json('data.data'));
        $redemptionRow = $items->firstWhere('type', 'redeemed_coupon');
        $earnedRow = $items->firstWhere('type', 'earned_order');

        $this->assertNotNull($redemptionRow);
        $this->assertSame($couponCode, $redemptionRow['coupon_code']);
        $this->assertNotNull($earnedRow);
        $this->assertNull($earnedRow['coupon_code']);
    }
}
