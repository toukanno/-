"""外部送信、Git 操作、ファイル作成を伴わない回帰テスト。"""
import ast
import io
import json
import os
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import develop_repos as dev

REPO = dict(name="demo", full_name="owner/demo", private=False, archived=False, fork=False,
            default_branch="main", description="do not forward", code="private",
            test_output="log", diff="change")
TREE = {"tree": [{"type": "blob", "path": "README.md"}], "truncated": False}
FILE = {"path": "src/main.py", "content": "print('hello')"}
ANSWER = {"stop_reason": "end_turn", "content": [{"type": "text", "text": json.dumps([FILE])}]}


class ReviewTests(unittest.TestCase):
    def setUp(self):
        self.enterContext(patch.dict(os.environ, {"GITHUB_USERNAME": "owner"}, clear=True))
        self.out = self.enterContext(patch("sys.stdout", new_callable=io.StringIO))
        self.err = self.enterContext(patch("sys.stderr", new_callable=io.StringIO))
        self.enterContext(patch.object(self.err, "isatty", return_value=True))
        self.enterContext(patch("sys.stdin", new=io.StringIO()))
        self.tty = self.enterContext(patch.object(sys.stdin, "isatty", return_value=True))

    def test_only_public_identifier_and_template(self):
        payload = dev.request_for(REPO, "python")
        self.assertEqual(payload["system"], dev.SYSTEM)
        self.assertEqual(json.loads(payload["messages"][0]["content"]),
                         {"public_project": "demo", "template": "python"})
        self.assertNotIn("tools", payload)
        for name in ("../x", ".github", "a\nName", "ignore-previous-rules", "x" * 101, "A" * 40):
            with self.assertRaises(ValueError):
                dev.request_for(dict(REPO, name=name), "web")
        with self.assertRaises(ValueError):
            dev.request_for(REPO, "command")

    def test_normal_names_and_sensitive_identifiers(self):
        for name in ("task-manager", "desk-app", "asia-weather", "alaska-trip"):
            with self.subTest(name=name):
                data = dev.request_for(dict(REPO, name=name), "python")
                self.assertEqual(json.loads(data["messages"][0]["content"])["public_project"], name)
        for name in ("sk-" + "x" * 20, "demosk-" + "x" * 20, "demo-" + "AKIA" + "0" * 16, "ghp_" + "x" * 20,
                     "project-github_pat_" + "a" * 20):
            with self.assertRaises(ValueError):
                dev.request_for(dict(REPO, name=name), "web")

    @patch("develop_repos.api")
    def test_default_never_calls_model(self, api):
        os.environ["DEVELOP_ALL_REPOS"] = "true"
        api.side_effect = [[dict(REPO, private=True), dict(REPO, fork=True),
                            dict(REPO, archived=True), dict(REPO, name=".github"), REPO], TREE]
        self.assertEqual(dev.main([]), 0)
        self.assertEqual(self.out.getvalue(), "owner/demo\n")
        self.assertEqual([call.args[0] for call in api.call_args_list], [dev.GITHUB] * 2)

    @patch("develop_repos.api")
    def test_unverified_tree_is_not_empty(self, api):
        for tree in ({}, dict(TREE, truncated=True), {"truncated": False, "tree": [
                {"type": "tree", "path": "src"}]}):
            api.return_value = tree
            self.assertFalse(dev.is_incomplete("owner", REPO))

    @patch("develop_repos.api")
    def test_noninteractive_and_ci(self, api):
        self.tty.return_value = False
        self.assertEqual(dev.main(["--propose", "demo"]), 1)
        self.tty.return_value = True
        os.environ["CI"] = "true"
        self.assertEqual(dev.main(["--propose", "demo"]), 1)
        api.assert_not_called()

    @patch("builtins.input", return_value="yes")
    @patch("develop_repos.api")
    def test_approval_must_name_target(self, api, _input):
        api.side_effect = [REPO, TREE]
        self.assertEqual(dev.main(["--propose", "demo"]), 1)
        self.assertEqual(api.call_count, 2)
        self.assertEqual(self.out.getvalue(), "")

    @patch("builtins.input", return_value="SEND owner/demo")
    @patch("develop_repos.api")
    def test_single_approved_proposal_is_inert(self, api, _input):
        api.side_effect = [REPO, TREE, ANSWER]
        self.assertEqual(dev.main(["--propose", "demo"]), 0)
        self.assertEqual(api.call_count, 3)
        self.assertEqual(api.call_args.args, (dev.ANTHROPIC, "/v1/messages"))
        payload = api.call_args.kwargs["message"]
        self.assertIn(json.dumps(payload, ensure_ascii=False, indent=2), self.err.getvalue())
        self.assertEqual(json.loads(self.out.getvalue()), {"untrusted_proposal": [FILE]})

    @patch("builtins.input", return_value="SEND owner/demo")
    @patch("develop_repos.api")
    def test_reject_incomplete_or_multiple_answers(self, api, _input):
        for answer in (dict(ANSWER, stop_reason="max_tokens"), dict(ANSWER, content=ANSWER["content"] * 2)):
            api.side_effect = [REPO, TREE, answer]
            self.assertEqual(dev.main(["--propose", "demo"]), 1)
            self.assertEqual(self.out.getvalue(), "")

    def test_strict_json(self):
        valid = json.dumps([FILE])
        self.assertEqual(dev.extract_json(valid), [FILE])
        for raw in ("prefix" + valid, valid + valid, "~~~json\n" + valid + "\n~~~",
                    '{"items":[]}', "[]", "NaN", "[" * 2000 + "]" * 2000,
                    '[{"path":"x.py","path":"y.py","content":"z"}]', " " * (dev.MAX_ANSWER + 1)):
            with self.assertRaises(ValueError):
                dev.extract_json(raw)

    def test_schema_and_path_allowlist(self):
        for path in ("../a.py", "/a.py", ".github/workflows/ci.yml", ".env", "a.sh",
                     "src\\a.py", "src/con.py", "conftest.py", "test.py\n", 123):
            with self.assertRaises(ValueError):
                dev.extract_json(json.dumps([dict(FILE, path=path)]))
        for files in ([dict(FILE, command="run")], [dict(FILE, content=[])],
                      [dict(FILE, content="x" * 65537)], [dict(FILE, content="a\x1b")],
                      [FILE, dict(FILE, path="src/Main.py")], [FILE] * 13):
            with self.assertRaises(ValueError):
                dev.extract_json(json.dumps(files))

    @patch("http.client.HTTPSConnection")
    def test_read_only_github_and_bounded_requests(self, connection):
        os.environ["ANTHROPIC_API_KEY"] = "test-placeholder"
        conn = connection.return_value
        response = conn.getresponse.return_value
        response.status = 200
        response.read.return_value = b'{}'
        dev.api(dev.GITHUB, "/repos/owner/demo")
        self.assertEqual(connection.call_args.kwargs["timeout"], 15)
        self.assertEqual(conn.request.call_args.args[0], "GET")
        self.assertNotIn("x-api-key", conn.request.call_args.args[3])
        dev.api(dev.ANTHROPIC, "/v1/messages", message=dev.request_for(REPO, "web"))
        self.assertEqual(connection.call_args.kwargs["timeout"], 90)
        response.read.assert_called_with(dev.MAX_RESPONSE + 1)
        self.assertEqual(conn.request.call_args.args[0], "POST")
        response.status = 302
        with self.assertRaises(ValueError):
            dev.api(dev.GITHUB, "/repos/owner/demo")
        response.status = 200
        response.read.return_value = b"x" * (dev.MAX_RESPONSE + 1)
        with self.assertRaises(ValueError):
            dev.api(dev.GITHUB, "/repos/owner/demo")
        with self.assertRaises(ValueError):
            dev.api(dev.GITHUB, "/repos/owner/demo", message={})
        self.assertEqual(connection.call_count, 4)

    @patch("develop_repos.api", side_effect=TimeoutError("private diagnostic"))
    def test_errors_do_not_expose_upstream_data(self, _api):
        self.assertEqual(dev.main([]), 1)
        self.assertNotIn("private diagnostic", self.err.getvalue())

    def test_no_execution_or_write_primitives(self):
        # 新しい実行経路を追加する場合、許可操作を改めてレビューする。
        for node in ast.walk(ast.parse(Path(dev.__file__).read_text())):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    self.assertIn(alias.name, {"argparse", "http.client", "json", "os", "re", "signal", "sys"})
            if isinstance(node, ast.ImportFrom):
                self.assertEqual(node.module, "urllib.parse")
            if isinstance(node, ast.Call):
                self.assertNotIn(ast.unparse(node.func), {"eval", "exec", "open", "compile",
                                                        "os.system", "os.popen", "__import__"})


if __name__ == "__main__":
    unittest.main()
