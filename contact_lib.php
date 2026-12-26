<?php
declare(strict_types=1);

const CONTACT_AGES = ['10代', '20代', '30代', '40代', '50代', '60代以上'];
const CONTACT_TTL = 900;
const CONTACT_LIMITS = ['confirm' => 10, 'insert' => 5];
const CONTACT_WINDOW = 600;

function contactEscape(string $value): string
{
    return htmlspecialchars($value, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

// 保存用の値と HTML 表示用の値を混ぜない。配列、不正な UTF-8、制御文字も拒否する。
function contactValidate(array $input): ?array
{
    $data = [];
    foreach (['name' => 100, 'mail' => 254, 'age' => 10, 'comments' => 2000] as $key => $limit) {
        $value = $input[$key] ?? '';
        if (!is_string($value) || strlen($value) > $limit * 4) {
            return null;
        }
        if ($key === 'comments') {
            $value = str_replace(["\r\n", "\r"], "\n", $value);
        }
        $disallowed = $key === 'comments' ? '/[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]/' : '/[\x00-\x1F\x7F]/';
        if (preg_match($disallowed, $value) || !preg_match('/\A.{0,' . $limit . '}\z/us', $value)) {
            return null;
        }
        $data[$key] = trim($value);
    }
    if (!preg_match('/\S/u', $data['name']) || !filter_var($data['mail'], FILTER_VALIDATE_EMAIL)
        || !in_array($data['age'], CONTACT_AGES, true)) {
        return null;
    }
    return $data;
}

function contactError(int $status, string $message): never
{
    http_response_code($status);
    echo '<!doctype html><html lang="ja"><meta charset="utf-8"><title>お問い合わせ</title><p>',
        contactEscape($message), '</p><a href="contact.php">入力画面へ戻る</a></html>';
    exit;
}

function contactStart(string $method): void
{
    ini_set('display_errors', '0');
    header('Content-Type: text/html; charset=UTF-8');
    header("Content-Security-Policy: default-src 'none'; style-src 'self'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'");
    header('Referrer-Policy: no-referrer');
    header('X-Content-Type-Options: nosniff');
    if ($_SERVER['REQUEST_METHOD'] !== $method) {
        header("Allow: $method");
        contactError(405, '許可されていないメソッドです。');
    }
    session_name('contact_session');
    if (!session_start([
        'use_strict_mode' => 1,
        'use_only_cookies' => 1,
        'cookie_httponly' => 1,
        'cookie_samesite' => 'Lax',
        // 本番は HTTPS 必須。PHP 組み込みサーバーだけローカル開発に対応する。
        'cookie_secure' => PHP_SAPI !== 'cli-server',
    ])) {
        contactError(503, '現在受付を停止しています。');
    }
    header('Cache-Control: no-store');
    if (($_SESSION['pending']['expires'] ?? 0) <= time()) {
        unset($_SESSION['pending']);
    }
}

// PHP のセッション保存失敗は、戻り値が true でも警告だけが発生する場合がある。
function contactSaveSession(): void
{
    $warning = false;
    set_error_handler(static function () use (&$warning): bool {
        $warning = true;
        return true;
    }, E_WARNING);
    try {
        $saved = session_write_close();
    } catch (Throwable) {
        $saved = false;
    } finally {
        restore_error_handler();
    }
    if (!$saved || $warning) {
        error_log('Contact session save failed');
        contactError(503, '現在受付を停止しています。');
    }
}

function contactCheckToken(mixed $provided, ?string $expected): void
{
    if (!is_string($provided) || !$expected || !hash_equals($expected, $provided)) {
        contactError(403, '入力が無効か、有効期限が切れました。もう一度入力してください。');
    }
}

// セッションを作り直しても同じ送信元には同じ制限を適用する。
// 単一ホスト用。保存先のロックを取得してから読み取り、集計、置換を行う。
function contactAllow(string $directory, string $ip, string $stage, int $now): bool
{
    $dir = realpath($directory);
    $root = realpath(($_SERVER['DOCUMENT_ROOT'] ?? '') ?: __DIR__);
    if (!str_starts_with($directory, '/') || !$dir || !$root || !is_dir($dir)
        || str_starts_with($dir . '/', rtrim($root, '/') . '/')
        || fileperms($dir) === false || (fileperms($dir) & 0077)
        || !filter_var($ip, FILTER_VALIDATE_IP) || !isset(CONTACT_LIMITS[$stage])) {
        throw new RuntimeException('Invalid rate limit configuration');
    }
    $path = $dir . '/' . $stage . '.json';
    $lock = fopen($path . '.lock', 'c');
    if (!$lock) {
        throw new RuntimeException('Cannot open lock');
    }
    try {
        if (!flock($lock, LOCK_EX)) {
            throw new RuntimeException('Cannot acquire lock');
        }
        $hits = is_file($path) ? json_decode(file_get_contents($path), true, 4, JSON_THROW_ON_ERROR) : [];
        if (!is_array($hits)) {
            throw new RuntimeException('Invalid rate limit data');
        }
        foreach ($hits as $key => $times) {
            $hits[$key] = array_values(array_filter($times, static fn(int $t): bool => $t > $now - CONTACT_WINDOW));
            if (!$hits[$key]) {
                unset($hits[$key]);
            }
        }
        $key = hash('sha256', inet_pton($ip));
        if (count($hits[$key] ?? []) >= CONTACT_LIMITS[$stage]
            || (!isset($hits[$key]) && count($hits) >= 1024)) {
            return false;
        }
        $hits[$key][] = $now;
        $json = json_encode($hits, JSON_THROW_ON_ERROR);
        if (file_put_contents($path . '.tmp', $json) !== strlen($json) || !rename($path . '.tmp', $path)) {
            throw new RuntimeException('Cannot save counters');
        }
        return true;
    } finally {
        fclose($lock);
    }
}

function contactThrottle(string $stage): void
{
    try {
        $allowed = contactAllow((string)getenv('CONTACT_RATE_DIR'), $_SERVER['REMOTE_ADDR'] ?? '', $stage, time());
    } catch (Throwable) {
        contactError(503, '現在受付を停止しています。');
    }
    if (!$allowed) {
        header('Retry-After: ' . CONTACT_WINDOW);
        contactError(429, '送信回数の上限に達しました。10分後にお試しください。');
    }
}

function contactDatabase(): PDO
{
    $config = [];
    foreach (['DB_HOST', 'DB_NAME', 'DB_USER', 'DB_PASS'] as $key) {
        $value = getenv($key);
        if ($value === false || $value === '') {
            throw new RuntimeException('Missing database configuration');
        }
        $config[$key] = $value;
    }
    // DSN 内に追加のパラメータを混入させない。
    if (!preg_match('/\A[a-zA-Z0-9_.:-]+\z/', $config['DB_HOST'])
        || !preg_match('/\A[a-zA-Z0-9_-]+\z/', $config['DB_NAME'])) {
        throw new RuntimeException('Invalid database configuration');
    }
    return new PDO(
        "mysql:host={$config['DB_HOST']};dbname={$config['DB_NAME']};charset=utf8mb4",
        $config['DB_USER'],
        $config['DB_PASS'],
        [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION, PDO::ATTR_EMULATE_PREPARES => false]
    );
}

function contactInsert(PDO $db, array $data): void
{
    $statement = $db->prepare(
        'INSERT INTO contactform (name, mail, age, comments) VALUES (:name, :mail, :age, :comments)'
    );
    $statement->execute($data);
}

// 接続先は呼び出し側で固定し、テストでも同じ登録処理を使う。
function contactRegister(callable $connect): void
{
    contactStart('POST');
    contactCheckToken($_POST['csrf_token'] ?? null, $_SESSION['pending']['token'] ?? null);
    contactThrottle('insert');

    $data = contactValidate($_SESSION['pending']['data'] ?? []);
    if ($data === null || array_keys($_POST) !== ['csrf_token']) {
        contactError(422, '確認画面から登録してください。');
    }

    // セッションのロックを保持したまま送信権を消費し、連続クリックでの再登録を防ぐ。
    unset($_SESSION['pending']);
    contactSaveSession();
    try {
        contactInsert($connect(), $data);
    } catch (Throwable) {
        // 例外の詳細や接続情報、入力値をレスポンス・ログに残さない。
        error_log('Contact registration failed');
        contactError(503, '登録できませんでした。時間をおいて再度お試しください。');
    }
}
