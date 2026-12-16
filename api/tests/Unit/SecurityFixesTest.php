<?php

namespace Tests\Unit;

use App\Base\Query;
use App\Base\Task;
use App\Core\Cache;
use App\Core\LoginThrottle;
use App\Core\RequestHolder;
use App\Core\SecretBox;
use App\Task\Business;
use PHPUnit\Framework\TestCase;
use Slim\Psr7\Factory\ServerRequestFactory;

class SecurityFixesTest extends TestCase
{
    protected function tearDown(): void
    {
        RequestHolder::set((new ServerRequestFactory())->createServerRequest('GET', '/'));
        unset($_ENV['SECRETS_KEY']);
    }

    private function withQuery(array $params): void
    {
        RequestHolder::set((new ServerRequestFactory())->createServerRequest('GET', '/')->withQueryParams($params));
    }

    private function listQuery(): Query
    {
        $q = (new Query('Test'))
            ->from('invoices i')
            ->select('list', 'i.id')
            ->sortable(['i.created_at', 'i.total', 'number' => 'i.number'], 'i.created_at')
            ->order('{sort_by}', '{sort_order}');
        $q->bind([]);
        return $q;
    }

    // ── SQL injection through sort_by ─────────────────────────────────────────

    public function test_injected_sort_by_never_reaches_sql(): void
    {
        $this->withQuery(['sort_by' => 'i.id, (SELECT SLEEP(5))', 'sort_order' => 'desc']);
        $sql = (string)$this->listQuery();
        $this->assertStringNotContainsString('SLEEP', $sql);
        $this->assertStringContainsString('ORDER BY i.created_at DESC', $sql);
    }

    public function test_allowed_sort_by_and_alias_are_used(): void
    {
        $this->withQuery(['sort_by' => 'total', 'sort_order' => 'asc']);
        $this->assertStringContainsString('ORDER BY i.total ASC', (string)$this->listQuery());

        $this->withQuery(['sort_by' => 'number']);
        $this->assertStringContainsString('ORDER BY i.number', (string)$this->listQuery());
    }

    public function test_bad_sort_order_is_dropped(): void
    {
        $this->withQuery(['sort_by' => 'i.total', 'sort_order' => 'desc; DROP TABLE users']);
        $sql = (string)$this->listQuery();
        $this->assertStringNotContainsString('DROP', $sql);
        $this->assertStringContainsString('ORDER BY i.total', $sql);
    }

    public function test_array_sort_by_falls_back_to_default(): void
    {
        $this->withQuery(['sort_by' => ['i.total']]);
        $this->assertStringContainsString('ORDER BY i.created_at', (string)$this->listQuery());
    }

    public function test_every_sql_class_using_sort_by_declares_sortable(): void
    {
        foreach (glob(__DIR__ . '/../../app/Sql/*.php') as $file) {
            $src = file_get_contents($file);
            $orders   = substr_count($src, "order('{sort_by}'");
            $sortable = substr_count($src, '->sortable(');
            $this->assertGreaterThanOrEqual($orders, $sortable, basename($file) . ' sorts by request without an allowlist');
        }
    }

    // ── Stored portal password encryption ────────────────────────────────────

    public function test_secret_round_trip_and_legacy_plain_text(): void
    {
        $_ENV['SECRETS_KEY'] = base64_encode(random_bytes(32));
        $sealed = SecretBox::seal('portal-pass');
        $this->assertStringStartsWith('enc:v1:', $sealed);
        $this->assertStringNotContainsString('portal-pass', $sealed);
        $this->assertSame('portal-pass', SecretBox::open($sealed));
        $this->assertSame('old-plain', SecretBox::open('old-plain'));
    }

    public function test_secret_with_wrong_key_is_refused(): void
    {
        $_ENV['SECRETS_KEY'] = base64_encode(random_bytes(32));
        $sealed = SecretBox::seal('portal-pass');
        $_ENV['SECRETS_KEY'] = base64_encode(random_bytes(32));
        $this->expectException(\RuntimeException::class);
        SecretBox::open($sealed);
    }

    // ── Logo uploads ─────────────────────────────────────────────────────────

    public function test_svg_and_html_are_not_images(): void
    {
        $this->assertNull(Business::imageExtension('<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>'));
        $this->assertNull(Business::imageExtension('<html><script>alert(1)</script></html>'));
    }

    public function test_real_png_is_accepted(): void
    {
        $png = base64_decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
        $this->assertSame('png', Business::imageExtension($png));
    }

    // ── Sign-in throttling ───────────────────────────────────────────────────

    public function test_login_is_blocked_after_five_failures_and_reopens(): void
    {
        Cache::init(sys_get_temp_dir() . '/billing-test-cache-' . bin2hex(random_bytes(4)));
        $now = 1_000_000;
        for ($i = 0; $i < LoginThrottle::MAX_PER_ACCOUNT; $i++) {
            $this->assertSame(0, LoginThrottle::retryAfter('a@b.test', '1.2.3.4', $now + $i));
            LoginThrottle::recordFailure('a@b.test', '1.2.3.4', $now + $i);
        }
        $this->assertGreaterThan(0, LoginThrottle::retryAfter('A@b.test ', '1.2.3.4', $now + 10));
        // Another address from the same IP is still allowed
        $this->assertSame(0, LoginThrottle::retryAfter('c@d.test', '1.2.3.4', $now + 10));
        // After the window the account opens again
        $this->assertSame(0, LoginThrottle::retryAfter('a@b.test', '1.2.3.4', $now + LoginThrottle::WINDOW_SECONDS + 5));
    }

    public function test_successful_login_clears_account_count(): void
    {
        Cache::init(sys_get_temp_dir() . '/billing-test-cache-' . bin2hex(random_bytes(4)));
        for ($i = 0; $i < LoginThrottle::MAX_PER_ACCOUNT; $i++)
            LoginThrottle::recordFailure('a@b.test', '5.6.7.8');
        LoginThrottle::clear('a@b.test', '5.6.7.8');
        $this->assertSame(0, LoginThrottle::retryAfter('a@b.test', '5.6.7.8'));
    }

    public function test_many_emails_from_one_ip_are_blocked(): void
    {
        Cache::init(sys_get_temp_dir() . '/billing-test-cache-' . bin2hex(random_bytes(4)));
        for ($i = 0; $i < LoginThrottle::MAX_PER_IP; $i++)
            LoginThrottle::recordFailure("user{$i}@b.test", '9.9.9.9');
        $this->assertGreaterThan(0, LoginThrottle::retryAfter('fresh@b.test', '9.9.9.9'));
    }

    // ── GST rate and discount checks ─────────────────────────────────────────

    private function rateChecker(): object
    {
        return new class extends Task {
            public function __construct() {}
            public function check(array $items): void { $this->validateRates($items); }
        };
    }

    public function test_valid_rates_pass(): void
    {
        $this->rateChecker()->check([
            ['gst_rate' => 18, 'discount_pct' => 10],
            ['gst_rate' => '5', 'discount_pct' => ''],
            ['gst_rate' => 0],
        ]);
        $this->addToAssertionCount(1);
    }

    public function test_made_up_gst_rate_is_refused(): void
    {
        $this->expectExceptionMessage('GST rate 17% is not a valid rate');
        $this->rateChecker()->check([['gst_rate' => 17]]);
    }

    public function test_discount_over_100_is_refused(): void
    {
        $this->expectExceptionMessage('discount must be between 0 and 100%');
        $this->rateChecker()->check([['gst_rate' => 18, 'discount_pct' => 150]]);
    }

    public function test_negative_discount_is_refused(): void
    {
        $this->expectExceptionMessage('discount must be between 0 and 100%');
        $this->rateChecker()->check([['gst_rate' => 18, 'discount_pct' => -5]]);
    }
}
