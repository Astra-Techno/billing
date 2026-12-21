<?php

namespace App\Controllers;

use App\Base\Sql;
use App\Core\ReadAccess;
use App\Core\RequestHolder;
use Psr\Http\Message\ResponseInterface as Response;
use Psr\Http\Message\ServerRequestInterface as Request;

class SqlController
{
    public function list(Request $request, Response $response, array $args): Response
    {
        $name  = $this->withMethod($args['name'], 'list');
        $input = self::pageInput(array_merge(RequestHolder::all(), ['select_type' => 'list']));
        $sql  = (new Sql())->load($name, $input);
        $data = self::redact($sql->assocList());

        // Also fetch total count (same filters, no limit) — skip if SQL has no 'total' select type
        try {
            $totalInput = array_merge(RequestHolder::all(), ['select_type' => 'total']);
            $totalSql   = (new Sql())->load($name, $totalInput);
            $totalRow   = $totalSql->assoc();
            $total      = (int)($totalRow['total'] ?? count($data));
        } catch (\Throwable $e) {
            $total = count($data);
        }

        return $this->json($response, [
            'success' => true,
            'data'    => $data,
            'total'   => $total,
            'limit'   => (int)$input['limit'],
            'page'    => (int)$input['page'],
        ]);
    }

    public function all(Request $request, Response $response, array $args): Response
    {
        $name  = $this->withMethod($args['name'], 'all');
        $input = RequestHolder::all();
        $sql   = (new Sql())->load($name, $input);
        return $this->json($response, ['success' => true, 'data' => self::redact($sql->assocList())]);
    }

    public function item(Request $request, Response $response, array $args): Response
    {
        $name  = $this->withMethod($args['name'], 'entity');
        $input = array_merge(RequestHolder::all(), ['select_type' => 'entity']);
        $sql   = (new Sql())->load($name, $input);
        return $this->json($response, ['success' => true, 'data' => self::redactRow($sql->assoc())]);
    }

    public function count(Request $request, Response $response, array $args): Response
    {
        $name  = $this->withMethod($args['name'], 'list');
        $input = array_merge(RequestHolder::all(), ['select_type' => 'total']);
        $sql   = (new Sql())->load($name, $input);
        return $this->json($response, ['success' => true, 'total' => (int)$sql->result()]);
    }

    public function options(Request $request, Response $response, array $args): Response
    {
        $name  = $this->withMethod($args['name'], 'options');
        $input = array_merge(RequestHolder::all(), ['select_type' => 'options']);
        $sql   = (new Sql())->load($name, $input);
        return $this->json($response, ['success' => true, 'data' => self::redact($sql->assocList())]);
    }

    public function groupedList(Request $request, Response $response, array $args): Response
    {
        $name        = $this->withMethod($args['name'], 'list');
        $input       = array_merge(RequestHolder::all(), ['select_type' => 'list']);
        $groupColumn = $input['group_by'] ?? null;
        $sql         = (new Sql())->load($name, $input);
        return $this->json($response, ['success' => true, 'data' => $sql->assocList($groupColumn)]);
    }

    /** Most rows one page of list/{name} may ask for. */
    public const MAX_PAGE_SIZE = 1000;

    /**
     * Settles the page a list asks for.
     *
     * A caller that sends a limit gets pages of that size (at most
     * MAX_PAGE_SIZE) and pages through them with page and total. A caller
     * that sends no limit gets the whole list, like all/{name}: it used to
     * get the first 50 rows with nothing to say more were left, so pickers,
     * bills with more than 50 lines and customer statements quietly lost rows.
     */
    public static function pageInput(array $input): array
    {
        $limit = (int)($input['limit'] ?? 0);
        $input['limit'] = $limit <= 0 ? 0 : min($limit, self::MAX_PAGE_SIZE);
        $page = (int)($input['page'] ?? 0);
        $input['page'] = $input['limit'] > 0 && $page > 1 ? $page : 1;
        return $input;
    }

    /** Columns that must never leave the server, whatever a query selects. */
    public const SECRET_COLUMNS = ['password', 'ewb_password', 'remember_token', 'token', 'secret', 'api_key'];

    public static function redactRow(array $row): array
    {
        foreach (self::SECRET_COLUMNS as $column) unset($row[$column]);
        return $row;
    }

    public static function redact(array $rows): array
    {
        foreach ($rows as $key => $row) {
            if (is_array($row)) {
                $rows[$key] = array_is_list($row) ? self::redact($row) : self::redactRow($row);
            }
        }
        return $rows;
    }

    // ── Helpers ───────────────────────────────────────────────────────────────

    /** Normalize URL separator (:) to Factory separator (.) and append default method if missing. */
    private function withMethod(string $name, string $default): string
    {
        $name = str_replace(':', '.', $name); // URL uses : but Factory expects .
        $name = str_contains($name, '.') ? $name : $name . '.' . $default;

        // Only named, permitted queries can be read over HTTP
        if (\App\Core\Auth::check()) {
            ReadAccess::check($name);
        } elseif (!in_array($name, ReadAccess::PUBLIC, true)) {
            throw new \Exception('Not found.', 404);
        }
        return $name;
    }

    private function json(Response $response, mixed $data, int $status = 200): Response
    {
        $response->getBody()->write(json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES));
        return $response
            ->withHeader('Content-Type', 'application/json')
            ->withStatus($status);
    }
}
