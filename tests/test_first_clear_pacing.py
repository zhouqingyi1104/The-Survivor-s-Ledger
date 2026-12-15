"""只验证估时的输入、分项和敏感度，百日通关由 Godot 脚本验证。"""
import json
import math
import unittest

from tools.first_clear_pacing import estimate, parse


def sample():
    counts = {"letters": 30, "waves": 18, "walk_minutes": 40, "fog_seconds": 80,
              "busy_minutes": 800, "sleep_minutes": 1500, "idle_minutes": 9999}
    return dict(role="escort", seed=5001, guide=True, selective=False, failed="", days=100,
                total=counts, acts=[dict(through=20, **counts)] + [dict(through=d) for d in range(40, 101, 20)])


def log(trace):
    line = dict(trace)
    acts = line.pop("acts")
    return f"PACE {json.dumps(line)}\r\nPACE_CH {json.dumps(acts)}\n[first_clear_pacing] 4000 checks, 0 failures\n"


class Pacing(unittest.TestCase):
    def test_scale_only_estimates(self):
        trace = parse(log(sample()))[0]
        self.assertEqual(trace, sample())
        normal = estimate(trace, {})
        fast = estimate(trace, {}, 0.5)
        parts = normal["contributions_minutes"]
        self.assertNotIn("idle_minutes", parts)
        for key in ["fog_seconds", "walk_minutes", "sleep_minutes", "busy_minutes"]:
            self.assertEqual(parts[key], fast["contributions_minutes"][key])
        fixed = 10 + 80 + 20 + 10
        self.assertAlmostEqual(normal["total_minutes"] * 60, 900 + 2800 + 30 * 44 + 18 * 124 + fixed, delta=0.31)
        self.assertAlmostEqual(fast["total_minutes"] * 60, (900 + 2800 + 30 * 44 + 18 * 124) / 2 + fixed, delta=0.31)
        self.assertAlmostEqual(estimate(trace, {"day": 40})["total_minutes"], normal["total_minutes"] + 20)

    def test_reject_incomplete_or_invalid_results(self):
        text = log(sample())
        for bad in ("", text[:-14], "ERROR: scripts\n" + text, text.replace("80", "85", 1),
                    text.replace('"through": 60', '"through": 20'), text.replace("0 failures", "1 failures")):
            with self.subTest(text=bad), self.assertRaises(ValueError):
                parse(bad)

    def test_reject_unusable_assumptions(self):
        for token in [{"day": "test"}, {"letters": math.inf}, {"events": -1}, {"walk_minutes": 1}, {"missing": 4}]:
            with self.subTest(token=token), self.assertRaises(ValueError):
                estimate(sample(), token)
        for speed in (0, -1, math.nan, math.inf):
            with self.subTest(speed=speed), self.assertRaises(ValueError):
                estimate(sample(), {}, speed)
