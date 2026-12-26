<?php
declare(strict_types=1);
require_once __DIR__ . '/contact_lib.php';
contactStart('POST');
contactCheckToken($_POST['csrf_token'] ?? null, $_SESSION['form_token'] ?? null);
contactThrottle('confirm');

$data = contactValidate($_POST);
if ($data === null) {
    contactError(422, '名前、メールアドレス、年代、コメントの入力内容を確認してください。');
}
// 確認済みの内容はサーバーだけで保持し、送信用には別のワンタイムトークンを発行する。
unset($_SESSION['form_token']);
$_SESSION['pending'] = [
    'data' => $data,
    'token' => bin2hex(random_bytes(32)),
    'expires' => time() + CONTACT_TTL,
];
contactSaveSession();
?>
<!DOCTYPE html>
<html lang="ja">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>お問い合わせ内容確認</title>
  <link rel="stylesheet" href="style2.css">
</head>
<body>
  <h1>お問い合わせ内容確認</h1>
  <div class="confirm">
    <p>内容をご確認のうえ、15分以内に「登録する」を押してください。</p>
    <p>名前<br><?= contactEscape($data['name']) ?></p>
    <p>メールアドレス<br><?= contactEscape($data['mail']) ?></p>
    <p>年齢<br><?= contactEscape($data['age']) ?></p>
    <p>コメント<br><?= nl2br(contactEscape($data['comments'])) ?></p>
    <form action="contact.php" method="get">
      <input type="submit" class="button1" value="戻って修正する">
    </form>
    <form action="insert.php" method="post">
      <input type="hidden" name="csrf_token" value="<?= contactEscape($_SESSION['pending']['token']) ?>">
      <input type="submit" class="button2" value="登録する">
    </form>
  </div>
</body>
</html>
