<?php

namespace App\Console\Commands;

use App\Services\WaylPaymentService;
use Illuminate\Console\Command;
use Illuminate\Support\Str;

class TestWaylPayment extends Command
{
    protected $signature = 'wayl:test {--create-link : Also test creating & reading back a 1000 IQD test link}';

    protected $description = 'Verify Wayl API key authentication and optionally test creating/fetching a payment link';

    public function handle(WaylPaymentService $wayl): int
    {
        if (! $wayl->isConfigured()) {
            $this->error('WAYL_API_KEY is not configured in .env.');
            return self::FAILURE;
        }

        $this->info('Checking Wayl auth key against ' . $wayl->baseUrl() . ' (env: ' . $wayl->environment() . ')...');
        $auth = $wayl->verifyAuthKey();

        if (! $auth['ok']) {
            $this->error('Auth verification FAILED (' . $auth['status'] . '): ' . $auth['message']);
            return self::FAILURE;
        }

        $this->info('Auth key VALID (' . $auth['status'] . '): ' . $auth['message']);

        if (! $this->option('create-link')) {
            return self::SUCCESS;
        }

        $referenceId = 'drroom_cli_test_' . Str::lower(Str::random(8));
        $this->info("Creating sample Wayl payment link ({$referenceId}, 1000 IQD)...");

        $created = $wayl->createLink([
            'reference_id'    => $referenceId,
            'amount'          => 1000,
            'title'           => 'DrRoom API Verification',
            'currency'        => 'IQD',
            'redirection_url' => url('/payment/wayl/callback?reference=' . $referenceId),
            'webhook_url'     => url('/api/payments/wayl/webhook'),
        ]);

        if (! $created['ok']) {
            $this->error('Create link FAILED (' . $created['status'] . '): ' . $created['message']);
            return self::FAILURE;
        }

        $this->info('Created URL: ' . $created['url']);
        $this->info('Wayl Link ID: ' . ($created['wayl_id'] ?? 'n/a') . ' | Status: ' . $created['wayl_status']);

        $lookup = $wayl->getLink($referenceId);
        if (! $lookup['ok']) {
            $this->warn('Status lookup warning (' . $lookup['status'] . '): ' . $lookup['message']);
            return self::SUCCESS;
        }

        $this->info('Verified Status Lookup: ' . $lookup['wayl_status'] . ' (mapped: ' . $wayl->mapStatus($lookup['wayl_status']) . ')');
        return self::SUCCESS;
    }
}
