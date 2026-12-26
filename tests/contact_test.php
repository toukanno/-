<?php
declare(strict_types=1);
if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}
require_once __DIR__ . '/../contact_lib.php';

// 本番環境の assert 設定にかかわらず、検証失敗は必ず非ゼロ終了にする。
function checkContact(bool $condition, string $label): void
{
    if (!$condition) {
        throw new RuntimeException("Failed: $label");
    }
}

$valid = [
    'name' => "O'Connor & 山田",
    'mail' => 'me@example.org',
    'age' => '20代',
    'comments' => "行1\n行2 <test> ' \"",
];
checkContact(contactValidate($valid) === $valid, 'preserve original text');
checkContact(contactValidate(['comments' => ''] + $valid) !== null, 'optional comments');
checkContact(contactValidate(['name' => str_repeat('名', 100)] + $valid) !== null, 'multibyte length');
checkContact(contactEscape("<>'\"&") === '&lt;&gt;&#039;&quot;&amp;', 'HTML encoding');
foreach ([
    ['mail' => 'invalid'], ['mail' => ['nested']], ['age' => '不正'], ['age' => ''],
    ['name' => '　 '], ['name' => "a\rb"], ['name' => str_repeat('名', 101)],
    ['comments' => ['nested']], ['comments' => "\x00"], ['comments' => "\xff"],
    ['comments' => str_repeat('a', 2001)],
] as $index => $change) {
    checkContact(contactValidate($change + $valid) === null, "reject invalid data #$index");
}

// ブラウザが改行を CRLF で送った場合も、入力欄と同じ文字数で判定する。
$multiline = str_repeat('あ', 1998) . "\r\n末";
checkContact(contactValidate(['comments' => $multiline] + $valid)['comments']
    === str_repeat('あ', 1998) . "\n末", 'normalize line endings before counting');
checkContact(contactValidate(['comments' => $multiline . '尾'] + $valid) === null, 'multiline limit');

// 外部のデータベースへ接続せず、SQL のバインド結果を実データで照合する。
$database = new PDO('sqlite::memory:', null, null, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
$database->exec('CREATE TABLE contactform (name TEXT, mail TEXT, age TEXT, comments TEXT)');
contactInsert($database, $valid);
checkContact($database->query('SELECT * FROM contactform')->fetchAll(PDO::FETCH_ASSOC) === [$valid], 'SQL roundtrip');

$dir = sys_get_temp_dir() . '/contact-' . bin2hex(random_bytes(12));
mkdir($dir, 0700);
try {
    $ip = '192.0.2.1';
    for ($i = 0; $i < CONTACT_LIMITS['insert']; $i++) {
        checkContact(contactAllow($dir, $ip, 'insert', 1000), 'initial quota');
    }
    checkContact(!contactAllow($dir, $ip, 'insert', 1599), 'rate cap');
    checkContact(contactAllow($dir, '192.0.2.2', 'insert', 1599), 'per-address');
    checkContact(contactAllow($dir, $ip, 'confirm', 1599), 'per-stage');
    checkContact(contactAllow($dir, $ip, 'insert', 1600), 'expiry');
    file_put_contents($dir . '/insert.json', '{');
    try {
        contactAllow($dir, $ip, 'insert', 1700);
        throw new RuntimeException('corrupt state accepted');
    } catch (JsonException) {
        // 壊れたカウンターで上限をリセットしてはならない。
    }
} finally {
    foreach (glob($dir . '/*') as $file) {
        unlink($file);
    }
    rmdir($dir);
}
echo "Contact tests passed\n";
