<?php

namespace Tests\Feature;

use App\Models\Banner;
use App\Models\Transaction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class BannerAccountingAndArchiveTest extends TestCase
{
    use RefreshDatabase;

    private function createAdmin(): User
    {
        return User::create([
            'name' => 'Super Admin',
            'email' => 'admin-banners@drroom.krd',
            'phone' => '07501119999',
            'password' => bcrypt('Secret123!'),
            'role' => 'admin',
            'status' => 'approved',
        ]);
    }

    public function test_creating_banner_with_price_adds_revenue_to_transactions_and_general_analytics(): void
    {
        Storage::fake('public');
        $admin = $this->createAdmin();

        $res = $this->actingAs($admin, 'sanctum')->post('/api/admin/banners', [
            'title' => 'تاقیگەی کوردستان',
            'advertiser_name' => 'Kurdistan Lab',
            'price' => 150000,
            'payment_method' => 'cash',
            'ad_date' => '2026-12-02', // Wednesday
            'end_date' => '2026-12-30',
            'is_active' => 1,
            'image' => UploadedFile::fake()->image('ad.jpg', 800, 400),
        ], ['Accept' => 'application/json']);

        $res->assertStatus(201)
            ->assertJsonPath('ad_date', '2026-12-02')
            ->assertJsonPath('end_date', '2026-12-30')
            ->assertJsonPath('weekday', 3)
            ->assertJsonPath('price', 150000)
            ->assertJsonPath('is_archived', false);

        $bannerId = (int) $res->json('id');
        $tx = Transaction::where('payable_type', Banner::class)
            ->where('payable_id', $bannerId)
            ->first();

        $this->assertNotNull($tx);
        $this->assertSame('completed', $tx->status);
        $this->assertEquals(150000.0, (float) $tx->amount);
        $this->assertSame('cash', $tx->method);

        // Included in /api/admin/transactions/summary
        $txSummary = $this->actingAs($admin, 'sanctum')->getJson('/api/admin/transactions/summary');
        $txSummary->assertOk();
        $this->assertEquals(150000.0, (float) $txSummary->json('total_revenue'));

        // Included in /api/admin/analytics/overview general revenue & net profit
        $analytics = $this->actingAs($admin, 'sanctum')->getJson('/api/admin/analytics/overview?month=2026-12');
        $analytics->assertOk()
            ->assertJsonPath('data.summary.banner_revenue', 150000)
            ->assertJsonPath('data.summary.banners_count', 1)
            ->assertJsonPath('data.summary.gross_revenue', 150000)
            ->assertJsonPath('data.summary.net_profit', 150000)
            ->assertJsonPath('data.overall.banner_revenue', 150000);
    }

    public function test_archiving_banner_moves_to_old_archive_hides_from_public_and_keeps_general_revenue(): void
    {
        Storage::fake('public');
        $admin = $this->createAdmin();

        $create = $this->actingAs($admin, 'sanctum')->post('/api/admin/banners', [
            'title' => 'ریکلامی کۆن',
            'price' => 200000,
            'payment_method' => 'fastpay',
            'ad_date' => '2026-12-04', // Friday
            'image' => UploadedFile::fake()->image('old-ad.jpg', 800, 400),
        ], ['Accept' => 'application/json']);
        $create->assertStatus(201);
        $bannerId = (int) $create->json('id');

        // Public sees it initially
        $this->getJson('/api/banners')->assertOk()->assertJsonCount(1);

        // Filter by Wednesday (3) excludes Friday (5)
        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/admin/banners?weekday=3')
            ->assertOk()
            ->assertJsonCount(0);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/admin/banners?weekday=5&date=2026-12-04&lang=en')
            ->assertOk()
            ->assertJsonCount(1)
            ->assertJsonPath('0.weekday_label', 'Friday');

        // Archive it
        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/admin/banners/{$bannerId}/archive")
            ->assertOk()
            ->assertJsonPath('is_archived', true)
            ->assertJsonPath('is_effectively_archived', true);

        // Public no longer sees archived banner
        $this->getJson('/api/banners')->assertOk()->assertJsonCount(0);

        // Admin archive filter sees it, active filter hides it
        $this->actingAs($admin, 'sanctum')->getJson('/api/admin/banners?status=archived')->assertOk()->assertJsonCount(1);
        $this->actingAs($admin, 'sanctum')->getJson('/api/admin/banners?status=active')->assertOk()->assertJsonCount(0);

        // General accounting STILL keeps the 200,000 IQD revenue!
        $analytics = $this->actingAs($admin, 'sanctum')->getJson('/api/admin/analytics/overview?month=2026-12');
        $analytics->assertOk()
            ->assertJsonPath('data.summary.banner_revenue', 200000)
            ->assertJsonPath('data.summary.net_profit', 200000);

        // Restore brings it back to public
        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/admin/banners/{$bannerId}/restore")
            ->assertOk()
            ->assertJsonPath('is_archived', false);

        $this->getJson('/api/banners')->assertOk()->assertJsonCount(1);
    }
}
