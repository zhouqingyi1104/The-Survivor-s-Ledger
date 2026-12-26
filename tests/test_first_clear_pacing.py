"""只验证估时的输入、分项和敏感度，百日通关由 Godot 脚本验证。"""
import json
import math
import unittest

from tools.first_clear_pacing import _mixed_groups, estimate, parse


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
    def test_mixed_same_seed(self):
        rows = [dict(role=role, seed=seed, well_plan=well, order_style=order, guide=True,
                     planned_wishes=True, later_meals=True, meal_plan=True, spillway=True,
                     selective=False, refill_below=12, cargo_plan="order", cargo_receipts=[{}] * 6)
                for seed, role in enumerate(("scholar", "escort", "herbalist", "watchman"), 5000)
                for well in ("guard", "garden") for order in ("pair", "single")]
        _mixed_groups(rows[::-1])
        for bad in [rows[:-1], rows + [rows[0]], rows[1:] + [rows[1]]]:
            with self.assertRaises(ValueError):
                _mixed_groups(bad)
        for field, value in [("seed", 5011), ("seed", 5000.0), ("guide", False), ("planned_wishes", 1),
                             ("well_plan", "skip"), ("meal_plan", False), ("later_meals", False),
                             ("order_style", "skip"), ("refill_below", 0), ("spillway", False),
                             ("cargo_plan", "hold"), ("cargo_receipts", [{}] * 5), ("selective", True)]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                _mixed_groups([rows[0] | {field: value}] + rows[1:])
        with self.assertRaises(ValueError):
            parse(log(sample()).replace("[first_clear_pacing]", "[mixed_journey]"))

    def test_story_groups(self):
        rows = [dict(role=role, seed=seed, well_plan=well, order_style="single", guide=True,
                     planned_wishes=True, later_meals=True, meal_plan=True, spillway=True,
                     selective=False, refill_below=12, cargo_plan="drill", cargo_receipts=[{}] * 6)
                for seed, role in enumerate(("scholar", "escort", "herbalist", "watchman"), 5000)
                for well in ("guard", "garden")]
        _mixed_groups(rows, story=True)
        for bad in (rows[:-1], rows + [rows[0]], [rows[0] | {"order_style": "pair"}] + rows[1:],
                    [rows[0] | {"cargo_plan": "order"}] + rows[1:]):
            with self.assertRaises(ValueError):
                _mixed_groups(bad, story=True)
        with self.assertRaises(ValueError):
            parse(log(sample()).replace("[first_clear_pacing]", "[story_journey]"))

    def test_inlay_groups(self):
        roles = ("scholar", "escort", "herbalist", "watchman")
        rows = [dict(role=role, seed=seed, well_plan=well, order_style="single", guide=True,
                     planned_wishes=True, later_meals=True, meal_plan=True, spillway=True,
                     selective=False, refill_below=12, cargo_plan="drill", cargo_receipts=[{}] * 6,
                     trade_fee="flatbread", stamp_plan=stamp)
                for seed, role in enumerate(roles, 5000)
                for well in ("guard", "garden") for stamp in ("old", "new")]
        _mixed_groups(rows[::-1], story=True, trade=True, craft=True)
        for bad in (rows[:-1], rows + [rows[0]], rows[1:] + [rows[1]],
                    [rows[0] | {"stamp_plan": "side"}] + rows[1:], [rows[0] | {"trade_fee": "firewood"}] + rows[1:]):
            with self.assertRaises(ValueError):
                _mixed_groups(bad, story=True, trade=True, craft=True)
        with self.assertRaises(ValueError):
            parse(log(sample()).replace("[first_clear_pacing]", "[craft_journey]"))

    def test_hound_clock(self):
        run = sample()
        run.update(dog_adopted=13, dog_food="jerky", dog_meetings=[[33, "night_knock"], [67, "drift_horde"]],
                   kindling=[[48, 1, 60, 6]], dog_pages=[
                       dict(day=day, choice=("home", "road")[i % 2], steps=[2, 0])
                       for i, day in enumerate([13, 25, 45, 65, 85, 95])])
        for i, act in enumerate(run["acts"]):
            finds = 1 if i < 4 else 2
            act.update(finds=finds, sniffs=finds * 2, dog_rescues=i % 2, events=1)
        run["acts"][0].update(dog_feed=1)
        run["acts"][2].update(bank=1, busy_minutes=60)
        run["total"].update(finds=6, sniffs=12, dog_rescues=2, events=5, dog_feed=1, bank=1, busy_minutes=860)
        row = estimate(run, {})
        self.assertEqual((row["finds"], row["sniffs"], row["dog_rescues"], row["dog_adopted"]), (6, 12, 2, 13))
        # 劈柴工时和帮忙的应事已计过，只加选择备料、喂食、阅读和寻路。
        base = estimate(run, dict(finds=0, sniffs=0, bank=0, dog_feed=0))
        self.assertAlmostEqual(row["total_minutes"] - base["total_minutes"], (6*45+12*9+14+12)/60, delta=0.01)
        for bad in ({"day": 12}, {"choice": "road"}, {"steps": [True]}, {"steps": [2, 2]},
                    {"steps": [6]}, {"steps": []}, {"steps": [0, 1, 2, 3]}):
            with self.assertRaises(ValueError):
                estimate(run | {"dog_pages": [run["dog_pages"][0] | bad] + run["dog_pages"][1:]}, {})
        for bad in ({"dog_adopted": 14}, {"dog_adopted": 1}, {"dog_food": "rice"},
                    {"dog_pages": run["dog_pages"][1:]}, {"kindling": [[47, 1, 60, 6]]},
                    {"kindling": [[48, True, 60, 6]]}, {"kindling": [[48, 1, 59, 6]]},
                    {"kindling": [[48, 1, 60, 6]] * 2}, {"dog_meetings": [[33, "home"], [67, "drift_horde"]]},
                    {"dog_meetings": [[33, "night_knock"], [33, "night_knock"]]},
                    {"dog_meetings": [[23, "drift_horde"], [67, "drift_horde"]]},
                    {"total": run["total"] | {"dog_rescues": 3}}):
            with self.assertRaises(ValueError):
                estimate(run | bad, {})
        with self.assertRaises(ValueError):
            parse(log(run))
        with self.assertRaises(ValueError):
            parse(log(sample()).replace("[first_clear_pacing]", "[hound_journey]"))
        # 已经在晨间事件收留，不再单独喂食。
        run["dog_adopted"], run["dog_food"] = 8, ""
        run["total"]["dog_feed"] = run["acts"][0]["dog_feed"] = 0
        self.assertEqual(estimate(run, {})["contributions_minutes"]["dog_feed"], 0)
        run["acts"][0]["busy_minutes"], run["acts"][2]["busy_minutes"] = 801, 59
        with self.assertRaises(ValueError):
            estimate(run, {})

    def test_missing_hound_pages(self):
        for key, value in (("dog_adopted", 9), ("kindling", []), ("dog_meetings", []), ("dog_food", "")):
            with self.assertRaises(ValueError):
                estimate(sample() | {key: value}, {})
        for key in ("finds", "sniffs", "dog_feed", "dog_rescues", "bank"):
            run = sample()
            run["total"][key] = run["acts"][0][key] = 1
            with self.assertRaises(ValueError):
                estimate(run, {})

    def test_inlay_clock(self):
        run = sample()
        run.update(stamp_plan="old", farewell="雁脚", inlays=[
            dict(role="escort", day=day, keep=keep, steps=[[p, 0, p] for p in range(i + 3)])
            for i, (day, keep) in enumerate(zip([27, 53, 77, 93], ["old", "new", "new", "old"]))])
        for i, duration in enumerate([40, 40, 30, 40], 1):
            run["acts"][i].update(lessons=1, patches=i + 2, inlay_minutes=duration, busy_minutes=duration)
        run["total"].update(lessons=4, patches=18, inlay_minutes=150, busy_minutes=950)
        row = estimate(run, {})
        self.assertEqual((row["lessons"], row["patches"], row["inlay_minutes"]), (4, 18, 150))
        self.assertAlmostEqual(row["total_minutes"] - estimate(run, {"lessons": 0, "patches": 0})["total_minutes"], 4.5)
        for wrong in ({"day": 26}, {"keep": "bad"}, {"role": "scholar"}, {"day": 27.5}, {"steps": []},
                      {"steps": [[0, 0, 1], [1, 1, 4], [2, 1, 1]]}, {"steps": [[0, 0, 1], [1, 1, 4], [2, 1, 12]]},
                      {"steps": [[0, 0, 1], [1, True, 4], [2, 1, 8]]}):
            with self.assertRaises(ValueError):
                estimate(run | {"inlays": [run["inlays"][0] | wrong] + run["inlays"][1:]}, {})
        for change in ({"stamp_plan": "all"}, {"farewell": ""}, {"inlays": run["inlays"][:-1]},
                       {"total": run["total"] | {"inlay_minutes": 130}}, {"total": run["total"] | {"lessons": True}}):
            with self.assertRaises(ValueError):
                estimate(run | change, {})
        with self.assertRaises(ValueError):
            parse(log(run))
        # 总数没有变，只把一次 30 分钟的熟练工时挪到第一课，也要拒绝。
        run["acts"][1]["inlay_minutes"], run["acts"][3]["inlay_minutes"] = 30, 40
        with self.assertRaises(ValueError):
            estimate(run, {})

    def test_witness_and_drill(self):
        run = sample()
        run.update(cargo_plan="drill", verdict="两下相认", signatures=[
            [0, "open", "opening", 3], [1, "name", "shift", 3], [29, "name", "sign", 4],
            [49, "mark", "clinic", 5], [73, "name", "proof", 5], [97, "mark", "gap", 6]])
        planned = [(33, 3, 8), (48, 3, 14), (64, 2, 18), (80, 2, 15), (94, 3, 11), (100, 2, 16)]
        run["cargo_receipts"] = [dict(day=day, round=wave, extra=tail, kept=True, missed=0, hit=3, entered=0,
                                      before=day < 100, shortfall=5 if day == 100 else 0, tries=2 if day == 100 else 0,
                                      item="dog_blood" if day == 100 else "", action="charm" if day == 100 else "")
                                 for day, wave, tail in planned]
        run["total"].update(lit=11, cargo_trips=6, cargo_orders=1, drill_nights=6, drill_tries=2,
                            writ_pages=6, writ_sounds=26)
        for i, act in enumerate(run["acts"]):
            trips = (0, 1, 1, 2, 2)[i]
            act.update(waves=(7, 2, 3, 3, 3)[i], lit=(0, 2, 3, 3, 3)[i], cargo_trips=trips, cargo_orders=int(i == 4),
                       drill_nights=trips, drill_tries=2 if i == 4 else 0, writ_pages=1 if i else 2,
                       writ_sounds=(6, 4, 5, 5, 6)[i])
        parts = estimate(run, {})["contributions_minutes"]
        self.assertEqual([parts[k] for k in ("writ_pages", "writ_sounds", "drill_nights", "drill_tries", "cargo_orders")],
                         [3.2, 2.17, 1.6, .4, .2])
        self.assertEqual(estimate(run, {"writ_sounds": 0})["contributions_minutes"]["writ_sounds"], 0)
        src = json.dumps(run, ensure_ascii=False)
        for key, value in [('0, "open"', '1, "open"'), ('"sign", 4', '"gap", 4'), ('"gap", 6', '"gap", 5'),
                           ('"name"', '"skip"'), ('两下相认', '一街同保'), ('"tries": 2', '"tries": 3'),
                           ('"before": false', '"before": true'), ('"shortfall": 5', '"shortfall": true'),
                           ('"dog_blood"', '"water"'), ('"charm"', '"shift"'), ('"drill"', '"order"'),
                           ('"writ_pages": 6', '"writ_pages": 7'), ('"drill_nights": 6', '"drill_nights": 7')]:
            with self.subTest(key=key, value=value), self.assertRaises(ValueError):
                estimate(json.loads(src.replace(key, value, 1)), {})
        no_story = sample()
        no_story["signatures"] = run["signatures"]
        with self.assertRaises(ValueError):
            estimate(no_story, {})

    def test_cargo_choices(self):
        rows = []
        for mode in ("skip", "hold", "manual", "order"):
            run = sample()
            planned = [] if mode == "skip" else [(48, 3, 14), (64, 2, 18), (80, 2, 15), (94, 3, 11), (100, 2, 16)]
            receipts = []
            for day, round_no, extra in planned:
                kept = day != 64 or mode == "order"
                action = "shift" if mode == "order" and day == 64 else ""
                receipts.append(dict(day=day, round=round_no, extra=extra, kept=kept, action=action,
                                     missed=int(not kept), hit=2, entered=0))
            run.update(cargo_plan=mode, cargo_receipts=receipts)
            run["total"].update(lit=11, cargo_trips=len(planned), cargo_orders=int(mode == "order"))
            for act, waves, lamps in zip(run["acts"], [7, 2, 3, 3, 3], [0, 2, 3, 3, 3]):
                group = [r for r in receipts if act["through"] - 20 < r["day"] <= act["through"]]
                act.update(waves=waves, lit=lamps, cargo_trips=len(group), cargo_orders=sum(bool(r["action"]) for r in group))
            rows.append(run)
        lines = [log(row).split("[first_clear_pacing]")[0] for row in rows]
        marker = "[cargo_journey] 100 checks, 0 failures"
        text = "".join(lines) + marker
        self.assertEqual(parse(text), rows)
        self.assertEqual([estimate(r, {})["contributions_minutes"]["cargo_trips"] for r in rows], [0, 2.33, 2.33, 2.33])
        self.assertEqual([estimate(r, {})["contributions_minutes"]["cargo_orders"] for r in rows], [0, 0, 0, .2])
        for bad in (log(rows[1]), lines[0] + text, "".join(lines[1:]) + marker, text.replace("5001", "5002", 1),
                    text.replace('"cargo_plan": "skip", ', ''), text.replace('"cargo_plan": "order"', '"cargo_plan": "other"'),
                    text.replace('"day": 64', '"day": 65'), text.replace('"day": 100', '"day": 80'),
                    text.replace('"round": 3', '"round": 2'), text.replace('"extra": 14', '"extra": 140'),
                    text.replace('"hit": 2', '"hit": 0'), text.replace('"kept": false', '"kept": true'),
                    text.replace('"kept": true', '"kept": 1'), text.replace('"lit": 3', '"lit": 0'),
                    text.replace('"cargo_trips": 5', '"cargo_trips": 6'), text.replace('"shift"', '"lure2"'),
                    text.replace('"cargo_orders": 1', '"cargo_orders": 0'), text.replace('"action": ""', '"action": "shift"')):
            with self.assertRaises(ValueError):
                parse(bad)

    def test_spillway_and_refill(self):
        rows = []
        for below in (0, 12):
            for enabled in (False, True):
                r = sample()
                r.update(spillway=enabled, refill_below=below, irrigated=[[22, 2], [99, 1]] if enabled else [],
                         home={"water": 2, "garden": 1})
                for part in (r["total"], r["acts"][0]):
                    part.update(pump=3, haul=1, water_minutes=135)
                if enabled:
                    r["acts"][1].update(spillway_plans=1, irrigations=1, irrigated_beds=2)
                    r["acts"][4].update(irrigations=1, irrigated_beds=1)
                    r["total"].update(spillway_plans=1, irrigations=2, irrigated_beds=3)
                rows.append(r)
        lines = [log(row).split("[first_clear_pacing]")[0] for row in rows]
        marker = "[spillway_journey] 32 checks, 0 failures"
        text = "".join(lines) + marker
        self.assertEqual(parse(text), rows)
        model = estimate(rows[1], {})
        self.assertEqual((model["water_jobs"], model["garden_jobs"], model["irrigations"]), (4, 1, 2))
        self.assertEqual(model["contributions_minutes"]["spillway_plans"], 0.42)
        self.assertEqual(estimate(rows[1], {"spillway_plans": 0})["total_minutes"], estimate(rows[0], {})["total_minutes"])
        for bad in (log(rows[0]), lines[0]+text, "".join(lines[1:])+marker, text.replace("5001", "5002", 1),
                    text.replace('"refill_below": 12', '"refill_below": 0'), text.replace('"spillway": false', '"spillway": 0'),
                    text.replace("[22, 2]", "[21, 2]"), text.replace("[99, 1]", "[22, 1]"),
                    text.replace("[22, 2]", "[22, 9]"), text.replace("[22, 2]", "[22, true]"),
                    text.replace("[99, 1]", "[99]"), text.replace("[99, 1]", "[49, 1]"),
                    text.replace('"haul": 1', '"haul": 0'), text.replace('"pump": 3', '"pump": 2'),
                    text.replace('"water": 2', '"water": false'), text.replace('"garden": 1', '"garden": -1'),
                    text.replace('"irrigated_beds": 2', '"irrigated_beds": 1'), text.replace('"spillway": true, ', ''),
                    text.replace("spillway_journey", "well_journey"), text.replace('"spillway_plans": 1', '"spillway_plans": 0')):
            with self.assertRaises(ValueError):
                parse(bad)

    def test_trade_groups(self):
        rows = [dict(role=role, seed=seed, well_plan=well, order_style="single", guide=True,
                     planned_wishes=True, later_meals=True, meal_plan=True, spillway=True,
                     selective=False, refill_below=12, cargo_plan="drill", cargo_receipts=[{}] * 6,
                     trade_fee=fee)
                for seed, role in enumerate(("scholar", "escort", "herbalist", "watchman"), 5000)
                for well in ("guard", "garden") for fee in ("firewood", "flatbread")]
        _mixed_groups(rows, story=True, trade=True)
        for bad in (rows[:-1], rows + rows[:1], [rows[0] | {"trade_fee": "rice"}] + rows[1:],
                    [rows[0] | {"trade_fee": "flatbread"}] + rows[1:]):
            with self.assertRaises(ValueError):
                _mixed_groups(bad, story=True, trade=True)
        with self.assertRaises(ValueError):
            _mixed_groups(rows[::2], story=True)

    def test_water_trade(self):
        r = sample()
        r.update(spillway=True, refill_below=12, irrigated=[[24, 1]], home={"water": 8, "garden": 3},
                 well_plan="garden", receipts=[[9 + i * 10, 2 + i] for i in range(10)],
                 paid_meals={"radish": 10}, well_mornings=28, well_nights=0)
        for i, act in enumerate(r["acts"]):
            act.update(busy_minutes=160, well_orders=2, well_pours=5 + 4*i)
        r["acts"][0].update(pump=9, water_minutes=135)
        r["acts"][1].update(spillway_plans=1, irrigations=1, irrigated_beds=1)
        r["total"].update(well_orders=10, well_pours=65, pump=9, water_minutes=135, spillway_plans=1,
                          irrigations=1, irrigated_beds=1)
        before = estimate(r, {})
        r.update(trade_fee="firewood", deliveries=[
            dict(day=d, fee="firewood", before=15, water=3, below=16) for d in (24, 54, 55)])
        r["acts"][1].update(water_plans=1, paid_draws=1, paid_water=3)
        r["acts"][2].update(paid_draws=2, paid_water=6)
        r["total"].update(water_plans=1, paid_draws=3, paid_water=9)
        row = estimate(r, {})
        self.assertEqual((row["paid_draws"], row["paid_water"], row["water_jobs"]), (3, 9, 9))
        self.assertEqual(estimate(r, {"water_plans": 0})["total_minutes"], before["total_minutes"])
        self.assertEqual(row["contributions_minutes"]["water_plans"], 0.5)
        for wrong in ({"fee": "flatbread"}, {"water": True}, {"water": 6}, {"before": 16},
                      {"day": 22}, {"day": 54}, {"day": 21}, {"day": 105}, {"below": 6}, {"extra": 1}):
            with self.assertRaises(ValueError):
                estimate(r | {"deliveries": [r["deliveries"][0] | wrong, *r["deliveries"][1:]]}, {})
        for change in ({"trade_fee": None}, {"trade_fee": "wood"}, {"deliveries": []},
                       {"total": r["total"] | {"paid_water": 10}}, {"total": r["total"] | {"paid_draws": 3.0}}):
            with self.assertRaises(ValueError):
                estimate(r | change, {})
        for marker in ("water_journey", "first_clear_pacing", "story_journey"):
            with self.assertRaises(ValueError):
                parse(log(r).replace("[first_clear_pacing]", f"[{marker}]"))
        del r["trade_fee"]
        with self.assertRaises(ValueError):
            estimate(r, {})
        del r["deliveries"]
        with self.assertRaises(ValueError):
            estimate(r, {})

    def test_first_order_receipts(self):
        names = ["market", "grocery", "smithy", "pawnshop"]
        rows = []
        for style, width in (("skip", 0), ("single", 1), ("pair", 2)):
            receipts = [] if not width else [
                {"day": 76 + 5 * (i + width), "stalls": dict.fromkeys(names[i:i+width], "pot")}
                for i in range(0, 4, width)]
            run = sample()
            run.update(order_style=style, order_receipts=receipts, epilogue=dict(
                visits=5, stalls=4, chars=300, keeper="school", echoes=0, seen=0, orders_read=len(receipts)))
            for part in (run["acts"][4], run["total"]):
                part.update(relief=12, reopened=4, first_orders=len(receipts))
            rows.append(run)
        lines = [log(row).split("[first_clear_pacing]")[0] for row in rows]
        marker = "[orders_journey] 100 checks, 0 failures"
        text = "".join(lines) + marker
        self.assertEqual(parse(text), rows)
        self.assertEqual([estimate(r, {})["contributions_minutes"]["first_orders"] for r in rows], [0, 2.4, 1.2])
        for bad in (log(rows[0]), lines[0]+text, "".join(lines[1:])+marker, text.replace("5001", "5002", 1),
                    text.replace('"market": "pot"', '"grocery": "pot"'), text.replace('"day": 81', '"day": 50'),
                    text.replace('"day": 96', '"day": 95'), text.replace('"day": 86', '"day": 62'),
                    text.replace('"orders_read": 2', '"orders_read": 4'), text.replace('"pot"', '"bread"'),
                    text.replace('"stalls": 4', '"stalls": 3'), text.replace('"first_orders": 4', '"first_orders": 3'),
                    text.replace('orders_journey', 'well_journey'), text.replace('"order_style": "skip", ', '')):
            with self.assertRaises(ValueError):
                parse(bad)

    def test_meal_habits(self):
        rows = []
        for later in (False, True):
            for on in (False, True):
                row = sample()
                row.update(meal_plan=on, later_meals=later, auto_items={"water": 1, "congee": 1} if on else {})
                for part in (row["acts"][0], row["total"]):
                    part.update(consumed=1, quick_uses=1, supply_rounds=1)
                    if on:
                        part.update(meal_plans=1, auto_tables=1, auto_uses=2)
                rows.append(row)
        logs = [log(row).split("[first_clear_pacing]")[0] for row in rows]
        marker = "[meal_journey] 32 checks, 0 failures"
        text = "".join(logs) + marker
        self.assertEqual(parse(text), rows)
        self.assertEqual(estimate(rows[0], {})["total_minutes"], estimate(rows[1], {"meal_plans": 0})["total_minutes"])
        meal = estimate(rows[1], {})
        self.assertEqual(meal["contributions_minutes"]["meal_plans"], 0.5)
        self.assertEqual((meal["manual_uses"], meal["auto_tables"], meal["auto_uses"]), (1, 1, 2))
        for bad in (log(rows[0]), logs[0]+text, "".join(logs[:3])+marker, text.replace("5001", "5002", 1),
                    text.replace('"later_meals": false', '"later_meals": 0'), text.replace('"congee": 1', '"rice": 1'),
                    text.replace('"water": 1, "congee": 1', '"water": 2'), text.replace('"congee": 1', '"congee": 0'),
                    text.replace('"meal_plan": true', '"meal_plan": false'), text.replace('"auto_tables": 1', '"auto_tables": 0'),
                    text.replace('"auto_uses": 2', '"auto_uses": 3', 1), text.replace('"meal_plans": 1', '"meal_plans": 2'),
                    text.replace('"meal_plan": true, ', ''), text.replace('"later_meals": true', '"later_meals": false')):
            with self.assertRaises(ValueError):
                parse(bad)
        too_many = rows[1]
        too_many["auto_items"] = {"water": 49}
        for part in (too_many["acts"][0], too_many["total"]):
            part.update(auto_tables=49, auto_uses=49)
        with self.assertRaises(ValueError):
            estimate(too_many, {})

    def test_well_triplets(self):
        rows = []
        for mode in ("skip", "garden", "guard"):
            n = 0 if mode == "skip" else 10
            run = sample()
            receipts = [[9 + i * 10, 2 + i] for i in range(n)]
            run.update(well_plan=mode, receipts=receipts, paid_meals={"cabbage": n} if n else {},
                       well_mornings=26 if mode == "garden" else 0, well_nights=10 if mode == "guard" else 0)
            run["total"].update(well_orders=n, well_pours=65 if n else 0)
            for i, act in enumerate(run["acts"]):
                act.update(busy_minutes=160, well_orders=2 if n else 0, well_pours=5 + 4*i if n else 0)
            rows.append(run)
        loglines = [log(row).split("[first_clear_pacing]")[0] for row in rows]
        marker = "[well_journey] 123 checks, 0 failures"
        text = "".join(loglines) + marker
        self.assertEqual(parse(text), rows)
        base, watered, guard = rows
        self.assertEqual(estimate(watered, {})["contributions_minutes"]["well_pours"], 6.5)
        self.assertEqual(estimate(guard, {})["contributions_minutes"]["well_orders"], 5)
        self.assertEqual(estimate(watered, {"well_orders": 0, "well_pours": 0})["total_minutes"],
                         estimate(base, {})["total_minutes"])
        for bad in (log(guard), loglines[1]+marker, loglines[0]+text, text.replace("5001", "5002", 1),
                    text.replace('"well_nights": 10', '"well_nights": 11'), text.replace("[99, 11]", "[98, 11]"),
                    text.replace("[99, 11]", "[100, 11]"), text.replace("[9, 2]", "[9, 3]"),
                    text.replace('"cabbage": 10', '"water": 10'), text.replace('"well_mornings": 26','"well_mornings": 29')):
            with self.assertRaises(ValueError):
                parse(bad)
        missing = dict(guard)
        del missing["well_plan"]
        with self.assertRaises(ValueError):
            estimate(missing, {})

    def test_optional_wish_pairs(self):
        no, yes = sample(), sample()
        no.update(planned_wishes=False, fulfilled={"rest": 1})
        yes.update(planned_wishes=True, fulfilled={"read": 2, "rest": 1})
        for data in (no["total"], no["acts"][0]):
            data.update(wishes_met=1)
        for data in (yes["total"], yes["acts"][0]):
            data.update(wishes_met=3, wish_views=4, wish_stories=3, album_started=2, pieces=8, album_pages=2)
        text = (log(no).split("[first_clear_pacing]")[0] + log(yes)).replace("first_clear_pacing", "wish_journey")
        self.assertEqual(parse(text), [no, yes])
        extra = estimate(yes, {})["total_minutes"] - estimate(no, {})["total_minutes"]
        self.assertAlmostEqual(extra, (4 * 6 + 3 * 6 + 2 * 12 + 8 * 4) / 60, delta=0.01)
        for invalid in (text.replace("5001", "5002", 1), log(no), text.replace("wish_journey", "branch_journey"),
                        text.replace('"read": 2', '"read": 1')):
            with self.assertRaises(ValueError):
                parse(invalid)
        for key, n in (("flips", 1), ("wish_views", 1), ("album_pages", 1), ("wish_stories", 4),
                       ("wish_meals", 1), ("album_started", 3), ("pieces", 7), ("pieces", 13)):
            wrong = json.loads(json.dumps(yes))
            wrong["total"][key] = wrong["acts"][0][key] = n
            with self.subTest(key=key), self.assertRaises(ValueError):
                estimate(wrong, {})

    def test_early_departure_counts_real_actions(self):
        boat, seal = sample(), sample()
        for trace, route in ((boat, "escape"), (seal, "ritual")):
            trace.update(route=route, days=98 if route == "escape" else 100)
            first = trace["acts"][0]
            first.update(reserved=9 if route == "escape" else 4, commitments=3,
                         field_minutes=90, slow_field_minutes=60, waves=17 if route == "escape" else 18)
            for i, row in enumerate(trace["acts"]):
                row["played"] = 18 if route == "escape" and i == 0 else 20
                row["letters"] = [5, 7, 6, 6, 6][i] if route == "escape" else 6
                row["street_runs"] = [4, 6, 5, 5, 5][i] if route == "escape" else 5
                row["labor"] = row["street_runs"]
            trace["total"] = {k: sum(row.get(k, 0) for row in trace["acts"])
                              for k in first if k != "through"}
        text = (log(boat).split("[first_clear_pacing]")[0] + log(seal)).replace("first_clear_pacing", "branch_journey")
        self.assertEqual(parse(text), [boat, seal])
        duration = estimate(boat, {})
        self.assertEqual(duration["days"], 98)
        self.assertEqual(duration["contributions_minutes"]["day"], round(98 * 28 / 60, 2))
        self.assertEqual(duration["contributions_minutes"]["waves"], round(17 * 124 / 60, 2))
        for invalid in (log(boat), text.replace("[branch_journey]", "[first_clear_pacing]"),
                        text.replace('"days": 98', '"days": 100')):
            with self.assertRaises(ValueError):
                parse(invalid)
        for key in ("letters", "played", "reserved", "labor"):
            wrong = json.loads(json.dumps(boat))
            wrong["acts"][0][key] -= 1
            wrong["acts"][1][key] = wrong["acts"][1].get(key, 0) + 1
            with self.subTest(key=key), self.assertRaises(ValueError):
                estimate(wrong, {})

    def test_partial_well_and_field_work(self):
        trace = sample()
        before = estimate(trace, {})
        for row in (trace["total"], trace["acts"][0]):
            row.update(water_minutes=15, water_extra_ms=2825, field_minutes=160, slow_field_minutes=80,
                       preparations=2, taught=5)
        result = estimate(parse(log(trace))[0], {})
        extra = 7 * 8 + 2.825 + 80 / 4 + 80 / 40
        self.assertAlmostEqual(result["total_minutes"] - before["total_minutes"], extra / 60, delta=0.01)
        fast = estimate(trace, {}, 0.5)
        for key in ("water_extra_ms", "slow_field_minutes", "field_minutes"):
            self.assertEqual(result["contributions_minutes"][key], fast["contributions_minutes"][key])
        for name, value in (("water_minutes", 801), ("water_minutes", 14), ("water_extra_ms", 3200),
                            ("slow_field_minutes", 161), ("field_minutes", 9.2), ("idle_minutes", 28700)):
            wrong = json.loads(json.dumps(trace))
            wrong["total"][name] = wrong["acts"][0][name] = value
            with self.subTest(name=name), self.assertRaises(ValueError):
                parse(log(wrong))

    def test_consumption_paths(self):
        trace = sample()
        base = estimate(trace, {})["total_minutes"]
        # 一次直接喝水，一次打开存货后连用两份。
        for data in [trace["total"], trace["acts"][1]]:
            data.update(supply_rounds=2, quick_uses=1, stock_uses=2, stock_opens=1, consumed=3)
        result = estimate(parse(log(trace))[0], {})["total_minutes"]
        self.assertAlmostEqual(result, base + 10 / 60, delta=0.01)
        for key, value in (("quick_uses", 2), ("consumed", 4), ("stock_opens", 0), ("stock_opens", 3),
                           ("supply_rounds", 3), ("stock_uses", True), ("food_opens", 2)):
            bad = json.loads(json.dumps(trace))
            bad["total"][key] = bad["acts"][1][key] = value
            with self.subTest(key=key, value=value), self.assertRaises(ValueError):
                parse(log(bad))
        old = sample()
        for data in [old["total"], old["acts"][0]]:
            data.update(food_opens=2, consumed=3)
        self.assertEqual(estimate(parse(log(old))[0], {})["total_minutes"], result)

    def test_followups_count_only_extra_thinking(self):
        trace = sample()
        base = estimate(trace, {})["total_minutes"]
        for data in [trace["total"], trace["acts"][4]]:
            data.update(events=15, visitors=15, quizzes=5, right=2, kites=3)
        trace["epilogue"] = dict(seen=0, echoes=0, visits=2, stalls=0, chars=125, keeper="ward",
                                 visitors=15, kites=3, news=1)
        self.assertEqual(estimate(parse(log(trace))[0], {})["total_minutes"], base + 7)
        self.assertEqual(estimate(trace, {"quizzes": 0})["total_minutes"], base + 6)
        for k, v in [("events", 14), ("right", 6), ("kites", 6), ("quizzes", 7), ("visitors", 10)]:
            bad = json.loads(json.dumps(trace))
            bad["total"][k] = bad["acts"][4][k] = v
            with self.subTest(key=k), self.assertRaises(ValueError):
                parse(log(bad))
        for k, v in [("news", 3), ("visitors", 14), ("kites", 2), ("news", True)]:
            bad = json.loads(json.dumps(trace))
            bad["epilogue"][k] = v
            with self.subTest(key=k), self.assertRaises(ValueError):
                parse(log(bad))
        trace["acts"][4], trace["acts"][0] = trace["acts"][0], trace["acts"][4]
        trace["acts"][0]["through"], trace["acts"][4]["through"] = 20, 100
        with self.assertRaises(ValueError):
            parse(log(trace))

    def test_promises_require_actual_reunions(self):
        trace = sample()
        first = estimate(trace, {})["total_minutes"]
        trace["total"]["promises"] = 2
        trace["acts"][3]["promises"] = 2
        result = estimate(parse(log(trace))[0], {})
        self.assertAlmostEqual(result["total_minutes"], first + 1.4)
        trace["acts"][0]["promises"] = trace["acts"][3].pop("promises")
        with self.assertRaisesRegex(ValueError, "旧约"):
            parse(log(trace))
        trace["acts"][2]["promises"] = trace["acts"][0].pop("promises")
        trace["epilogue"] = dict(seen=0, echoes=0, visits=5, stalls=0, chars=458, keeper="kiln",
                                 promises=2, last_word=1)
        with self.assertRaisesRegex(ValueError, "旧约"):
            parse(log(trace))
        trace["epilogue"].update(promises=4, last_word=0)
        with self.assertRaisesRegex(ValueError, "旧约"):
            parse(log(trace))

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

    def test_epilogue_after_first_clear(self):
        trace = sample()
        base = estimate(trace, {})
        measured = dict(seasonal=4, echoes=2, relief=3, reopened=1)
        trace["total"].update(measured)
        trace["acts"][3].update(measured)
        without = estimate(trace, {})
        self.assertEqual(without["epilogue_minutes"], 0)
        self.assertAlmostEqual(without["total_minutes"] - base["total_minutes"], (4*24+2*7+3*26+13)/60, delta=0.01)
        trace["epilogue"] = dict(seen=4, echoes=2, chars=660, visits=3, stalls=1, keeper="market")
        with_visit = estimate(parse(log(trace))[0], {})
        self.assertEqual(with_visit["total_minutes"], without["total_minutes"])
        self.assertAlmostEqual(with_visit["epilogue_minutes"], (110+42+12+26)/60, delta=0.01)
        # 总秒数相加后才保留两位。相减两个已舍入的分钟数会差一分位。
        seconds = 900 + 2800 + 30*44 + 18*124 + 10 + 80 + 20 + 10 + 4*24 + 2*7 + 3*26 + 13
        self.assertEqual(with_visit["total_minutes"], round(seconds/60, 2))
        self.assertEqual(with_visit["with_epilogue_minutes"], round((seconds+110+42+12+26)/60, 2))
        self.assertAlmostEqual(estimate(trace, {}, 0.5)["epilogue_minutes"], with_visit["epilogue_minutes"]/2, delta=0.01)

    def test_reject_unearned_content(self):
        for key, value in [("reopened", 1), ("relief", 13), ("seasonal", 21), ("echoes", 1), ("letters", 30.0)]:
            trace = sample()
            trace["total"][key] = trace["acts"][0][key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                parse(log(trace))
        for key, value in [("chars", -1), ("visits", 6), ("keeper", ""), ("seen", 1), ("stalls", 2), ("echoes", True)]:
            trace = sample()
            trace["epilogue"] = dict(seen=0, echoes=0, chars=180, visits=1, stalls=0, keeper="ferry")
            trace["epilogue"][key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                parse(log(trace))
