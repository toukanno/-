<?php
declare(strict_types=1);
require_once __DIR__ . '/contact_lib.php';
contactRegister('contactDatabase');
?>
<!DOCTYPE html>
<html lang="ja">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>お問い合わせフォーム</title>
  <link rel="stylesheet" href="style2.css">
</head>
<body>
  <h1>お問い合わせフォーム</h1>
  <div class="confirm">
    <p>お問い合わせ有難うございました。<br>3営業日以内に担当者よりご連絡差し上げます。</p>
  </div>
</body>
</html>
