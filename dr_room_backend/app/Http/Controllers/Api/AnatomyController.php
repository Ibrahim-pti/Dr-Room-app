<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Client\Pool;
use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;

class AnatomyController extends Controller
{
    private const ORGANS_CACHE_KEY = 'anatomy.organs';

    /**
     * Map of 27 detailed anatomical body parts to Wikipedia REST API titles
     */
    private array $organWikiMap = [
        'head' => 'Human_brain',
        'face' => 'Facial_muscles',
        'jaw' => 'Human_jaw',
        'neck' => 'Neck',
        'thyroid' => 'Thyroid',
        'shoulder' => 'Deltoid_muscle',
        'chest_muscle' => 'Pectoralis_major',
        'heart' => 'Heart',
        'lungs' => 'Lung',
        'ribs' => 'Rib_cage',
        'biceps' => 'Biceps',
        'forearm' => 'Forearm',
        'liver' => 'Liver',
        'stomach' => 'Stomach',
        'pancreas' => 'Pancreas',
        'spleen' => 'Spleen',
        'gallbladder' => 'Gallbladder',
        'kidneys' => 'Kidney',
        'abs' => 'Rectus_abdominis_muscle',
        'small_intestine' => 'Small_intestine',
        'large_intestine' => 'Large_intestine',
        'pelvis' => 'Pelvis',
        'quadriceps' => 'Quadriceps_femoris_muscle',
        'knee' => 'Knee',
        'shin' => 'Tibialis_anterior_muscle',
        'calf' => 'Gastrocnemius_muscle',
        'feet' => 'Foot',
    ];

    /**
     * Fetch complete 27-part detailed doctor-grade anatomical dataset
     */
    public function organs(Request $request): JsonResponse
    {
        $lang = \App\Support\ApiLocale::current($request);
        $wikiLang = match ($lang) {
            'ar' => 'ar',
            'ckb', 'kmr' => 'ckb',
            default => 'en',
        };
        $cacheKey = self::ORGANS_CACHE_KEY . '.' . $wikiLang;

        // The body map opens on app start, so this used to hold every other API
        // call behind ~10s of Wikipedia round trips. The summaries barely
        // change, so a warm cache serves them instantly.
        $organsData = Cache::get($cacheKey);

        if ($organsData === null) {
            $organsData = $this->fetchOrgansFromWikipedia($wikiLang, $lang);

            // A sweep that came back empty means Wikipedia was unreachable, not
            // that there is no anatomy data — caching that would blank the body
            // map for a week.
            if ($organsData !== []) {
                Cache::put($cacheKey, $organsData, now()->addWeek());
            }
        }

        return response()->json([
            'status' => 'success',
            'locale' => $lang,
            'source' => 'Anatomy Arts USA & Wikipedia REST API (27 Detailed Parts)',
            'count' => count($organsData),
            'data' => $organsData
        ]);
    }

    /**
     * Alias for systems endpoint
     */
    public function systems(Request $request): JsonResponse
    {
        return $this->organs($request);
    }

    /**
     * Pulls all 27 Wikipedia summaries in a single concurrent pool. Fetching
     * them one after another took roughly ten seconds; in parallel it is one.
     *
     * @return array<string, array<string, mixed>>
     */
    private function fetchOrgansFromWikipedia(string $wikiLang = 'en', string $appLang = 'en'): array
    {
        $responses = Http::pool(fn (Pool $pool) => collect($this->organWikiMap)
            ->map(fn (string $wikiTitle, string $key) => $pool->as($key)
                ->withHeaders([
                    'User-Agent' => 'DrRoomApp/1.0 (https://drroom.app; contact@drroom.app)'
                ])
                ->timeout(3)
                ->get("https://{$wikiLang}.wikipedia.org/api/rest_v1/page/summary/{$wikiTitle}"))
            ->all());

        // Fallback to English Wikipedia for keys missing in regional wikis
        $enResponses = [];
        if ($wikiLang !== 'en') {
            $missing = collect($this->organWikiMap)->filter(function ($title, $key) use ($responses) {
                $r = $responses[$key] ?? null;
                return !($r instanceof Response) || !$r->successful();
            });
            if ($missing->isNotEmpty()) {
                $enResponses = Http::pool(fn (Pool $pool) => $missing
                    ->map(fn (string $wikiTitle, string $key) => $pool->as($key)
                        ->withHeaders([
                            'User-Agent' => 'DrRoomApp/1.0 (https://drroom.app; contact@drroom.app)'
                        ])
                        ->timeout(3)
                        ->get("https://en.wikipedia.org/api/rest_v1/page/summary/{$wikiTitle}"))
                    ->all());
            }
        }

        $organsData = [];

        foreach ($this->organWikiMap as $key => $wikiTitle) {
            $response = $responses[$key] ?? null;
            if (!($response instanceof Response) || !$response->successful()) {
                $response = $enResponses[$key] ?? $response;
            }

            // A failed request comes back as the exception itself rather than a
            // response, so anything that is not a Response is simply skipped.
            if ($response instanceof Response) {
                if ($response->successful()) {
                    $data = $response->json();
                    $extract = $data['extract'] ?? '';
                    $sentences = array_values(array_filter(explode('. ', $extract)));

                    $organsData[$key] = [
                        'id' => $key,
                        'title' => $data['title'] ?? ucfirst(str_replace('_', ' ', $key)),
                        'description' => $data['description'] ?? ($sentences[0] ?? $extract),
                        'imageUrl' => $data['thumbnail']['source'] ?? ($data['originalimage']['source'] ?? ''),
                        'wikiUrl' => $data['content_urls']['desktop']['page'] ?? "https://{$wikiLang}.wikipedia.org/wiki/{$wikiTitle}",
                        'latin' => $data['description'] ?? 'Anatomical Structure',
                        'specialist' => 'Anatomy Arts USA & Medical REST API',
                        'stats' => [
                            ['value' => \App\Support\ApiLocale::pick(['ckb' => 'وردەکاری', 'kmr' => 'هوورکاری', 'ar' => 'مفصل', 'en' => 'Detailed'], $appLang), 'label' => \App\Support\ApiLocale::pick(['ckb' => 'ئەناتۆمی', 'kmr' => 'ئەناتۆمی', 'ar' => 'التشريح', 'en' => 'Anatomy'], $appLang), 'icon' => 'medical_information'],
                            ['value' => \App\Support\ApiLocale::pick(['ckb' => 'پەسەندکراو', 'kmr' => 'پەسەندکری', 'ar' => 'معتمد', 'en' => 'Verified'], $appLang), 'label' => \App\Support\ApiLocale::pick(['ckb' => 'پزیشکی', 'kmr' => 'نوژداری', 'ar' => 'طبي', 'en' => 'Clinical'], $appLang), 'icon' => 'verified'],
                            ['value' => 'Wikipedia', 'label' => \App\Support\ApiLocale::pick(['ckb' => 'سەرچاوە', 'kmr' => 'ژێدەر', 'ar' => 'المصدر', 'en' => 'Source'], $appLang), 'icon' => 'public'],
                            ['value' => 'REST v1', 'label' => 'API', 'icon' => 'api'],
                        ],
                        'functions' => count($sentences) > 0 ? $sentences : [$extract],
                        'fact' => $extract,
                        'anatomy_details' => [
                            \App\Support\ApiLocale::pick(['ckb' => 'بەشی ئەناتۆمی', 'kmr' => 'بەشێ ئەناتۆمی', 'ar' => 'المنطقة التشريحية', 'en' => 'Anatomical Region'], $appLang) => $data['title'] ?? '',
                            \App\Support\ApiLocale::pick(['ckb' => 'وەسفی پزیشکی', 'kmr' => 'وەسفا نوژداری', 'ar' => 'الوصف الطبي', 'en' => 'Medical Description'], $appLang) => $data['description'] ?? '',
                            \App\Support\ApiLocale::pick(['ckb' => 'پوختەی ورد', 'kmr' => 'کورتییا هوور', 'ar' => 'الملخص التفصيلي', 'en' => 'Detailed Extract'], $appLang) => $extract,
                            \App\Support\ApiLocale::pick(['ckb' => 'لینکی سەرچاوە', 'kmr' => 'لینکێ ژێدەری', 'ar' => 'رابط المرجع', 'en' => 'Reference Link'], $appLang) => $data['content_urls']['desktop']['page'] ?? '',
                        ]
                    ];
                }
            }
        }

        return $organsData;
    }
}
