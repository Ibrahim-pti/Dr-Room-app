<?php

namespace Tests\Feature;

use App\Models\Lab;
use App\Models\Nurse;
use App\Models\Order;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class ProviderCommissionRatesTest extends TestCase
{
    use RefreshDatabase;

    private function makeUser(string $name, string $phone, string $role): User
    {
        return User::create([
            'name' => $name,
            'phone' => $phone,
            'role' => $role,
            'status' => 'approved',
            'password' => Hash::make('password123'),
        ]);
    }

    public function test_admin_can_add_edit_remove_per_nurse_and_per_lab_fixed_iqd_commission_rates(): void
    {
        $admin = $this->makeUser('Admin', '07501000001', 'admin');
        $patient = $this->makeUser('Patient', '07501000002', 'patient');

        $nurseCustom = $this->makeUser('پەرستار سارا', '07501000003', 'nurse');
        Nurse::create(['user_id' => $nurseCustom->id, 'phone' => $nurseCustom->phone, 'city' => 'Erbil', 'is_approved' => true]);

        $nurseDefault = $this->makeUser('پەرستار ئازاد', '07501000004', 'nurse');
        Nurse::create(['user_id' => $nurseDefault->id, 'phone' => $nurseDefault->phone, 'city' => 'Erbil', 'is_approved' => true]);

        $labCustomUser = $this->makeUser('تاقیگەی ڕۆژ', '07501000005', 'lab');
        $labCustom = Lab::create(['user_id' => $labCustomUser->id, 'phone' => $labCustomUser->phone, 'location' => 'Erbil', 'is_approved' => true]);

        $labDefaultUser = $this->makeUser('تاقیگەی شەقام', '07501000006', 'lab');
        $labDefault = Lab::create(['user_id' => $labDefaultUser->id, 'phone' => $labDefaultUser->phone, 'location' => 'Erbil', 'is_approved' => true]);

        $now = now();

        // Set monthly fixed IQD per completed order defaults: nursing=2000 IQD, lab=3000 IQD
        $this->actingAs($admin)
            ->postJson('/api/admin/commission/settings', [
                'year' => $now->year,
                'month' => $now->month,
                'nursing_rate' => 2000,
                'lab_rate' => 3000,
            ])
            ->assertOk()
            ->assertJsonPath('data.commission_mode', 'fixed')
            ->assertJsonPath('data.nursing_rate', 2000)
            ->assertJsonPath('data.lab_rate', 3000);

        // Completed orders for each provider (nursingCustom has 2 orders -> 2 * fixed fee)
        $oNurseCustom1 = Order::create([
            'patient_id' => $patient->id,
            'assigned_nurse_id' => $nurseCustom->id,
            'service_type' => 'nursing',
            'subtotal' => 50000,
            'extra_fee' => 0,
            'total_price' => 50000,
            'commission_rate' => 2000,
            'commission_type' => 'fixed',
            'commission_amount' => 2000,
            'provider_net_amount' => 48000,
            'status' => 'completed',
            'payment_method' => 'cash',
        ]);
        $oNurseCustom2 = Order::create([
            'patient_id' => $patient->id,
            'assigned_nurse_id' => $nurseCustom->id,
            'service_type' => 'nursing',
            'subtotal' => 90000,
            'extra_fee' => 0,
            'total_price' => 90000,
            'commission_rate' => 2000,
            'commission_type' => 'fixed',
            'commission_amount' => 2000,
            'provider_net_amount' => 88000,
            'status' => 'completed',
            'payment_method' => 'cash',
        ]);
        $oNurseDefault = Order::create([
            'patient_id' => $patient->id,
            'assigned_nurse_id' => $nurseDefault->id,
            'service_type' => 'nursing',
            'subtotal' => 40000,
            'extra_fee' => 0,
            'total_price' => 40000,
            'commission_rate' => 2000,
            'commission_type' => 'fixed',
            'commission_amount' => 2000,
            'provider_net_amount' => 38000,
            'status' => 'completed',
            'payment_method' => 'cash',
        ]);
        $oLabCustom = Order::create([
            'patient_id' => $patient->id,
            'assigned_lab_id' => $labCustomUser->id,
            'service_type' => 'lab',
            'subtotal' => 80000,
            'extra_fee' => 0,
            'total_price' => 80000,
            'commission_rate' => 3000,
            'commission_type' => 'fixed',
            'commission_amount' => 3000,
            'provider_net_amount' => 77000,
            'status' => 'completed',
            'payment_method' => 'cash',
        ]);
        $oLabDefault = Order::create([
            'patient_id' => $patient->id,
            'assigned_lab_id' => $labDefaultUser->id,
            'service_type' => 'lab',
            'subtotal' => 60000,
            'extra_fee' => 0,
            'total_price' => 60000,
            'commission_rate' => 3000,
            'commission_type' => 'fixed',
            'commission_amount' => 3000,
            'provider_net_amount' => 57000,
            'status' => 'completed',
            'payment_method' => 'cash',
        ]);

        // 1. Add custom fixed fee 5000 IQD for nurseCustom and 7500 IQD for labCustom
        $this->actingAs($admin)
            ->postJson("/api/admin/commission/providers/{$nurseCustom->id}/rate", [
                'service_type' => 'nursing',
                'rate' => 5000,
                'year' => $now->year,
                'month' => $now->month,
            ])
            ->assertOk()
            ->assertJsonPath('data.rate', 5000)
            ->assertJsonPath('data.is_custom', true)
            ->assertJsonPath('data.recalculated_orders', 2);

        $this->actingAs($admin)
            ->postJson("/api/admin/commission/providers/{$labCustomUser->id}/rate", [
                'service_type' => 'lab',
                'rate' => 7500,
                'year' => $now->year,
                'month' => $now->month,
            ])
            ->assertOk()
            ->assertJsonPath('data.rate', 7500)
            ->assertJsonPath('data.is_custom', true)
            ->assertJsonPath('data.recalculated_orders', 1);

        // Verify orders recalculated accurately with fixed IQD per completed order
        $oNurseCustom1->refresh();
        $oNurseCustom2->refresh();
        $oNurseDefault->refresh();
        $oLabCustom->refresh();
        $oLabDefault->refresh();

        $this->assertEquals(5000.0, (float) $oNurseCustom1->commission_rate);
        $this->assertEquals('fixed', $oNurseCustom1->commission_type);
        $this->assertEquals(5000.0, (float) $oNurseCustom1->commission_amount);
        $this->assertEquals(45000.0, (float) $oNurseCustom1->provider_net_amount);

        $this->assertEquals(5000.0, (float) $oNurseCustom2->commission_amount);
        $this->assertEquals(85000.0, (float) $oNurseCustom2->provider_net_amount);

        $this->assertEquals(2000.0, (float) $oNurseDefault->commission_rate);
        $this->assertEquals(2000.0, (float) $oNurseDefault->commission_amount);

        $this->assertEquals(7500.0, (float) $oLabCustom->commission_rate);
        $this->assertEquals(7500.0, (float) $oLabCustom->commission_amount);
        $this->assertEquals(72500.0, (float) $oLabCustom->provider_net_amount);
        $this->assertEquals(3000.0, (float) $oLabDefault->commission_rate);
        $this->assertEquals(3000.0, (float) $oLabDefault->commission_amount);

        // Verify summary reflects per-provider fixed IQD fees & total_commission = orders * fixed_fee
        $sumRes = $this->actingAs($admin)
            ->getJson("/api/admin/commission/summary?year={$now->year}&month={$now->month}")
            ->assertOk()
            ->assertJsonPath('data.commission_mode', 'fixed');
        $providers = collect($sumRes->json('data.providers'));

        $pNurseCustom = $providers->firstWhere('id', $nurseCustom->id);
        $this->assertTrue($pNurseCustom['has_custom_rate']);
        $this->assertEquals(5000, $pNurseCustom['rate']);
        $this->assertEquals(2000, $pNurseCustom['category_rate']);
        $this->assertEquals(2, $pNurseCustom['total_orders']);
        $this->assertEquals(10000, $pNurseCustom['total_commission']);
        $this->assertEquals(130000, $pNurseCustom['provider_net']);

        $pNurseDefault = $providers->firstWhere('id', $nurseDefault->id);
        $this->assertFalse($pNurseDefault['has_custom_rate']);
        $this->assertEquals(2000, $pNurseDefault['rate']);

        // 2. Updating category settings preserves existing per-provider custom fees!
        $this->actingAs($admin)
            ->postJson('/api/admin/commission/settings', [
                'year' => $now->year,
                'month' => $now->month,
                'nursing_rate' => 4000,
                'lab_rate' => 6000,
            ])
            ->assertOk();

        $oNurseCustom1->refresh();
        $oNurseDefault->refresh();
        $oLabCustom->refresh();
        $oLabDefault->refresh();

        $this->assertEquals(5000.0, (float) $oNurseCustom1->commission_rate);
        $this->assertEquals(4000.0, (float) $oNurseDefault->commission_rate);
        $this->assertEquals(4000.0, (float) $oNurseDefault->commission_amount);
        $this->assertEquals(7500.0, (float) $oLabCustom->commission_rate);
        $this->assertEquals(6000.0, (float) $oLabDefault->commission_rate);
        $this->assertEquals(6000.0, (float) $oLabDefault->commission_amount);

        // 3. Edit nurseCustom fee from 5000 -> 8000 IQD
        $this->actingAs($admin)
            ->postJson("/api/admin/commission/providers/{$nurseCustom->id}/rate", [
                'service_type' => 'nursing',
                'rate' => 8000,
                'year' => $now->year,
                'month' => $now->month,
            ])
            ->assertOk()
            ->assertJsonPath('data.rate', 8000);

        $oNurseCustom1->refresh();
        $this->assertEquals(8000.0, (float) $oNurseCustom1->commission_rate);
        $this->assertEquals(8000.0, (float) $oNurseCustom1->commission_amount);

        // 4. New lab order uses fixed fee: labCustom (7500), labDefault (6000), small order capped cleanly
        $newLabCustomRes = $this->actingAs($patient)
            ->postJson('/api/orders', [
                'service_type' => 'lab',
                'subtotal' => 100000,
                'extra_fee' => 0,
                'total_price' => 100000,
                'payment_method' => 'cash',
                'assigned_lab_id' => $labCustom->id,
                'items' => [['name' => 'CBC', 'price' => 100000, 'quantity' => 1]],
            ])
            ->assertCreated();
        $newLabCustomOrder = Order::findOrFail($newLabCustomRes->json('order.id'));
        $this->assertEquals(7500.0, (float) $newLabCustomOrder->commission_rate);
        $this->assertEquals('fixed', $newLabCustomOrder->commission_type);
        $this->assertEquals(7500.0, (float) $newLabCustomOrder->commission_amount);
        $this->assertEquals(92500.0, (float) $newLabCustomOrder->provider_net_amount);

        // Small order (3000 IQD) when fixed fee is 6000 IQD caps at total_price (3000) so net >= 0
        $smallLabDefaultRes = $this->actingAs($patient)
            ->postJson('/api/orders', [
                'service_type' => 'lab',
                'subtotal' => 3000,
                'extra_fee' => 0,
                'total_price' => 3000,
                'payment_method' => 'cash',
                'assigned_lab_id' => $labDefault->id,
                'items' => [['name' => 'Quick Test', 'price' => 3000, 'quantity' => 1]],
            ])
            ->assertCreated();
        $smallLabOrder = Order::findOrFail($smallLabDefaultRes->json('order.id'));
        $this->assertEquals(6000.0, (float) $smallLabOrder->commission_rate);
        $this->assertEquals(3000.0, (float) $smallLabOrder->commission_amount);
        $this->assertEquals(0.0, (float) $smallLabOrder->provider_net_amount);

        // 5. Late assignment: unassigned nursing order starts at 4000, then admin assigns nurseCustom -> 8000
        $unassignedOrderRes = $this->actingAs($patient)
            ->postJson('/api/orders', [
                'service_type' => 'nursing',
                'subtotal' => 100000,
                'extra_fee' => 0,
                'total_price' => 100000,
                'payment_method' => 'cash',
                'items' => [['name' => 'Care', 'price' => 100000, 'quantity' => 1]],
            ])
            ->assertCreated();
        $unassignedId = $unassignedOrderRes->json('order.id');
        $unassignedOrder = Order::findOrFail($unassignedId);
        $this->assertEquals(4000.0, (float) $unassignedOrder->commission_rate);

        $this->actingAs($admin)
            ->patchJson("/api/admin/orders/{$unassignedId}/assign-nurse", [
                'nurse_id' => $nurseCustom->id,
            ])
            ->assertOk();
        $assignedOrder = Order::findOrFail($unassignedId);
        $this->assertEquals(8000.0, (float) $assignedOrder->commission_rate);
        $this->assertEquals(8000.0, (float) $assignedOrder->commission_amount);

        // 6. Remove nurseCustom override -> reverts cleanly to category fee (4000 IQD)
        $this->actingAs($admin)
            ->deleteJson("/api/admin/commission/providers/{$nurseCustom->id}/rate?service_type=nursing&year={$now->year}&month={$now->month}")
            ->assertOk()
            ->assertJsonPath('data.is_custom', false)
            ->assertJsonPath('data.rate', 4000);

        $oNurseCustom1->refresh();
        $this->assertEquals(4000.0, (float) $oNurseCustom1->commission_rate);
        $this->assertEquals(4000.0, (float) $oNurseCustom1->commission_amount);

        // 7. Validation & authorization checks (negative value rejected, patient forbidden)
        $this->actingAs($admin)
            ->postJson("/api/admin/commission/providers/{$nurseCustom->id}/rate", [
                'service_type' => 'nursing',
                'rate' => -500,
            ])
            ->assertStatus(422);

        $this->actingAs($patient)
            ->postJson("/api/admin/commission/providers/{$nurseCustom->id}/rate", [
                'service_type' => 'nursing',
                'rate' => 2000,
            ])
            ->assertStatus(403);
    }
}
