<?php

namespace App\Task;

use App\Base\Task;
use App\Core\DB;
use App\Core\InventoryStock;
use App\Tables\Product as ProductTable;

class Product extends Task
{
    public function create(array $input): array
    {
        $this->validate([
            'type'  => 'required|in:product,service',
            'name'  => 'required|string|min_length:2',
            'price' => 'required|numeric',
        ]);

        $businessId = $this->requireBusiness(); $this->assertOwned($businessId, $input, ['tax_rate_id' => 'tax_rates']);
        $this->requirePermission('products', 'create');

        $exists = DB::selectOne(
            "SELECT id FROM products WHERE business_id = ? AND LOWER(name) = LOWER(?) AND active = 1 LIMIT 1",
            [$businessId, trim($input['name'])]
        );
        if ($exists)
            $this->fail('A product/service with this name already exists.');

        $product = ProductTable::create([
            'business_id' => $businessId,
            'type'        => $input['type'],
            'track_stock' => ($input['type'] === 'product' && !empty($input['track_stock'])) ? 1 : 0,
            'name'        => trim($input['name']),
            'description' => $input['description'] ?? null,
            'pos_category'=> trim((string)($input['pos_category'] ?? '')) ?: null,
            'hsn_sac'     => $input['hsn_sac']     ?? null,
            'unit'        => $input['unit']         ?? 'Nos',
            'price'       => (float)$input['price'],
            'price_includes_tax' => !empty($input['price_includes_tax']) ? 1 : 0,
            'discount_type' => in_array($input['discount_type'] ?? '', ['percent','amount']) ? $input['discount_type'] : 'percent',
            'discount_value'=> max(0, (float)($input['discount_value'] ?? 0)),
            'purchase_price' => (float)($input['purchase_price'] ?? 0),
            'mrp'         => ($input['mrp'] ?? '') !== '' ? (float)$input['mrp'] : null,
            'reorder_level' => (float)($input['reorder_level'] ?? 0),
            'tax_rate_id' => !empty($input['tax_rate_id']) ? (int)$input['tax_rate_id'] : null,
            'sku'         => trim((string)($input['sku'] ?? '')) ?: null,
            'barcode'     => trim((string)($input['barcode'] ?? '')) ?: null,
            'base_unit'   => $input['base_unit']    ?? ($input['unit'] ?? 'Nos'),
            'conversion_factor' => max(0.0001, (float)($input['conversion_factor'] ?? 1)),
            'batch_tracking' => !empty($input['batch_tracking']) ? 1 : 0,
            'expiry_tracking' => !empty($input['expiry_tracking']) ? 1 : 0,
            'serial_tracking' => !empty($input['serial_tracking']) ? 1 : 0,
            'active'      => 1,
        ]);

        $this->syncLocations((int)$product->id, $businessId, $input['locations'] ?? []);

        return $this->success([
            'product_id'  => $product->id,
            'id'          => $product->id,
            'name'        => $product->name,
            'price'       => $product->price,
            'unit'        => $product->unit,
            'hsn_sac'     => $product->hsn_sac,
            'description' => $product->description,
            'type'        => $product->type,
        ], 'Product/service added.');
    }

    public function update(array $input): array
    {
        $this->validate([
            'id'    => 'required|integer',
            'name'  => 'required|string',
            'price' => 'required|numeric',
        ]);

        $businessId = $this->requireBusiness(); $this->assertOwned($businessId, $input, ['tax_rate_id' => 'tax_rates']);
        $this->requirePermission('products', 'edit');
        $product    = $this->findProduct((int)$input['id'], $businessId);

        $product->fill([
            'type'        => $input['type']        ?? $product->type,
            'track_stock' => (($input['type'] ?? $product->type) === 'product' && !empty($input['track_stock'])) ? 1 : 0,
            'name'        => trim($input['name']),
            'description' => $input['description'] ?? $product->description,
            'pos_category'=> array_key_exists('pos_category', $input) ? (trim((string)$input['pos_category']) ?: null) : $product->pos_category,
            'hsn_sac'     => $input['hsn_sac']     ?? $product->hsn_sac,
            'unit'        => $input['unit']         ?? $product->unit,
            'price'       => (float)$input['price'],
            'price_includes_tax' => isset($input['price_includes_tax']) ? (!empty($input['price_includes_tax']) ? 1 : 0) : (int)($product->price_includes_tax ?? 0),
            'discount_type' => in_array($input['discount_type'] ?? '', ['percent','amount']) ? $input['discount_type'] : ($product->discount_type ?? 'percent'),
            'discount_value'=> array_key_exists('discount_value', $input) ? max(0, (float)$input['discount_value']) : (float)($product->discount_value ?? 0),
            'purchase_price' => (float)($input['purchase_price'] ?? $product->purchase_price ?? 0),
            'mrp'         => ($input['mrp'] ?? '') !== '' ? (float)$input['mrp'] : null,
            'reorder_level' => (float)($input['reorder_level'] ?? $product->reorder_level ?? 0),
            'tax_rate_id' => !empty($input['tax_rate_id']) ? (int)$input['tax_rate_id']
                           : (array_key_exists('tax_rate_id', $input) ? null : $product->tax_rate_id),
            'sku'         => trim((string)($input['sku'] ?? '')) ?: null,
            'barcode'     => trim((string)($input['barcode'] ?? '')) ?: null,
            'base_unit'   => $input['base_unit']    ?? $product->base_unit ?? $product->unit,
            'conversion_factor' => max(0.0001, (float)($input['conversion_factor'] ?? $product->conversion_factor ?? 1)),
            'batch_tracking' => !empty($input['batch_tracking']) ? 1 : 0,
            'expiry_tracking' => !empty($input['expiry_tracking']) ? 1 : 0,
            'serial_tracking' => !empty($input['serial_tracking']) ? 1 : 0,
            'active'      => isset($input['is_active']) ? ($input['is_active'] ? 1 : 0) : (int)$product->active,
        ]);
        $product->save();

        $this->syncLocations((int)$input['id'], $businessId, $input['locations'] ?? []);

        return $this->success(null, 'Product updated.');
    }

    public function delete(array $input): array
    {
        $this->validate(['id' => 'required|integer']);

        $businessId = $this->requireBusiness();
        $this->requireRole(['owner', 'admin']);
        $this->requirePermission('products', 'delete');
        $product    = $this->findProduct((int)$input['id'], $businessId);

        $product->setAttribute('active', 0);
        $product->save();

        return $this->success(null, 'Product deactivated.');
    }

    public function import(array $input): array
    {
        $this->validate(['csv' => 'required|string']);

        $businessId = $this->requireBusiness();
        $this->requirePermission('products', 'create');

        $locationId = !empty($input['location_id']) ? (int)$input['location_id'] : 0;

        $csv = trim($input['csv']);
        $lines = preg_split('/\r?\n/', $csv);
        if (count($lines) < 2)
            $this->fail('CSV must have a header row and at least one data row.');

        // Parse header
        $header = str_getcsv(array_shift($lines));
        $header = array_map(fn($h) => strtolower(trim($h)), $header);

        // Map column names to all fields available in Product Edit screen
        $colMap = [
            'type'               => ['type', 'item type'],
            'name'               => ['name', 'product name', 'item name', 'item'],
            'description'        => ['description', 'desc', 'note', 'notes'],
            'pos_category'       => ['pos category', 'pos_category', 'category'],
            'hsn_sac'            => ['hsn/sac', 'hsn_sac', 'hsn', 'sac'],
            'unit'               => ['unit', 'uom', 'billing unit'],
            'price'              => ['price', 'rate', 'amount', 'selling price'],
            'price_includes_tax' => ['includes gst', 'price includes tax', 'price_includes_tax', 'tax inclusive', 'gst inclusive', 'includes tax', 'tax included', 'is_tax_inclusive'],
            'discount_type'      => ['discount type', 'discount_type'],
            'discount_value'     => ['discount', 'discount value', 'discount_value', 'disc', 'disc %'],
            'purchase_price'     => ['purchase price', 'purchase_price', 'cost', 'cost price', 'buy price'],
            'mrp'                => ['mrp', 'max price', 'maximum retail price'],
            'tax_rate'           => ['tax rate %', 'tax rate', 'gst %', 'gst', 'tax %', 'tax'],
            'sku'                => ['sku', 'item code', 'product code'],
            'barcode'            => ['barcode', 'ean', 'upc'],
            'track_stock'        => ['track stock', 'track_stock', 'maintain stock', 'track stock?', 'inventory tracking', 'manage stock'],
            'reorder_level'      => ['reorder level', 'reorder_level', 'low stock alert', 'alert level', 'min stock', 'alert qty', 'reorder qty'],
            'base_unit'          => ['base unit', 'base_unit', 'purchase unit', 'purchase_unit'],
            'conversion_factor'  => ['conversion factor', 'conversion_factor', 'unit conversion', 'multiplier', 'conversion'],
            'batch_tracking'     => ['batch tracking', 'batch_tracking', 'track batch', 'batch', 'batch number', 'batch tracking?'],
            'expiry_tracking'    => ['expiry tracking', 'expiry_tracking', 'track expiry', 'expiry', 'expiry date', 'expiry tracking?'],
            'serial_tracking'    => ['serial tracking', 'serial_tracking', 'track serial', 'serial', 'imei', 'serial number', 'serial tracking?'],
            'active'             => ['status', 'active', 'is_active', 'enabled', 'item status'],
            'stock'              => ['stock', 'opening stock', 'qty', 'quantity'],
            'shop_price'         => ['shop price', 'shop_price', 'location price', 'branch price'],
            'shop_tax_rate'      => ['shop gst %', 'shop gst', 'shop tax rate %', 'shop tax rate', 'shop tax', 'location gst', 'location tax'],
        ];

        $colIndex = [];
        foreach ($colMap as $field => $aliases) {
            foreach ($aliases as $alias) {
                $idx = array_search($alias, $header);
                if ($idx !== false) { $colIndex[$field] = $idx; break; }
            }
        }

        if (!isset($colIndex['name']))
            $this->fail('CSV must have a "Name" column.');

        $parseBool = function($val, ?bool $default = null): ?bool {
            if ($val === null) return $default;
            $v = strtolower(trim((string)$val));
            if ($v === '') return $default;
            if (in_array($v, ['1', 'true', 'yes', 'y', 'active', 'on', 'checked'], true)) return true;
            if (in_array($v, ['0', 'false', 'no', 'n', 'inactive', 'off', 'unchecked'], true)) return false;
            return $default;
        };

        // Load tax rates for matching
        $taxRates = DB::select(
            "SELECT id, rate FROM tax_rates WHERE business_id = ? AND active = 1",
            [$businessId]
        );
        $taxRateMap = [];
        foreach ($taxRates as $tr) {
            $taxRateMap[(string)$tr->rate] = (int)$tr->id;
        }

        $created = 0;
        $updated = 0;
        $errors  = [];

        foreach ($lines as $lineNum => $line) {
            $line = trim($line);
            if ($line === '') continue;

            $cols = str_getcsv($line);
            $row  = $lineNum + 2; // 1-based, header was row 1

            $name = isset($colIndex['name']) ? trim($cols[$colIndex['name']] ?? '') : '';
            if ($name === '') {
                $errors[] = ['row' => $row, 'message' => 'Name is empty'];
                continue;
            }

            $type = isset($colIndex['type']) ? strtolower(trim($cols[$colIndex['type']] ?? '')) : 'product';
            if (!in_array($type, ['product', 'service'], true)) $type = 'product';

            $unit = isset($colIndex['unit']) ? (trim($cols[$colIndex['unit']] ?? '') ?: 'Nos') : 'Nos';
            $price = isset($colIndex['price']) ? (float)($cols[$colIndex['price']] ?? 0) : 0;
            $purchasePrice = isset($colIndex['purchase_price']) ? trim($cols[$colIndex['purchase_price']] ?? '') : '';
            $mrp = isset($colIndex['mrp']) ? trim($cols[$colIndex['mrp']] ?? '') : '';
            $sku = isset($colIndex['sku']) ? trim($cols[$colIndex['sku']] ?? '') : '';
            $barcode = isset($colIndex['barcode']) ? trim($cols[$colIndex['barcode']] ?? '') : '';
            $description = isset($colIndex['description']) ? trim($cols[$colIndex['description']] ?? '') : '';
            $posCategory = isset($colIndex['pos_category']) ? trim($cols[$colIndex['pos_category']] ?? '') : '';
            $hsnSac = isset($colIndex['hsn_sac']) ? trim($cols[$colIndex['hsn_sac']] ?? '') : '';

            $priceIncludesTax = isset($colIndex['price_includes_tax']) ? $parseBool($cols[$colIndex['price_includes_tax']] ?? null) : null;

            $discountType = isset($colIndex['discount_type']) ? strtolower(trim($cols[$colIndex['discount_type']] ?? '')) : '';
            if (!in_array($discountType, ['percent', 'amount', '%', '₹'], true)) $discountType = '';
            if ($discountType === '%') $discountType = 'percent';
            if ($discountType === '₹') $discountType = 'amount';
            $discountValue = isset($colIndex['discount_value']) ? (float)($cols[$colIndex['discount_value']] ?? 0) : 0;
            if ($discountValue > 0 && $discountType === '') $discountType = 'percent';

            $trackStock = isset($colIndex['track_stock']) ? $parseBool($cols[$colIndex['track_stock']] ?? null) : null;
            $reorderLevel = isset($colIndex['reorder_level']) ? trim($cols[$colIndex['reorder_level']] ?? '') : '';
            $baseUnit = isset($colIndex['base_unit']) ? trim($cols[$colIndex['base_unit']] ?? '') : '';
            $conversionFactor = isset($colIndex['conversion_factor']) ? trim($cols[$colIndex['conversion_factor']] ?? '') : '';

            $batchTracking = isset($colIndex['batch_tracking']) ? $parseBool($cols[$colIndex['batch_tracking']] ?? null) : null;
            $expiryTracking = isset($colIndex['expiry_tracking']) ? $parseBool($cols[$colIndex['expiry_tracking']] ?? null) : null;
            $serialTracking = isset($colIndex['serial_tracking']) ? $parseBool($cols[$colIndex['serial_tracking']] ?? null) : null;
            $isActive = isset($colIndex['active']) ? $parseBool($cols[$colIndex['active']] ?? null) : null;

            $stock = isset($colIndex['stock']) ? (float)($cols[$colIndex['stock']] ?? 0) : 0;
            $shopPrice = isset($colIndex['shop_price']) ? trim($cols[$colIndex['shop_price']] ?? '') : '';
            $shopTaxRate = isset($colIndex['shop_tax_rate']) ? trim(str_replace('%', '', $cols[$colIndex['shop_tax_rate']] ?? '')) : '';

            // Match product GST tax rate
            $taxRateId = null;
            $hasTaxCol = false;
            if (isset($colIndex['tax_rate'])) {
                $rateRaw = trim(str_replace('%', '', $cols[$colIndex['tax_rate']] ?? ''));
                if ($rateRaw !== '') {
                    $hasTaxCol = true;
                    if (isset($taxRateMap[$rateRaw])) {
                        $taxRateId = $taxRateMap[$rateRaw];
                    } elseif (in_array(strtolower($rateRaw), ['0', 'exempt', 'nil', 'none'], true)) {
                        $taxRateId = null;
                    }
                }
            }

            try {
                // Upsert: find existing by name in active or inactive records
                $existing = DB::selectOne(
                    "SELECT id, track_stock, active FROM products WHERE business_id = ? AND LOWER(name) = LOWER(?) LIMIT 1",
                    [$businessId, $name]
                );

                if ($existing) {
                    // Update existing product
                    $productId = (int)$existing->id;
                    $updateData = ['price' => $price];

                    if (isset($colIndex['type']))              $updateData['type']               = $type;
                    if (isset($colIndex['unit']))              $updateData['unit']               = $unit;
                    if (isset($colIndex['hsn_sac']))           $updateData['hsn_sac']           = $hsnSac !== '' ? $hsnSac : null;
                    if (isset($colIndex['sku']))                $updateData['sku']               = $sku !== '' ? $sku : null;
                    if ($barcode !== '')                         $updateData['barcode']           = $barcode;
                    if (isset($colIndex['description']))        $updateData['description']       = $description !== '' ? $description : null;
                    if (isset($colIndex['pos_category']))       $updateData['pos_category']      = $posCategory !== '' ? $posCategory : null;
                    if ($purchasePrice !== '')                   $updateData['purchase_price']     = (float)$purchasePrice;
                    if ($mrp !== '')                             $updateData['mrp']                = (float)$mrp;
                    if ($discountType !== '') {
                        $updateData['discount_type']  = $discountType;
                        $updateData['discount_value'] = max(0, $discountValue);
                    }
                    if ($hasTaxCol)                              $updateData['tax_rate_id']       = $taxRateId;
                    if ($priceIncludesTax !== null)              $updateData['price_includes_tax'] = $priceIncludesTax ? 1 : 0;
                    if ($trackStock !== null) {
                        $updateData['track_stock'] = $trackStock ? 1 : 0;
                    } elseif ($stock > 0 && !$existing->track_stock) {
                        $updateData['track_stock'] = 1;
                    }
                    if ($reorderLevel !== '')                    $updateData['reorder_level']      = max(0, (float)$reorderLevel);
                    if ($baseUnit !== '')                        $updateData['base_unit']          = $baseUnit;
                    if ($conversionFactor !== '')                $updateData['conversion_factor']  = max(0.0001, (float)$conversionFactor);
                    if ($batchTracking !== null)                 $updateData['batch_tracking']     = $batchTracking ? 1 : 0;
                    if ($expiryTracking !== null)                $updateData['expiry_tracking']    = $expiryTracking ? 1 : 0;
                    if ($serialTracking !== null)                $updateData['serial_tracking']    = $serialTracking ? 1 : 0;
                    if ($isActive !== null) {
                        $updateData['active'] = $isActive ? 1 : 0;
                    } elseif ((int)$existing->active === 0) {
                        $updateData['active'] = 1;
                    }

                    $sets = []; $vals = [];
                    foreach ($updateData as $col => $val) { $sets[] = "$col = ?"; $vals[] = $val; }
                    $vals[] = $productId;
                    DB::statement('UPDATE products SET ' . implode(', ', $sets) . ' WHERE id = ?', $vals);
                    $updated++;
                } else {
                    // Create new product
                    $isTracking = ($trackStock !== null)
                        ? ($trackStock ? 1 : 0)
                        : (($type === 'product' && $stock > 0) ? 1 : 0);

                    $product = ProductTable::create([
                        'business_id'        => $businessId,
                        'type'               => $type,
                        'track_stock'        => $isTracking,
                        'name'               => $name,
                        'description'        => $description !== '' ? $description : null,
                        'pos_category'       => $posCategory !== '' ? $posCategory : null,
                        'hsn_sac'            => $hsnSac !== '' ? $hsnSac : null,
                        'unit'               => $unit,
                        'price'              => $price,
                        'price_includes_tax' => $priceIncludesTax !== null ? ($priceIncludesTax ? 1 : 0) : 0,
                        'discount_type'      => $discountType ?: 'percent',
                        'discount_value'     => max(0, $discountValue),
                        'purchase_price'     => $purchasePrice !== '' ? (float)$purchasePrice : 0,
                        'mrp'                => $mrp !== '' ? (float)$mrp : null,
                        'reorder_level'      => $reorderLevel !== '' ? max(0, (float)$reorderLevel) : 0,
                        'tax_rate_id'        => $taxRateId,
                        'sku'                => $sku !== '' ? $sku : null,
                        'barcode'            => $barcode !== '' ? $barcode : null,
                        'base_unit'          => $baseUnit !== '' ? $baseUnit : $unit,
                        'conversion_factor'  => $conversionFactor !== '' ? max(0.0001, (float)$conversionFactor) : 1,
                        'batch_tracking'     => $batchTracking !== null ? ($batchTracking ? 1 : 0) : 0,
                        'expiry_tracking'    => $expiryTracking !== null ? ($expiryTracking ? 1 : 0) : 0,
                        'serial_tracking'    => $serialTracking !== null ? ($serialTracking ? 1 : 0) : 0,
                        'active'             => $isActive !== null ? ($isActive ? 1 : 0) : 1,
                    ]);
                    $productId = (int)$product->id;
                    $created++;
                }

                // Assign to shop + set shop price & shop GST override
                if ($locationId) {
                    $shopPriceVal = ($shopPrice !== '') ? (float)$shopPrice : null;
                    $shopTaxRateId = null;
                    if (isset($colIndex['shop_tax_rate']) && $shopTaxRate !== '') {
                        if (isset($taxRateMap[$shopTaxRate])) {
                            $shopTaxRateId = (int)$taxRateMap[$shopTaxRate];
                        } elseif (in_array(strtolower($shopTaxRate), ['0', 'exempt', 'nil', 'none'], true)) {
                            $shopTaxRateId = 0; // 0 denotes tax exempt override in product_locations
                        }
                    }

                    if (isset($colIndex['shop_tax_rate'])) {
                        DB::statement(
                            'INSERT INTO product_locations (product_id, location_id, price, tax_rate_id) VALUES (?, ?, ?, ?)
                             ON DUPLICATE KEY UPDATE price = VALUES(price), tax_rate_id = VALUES(tax_rate_id)',
                            [$productId, $locationId, $shopPriceVal, $shopTaxRateId]
                        );
                    } else {
                        DB::statement(
                            'INSERT INTO product_locations (product_id, location_id, price) VALUES (?, ?, ?)
                             ON DUPLICATE KEY UPDATE price = VALUES(price)',
                            [$productId, $locationId, $shopPriceVal]
                        );
                    }

                    // Opening stock
                    if ($stock > 0) {
                        // Enable track_stock if not already
                        DB::statement('UPDATE products SET track_stock = 1 WHERE id = ? AND track_stock = 0', [$productId]);
                        try {
                            InventoryStock::move($businessId, $locationId, $productId, $stock, 'opening', 'import', null, $this->userId(), [
                                'note' => 'CSV import opening stock',
                            ]);
                        } catch (\Throwable $e) {
                            $errors[] = ['row' => $row, 'message' => "Stock: {$e->getMessage()}"];
                        }
                    }
                }
            } catch (\Throwable $e) {
                $errors[] = ['row' => $row, 'message' => "Failed: {$e->getMessage()}"];
            }
        }

        $msg = [];
        if ($created) $msg[] = "$created created";
        if ($updated) $msg[] = "$updated updated";
        if (!$msg)    $msg[] = "No products imported";

        return $this->success([
            'created' => $created,
            'updated' => $updated,
            'errors'  => $errors,
        ], implode(', ', $msg) . '.');
    }

    public function loadForm(array $input): array
    {
        $businessId = $this->requireBusiness();
        $this->requirePermission('products', 'view');

        $locations = DB::select(
            'SELECT id, name, type, is_default, active FROM inventory_locations WHERE business_id = ? AND active = 1 ORDER BY is_default DESC, name',
            [$businessId]
        );

        $result = ['locations' => $locations];

        if (!empty($input['id'])) {
            $productId = (int)$input['id'];
            $result['product_locations'] = DB::select(
                'SELECT pl.location_id, pl.price, pl.tax_rate_id, COALESCE(sb.quantity, 0) AS stock
                 FROM product_locations pl
                 LEFT JOIN stock_balances sb ON sb.product_id = pl.product_id AND sb.location_id = pl.location_id AND sb.business_id = ?
                 WHERE pl.product_id = ?',
                [$businessId, $productId]
            );
        }

        return $this->success($result);
    }

    private function syncLocations(int $productId, int $businessId, array $locations): void
    {
        // locations = [{ location_id: 1, price: null, tax_rate_id: null }, ...]
        DB::statement('DELETE FROM product_locations WHERE product_id = ?', [$productId]);

        // Validate location_ids belong to this business
        if (empty($locations)) return;
        $validIds = array_map(fn($r) => (int)$r->id, DB::select(
            'SELECT id FROM inventory_locations WHERE business_id = ? AND active = 1', [$businessId]
        ));

        foreach ($locations as $loc) {
            $locId = (int)($loc['location_id'] ?? 0);
            if (!$locId || !in_array($locId, $validIds, true)) continue;
            $price = isset($loc['price']) && $loc['price'] !== '' && $loc['price'] !== null ? (float)$loc['price'] : null;
            $taxRateId = isset($loc['tax_rate_id']) && $loc['tax_rate_id'] !== '' && $loc['tax_rate_id'] !== null ? (int)$loc['tax_rate_id'] : null;
            DB::statement(
                'INSERT INTO product_locations (product_id, location_id, price, tax_rate_id) VALUES (?, ?, ?, ?)',
                [$productId, $locId, $price, $taxRateId]
            );
        }
    }

    public function generateBarcode(array $input): array
    {
        $businessId = $this->requireBusiness();
        $this->requirePermission('products', 'create');
        // Generate a unique EAN-13 barcode: 200 (in-store prefix) + business(4) + seq(5) + check
        $prefix = '200' . str_pad((string)($businessId % 10000), 4, '0', STR_PAD_LEFT);
        $maxAttempts = 100;
        for ($i = 0; $i < $maxAttempts; $i++) {
            $seq = str_pad((string)random_int(0, 99999), 5, '0', STR_PAD_LEFT);
            $partial = $prefix . $seq;
            $check = $this->ean13Check($partial);
            $barcode = $partial . $check;
            $exists = DB::selectOne("SELECT 1 FROM products WHERE barcode = ? LIMIT 1", [$barcode]);
            if (!$exists) return $this->success(['barcode' => $barcode]);
        }
        $this->fail('Could not generate a unique barcode. Please try again.');
    }

    private function ean13Check(string $digits): int
    {
        $sum = 0;
        for ($i = 0; $i < 12; $i++) {
            $sum += (int)$digits[$i] * ($i % 2 === 0 ? 1 : 3);
        }
        return (10 - ($sum % 10)) % 10;
    }

    private function findProduct(int $id, int $businessId): object
    {
        $product = ProductTable::find($id);
        if (!$product || (int)$product->business_id !== $businessId)
            $this->fail('Product not found.', 404);
        return $product;
    }
}
