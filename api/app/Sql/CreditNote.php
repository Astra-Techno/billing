<?php

namespace App\Sql;

use App\Base\Query;
use App\Base\Sql;

class CreditNote extends Sql
{
    public function list(array $input = []): Query
    {
        return (new Query('CreditNote.list'))
            ->from('credit_notes cn')
            ->inner('clients c ON c.id = cn.client_id')
            ->left('invoices i ON i.id = cn.invoice_id')
            ->select('list', '
                cn.id, cn.number, cn.reason, cn.status, cn.issue_date,
                cn.subtotal, cn.tax_total, cn.total, cn.created_at,
                cn.invoice_id, i.number AS invoice_number,
                c.id AS client_id, c.name AS client_name, c.company AS client_company
            ')
            ->select('total', 'COUNT(*) AS total')
            ->filter('cn.business_id = {business_id}')
            ->filterOptional('cn.status = {filter.status}')
            ->filterOptional('cn.client_id = {filter.client_id}')
            ->filterOptional('cn.invoice_id = {filter.invoice_id}')
            ->filterOptional('cn.issue_date >= {filter.from_date}')
            ->filterOptional('cn.issue_date <= {filter.to_date}')
            ->filterOptional('(cn.number LIKE {filter.search} OR i.number LIKE {filter.search} OR c.name LIKE {filter.search} OR c.company LIKE {filter.search} OR c.mobile LIKE {filter.search})')
            ->sortable(['cn.created_at', 'cn.issue_date', 'cn.number', 'cn.total'], 'cn.created_at')
            ->order('{sort_by}', '{sort_order}');
    }

    public function entity(array $input = []): Query
    {
        return (new Query('CreditNote.entity'))
            ->from('credit_notes cn')
            ->inner('clients c ON c.id = cn.client_id')
            ->left('invoices i ON i.id = cn.invoice_id')
            ->select('entity', '
                cn.*,
                i.number AS invoice_number, i.total AS invoice_total,
                c.name AS client_name, c.company AS client_company,
                c.gstin AS client_gstin, c.mobile AS client_mobile
            ')
            ->select('list', 'cn.*, i.number AS invoice_number, c.name AS client_name')
            ->filter('cn.id = {id}')
            ->filter('cn.business_id = {business_id}');
    }

    public function items(array $input = []): Query
    {
        return (new Query('CreditNote.items'))
            ->from('credit_note_items ci')
            ->left('products p ON p.id = ci.product_id')
            ->select('list', '
                ci.id, ci.credit_note_id, ci.product_id, ci.description, ci.hsn_sac, ci.unit,
                ci.quantity, ci.unit_price, ci.taxable_amt, ci.gst_rate,
                ci.cgst_amt, ci.sgst_amt, ci.igst_amt, ci.total,
                p.name AS product_name
            ')
            ->inner('credit_notes own ON own.id = ci.credit_note_id')
            ->filter('ci.credit_note_id = {credit_note_id}')
            ->filter('own.business_id = {business_id}')
            ->order('ci.id', 'asc');
    }
}
