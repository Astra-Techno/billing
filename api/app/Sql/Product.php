<?php

namespace App\Sql;

use App\Base\Query;
use App\Base\Sql;

class Product extends Sql
{
    public function all(array $input = []): Query
    {
        return (new Query('Product.all'))
            ->from('products p')
            ->left('tax_rates t ON t.id = p.tax_rate_id')
            ->left('(SELECT business_id, product_id, SUM(quantity-reserved_quantity) available_stock FROM stock_balances GROUP BY business_id, product_id) sb ON sb.business_id=p.business_id AND sb.product_id=p.id')
            ->select('list', 'p.id, p.name, p.type, p.pos_category, p.hsn_sac, p.unit, p.price, p.price_includes_tax, p.discount_type, p.discount_value, p.purchase_price, p.mrp, p.tax_rate_id, p.sku, p.barcode, p.track_stock, p.reorder_level, COALESCE(sb.available_stock,0) AS available_stock, t.rate AS gst_rate')
            ->filter('p.business_id = {business_id}')
            ->filter('p.active = 1')
            ->order('p.name', 'asc');
    }

    public function list(array $input = []): Query
    {
        return (new Query('Product.list'))
            ->from('products p')
            ->left('tax_rates t ON t.id = p.tax_rate_id')
            ->select('list',    'p.id, p.type, p.name, p.pos_category, p.hsn_sac, p.unit, p.price, p.price_includes_tax, p.discount_type, p.discount_value, p.sku, p.barcode, p.active, t.name AS tax_name, t.rate AS gst_rate')
            ->select('total',   'COUNT(*) AS total')
            ->select('options', 'p.id, p.name, p.type, p.hsn_sac, p.unit, p.price, p.price_includes_tax, p.tax_rate_id, t.rate AS gst_rate, t.cgst_rate, t.sgst_rate, t.igst_rate')
            ->filter('p.business_id = {business_id}')
            ->filterOptional('p.active = {filter.active}')
            ->filterOptional('p.type = {filter.type}')
            ->filterOptional('(p.name LIKE {filter.search} OR p.hsn_sac LIKE {filter.search} OR p.sku LIKE {filter.search} OR CAST(p.price AS CHAR) LIKE {filter.search})')
            ->sortable(['p.name', 'p.price', 'p.sku', 'p.created_at'], 'p.name')
            ->order('{sort_by}', '{sort_order}');
    }

    public function entity(array $input = []): Query
    {
        return (new Query('Product.entity'))
            ->from('products p')
            ->left('tax_rates t ON t.id = p.tax_rate_id')
            ->select('entity', 'p.*, t.name AS tax_name, t.rate AS gst_rate, t.cgst_rate, t.sgst_rate, t.igst_rate, t.utgst_rate')
            ->select('list',   'p.*, t.name AS tax_name, t.rate AS gst_rate, t.cgst_rate, t.sgst_rate, t.igst_rate, t.utgst_rate')
            ->filter('p.id = {id}')
            ->filter('p.business_id = {business_id}');
    }
}
