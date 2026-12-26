<?php
declare(strict_types=1);
require_once __DIR__ . '/contact_lib.php';
contactStart('GET');

$_SESSION['form_token'] ??= bin2hex(random_bytes(32));
$draft = $_SESSION['pending']['data'] ?? [];
contactSaveSession();
?>
<!DOCTYPE html>
<html lang="ja">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>お問い合わせフォーム</title>
  <link rel="stylesheet" href="style.css">
</head>
<body>
  <h1>お問い合わせフォーム</h1>
  <form action="mail_confirm.php" method="post">
    <input type="hidden" name="csrf_token" value="<?= contactEscape($_SESSION['form_token']) ?>">
    <div>
      <label for="name">名前</label><br>
      <input type="text" id="name" name="name" class="text" placeholder="山田 太郎" required
             maxlength="100" value="<?= contactEscape($draft['name'] ?? '') ?>">
    </div>
    <div>
      <label for="mail">メールアドレス</label><br>
      <input type="email" id="mail" name="mail" class="text" placeholder="name@example.com" required
             maxlength="254" value="<?= contactEscape($draft['mail'] ?? '') ?>">
    </div>
    <div>
      <label for="age">年齢</label><br>
      <select id="age" name="age" class="dropdown" required>
        <option value="">選択してください</option>
        <?php foreach (CONTACT_AGES as $age): ?>
          <option value="<?= contactEscape($age) ?>"<?= ($draft['age'] ?? '') === $age ? ' selected' : '' ?>><?= contactEscape($age) ?></option>
        <?php endforeach; ?>
      </select>
    </div>
    <div>
      <label for="comments">コメント</label><br>
      <textarea id="comments" name="comments" rows="5" cols="40" maxlength="2000"
                placeholder="お問い合わせ内容をご記入ください"><?= contactEscape($draft['comments'] ?? '') ?></textarea>
    </div>
    <div>
      <input type="submit" class="submit" value="確認する">
    </div>
  </form>
</body>
</html>
