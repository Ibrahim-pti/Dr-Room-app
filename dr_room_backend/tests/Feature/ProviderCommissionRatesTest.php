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

    public function test_admin_can_add_edit_remove_per_nurse_and_per_lab_commission_rates(): void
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

        // Set monthly category defaults: nursing=10%, lab=15%
        $this->actingAs($admin)
            ->postJson('/api/admin/commission/settings', [
                'year' => $now->year,
                'month' => $now->month,
                'nursing_rate' => 10,
                'lab_rate' => 15,
            ])
            ->assertOk();

        // Completed orders for each provider
        $oNurseCustom = Order::create([
            'patient_id' => $patient->id,
            'assigned_nurse_id' => $nurseCustom->id,
            'service_type' => 'nursing',
            'subtotal' => 50000,
            'extra_fee' => 0,
            'total_price' => 50000,
            'commission_rate' => 10,
            'commission_amount' => 5000,
            'provider_net_amount' => 45000,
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
            'commission_rate' => 10,
            'commission_amount' => 4000,
            'provider_net_amount' => 36000,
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
            'commission_rate' => 15,
            'commission_amount' => 12000,
            'provider_net_amount' => 68000,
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
            'commission_rate' => 15,
            'commission_amount' => 9000,
            'provider_net_amount' => 51000,
            'status' => 'completed',
            'payment_method' => 'cash',
        ]);

        // 1. Add custom rate 25% for nurseCustom and 30% for labCustom
        $this->actingAs($admin)
            ->postJson("/api/admin/commission/providers/{$nurseCustom->id}/rate", [
                'service_type' => 'nursing',
                'rate' => 25,
                'year' => $now->year,
                'month' => $now->month,
            ])
            ->assertOk()
            ->assertJsonPath('data.rate', 25)
            ->assertJsonPath('data.is_custom', true)
            ->assertJsonPath('data.recalculated_orders', 1);

        $this->actingAs($admin)
            ->postJson("/api/admin/commission/providers/{$labCustomUser->id}/rate", [
                'service_type' => 'lab',
                'rate' => 30,
                'year' => $now->year,
                'month' => $now->month,
            ])
            ->assertOk()
            ->assertJsonPath('data.rate', 30)
            ->assertJsonPath('data.is_custom', true)
            ->assertJsonPath('data.recalculated_orders', 1);

        // Verify orders recalculated accurately only for custom providers
        $oNurseCustom->refresh();
        $oNurseDefault->refresh();
        $oLabCustom->refresh();
        $oLabDefault->refresh();

        $this->assertEquals(25.0, (float) $oNurseCustom->commission_rate);
        $this->assertEquals(12500.0, (float) $oNurseCustom->commission_amount);
        $this->assertEquals(37500.0, (float) $oNurseCustom->provider_net_amount);
        $this->assertEquals(10.0, (float) $oNurseDefault->commission_rate);
        $this->assertEquals(4000.0, (float) $oNurseDefault->commission_amount);

        $this->assertEquals(30.0, (float) $oLabCustom->commission_rate);
        $this->assertEquals(24000.0, (float) $oLabCustom->commission_amount);
        $this->assertEquals(56000.0, (float) $oLabCustom->provider_net_amount);
        $this->assertEquals(15.0, (float) $oLabDefault->commission_rate);
        $this->assertEquals(9000.0, (float) $oLabDefault->commission_amount);

        // Verify summary reflects per-provider custom rates & totals
        $sumRes = $this->actingAs($admin)
            ->getJson("/api/admin/commission/summary?year={$now->year}&month={$now->month}")
            ->assertOk();
        $providers = collect($sumRes->json('data.providers'));

        $pNurseCustom = $providers->firstWhere('id', $nurseCustom->id);
        $this->assertTrue($pNurseCustom['has_custom_rate']);
        $this->assertEquals(25, $pNurseCustom['rate']);
        $this->assertEquals(10, $pNurseCustom['category_rate']);
        $this->assertEquals(12500, $pNurseCustom['total_commission']);

        $pNurseDefault = $providers->firstWhere('id', $nurseDefault->id);
        $this->assertFalse($pNurseDefault['has_custom_rate']);
        $this->assertEquals(10, $pNurseDefault['rate']);

        // 2. Updating category settings preserves existing per-provider custom rates!
        $this->actingAs($admin)
            ->postJson('/api/admin/commission/settings', [
                'year' => $now->year,
                'month' => $now->month,
                'nursing_rate' => 42,
                'lab_rate' => 58,
            ])
            ->assertOk();

        $oNurseCustom->refresh();
        $oNurseDefault->refresh();
        $oLabCustom->refresh();
        $oLabDefault->refresh();

        $this->assertEquals(25.0, (float) $oNurseCustom->commission_rate);
        $this->assertEquals(42.0, (float) $oNurseDefault->commission_rate);
        $this->assertEquals(30.0, (float) $oLabCustom->commission_rate);
        $this->assertEquals(58.0, (float) $oLabDefault->commission_rate);

        // 3. Edit nurseCustom rate from 25% -> 35%
        $this->actingAs($admin)
            ->postJson("/api/admin/commission/providers/{$nurseCustom->id}/rate", [
                'service_type' => 'nursing',
                'rate' => 35,
                'year' => $now->year,
                'month' => $now->month,
            ])
            ->assertOk()
            ->assertJsonPath('data.rate', 35);

        $oNurseCustom->refresh();
        $this->assertEquals(35.0, (float) $oNurseCustom->commission_rate);
        $this->assertEquals(17500.0, (float) $oNurseCustom->commission_amount);

        // 4. New lab order for labCustom (via lab_id) uses 30%, while labDefault uses 58%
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
        $this->assertEquals(30.0, (float) $newLabCustomOrder->commission_rate);
        $this->assertEquals(30000.0, (float) $newLabCustomOrder->commission_amount);
        $this->assertEquals(70000.0, (float) $newLabCustomOrder->provider_net_amount);

        $newLabDefaultRes = $this->actingAs($patient)
            ->postJson('/api/orders', [
                'service_type' => 'lab',
                'subtotal' => 100000,
                'extra_fee' => 0,
                'total_price' => 100000,
                'payment_method' => 'cash',
                'assigned_lab_id' => $labDefault->id,
                'items' => [['name' => 'CBC', 'price' => 100000, 'quantity' => 1]],
            ])
            ->assertCreated();
        $newLabDefaultOrder = Order::findOrFail($newLabDefaultRes->json('order.id'));
        $this->assertEquals(58.0, (float) $newLabDefaultOrder->commission_rate);
        $this->assertEquals(58000.0, (float) $newLabDefaultOrder->commission_amount);

        // 5. Late assignment: unassigned nursing order starts at 42%, then admin assigns nurseCustom -> switches to 35%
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
        $this->assertEquals(42.0, (float) $unassignedOrder->commission_rate);

        $this->actingAs($admin)
            ->patchJson("/api/admin/orders/{$unassignedId}/assign-nurse", [
                'nurse_id' => $nurseCustom->id,
            ])
            ->assertOk();
        $assignedOrder = Order::findOrFail($unassignedId);
        $this->assertEquals(35.0, (float) $assignedOrder->commission_rate);
        $this->assertEquals(35000.0, (float) $assignedOrder->commission_amount);

        // 6. Remove nurseCustom override -> reverts cleanly to category rate (42%)
        $this->actingAs($admin)
            ->deleteJson("/api/admin/commission/providers/{$nurseCustom->id}/rate?service_type=nursing&year={$now->year}&month={$now->month}")
            ->assertOk()
            ->assertJsonPath('data.is_custom', false)
            ->assertJsonPath('data.rate', 42);

        $oNurseCustom->refresh();
        $this->assertEquals(42.0, (float) $oNurseCustom->commission_rate);
        $this->assertEquals(21000.0, (float) $oNurseCustom->commission_amount);

        // 7. Validation & authorization checks
        $this->actingAs($admin)
            ->postJson("/api/admin/commission/providers/{$nurseCustom->id}/rate", [
                'service_type' => 'nursing',
                'rate' => 150,
            ])
            ->assertStatus(422);

        $this->actingAs($patient)
            ->postJson("/api/admin/commission/providers/{$nurseCustom->id}/rate", [
                'service_type' => 'nursing',
                'rate' => 20,
            ])
            ->assertStatus(403);
    }
}
