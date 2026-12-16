<?php
/**
 * BillBook India — One-Click Deployer
 *
 * Place this file at the ROOT of your hosting alongside the api/ folder.
 * Visit: https://yourdomain.com/deploy.php and enter your deploy key in the form.
 * (The key is sent in the request body, not the address, so it does not end
 * up in server logs or browser history. Scripts can send an X-Deploy-Key header.)
 *
 * What it does:
 *   1. Downloads latest code from GitHub
 *   2. Checks the download is complete, then copies the new API (PHP) files
 *      over the live ones and removes files that are no longer in the repo
 *      — preserves api/.env, api/vendor/ and api/storage/
 *   3. Same for the frontend — preserves deploy.php, api/, downloads/ and .well-known/
 *   4. Runs any pending DB migrations
 *
 * Add these to api/.env:
 *   DEPLOY_KEY=your_secret_key_here
 *   GITHUB_REPO=your-org/billing
 *   GITHUB_BRANCH=main
 *   GITHUB_TOKEN=ghp_xxx          (only for private repos)
 *   SUPER_ADMIN_PASSWORD=...      (optional, first install only: sets the
 *                                  super admin password while it is locked;
 *                                  remove it from .env afterwards)
 *
 * Repo must have:
 *   api/           → PHP backend source
 *   public_html/   → Built Vue frontend (run: npm run build first)
 */

// Never print PHP errors to the browser: they can include file paths and settings
ini_set('display_errors', 0);
ini_set('display_startup_errors', 0);
ini_set('log_errors', 1);
error_reporting(E_ALL);
ini_set('memory_limit', '512M');

// ── Bootstrap ─────────────────────────────────────────────────────────────────
define('BASE_DIR',  __DIR__);
define('API_DIR',   BASE_DIR . '/api');
define('START_TIME', microtime(true));

// Load api/.env
$envFile = API_DIR . '/.env';
if (file_exists($envFile)) {
    foreach (file($envFile) as $line) {
        $line = trim($line);
        if (!$line || $line[0] === '#') continue;
        if (strpos($line, '=') !== false) {
            [$k, $v] = explode('=', $line, 2);
            $_ENV[trim($k)] = trim($v, " \t\n\r\0\x0B\"'");
        }
    }
}

// ── Auth ──────────────────────────────────────────────────────────────────────
$deployKey = (string)($_ENV['DEPLOY_KEY'] ?? '');
$givenKey  = (string)($_POST['key'] ?? ($_SERVER['HTTP_X_DEPLOY_KEY'] ?? ''));

header('Content-Type: text/html; charset=UTF-8');
header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');
header('Referrer-Policy: no-referrer');

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'POST') {
    // Show the form. A key in the address (?key=) is no longer accepted.
    die(page('Deploy', '<form method="post" autocomplete="off" style="margin-top:16px">'
        . (isset($_GET['key']) ? '<div class="err-box">The key is no longer accepted in the address. Enter it below.</div>' : '')
        . '<label>Deploy key<br><input type="password" name="key" required style="width:100%;padding:8px;margin:8px 0"></label>'
        . '<button type="submit" style="padding:8px 16px">Deploy now</button></form>'));
}

if (strlen($deployKey) < 16 || !hash_equals($deployKey, $givenKey)) {
    usleep(random_int(200000, 600000));
    http_response_code(403);
    die(page('Access Denied', '<div class="err-box">403 — Invalid or missing deploy key.<br>DEPLOY_KEY in api/.env must be set and at least 16 characters.</div>'));
}

// ── Config ────────────────────────────────────────────────────────────────────
$repo   = $_ENV['GITHUB_REPO']   ?? '';
$branch = $_ENV['GITHUB_BRANCH'] ?? 'main';
$token  = $_ENV['GITHUB_TOKEN']  ?? '';

if (!$repo) {
    die(page('Config Error', '<div class="err-box">GITHUB_REPO is not set in api/.env</div>'));
}

// ── Log helpers ───────────────────────────────────────────────────────────────
$log = [];

function log_step(string $icon, string $msg, string $type = 'info'): void {
    global $log;
    $log[] = ['icon' => $icon, 'msg' => $msg, 'type' => $type];
    ob_flush(); flush();
}

function abort(string $msg): void {
    log_step('✖', $msg, 'err');
    echo render_log();
    echo render_banner(false, $msg);
    echo '</div></body></html>';
    exit;
}

// ─────────────────────────────────────────────────────────────────────────────
// STEP 1 — Download repo ZIP from GitHub
// ─────────────────────────────────────────────────────────────────────────────
echo page_open();
log_step('⬇', "Downloading <strong>{$repo}@{$branch}</strong> from GitHub…");

$zipUrl = "https://github.com/{$repo}/archive/refs/heads/{$branch}.tar.gz";

$tmpTar = sys_get_temp_dir() . '/billing_deploy_' . time() . '.tar.gz';
$tmpDir = sys_get_temp_dir() . '/billing_extract_' . time();

// Stream download directly to file to avoid memory exhaustion on large repos
if (function_exists('curl_init')) {
    $fp = fopen($tmpTar, 'wb');
    $ch = curl_init($zipUrl);
    curl_setopt_array($ch, [
        CURLOPT_FILE           => $fp,
        CURLOPT_FOLLOWLOCATION => true,
        CURLOPT_TIMEOUT        => 300,
        CURLOPT_SSL_VERIFYPEER => true,
        CURLOPT_USERAGENT      => 'BillBook-Deployer/1.0',
        CURLOPT_HTTPHEADER     => array_filter([
            $token ? "Authorization: Bearer {$token}" : null,
        ]),
    ]);
    curl_exec($ch);
    $httpCode = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    $curlErr  = curl_error($ch);
    curl_close($ch);
    fclose($fp);

    if ($httpCode === 404) abort("Repo not found (404). Check GITHUB_REPO in api/.env");
    if ($httpCode === 401 || $httpCode === 403) abort("GitHub auth failed ({$httpCode}). Add GITHUB_TOKEN to api/.env");
    if ($httpCode !== 200) abort("GitHub returned HTTP {$httpCode}. cURL: {$curlErr}");
} else {
    $ctx     = stream_context_create(['http' => [
        'timeout' => 300,
        'header'  => $token ? "Authorization: Bearer {$token}\r\n" : '',
        'user_agent' => 'BillBook-Deployer/1.0',
    ]]);
    $data = @file_get_contents($zipUrl, false, $ctx);
    if ($data) { file_put_contents($tmpTar, $data); unset($data); }
}

if (!file_exists($tmpTar) || filesize($tmpTar) < 100) abort('Failed to download archive. Enable cURL or allow_url_fopen.');
log_step('✔', 'Download complete (' . round(filesize($tmpTar) / 1024) . ' KB)', 'ok');

// ─────────────────────────────────────────────────────────────────────────────
// STEP 2 — Extract tar.gz to temp dir (uses PharData — no extension needed)
// ─────────────────────────────────────────────────────────────────────────────
log_step('📦', 'Extracting archive…');

mkdir($tmpDir, 0755, true);

// Try system tar first (low memory), then PharData as fallback
$extracted = false;

if (function_exists('exec')) {
    $out = []; $rc = 0;
    exec('tar -xzf ' . escapeshellarg($tmpTar) . ' -C ' . escapeshellarg($tmpDir) . ' 2>&1', $out, $rc);
    if ($rc === 0) $extracted = true;
    else log_step('⚠', 'exec tar failed: ' . implode(' ', $out), 'warn');
}

if (!$extracted && function_exists('shell_exec')) {
    $result = shell_exec('tar -xzf ' . escapeshellarg($tmpTar) . ' -C ' . escapeshellarg($tmpDir) . ' 2>&1');
    if (is_dir($tmpDir) && count(glob($tmpDir . '/*')) > 0) $extracted = true;
    else log_step('⚠', 'shell_exec tar output: ' . $result, 'warn');
}

if (!$extracted && class_exists('PharData')) {
    try {
        $phar = new PharData($tmpTar);
        $phar->extractTo($tmpDir);
        unset($phar);
        $extracted = true;
    } catch (Throwable $e) {
        log_step('⚠', 'PharData failed: ' . $e->getMessage(), 'warn');
    }
}

@unlink($tmpTar);

if (!$extracted) {
    abort('Cannot extract archive. Enable phar, exec, or shell_exec on this server.');
}

// GitHub names the top folder: owner-repo-branch/
$extractedDirs = glob($tmpDir . '/*', GLOB_ONLYDIR);
if (empty($extractedDirs)) {
    rrmdir($tmpDir);
    abort('ZIP extraction failed — no directories found.');
}
$repoRoot = $extractedDirs[0];
log_step('✔', 'Extracted to temp directory', 'ok');

// ─────────────────────────────────────────────────────────────────────────────
// STEP 3 — Clean + replace API (PHP backend) files
// ─────────────────────────────────────────────────────────────────────────────
log_step('🧹', 'Cleaning old API files…');

$srcApi = $repoRoot . '/api';
if (!is_dir($srcApi)) {
    cleanup($tmpDir);
    abort('api/ folder not found in repo. Make sure GITHUB_REPO is correct.');
}

// Check the download is complete BEFORE touching the live site
foreach (['index.php', 'app', 'routes', 'bootstrap', 'database/migrations'] as $required) {
    if (!file_exists($srcApi . '/' . $required)) {
        cleanup($tmpDir);
        abort("Download looks incomplete (api/{$required} missing). Live site was not changed.");
    }
}
if (is_dir($repoRoot . '/public_html') && !is_file($repoRoot . '/public_html/index.html')) {
    cleanup($tmpDir);
    abort('Download looks incomplete (public_html/index.html missing). Live site was not changed.');
}

log_step('🔄', 'Copying fresh API files…');
// Copy over the live files first (skip .env so we never overwrite secrets),
// then remove files that are no longer in the repo. The site keeps working
// during the copy instead of being empty.
$apiFiles = rcopy($srcApi, API_DIR, ['.env']);
log_step('✔', 'API updated — ' . count($apiFiles) . ' file(s)', 'ok');
$deletedApi = prune_stale(API_DIR, $srcApi, ['.env', 'vendor', 'storage']);
log_step('🗑', "Removed {$deletedApi} old file(s) from api/", 'muted');
log_step('📄', render_file_list($apiFiles, API_DIR, 'api'), 'muted');

// ─────────────────────────────────────────────────────────────────────────────
// STEP 4 — Clean + replace frontend files
// ─────────────────────────────────────────────────────────────────────────────
$srcFrontend = $repoRoot . '/public_html';

if (!is_dir($srcFrontend)) {
    log_step('⚠', 'public_html/ not found in repo — skipping frontend. Build and commit first: npm run build', 'warn');
} else {
    log_step('🔄', 'Copying fresh frontend files…');
    $feFiles = rcopy($srcFrontend, BASE_DIR, ['deploy.php', 'api']);
    log_step('✔', 'Frontend updated — ' . count($feFiles) . ' file(s)', 'ok');
    // Remove old files, keeping deploy.php, api/, downloads/ and .well-known/
    $deletedFe = prune_stale(BASE_DIR, $srcFrontend, ['deploy.php', 'api', 'downloads', '.well-known']);
    log_step('🗑', "Removed {$deletedFe} old file(s) from frontend", 'muted');
    log_step('📄', render_file_list($feFiles, BASE_DIR, ''), 'muted');
}

// ─────────────────────────────────────────────────────────────────────────────
// STEP 4b — Self-update deploy.php from repo (so migration logic stays current)
// ─────────────────────────────────────────────────────────────────────────────
$repoDeployPhp = $repoRoot . '/deploy.php';
if (is_file($repoDeployPhp)) {
    $live = BASE_DIR . '/deploy.php';
    $old  = md5_file($live);
    $new  = md5_file($repoDeployPhp);
    if ($old !== $new) {
        copy($repoDeployPhp, $live);
        log_step('✔', 'deploy.php updated from repo', 'ok');
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// STEP 5 — Run DB migrations
// ─────────────────────────────────────────────────────────────────────────────
log_step('🗄', 'Running database migrations…');
$migLog = runMigrations();
$migLog = array_merge($migLog, setLockedSuperAdminPassword());
foreach ($migLog as $m) {
    log_step(
        $m['status'] === 'done' ? '✔' : ($m['status'] === 'skip' ? '·' : '✖'),
        htmlspecialchars($m['name']) . ($m['error'] ?? ''),
        $m['status'] === 'done' ? 'ok' : ($m['status'] === 'fail' ? 'err' : 'muted')
    );
}

// ─────────────────────────────────────────────────────────────────────────────
// Done
// ─────────────────────────────────────────────────────────────────────────────
cleanup($tmpDir);

$elapsed  = round(microtime(true) - START_TIME, 2);
$hasError = (bool) array_filter($log, fn($l) => $l['type'] === 'err');
log_step('🎉', "Finished in {$elapsed}s", 'ok');

echo render_log();
echo render_banner(!$hasError, $hasError ? 'Deployment completed with errors.' : 'Deployment successful!');
echo '</div></body></html>';

// ══════════════════════════════════════════════════════════════════════════════
// Helpers
// ══════════════════════════════════════════════════════════════════════════════

/**
 * Delete all files and subdirectories inside $dir, skipping entries whose
 * basename is in $except. Returns count of deleted items.
 */
function clean_dir(string $dir, array $except = []): int {
    if (!is_dir($dir)) return 0;
    $count = 0;
    foreach (new DirectoryIterator($dir) as $item) {
        if ($item->isDot()) continue;
        if (in_array($item->getFilename(), $except)) continue;
        if ($item->isDir()) {
            rrmdir($item->getPathname());
        } else {
            unlink($item->getPathname());
        }
        $count++;
    }
    return $count;
}

/**
 * Recursively copy $src → $dst, skipping filenames listed in $skip.
 * Returns list of copied file paths.
 */
function rcopy(string $src, string $dst, array $skip = [], array &$copied = []): array {
    if (!is_dir($dst)) mkdir($dst, 0755, true);
    foreach (new DirectoryIterator($src) as $item) {
        if ($item->isDot()) continue;
        if (in_array($item->getFilename(), $skip)) continue;
        $srcPath = $item->getPathname();
        $dstPath = $dst . '/' . $item->getFilename();
        if ($item->isDir()) {
            rcopy($srcPath, $dstPath, [], $copied);
        } else {
            copy($srcPath, $dstPath);
            $copied[] = $dstPath;
        }
    }
    return $copied;
}

/**
 * Delete anything under $live that does not exist under $src.
 * Top-level names in $keep are never touched. Returns how many were removed.
 */
function prune_stale(string $live, string $src, array $keep = [], bool $top = true): int {
    if (!is_dir($live)) return 0;
    $count = 0;
    foreach (new DirectoryIterator($live) as $item) {
        if ($item->isDot()) continue;
        $name = $item->getFilename();
        if ($top && in_array($name, $keep, true)) continue;
        $srcPath = $src . '/' . $name;
        if ($item->isDir() && !$item->isLink()) {
            if (is_dir($srcPath)) {
                $count += prune_stale($item->getPathname(), $srcPath, [], false);
            } else {
                rrmdir($item->getPathname());
                $count++;
            }
        } elseif (!file_exists($srcPath) || is_dir($srcPath)) {
            unlink($item->getPathname());
            $count++;
        }
    }
    return $count;
}

/** Recursively delete a directory and all its contents. */
function rrmdir(string $dir): void {
    if (!is_dir($dir)) return;
    foreach (new DirectoryIterator($dir) as $item) {
        if ($item->isDot()) continue;
        $item->isDir() ? rrmdir($item->getPathname()) : unlink($item->getPathname());
    }
    rmdir($dir);
}

function cleanup(string $tmpDir): void { rrmdir($tmpDir); }

/** Run SQL migration files from api/database/migrations/ */
/**
 * First-install helper: if SUPER_ADMIN_PASSWORD is set in api/.env, give it to
 * super admin accounts that are still locked (password '!', as seeded by
 * migration 010). Accounts that already have a password are never touched.
 */
function setLockedSuperAdminPassword(): array {
    $plain = (string)($_ENV['SUPER_ADMIN_PASSWORD'] ?? '');
    if ($plain === '' || empty($_ENV['DB_DATABASE'])) return [];
    if (strlen($plain) < 12) {
        return [['status' => 'fail', 'name' => 'SUPER_ADMIN_PASSWORD', 'error' => ' — must be at least 12 characters; not used']];
    }
    try {
        $pdo = new PDO(
            "mysql:host=" . ($_ENV['DB_HOST'] ?? '127.0.0.1') . ";port=" . ($_ENV['DB_PORT'] ?? '3306') . ";dbname={$_ENV['DB_DATABASE']};charset=utf8mb4",
            $_ENV['DB_USERNAME'] ?? 'root', $_ENV['DB_PASSWORD'] ?? '',
            [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]
        );
        $stmt = $pdo->prepare("UPDATE users SET password = ?, updated_at = NOW() WHERE is_super_admin = 1 AND password = '!'");
        $stmt->execute([password_hash($plain, PASSWORD_BCRYPT)]);
        $n = $stmt->rowCount();
        return $n > 0 ? [['status' => 'done', 'name' => "Super admin password set ({$n} account). Remove SUPER_ADMIN_PASSWORD from api/.env now."]] : [];
    } catch (Throwable $e) {
        return [['status' => 'fail', 'name' => 'Super admin password', 'error' => ' — could not update']];
    }
}

function runMigrations(): array {
    $log = [];
    try {
        // Load env vars manually (PDO, no framework)
        $host = $_ENV['DB_HOST']     ?? '127.0.0.1';
        $port = $_ENV['DB_PORT']     ?? '3306';
        $db   = $_ENV['DB_DATABASE'] ?? '';
        $user = $_ENV['DB_USERNAME'] ?? 'root';
        $pass = $_ENV['DB_PASSWORD'] ?? '';

        if (!$db) {
            $log[] = ['status' => 'skip', 'name' => 'DB_DATABASE not set in api/.env — skipping migrations'];
            return $log;
        }

        $pdo = new PDO("mysql:host={$host};port={$port};dbname={$db};charset=utf8mb4", $user, $pass, [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        ]);

        $pdo->exec("CREATE TABLE IF NOT EXISTS _migrations (
            id INT AUTO_INCREMENT PRIMARY KEY,
            filename VARCHAR(255) NOT NULL UNIQUE,
            applied_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )");

        $applied = $pdo->query("SELECT filename FROM _migrations ORDER BY filename")
                       ->fetchAll(PDO::FETCH_COLUMN);

        // Look for migration files in api/database/migrations/
        $migDir = API_DIR . '/database/migrations';
        $files  = is_dir($migDir) ? glob($migDir . '/*.sql') : [];
        sort($files);

        if (empty($files)) {
            $log[] = ['status' => 'skip', 'name' => 'No SQL migration files found in api/database/migrations/'];
            return $log;
        }

        foreach ($files as $file) {
            $name = basename($file);
            if (in_array($name, $applied)) {
                $log[] = ['status' => 'skip', 'name' => $name];
                continue;
            }
            $sql        = file_get_contents($file);
            $statements = array_filter(
                array_map('trim', explode(';', preg_replace('/--[^\n]*/', '', $sql))),
                fn($s) => $s !== ''
            );
            // No transaction wrapper — MySQL DDL (CREATE TABLE, ALTER TABLE) causes
            // implicit commit, leaving PDO's transaction state stale and causing
            // a secondary exception on rollBack(). Run statements directly instead.
            try {
                foreach ($statements as $stmt) {
                    try { $pdo->exec($stmt); }
                    catch (PDOException $se) {
                        // Ignore "already exists" errors so migrations are idempotent
                        $code = (int)$se->errorInfo[1];
                        if (!in_array($code, [1060, 1061, 1050, 1068, 1826], true)) throw $se;
                    }
                }
                $pdo->prepare("INSERT INTO _migrations (filename) VALUES (?)")->execute([$name]);
                $log[] = ['status' => 'done', 'name' => $name];
            } catch (PDOException $e) {
                $log[] = ['status' => 'fail', 'name' => $name, 'error' => ' — ' . $e->getMessage()];
                break;
            }
        }
    } catch (Throwable $e) {
        $log[] = ['status' => 'fail', 'name' => 'DB connection failed', 'error' => ' — ' . $e->getMessage()];
    }
    return $log;
}

function render_file_list(array $files, string $baseDir, string $prefix): string {
    if (empty($files)) return 'No files copied.';
    $base  = rtrim($baseDir, '/\\');
    $items = '';
    foreach ($files as $f) {
        $rel    = ltrim(str_replace([$base, '\\'], ['', '/'], $f), '/');
        $items .= '<li>' . htmlspecialchars($prefix ? $prefix . '/' . $rel : $rel) . '</li>';
    }
    return '<details><summary>' . count($files) . ' files — click to expand</summary>'
         . '<ul>' . $items . '</ul></details>';
}

function render_log(): string {
    global $log;
    $out = '';
    foreach ($log as $l) {
        $cls = ['ok' => 'ok', 'err' => 'err', 'warn' => 'warn', 'muted' => 'mu', 'info' => ''][$l['type']] ?? '';
        $out .= "<div class=\"row{$cls}\"><span class=\"ic\">{$l['icon']}</span><span>{$l['msg']}</span></div>";
    }
    return $out;
}

function render_banner(bool $ok, string $msg): string {
    $cls = $ok ? 'ok' : 'err';
    $ico = $ok ? '✔' : '✖';
    return "<div class=\"banner {$cls}\">{$ico} {$msg}</div>";
}

function page_open(): string {
    $host = htmlspecialchars($_SERVER['HTTP_HOST'] ?? 'localhost');
    $now  = date('Y-m-d H:i:s');
    return <<<HTML
<!DOCTYPE html><html lang="en"><head>
<meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>BillBook Deployer</title>
<style>
*{box-sizing:border-box}
body{font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',sans-serif;max-width:700px;margin:32px auto;padding:0 18px;background:#f8fafc;color:#1e293b}
h1{font-size:1.25rem;font-weight:700;margin:0 0 2px}
.sub{color:#64748b;font-size:.82rem;margin-bottom:22px}
.wrap{background:#fff;border:1px solid #e2e8f0;border-radius:14px;padding:20px}
.row,.rowok,.rowerr,.rowwarn,.rowmu{display:flex;align-items:flex-start;gap:10px;padding:8px 12px;border-radius:8px;margin-bottom:3px;font-size:.86rem;border:1px solid #e2e8f0;background:#fff}
.rowok{border-color:#bbf7d0;background:#f0fdf4}
.rowerr{border-color:#fecaca;background:#fff5f5}
.rowwarn{border-color:#fde68a;background:#fffbeb}
.rowmu{opacity:.5}
.ic{flex-shrink:0;width:20px;text-align:center}
.banner{padding:13px 16px;border-radius:10px;margin-top:18px;font-weight:600;font-size:.93rem}
.banner.ok{background:#dcfce7;color:#166534;border:1px solid #bbf7d0}
.banner.err{background:#fee2e2;color:#991b1b;border:1px solid #fecaca}
.err-box{background:#fee2e2;color:#991b1b;padding:16px;border-radius:10px;border:1px solid #fecaca}
details{margin:2px 0}
summary{font-size:.78rem;color:#64748b;cursor:pointer}
ul{margin:4px 0 0 16px;padding:0;list-style:disc;font-family:monospace;font-size:.75rem;color:#475569}
</style></head><body>
<h1>🚀 BillBook Deployer</h1>
<p class="sub">{$host} &nbsp;·&nbsp; {$now}</p>
<div class="wrap">
HTML;
}

function page(string $title, string $body): string {
    return page_open() . $body . '</div></body></html>';
}
