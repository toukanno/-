"""外部通信や本番 DB を使わずに、入力から登録までの HTTP 境界を確認する。"""
import http.cookiejar
import os
from pathlib import Path
import re
import shutil
import socket
import sqlite3
import subprocess
import tempfile
import time
import unittest
import urllib.error
import urllib.parse
import urllib.request


def client():
    return urllib.request.build_opener(
        urllib.request.ProxyHandler({}),
        urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()),
    )


class ContactTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        root = Path(directory.name)
        public = root / "public"
        public.mkdir()
        self.public = public
        for file in ("contact.php", "contact_lib.php", "mail_confirm.php", "insert.php", "contact.html"):
            shutil.copyfile(Path(__file__).resolve().parents[1] / file, public / file)
        rates = root / "rates"
        rates.mkdir(mode=0o700)
        # 実際の認証情報を子プロセスに渡さず、DB 未設定時の拒否を検証する。
        env = {k: v for k, v in os.environ.items() if not k.startswith("DB_")}
        env["CONTACT_RATE_DIR"] = str(rates)
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            port = listener.getsockname()[1]
        address = f"127.0.0.1:{port}"
        self.base = f"http://{address}/"
        self.browser = client()
        process = subprocess.Popen(
            ["php", "-d", f"session.save_path={root}", "-S", address, "-t", str(public)],
            env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        self.addCleanup(process.wait, timeout=5)
        self.addCleanup(process.terminate)
        for _ in range(100):
            if process.poll() is not None:
                self.fail("PHP server exited")
            try:
                with socket.create_connection(("127.0.0.1", port), timeout=1):
                    return
            except OSError:
                time.sleep(0.02)
        self.fail("PHP server unavailable")

    def request(self, path, status, data=None):
        body = urllib.parse.urlencode(data).encode() if data is not None else None
        try:
            response = self.browser.open(self.base + path, body, timeout=5)
        except urllib.error.HTTPError as exc:
            response = exc
        with response:
            self.assertEqual(response.status, status, path)
            return response.read().decode()

    def token(self, html):
        tokens = re.findall(r'name="csrf_token" value="([a-f0-9]{64})"', html)
        self.assertEqual(len(tokens), 1)
        return tokens[0]

    def test_flow(self):
        self.assertIn("contact.php", self.request("contact.html", 200))
        self.request("mail_confirm.php", 405)
        self.request("insert.php", 405)
        form = self.token(self.request("contact.php", 200))
        self.request("mail_confirm.php", 403, {})
        self.request("mail_confirm.php", 403, {"csrf_token[]": form})
        self.request("mail_confirm.php", 422, {"csrf_token": form, "name[]": "x"})
        self.request("insert.php", 403, {"csrf_token": form})
        fields = dict(name='"<b>太郎</b>', age="20代", mail="a@example.org",
                      comments="</textarea>", csrf_token=form)
        confirm = self.request("mail_confirm.php", 200, fields)
        self.assertNotIn("<b>", confirm)
        self.assertIn("&quot;&lt;b&gt;", confirm)
        self.assertIn("&lt;/textarea&gt;", confirm)
        self.assertNotIn('name="mail"', confirm)
        self.request("mail_confirm.php", 403, fields)
        pending = {"csrf_token": self.token(confirm)}
        self.assertNotEqual(pending["csrf_token"], form)
        original, self.browser = self.browser, client()
        self.request("insert.php", 403, pending)
        self.browser = original
        self.request("insert.php", 422, {**pending, "mail": "other@example.org"})
        error = self.request("insert.php", 503, pending)
        self.assertNotIn("DB_", error)
        self.assertNotIn("PDO", error)
        self.request("insert.php", 403, pending)

    def test_success_and_replay(self):
        # 接続先だけを差し替えるテスト専用エントリを一時ディレクトリ内に作成する。
        (self.public / "submit.php").write_text(
            """<?php
require_once __DIR__ . '/contact_lib.php';
contactRegister(static fn(): PDO => new PDO('sqlite:' . dirname(__DIR__) . '/contact.sqlite'));
echo 'registered';
""", encoding="utf-8")
        db = sqlite3.connect(self.public.parent / "contact.sqlite")
        self.addCleanup(db.close)
        db.execute("CREATE TABLE contactform(name TEXT, mail TEXT, age TEXT, comments TEXT)")
        data = dict(name="O'Connor", mail="a@example.org", age="30代", comments="</textarea>")
        first = self.token(self.request("contact.php", 200))
        confirm = self.request("mail_confirm.php", 200, dict(data, csrf_token=first))
        edited = self.request("contact.php", 200)
        self.assertIn("&lt;/textarea&gt;", edited)
        data["name"] = "O'Connor & 山田"
        second = self.request("mail_confirm.php", 200, dict(data, csrf_token=self.token(edited)))
        self.request("submit.php", 403, {"csrf_token": self.token(confirm)})
        submitted = {"csrf_token": self.token(second)}
        self.assertEqual(self.request("submit.php", 200, submitted), "registered")
        self.request("submit.php", 403, submitted)
        self.assertEqual(db.execute("SELECT * FROM contactform").fetchall(), [tuple(data.values())])

    def test_session_write_failure_stops_before_database(self):
        # アプリと同じファイルセッションを読み、保存だけが失敗する状況を再現する。
        failure = """<?php
session_set_save_handler(new class extends SessionHandler {
    public function write(string $id, string $data): bool { return false; }
}, true);
"""
        (self.public / "unavailable.php").write_text(failure + """
require_once __DIR__ . '/contact_lib.php';
contactRegister(static function (): PDO {
    touch(dirname(__DIR__) . '/db-opened');
    return new PDO('sqlite::memory:');
});
""", encoding="utf-8")
        fields = dict(name='山田', age='20代', mail='test@example.org',
                      csrf_token=self.token(self.request("contact.php", 200)))
        pending = self.token(self.request("mail_confirm.php", 200, fields))
        self.request("unavailable.php", 503, {"csrf_token": pending})
        self.assertFalse((self.public.parent / "db-opened").exists())

        # 保存できなかったトークンを利用者に発行しない。
        for page in ["contact.php", "mail_confirm.php"]:
            self.browser = client()
            (self.public / "bad.php").write_text(
                failure + f"require __DIR__ . '/{page}';", encoding="utf-8")
            payload = None
            if page == "mail_confirm.php":
                payload = dict(fields, csrf_token=self.token(self.request("contact.php", 200)))
            self.assertNotIn("csrf_token", self.request("bad.php", 503, payload))

    def test_rate_limit_across_sessions(self):
        for i in range(11):
            self.browser = client()
            form = self.token(self.request("contact.php", 200))
            self.request("mail_confirm.php", 422 if i < 10 else 429, {"csrf_token": form})


if __name__ == "__main__":
    unittest.main()
