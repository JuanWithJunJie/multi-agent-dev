"""Offline contract tests. No CLI, token or gateway required."""

import datetime as dt
import json
import sys
import tempfile
import time
import unittest
from unittest.mock import patch
from pathlib import Path

from multi_agent_dev import dispatch as d


class Contracts(unittest.TestCase):
    def test_rule_priority(self):
        self.assertEqual(d.level_for("改一下 README 的拼写"), "simple")
        self.assertEqual(d.level_for("修改支付鉴权的注释"), "hard")
        self.assertEqual(d.level_for("增加导出选项"), "normal")

    def test_all_percent_pairs(self):
        for level in d.LEVELS:
            cfg = d.CFG[level]
            for left in range(101):
                for right in range(101):
                    q = {"codex": left, "agy": right}
                    pair_ok = max(left, right) >= cfg["write"] and min(left, right) >= cfg["review"]
                    z = d.route(level, q, True)
                    if z["status"] == "WAIT":
                        self.assertLess(max(left, right), cfg["review"])
                        continue
                    a, b = z["writer"], z["reviewer"]
                    d.disjoint(a, b)
                    self.assertGreaterEqual(q[b["worker"]], cfg["review"])
                    if pair_ok:
                        self.assertIn(a["worker"], d.NATIVE)
                        self.assertGreaterEqual(q[a["worker"]], cfg["write"])
                    else:
                        self.assertEqual(a["worker"], d.PAID)
                        self.assertEqual(d.route(level, q)["status"], "NEED_PAID_PERMISSION")

    def test_bad_quota(self):
        for missing in [None, -1, 110, False, float("nan"), "欠费"]:
            with self.assertRaises(d.Hold):
                d.route("normal", {"codex": missing, "agy": 56}, True)

    def worker(self):
        now = time.time()
        stamp = lambda t: dt.datetime.fromtimestamp(t, dt.timezone.utc).isoformat()
        win = lambda m, u: dict(usedPercent=u, minutes=m, resetsAt=stamp(now + 7200))
        g = [
            dict(name="Claude and GPT models", windows=[win(300, 0), win(10080, 0)]),
            dict(name="Gemini Models", windows=[win(300, 65), win(10080, 78)]),
        ]
        return dict(
            id="agy",
            quota=dict(source="native", at=stamp(now), groups=g),
            loginStatus="ready",
            allowed=True,
            installed=True,
        )

    def test_agy_pool(self):
        w = self.worker()
        self.assertEqual(d.quota(w, time.time()), 22)
        w["quota"]["groups"].pop()
        with self.assertRaises(d.Hold):
            d.quota(w, time.time())

    def test_weekly_only(self):
        w = self.worker()
        q = w["quota"]
        q.update(plan="pro", windows=[q["groups"][1]["windows"][1]])
        w.update(id="codex")
        self.assertEqual(d.quota(w, time.time()), 22)
        q["reached"] = True
        with self.assertRaises(d.Hold):
            d.quota(w, time.time())

    def test_stale_and_unready(self):
        w = self.worker()
        with self.assertRaises(d.Hold):
            d.quota(w, time.time() + d.CFG["max_age_seconds"] + 1)
        w["loginStatus"] = "signed-out"
        with self.assertRaises(d.Hold):
            d.quota(w, time.time())

    def test_family(self):
        with self.assertRaises(d.Hold):
            d.disjoint(d.spec("codex", "simple", "writer"), d.spec("codex", "hard", "reviewer"))
        with patch.dict(d.CFG["normal"], review_agy=["gpt-6-luna"]):
            with self.assertRaises(d.Hold):
                d.spec("agy", "normal", "reviewer")

    def test_malformed_or_unapproved(self):
        writer = d.spec("codex", "simple", "writer")
        reviewer = d.spec("agy", "simple", "reviewer")
        tree = str(Path.cwd())
        state = dict(writer=writer, tree=tree, ticket="example")
        res = dict(
            **reviewer,
            status="done",
            turn=1,
            reviewMode="blind",
            name="example-review-x",
            cwd=tree,
            reply=json.dumps(dict(verdict="APPROVE", findings=[], checks=["checked additions"])),
        )
        d.check_review(res, reviewer, state)
        d.check_review(
            {**res, "reply": "Review Summary\\n\\nNo blocking issues found. The implementation is approved."},
            reviewer,
            state,
        )
        d.check_review(
            {**res, "reply": "## 审查结果\\n\\n未发现功能性问题。测试通过。"},
            reviewer,
            state,
        )
        for kw in (
            dict(status="failure"),
            dict(model="switched"),
            dict(reviewMode="with-summary"),
            dict(reply="OK"),
            dict(reply='{"verdict":"BLOCKED"}'),
            dict(reply='{"verdict":"APPROVE","checks":["ok"],"findings":["critical"]}'),
            dict(reply='{"verdict":"APPROVE","checks":[],"findings":[]}'),
        ):
            with self.assertRaises((ValueError, d.Hold)):
                d.check_review({**res, **kw}, reviewer, state)

    def test_parallel(self):
        tasks = ["修改文案", "设计事务重试"]
        a, b = d.pair_plans(tasks, {"codex": 90, "agy": 80})
        self.assertNotEqual(a["writer"]["worker"], b["writer"]["worker"])
        self.assertEqual(a["reviewer"]["worker"], b["writer"]["worker"])
        with self.assertRaises(d.Hold):
            d.pair_plans(tasks, {"codex": 90, "agy": 5})

    def test_only_local_gateway(self):
        with patch.dict(d.CFG, gateway="http://192.0.2.1:4321/v1"):
            with self.assertRaises(d.Hold):
                d.pi_config("fake")
        with patch.dict(d.CFG, deepseek="group/auto"):
            with self.assertRaises(d.Hold):
                d.pi_config("fake")

    def test_env_prefix_is_portable(self):
        with tempfile.TemporaryDirectory() as folder:
            result = d.run_test(
                [
                    "env",
                    "MADC_TEST_VALUE=portable",
                    sys.executable,
                    "-c",
                    "import os, sys; sys.exit(os.environ.get('MADC_TEST_VALUE') != 'portable')",
                ],
                Path(folder),
            )
        self.assertEqual(result.returncode, 0)

    def test_ledger_lock(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "router.lock"
            with d.LedgerLock(path):
                self.assertTrue(path.is_file())


if __name__ == "__main__":
    unittest.main()
