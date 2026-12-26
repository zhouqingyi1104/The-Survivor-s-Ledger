"""全部为合成用时单，不作真人首玩数据。"""
from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
import json
import sys
import unittest
from unittest.mock import patch, mock_open

from tools.playtest_times import MAX_BYTES, display, main, parse, summarize

SHA = "1" * 40
SIX = [20, 100, 125, 120, 115, 120]


def sample(**change):
    base = dict(schema=1, build=SHA, phase="ending", day=100, route="hold",
                periods_ms=[n * 60000 for n in SIX], partial=False, previous=False, first=True)
    return json.dumps(base | change).encode("utf8")


class TestTimes(unittest.TestCase):
    def test_odd_and_even(self):
        rows = [("P1", sample()), ("P2", sample(route="ritual", periods_ms=[100 * 60000] * 6)),
                ("P3", sample(route="escape", periods_ms=[120 * 60000] * 6))]
        out = summarize(rows)
        self.assertEqual((out["included"], out["median_minutes"], out["difference_minutes"]), (3, 600, 0))
        self.assertEqual(out["routes"], {"留守": 1, "封阵": 1, "乘船": 1})
        self.assertEqual(out["period_medians"]["备荒"], 100)
        self.assertEqual(out["period_medians"]["第二幕"], 120)
        self.assertNotEqual(sum(out["period_medians"].values()), out["median_minutes"])
        self.assertEqual(summarize(rows[1:])["difference_minutes"], 60)
        self.assertEqual(out["range_minutes"], [600, 720])
        self.assertNotIn("P1", display(out))

    def test_separate_builds(self):
        with self.assertRaises(ValueError):
            summarize([("P01", sample()), ("P02", sample(build="c" * 40))])
        out = summarize([("P01", sample()), ("P02", sample(build="c" * 40)), ("P03", sample(build=""))], SHA)
        self.assertEqual((out["received"], out["included"]), (3, 1))
        self.assertEqual(out["excluded"], {"其他构建": 1, "构建不明": 1})
        self.assertNotIn("median_minutes", summarize([("P01", sample(build=""))]))
        for tag in ("123", SHA + "\n", "G" * 40):
            with self.assertRaises(ValueError):
                summarize([("P1", sample())], tag)

    def test_declines_and_unfinished(self):
        rows = [dict(phase="pre", day=0, route="", periods_ms=[0] * 6),
                dict(phase="post", day=41), dict(phase="dead", day=22), dict(previous=True),
                dict(partial=True), dict(periods_ms=[0] + SIX[1:]), {}]
        out = summarize([(f"P{i}", sample(first=False, **change)) for i, change in enumerate(rows, 1)])
        self.assertEqual(out["included"], 0)
        self.assertEqual(out["stops"], {"备荒": 1, "进行中 · 第 41 日": 1, "身死 · 第 22 日": 1})
        self.assertEqual(out["excluded"], {"没有通关": 3, "计时不全": 2, "已有旧卷": 1, "未确认首次": 1})
        self.assertNotIn("中位", display(out))
        self.assertNotIn("range_minutes", out)
        self.assertNotIn("period_medians", out)

    def test_repeated_export_and_subject(self):
        raw = sample()
        out = summarize([("P01", raw), ("P02", b"\xef\xbb\xbf" + raw)])
        self.assertEqual((out["included"], out["excluded"]), (1, {"六段时间相同": 1}))
        for name in ("P01", "p1", "player", "../P13", ""):
            with self.assertRaises(ValueError):
                summarize([("P1", raw), (name, sample())])
        with self.assertRaises(ValueError):
            summarize([("P1", raw), ("P2", sample(route="escape"))])

    def test_damaged(self):
        damaged = [dict(schema=True), dict(phase="post"), dict(day=99), dict(day=True), dict(first=1),
                   dict(phase="pre", day=0, first=False), dict(phase="pre", first=False, route=""),
                   dict(previous=True), dict(partial=True), dict(route=""), dict(route="unknown"),
                   dict(periods_ms=[0, 1, 2, 3, 4, 5]), dict(periods_ms=[1] * 5),
                   dict(periods_ms=[1.0] * 6), dict(periods_ms=[True] * 6), dict(periods_ms=[-1] * 6),
                   dict(periods_ms=[10**14 + 1] * 6), dict(build="x" * 40), dict(seed=333), dict(log=[])]
        for change in damaged:
            with self.subTest(change=change), self.assertRaises(ValueError):
                parse(sample(**change))
        for raw in (b"", b"[]", b"{}", b"\xfd", b"[" * MAX_BYTES, b" " * (MAX_BYTES + 1),
                    sample()[:-1] + b', "first": true}', b'{"name":"no extra history"}'):
            with self.assertRaises(ValueError):
                parse(raw)

    def test_cli_reads_only_named_cards(self):
        out, err = StringIO(), StringIO()
        file = mock_open(read_data=sample())
        with patch.object(sys, "argv", ["test", "--json", "P15=private/path/to/time.json"]), \
                patch("pathlib.Path.is_file", return_value=True), patch("pathlib.Path.open", file), \
                redirect_stdout(out), redirect_stderr(err):
            self.assertEqual(main(), 0)
        file.assert_called_once_with("rb")
        file().read.assert_called_once_with(MAX_BYTES + 1)
        self.assertEqual(json.loads(out.getvalue())["included"], 1)
        self.assertNotIn("private", out.getvalue() + err.getvalue())
        self.assertNotIn("P15", out.getvalue())
        with patch.object(sys, "argv", ["test", "P16=private/folder/report.md"]), \
                patch("pathlib.Path.open") as read, redirect_stderr(err), self.assertRaises(SystemExit):
            main()
        read.assert_not_called()
        self.assertNotIn("private", err.getvalue())


if __name__ == "__main__":
    unittest.main()
