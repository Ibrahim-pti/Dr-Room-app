<?php

namespace Tests\Feature;

use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AdminAccountAndCredentialsTest extends TestCase
{
    use RefreshDatabase;

    public function test_primary_admin_seeded_and_migrated_to_yahya_admin(): void
    {
        $this->seed(DatabaseSeeder::class);

        $admin = User::where('phone', '07506148003')->where('role', 'admin')->first();
        $this->assertNotNull($admin);
        $this->assertSame('Yahya Admin', $admin->name);
        $this->assertTrue(Hash::check('DrRoom@2026', $admin->password));
    }

    public function test_admin_can_update_own_name_phone_email_and_password_in_admin_panel(): void
    {
        $admin = User::create([
            'name' => 'Yahya Admin',
            'email' => 'admin@drroom.com',
            'phone' => '07506148003',
            'password' => Hash::make('DrRoom@2026'),
            'role' => 'admin',
            'status' => 'approved',
        ]);

        // Wrong current password rejected
        $this->actingAs($admin, 'sanctum')
            ->putJson('/api/admin/me/profile', [
                'name' => 'Yahya Updated',
                'current_password' => 'WrongPass123',
                'password' => 'NewSecret@2027',
                'password_confirmation' => 'NewSecret@2027',
            ])
            ->assertStatus(422);

        // Valid update changes name, phone (normalized), email, and password
        $this->actingAs($admin, 'sanctum')
            ->putJson('/api/admin/me/profile', [
                'name' => 'Yahya Super Admin',
                'phone' => '+964 750 614 8003',
                'email' => 'yahya@drroom.krd',
                'current_password' => 'DrRoom@2026',
                'password' => 'NewSecret@2027',
                'password_confirmation' => 'NewSecret@2027',
            ])
            ->assertOk()
            ->assertJsonPath('user.name', 'Yahya Super Admin')
            ->assertJsonPath('user.phone', '07506148003')
            ->assertJsonPath('user.email', 'yahya@drroom.krd');

        $admin->refresh();
        $this->assertTrue(Hash::check('NewSecret@2027', $admin->password));

        // Web admin login works immediately with new password
        $this->post('/admin/login', [
            'phone' => '07506148003',
            'password' => 'NewSecret@2027',
        ])->assertRedirect('/admin');
    }

    public function test_user_profile_endpoint_supports_phone_and_password_change(): void
    {
        $user = User::create([
            'name' => 'Yahya Admin',
            'phone' => '07506148003',
            'password' => Hash::make('DrRoom@2026'),
            'role' => 'admin',
            'status' => 'approved',
        ]);

        $this->actingAs($user, 'sanctum')
            ->putJson('/api/user', [
                'name' => 'Yahya Admin',
                'phone' => '0750 614 8009',
                'current_password' => 'DrRoom@2026',
                'password' => 'Updated@999',
                'password_confirmation' => 'Updated@999',
            ])
            ->assertOk()
            ->assertJsonPath('user.phone', '07506148009');

        $user->refresh();
        $this->assertTrue(Hash::check('Updated@999', $user->password));
    }
}
