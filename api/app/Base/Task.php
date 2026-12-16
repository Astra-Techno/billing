<?php

namespace App\Base;

use App\Core\DB;
use App\Core\Validator;
use App\Core\Auth;
use App\Core\RequestHolder;

class Task extends ClassObject
{
    // ── Subclass can override ──────────────────────────────────────────────────
    protected array  $rules    = [];   // validation rules
    protected array  $messages = [];   // custom validation messages
    protected bool   $useTransaction = false;

    // ── Internal ───────────────────────────────────────────────────────────────
    protected array  $input    = [];
    protected ?object $user    = null;
    protected array  $output   = [];

    // =========================================================================
    // Execute (main entry point — called by TaskController)
    // =========================================================================

    /**
     * Load and run a Task method.
     *
     * Usage:
     *   Task::run('Auth.login', $input)
     *   Task::run('Invoice.create', $input)
     */
    final public static function run(string $name, array $input = []): array
    {
        [$className, $method] = Factory::findClass('App\\Task', $name);

        $method = $method ?? 'handle';

        if (!method_exists($className, $method))
            (new static())->raiseError("{$className}::{$method} - method not found!", 404);

        $instance         = new $className();
        $instance->input  = $input;
        $instance->user   = Auth::user();

        // Validate
        if (!empty($instance->rules)) {
            $validator = Validator::make($input, $instance->rules, $instance->messages);
            if ($validator->fails())
                $instance->raiseError($validator->firstError(), 422);
        }

        // Run (with optional transaction)
        if ($instance->useTransaction) {
            return DB::transaction(fn() => $instance->$method($input));
        }

        return $instance->$method($input);
    }

    // =========================================================================
    // Helpers available inside task methods
    // =========================================================================

    protected function input(string $key, mixed $default = null): mixed
    {
        return $this->input[$key] ?? $default;
    }

    protected function allInput(): array
    {
        return $this->input;
    }

    protected function user(): ?object
    {
        return $this->user;
    }

    protected function userId(): ?int
    {
        return $this->user ? (int)($this->user->id ?? null) : null;
    }

    protected function businessId(): ?int
    {
        return \App\Core\Auth::businessId();
    }

    protected function requireBusiness(): int
    {
        $id = $this->businessId();
        if (!$id) $this->fail('No active business context.', 403);
        return $id;
    }

    /**
     * Stop with 404 unless every ID in $input belongs to $businessId.
     * $map: input field => table, for example
     *   ['client_id' => 'clients', 'items.product_id' => 'products']
     * Empty values are skipped (optional fields). Table names come from code only.
     */
    protected function assertOwned(int $businessId, array $input, array $map): void
    {
        foreach ($map as $field => $table) {
            if (str_starts_with($field, 'items.')) {
                $key = substr($field, 6);
                foreach ((array)($input['items'] ?? []) as $item) {
                    if (is_array($item)) $this->assertOwnedId($businessId, $table, $item[$key] ?? null, $key);
                }
            } else {
                $this->assertOwnedId($businessId, $table, $input[$field] ?? null, $field);
            }
        }
    }

    protected function assertOwnedId(int $businessId, string $table, mixed $id, string $label = 'record'): void
    {
        if ($id === null || $id === '' || $id === 0 || $id === '0' || $id === false) return;
        if (!is_int($id) && !(is_string($id) && ctype_digit($id)))
            $this->fail('Invalid ' . str_replace('_', ' ', $label) . '.', 422);
        if (!preg_match('/^[a-z_]+$/', $table))
            $this->fail('Invalid table.', 500);
        $row = DB::selectOne("SELECT id FROM `{$table}` WHERE id = ? AND business_id = ? LIMIT 1", [(int)$id, $businessId]);
        if (!$row)
            $this->fail(ucfirst(str_replace(['_id', '_'], ['', ' '], $label)) . ' not found.', 404);
    }

    /** GST slabs in use in India, plus any rate the business has set up itself. */
    public const GST_SLABS = [0, 0.1, 0.25, 1, 1.5, 3, 5, 6, 7.5, 12, 18, 28, 40];

    /** Item discount must be 0-100 % and GST rate a known slab. */
    protected function validateRates(array $items, int $businessId = 0): void
    {
        $allowed = self::GST_SLABS;
        if ($businessId) {
            foreach (DB::select('SELECT rate FROM tax_rates WHERE business_id = ?', [$businessId]) as $row)
                $allowed[] = (float)$row->rate;
        }
        foreach (array_values($items) as $i => $item) {
            $n = $i + 1;
            $disc = $item['discount_pct'] ?? 0;
            if ($disc === null || $disc === '') $disc = 0;
            if (!is_numeric($disc) || (float)$disc < 0 || (float)$disc > 100)
                $this->fail("Item {$n}: discount must be between 0 and 100%.", 422);
            $rate = $item['gst_rate'] ?? 0;
            if ($rate === null || $rate === '') $rate = 0;
            if (!is_numeric($rate)) $this->fail("Item {$n}: GST rate is not valid.", 422);
            $ok = false;
            foreach ($allowed as $a) if (abs((float)$rate - (float)$a) < 0.0001) { $ok = true; break; }
            if (!$ok) $this->fail("Item {$n}: GST rate {$rate}% is not a valid rate.", 422);
        }
    }

    protected function userRole(): ?string
    {
        return $this->user?->business_role ?? null;
    }

    protected function requireRole(array $roles): void
    {
        if (!in_array($this->userRole(), $roles, true))
            $this->fail('Insufficient permissions.', 403);
    }

    /**
     * Check granular permission for accountant/staff roles.
     * Owner and admin always pass. For others, checks the permissions JSON.
     *
     * Usage:
     *   $this->requirePermission('invoices');           // view
     *   $this->requirePermission('invoices', 'create');
     *   $this->requirePermission('invoices', 'edit');
     *   $this->requirePermission('invoices', 'delete');
     */
    protected function requirePermission(string $module, string $action = 'view'): void
    {
        $role = $this->userRole();
        if (in_array($role, ['owner', 'admin'], true)) return;

        $perms = $this->userPermissions();

        // Check view (page-level) access
        if (!in_array($module, $perms, true))
            $this->fail('You do not have access to this module.', 403);

        // Check action-level access
        if ($action !== 'view') {
            $key = "{$module}.{$action}";
            if (!in_array($key, $perms, true))
                $this->fail('You do not have permission to perform this action.', 403);
        }
    }

    /** Owner/admin pass; others need at least one of $keys (e.g. "invoices.edit"). */
    protected function requireAnyPermission(array $keys): void
    {
        if (in_array($this->userRole(), ['owner', 'admin'], true)) return;
        if (!array_intersect($keys, $this->userPermissions()))
            $this->fail('You do not have access to this action.', 403);
    }

    protected function userPermissions(): array
    {
        if (!$this->user) return [];
        $businessId = $this->businessId();
        if (!$businessId) return [];

        $row = DB::selectOne(
            "SELECT permissions FROM business_users WHERE business_id = ? AND user_id = ? AND active = 1 LIMIT 1",
            [$businessId, $this->userId()]
        );

        return $row && $row->permissions ? json_decode($row->permissions, true) : [];
    }

    /**
     * Get the location IDs this user is restricted to.
     * Returns empty array if user has no location restriction (owner/admin or no assignment).
     */
    protected function userLocationIds(): array
    {
        $role = $this->userRole();
        if (in_array($role, ['owner', 'admin'], true)) return [];

        if (!$this->user) return [];
        $businessId = $this->businessId();
        if (!$businessId) return [];

        $row = DB::selectOne(
            "SELECT location_ids FROM business_users WHERE business_id = ? AND user_id = ? AND active = 1 LIMIT 1",
            [$businessId, $this->userId()]
        );

        return $row && $row->location_ids ? json_decode($row->location_ids, true) : [];
    }

    /**
     * Build a SQL IN clause for location filtering.
     * Returns null if user has access to all locations.
     */
    protected function locationFilter(string $column = 'location_id'): ?string
    {
        $ids = $this->userLocationIds();
        if (empty($ids)) return null;
        $list = implode(',', array_map('intval', $ids));
        return "{$column} IN ({$list})";
    }

    /**
     * Check that a feature module is enabled for the business.
     * Reads the JSON stored in the settings table under the 'features' key.
     */
    protected function requireFeature(int $businessId, string $feature): void
    {
        $row = DB::selectOne(
            "SELECT `value` FROM settings WHERE business_id = ? AND `key` = 'features' LIMIT 1",
            [$businessId]
        );

        if ($row && $row->value) {
            $features = json_decode($row->value, true);
            if (is_array($features) && isset($features[$feature]) && !$features[$feature]) {
                $this->fail('This module is not enabled. Enable it in Settings > Features.', 403);
            }
        }
        // If no features row or key not set, allow by default
    }

    protected function validate(array $rules, array $messages = []): void
    {
        $validator = Validator::make($this->input, $rules, $messages);
        if ($validator->fails())
            $this->raiseError($validator->firstError(), 422);
    }

    protected function success(mixed $data = null, string $message = 'Success'): array
    {
        $response = ['success' => true, 'message' => $message];
        if ($data !== null) $response['data'] = $data;
        return $response;
    }

    protected function fail(string $message, int $code = 400): never
    {
        $this->raiseError($message, $code);
    }

    protected function sql(string $name, array $input = [], string $db = ''): Sql
    {
        return (new Sql())->load($name, $input, $db);
    }
}
