<?php

namespace Tests\Unit;

use App\Base\Task;
use App\Core\Auth;
use App\Core\DB;
use PDO;
use PHPUnit\Framework\TestCase;

/**
 * Stock after editing and cancelling documents, on a real MySQL server.
 *
 * Skipped unless TEST_DB_PORT is set (TEST_DB_HOST, TEST_DB_USERNAME and
 * TEST_DB_PASSWORD are optional). It creates its own database and drops it.
 */
class InventoryStockDatabaseTest extends TestCase
{
    private static ?PDO $pdo = null;
    private static string $database;
    private static int $owner;
    private static int $business;

    public static function setUpBeforeClass(): void
    {
        if (!getenv('TEST_DB_PORT')) self::markTestSkipped('Set TEST_DB_PORT to run the stock database tests.');
        $host = getenv('TEST_DB_HOST') ?: '127.0.0.1';
        $user = getenv('TEST_DB_USERNAME') ?: 'root';
        $pass = getenv('TEST_DB_PASSWORD') ?: '';
        self::$database = 'billing_test_' . bin2hex(random_bytes(6));
        self::$pdo = new PDO("mysql:host={$host};port=" . getenv('TEST_DB_PORT') . ';charset=utf8mb4', $user, $pass, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
        self::$pdo->exec('CREATE DATABASE `' . self::$database . '` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci');
        self::$pdo->exec('USE `' . self::$database . '`');
        $files = glob(__DIR__ . '/../../database/migrations/*.sql');
        sort($files);
        foreach ($files as $file) {
            foreach (array_filter(array_map('trim', explode(';', preg_replace('/--[^\n]*/', '', file_get_contents($file))))) as $sql) {
                try {
                    self::$pdo->exec($sql);
                } catch (\PDOException $e) {
                    // "Already exists" codes, as in deploy.php
                    if (!in_array((int)$e->errorInfo[1], [1060, 1061, 1050, 1068, 1826], true)) throw $e;
                }
            }
        }
        DB::connect(['default' => 'mysql', 'connections' => ['mysql' => [
            'host' => $host, 'port' => getenv('TEST_DB_PORT'), 'database' => self::$database,
            'username' => $user, 'password' => $pass, 'charset' => 'utf8mb4',
        ]]]);
        $session = Task::run('Auth.register', [
            'name' => 'Owner', 'email' => 'owner@example.test', 'mobile' => '9000000000',
            'password' => 'password123', 'password_confirmation' => 'password123',
            'business_name' => 'Test Shop', 'business_type' => 'proprietorship',
            'state_id' => (int)DB::selectOne('SELECT id FROM indian_states LIMIT 1')->id,
        ])['data'];
        self::$owner = (int)$session['user']['id'];
        self::$business = (int)$session['business_id'];
    }

    public static function tearDownAfterClass(): void
    {
        if (!self::$pdo) return;
        self::$pdo->exec('DROP DATABASE `' . self::$database . '`');
        self::$pdo = null;
        Auth::setUser(null);
        Auth::setBusinessId(null);
    }

    protected function setUp(): void
    {
        Auth::setUser((object)['id' => self::$owner, 'business_role' => 'owner']);
        Auth::setBusinessId(self::$business);
        Task::run('Inventory.saveSettings', ['mode' => 'warn']);
    }

    private function product(string $name, float $opening = 10): int
    {
        $id = (int)Task::run('Product.create', [
            'name' => $name, 'type' => 'product', 'unit' => 'Nos', 'price' => 100, 'purchase_price' => 50, 'track_stock' => 1,
        ])['data']['product_id'];
        Task::run('Inventory.adjust', ['product_id' => $id, 'quantity' => $opening, 'kind' => 'opening']);
        return $id;
    }

    private function stock(int $productId): float
    {
        return (float)DB::selectOne('SELECT COALESCE(SUM(quantity), 0) AS q FROM stock_balances WHERE product_id = ?', [$productId])->q;
    }

    /** @param array<int,float> $quantities product id => quantity */
    private function document(array $quantities): array
    {
        $items = [];
        foreach ($quantities as $id => $quantity)
            $items[] = ['product_id' => $id, 'description' => "Item {$id}", 'quantity' => $quantity, 'unit_price' => 100, 'gst_rate' => 18];
        return ['issue_date' => date('Y-m-d'), 'due_date' => date('Y-m-d'), 'items' => $items];
    }

    private function sentInvoice(array $quantities): int
    {
        $id = (int)Task::run('Invoice.create', $this->document($quantities))['data']['invoice_id'];
        Task::run('Invoice.markSent', ['id' => $id]);
        return $id;
    }

    private function recordedPurchase(array $quantities): int
    {
        $supplier = (int)Task::run('Client.create', ['name' => 'Supplier', 'type' => 'business'])['data']['client_id'];
        Task::run('PurchaseInvoice.create', $this->document($quantities) + ['supplier_id' => $supplier, 'invoice_date' => date('Y-m-d')]);
        $id = (int)DB::selectOne('SELECT MAX(id) AS id FROM purchase_invoices')->id;
        Task::run('PurchaseInvoice.record', ['id' => $id]);
        return $id;
    }

    public function test_editing_a_sent_invoice_deducts_the_new_quantity_every_time(): void
    {
        $soap = $this->product('Soap');
        $rice = $this->product('Rice');
        $invoice = $this->sentInvoice([$soap => 3]);
        $this->assertSame(7.0, $this->stock($soap));

        Task::run('Invoice.update', $this->document([$soap => 4]) + ['id' => $invoice]);
        $this->assertSame(6.0, $this->stock($soap));

        Task::run('Invoice.update', $this->document([$soap => 1, $rice => 2]) + ['id' => $invoice]);
        $this->assertSame(9.0, $this->stock($soap));
        $this->assertSame(8.0, $this->stock($rice));

        // Payment posts stock only when nothing is posted yet
        Task::run('Payment.record', ['invoice_id' => $invoice, 'amount' => 10, 'method' => 'cash', 'payment_date' => date('Y-m-d')]);
        $this->assertSame(9.0, $this->stock($soap));

        Task::run('Invoice.cancel', ['id' => $invoice]);
        $this->assertSame(10.0, $this->stock($soap));
        $this->assertSame(10.0, $this->stock($rice));
    }

    public function test_editing_still_deducts_when_another_item_is_no_longer_tracked(): void
    {
        $soap = $this->product('Soap bar');
        $old  = $this->product('Old item');
        $invoice = $this->sentInvoice([$soap => 3, $old => 2]);
        DB::statement('UPDATE products SET track_stock = 0 WHERE id = ?', [$old]);

        Task::run('Invoice.update', $this->document([$soap => 5, $old => 2]) + ['id' => $invoice]);
        $this->assertSame(5.0, $this->stock($soap));
        $this->assertSame(8.0, $this->stock($old));
    }

    public function test_cancelling_a_purchase_takes_its_stock_back_out(): void
    {
        $soap = $this->product('Purchased soap');
        $purchase = $this->recordedPurchase([$soap => 5]);
        $this->assertSame(15.0, $this->stock($soap));

        Task::run('PurchaseInvoice.cancel', ['id' => $purchase]);
        $this->assertSame(10.0, $this->stock($soap));
    }

    public function test_strict_mode_refuses_to_cancel_a_purchase_already_sold(): void
    {
        $soap = $this->product('Strict soap', 1);
        $purchase = $this->recordedPurchase([$soap => 5]);
        $this->sentInvoice([$soap => 4]);
        Task::run('Inventory.saveSettings', ['mode' => 'strict']);

        try {
            Task::run('PurchaseInvoice.cancel', ['id' => $purchase]);
            $this->fail('Cancel should be refused.');
        } catch (\RuntimeException $e) {
            $this->assertSame(422, $e->getCode());
            $this->assertStringContainsString('Only 2 available', $e->getMessage());
        }
        $this->assertSame(2.0, $this->stock($soap));
        $this->assertSame('recorded', DB::selectOne('SELECT status FROM purchase_invoices WHERE id = ?', [$purchase])->status);
    }
}
