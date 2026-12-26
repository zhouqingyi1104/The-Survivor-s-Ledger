"""按 Godot 百日实走日志估算内容时长。不会改动游戏速度或规则。"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
import re
import sys

# 每次操作的秒数是假设，可换成实际试玩观察值。house 排除了归物、摆席、巡巷和外出。
# 送货的地图推演、查证、解题和出行收拾分别计，避免同一段路走两次。
SECONDS = {
    "prep": 15 * 60, "day": 28, "house": 8, "events": 24,
    # 初次汲水、下锅、查窗和守位，以及推演后额外开工的准备，未经过普通家务选择。
    "taught": 8, "preparations": 8,
    # 新记录按份计，翻一次存货只加一次找物和关窗时间。旧日志仅有取用回合 food_opens。
    "quick_uses": 2, "stock_opens": 4, "stock_uses": 2, "food_opens": 5,
    "letters": 44, "case_visits": 80, "new_street": 60, "landmarks": 16,
    "steps": 6, "errands": 20, "old_street": 125, "witnesses": 15,
    "tags": 7, "tables": 112, "turns": 12, "lit": 54, "waves": 124,
    "originals": 62, "slips": 59, "searches": 9, "supply_actions": 12,
    "outings": 22, "patrols": 30, "fog_actions": 6, "retrieved": 6,
    # 排入时令差事、重逢、发车、开张的阅读和选项。工时已由游戏时钟另计。
    "seasonal": 24, "echoes": 7, "relief": 26, "reopened": 13,
    # 每次叙旧约 180 字，按每秒 6 字、再给阅读条件和确认选择 12 秒估算。
    "promises": 42,
    # 三次串门都已经计入普通事件。只给中间那次的回忆、比较三答另留十二秒。
    "quizzes": 12,
    # 行装逐件预留。决定去路、准备与上船的阅读和确认另计，不重复计算搜寻。
    "reserved": 4, "commitments": 24,
    # 顺带完成不给额外时间。只计主动翻出的页面、后话和另起的炉火；吃饭已逐份计算。
    "wish_views": 6, "wish_stories": 6, "wish_cooks": 8,
    "album_started": 12, "pieces": 4, "flips": 3,
    # 公水按一单约 90 字加挑目标、谢饭及确认计 30 秒。每次成功倒水另假设 6 秒。
    # 这组脚本走最短路。工时落在 busy_minutes，井班代打水不算玩家点击。
    "well_orders": 30, "well_pours": 6,
    # 第五日翻存货，设置一次顺序、余量和饮水。自动吃喝不计为手动取用。
    "meal_plans": 30,
    # 只为接槽时的读说明、对照饭单和选择留水刻度计时。日后清晨自行引水不计操作。
    "spillway_plans": 25,
    # 只给初次翻水牌、看家底与确认选项留半分钟。井班代打不计玩家操作或工时。
    "water_plans": 30,
    # 比对四种用料、读口信与回执、做选择。合做只算一张，归市后话另记字数。
    "first_orders": 36,
    # 二更读两户口信、比较风险和确认托付按 28 秒算。只计额外发出的调令，三轮演出在 waves 中。
    "cargo_trips": 28, "cargo_orders": 12,
    # 额外翻看试守表一次、真正改排一次，和实际下令分开。核对全夜的内部计算不算操作。
    "drill_nights": 16, "drill_tries": 12,
    # 含开场残页。每页读线索、选证、看回音按 32 秒算，每声按 5 秒。未计试错。
    "writ_pages": 32, "writ_sounds": 5,
    # 读题、比较取舍、看收工回话按每课 36 秒估，照一步提示选片落片按每块 7 秒估。工时归入 busy_minutes。
    "lessons": 36, "patches": 7,
    # 每回约 180 字，加看题和选答。每处另计看图、走近和听敲击。主动喂食与灯图挑活各算一次。
    # 阿黄应事已在 events，劈柴的游戏内工时已在 busy_minutes，均不重复计。
    "finds": 45, "sniffs": 9, "dog_feed": 14, "bank": 12,
}
# 通关后的自愿归市。以新读短句字数、走访个数和一次托付估算，回顾的旧句不重复计。
AFTERWARDS = {"chars": 1 / 6, "visits": 14, "stalls": 12, "keeper": 26}
# 对应 Post.SPEEDS[1]、BUSY_RATE、SLEEP_RATE 和 Walker 的距离与等风。
# 空等可由「等一刻」跳过，不计入内容。打水已计入工时，只补握柄和收手多等的时间。
# 外出现场需等时钟的调查另记。案情调查走 40 倍，主线调查每秒 4 分钟，只补两者之差。
FIXED = {"walk_minutes": 1 / 4, "busy_minutes": 1 / 40, "sleep_minutes": 1 / 150, "fog_seconds": 1,
         "water_extra_ms": 1 / 1000, "field_minutes": 1 / 40, "slow_field_minutes": 1 / 4 - 1 / 40}
MARK = re.compile(r"^\[(first_clear_pacing|branch_journey|wish_journey|well_journey|meal_journey|orders_journey|spillway_journey|cargo_journey|mixed_journey|story_journey|water_journey|craft_journey|hound_journey)\] [1-9]\d* checks, 0 failures$")
WATER_FEES = {"firewood": "柴", "flatbread": "炊饼"}
ROUTES = {"hold": "守院", "escape": "乘船", "ritual": "封阵"}
WELL = {"skip": "未接水单", "garden": "浇菜", "guard": "守窗"}
ORDERS = {"skip": "不接头单", "single": "单铺各办", "pair": "两家搭伙"}
CART_NIGHTS = {33: (3, 8), 48: (3, 14), 64: (2, 18), 80: (2, 15), 94: (3, 11), 100: (2, 16)}
CARGO_ONLY = {"skip": "只接人", "hold": "捎货稳守", "manual": "亲守护车", "order": "亲守并发令护车"}
CARGO = CARGO_ONLY | {"drill": "试守再护车"}
MEALS = {"congee", "millet_cake", "flatbread", "veg_soup", "egg_soup", "rice_cake", "fried_rice",
         "smoked_rat", "water"}


def _meal_counts(trace: dict) -> None:
    total = trace["total"]
    if "meal_plan" not in trace:
        if "later_meals" in trace or "auto_items" in trace or any(
            total.get(k, 0) for k in ("meal_plans", "auto_uses", "auto_tables")
        ):
            raise ValueError("饭单对照缺少吃喝习惯")
        return
    on, items = trace["meal_plan"], trace.get("auto_items")
    if (type(on) is not bool or type(trace.get("later_meals")) is not bool or trace.get("route", "hold") != "hold"
            or not isinstance(items, dict) or set(items) - MEALS or "food_opens" in total
            or any(type(n) is not int or n <= 0 for n in items.values())):
        raise ValueError("未知的饭单或取用记录")
    for i, act in enumerate(trace["acts"]):
        tables = act.get("auto_tables", 0)
        if (act.get("meal_plans", 0) != int(on and i == 0) or tables > (60 if i else 48)
                or not tables <= act.get("auto_uses", 0) <= 2 * tables):
            raise ValueError("第五日起留单一次，每日三顿，每顿取一至两份")
    count, drinks = sum(items.values()), items.get("water", 0)
    if (bool(count) != on or count != total.get("auto_uses", 0)
            or max(count - drinks, drinks) > total.get("auto_tables", 0)):
        raise ValueError("饭账与开启状态、份数或餐数不符")


def _well_counts(trace: dict) -> None:
    plan = trace.get("well_plan")
    if "well_plan" not in trace:
        if any(k in trace for k in ("receipts", "well_mornings", "well_nights", "paid_meals")) or any(
            trace["total"].get(k, 0) for k in ("well_orders", "well_pours")
        ):
            raise ValueError("分水走法未记载")
        return
    if not isinstance(plan, str) or plan not in WELL or trace.get("route", "hold") != "hold":
        raise ValueError("未知的井班水单组")
    orders = trace.get("receipts")
    n = 0 if plan == "skip" else 10
    if not isinstance(orders, list) or len(orders) != n:
        raise ValueError("旬次不全")
    count = [[0, 0] for _ in range(5)]
    mornings = set()
    for i, entry in enumerate(orders):
        if not isinstance(entry, list) or len(entry) != 2 or any(type(x) is not int for x in entry):
            raise ValueError("水单应含日期与实走步数")
        day, steps = entry
        if not 9 + 10*i <= day <= min(18 + 10*i, 100) or not 1 <= steps <= 12:
            raise ValueError("日期越旬或超过本组求解步数")
        act = count[(day - 1)//20]
        act[0] += 1
        act[1] += steps
        if plan == "garden":
            for dawn in range(day + 1, min(day + 3, 100) + 1):
                if dawn in mornings:
                    raise ValueError("重复浇菜")
                mornings.add(dawn)
            if day == 100:
                raise ValueError("最后一天不能约浇菜")
    for act, (jobs, pours) in zip(trace["acts"], count):
        if (act.get("well_orders", 0), act.get("well_pours", 0)) != (jobs, pours) or act.get("busy_minutes", 0) < jobs * 30:
            raise ValueError("水单次数、工时或步数与当幕记录不符")
    paid = trace.get("paid_meals")
    if not isinstance(paid, dict) or set(paid) - {"cabbage", "radish", "flatbread", "millet_cake"} or any(
            type(x) is not int or x <= 0 for x in paid.values()) or sum(paid.values()) != n:
        raise ValueError("谢饭次数与水单不符")
    helped, guarded = trace.get("well_mornings"), trace.get("well_nights")
    if (type(helped) is not int or type(guarded) is not int or not (20 if plan == "garden" else 0) <= helped <= len(mornings)
            or guarded != (10 if plan == "guard" else 0)):
        raise ValueError("井班帮工次数不符")


def _spillway_counts(trace: dict) -> None:
    total = trace["total"]
    if "spillway" not in trace:
        if "irrigated" in trace or "refill_below" in trace or any(
            total.get(k, 0) for k in ("spillway_plans", "irrigations", "irrigated_beds", "pump", "haul")
        ):
            raise ValueError("溢水槽记录缺少对照方式")
        return
    on, refill, records = trace["spillway"], trace.get("refill_below"), trace.get("irrigated")
    home = trace.get("home")
    if (type(on) is not bool or type(refill) is not int or refill not in (0, 12)
            or not isinstance(records, list) or bool(records) != on or not isinstance(home, dict)
            or any(type(home.get(k)) is not int or home[k] < 0 for k in ("water", "garden"))
            or total.get("pump", 0) != home["water"] + 1):
        raise ValueError("接槽、打水方式或家务记录有误")
    # 只检验这组从第 21 日接槽、次晨起引水的对照。提前为井班分水另测。
    previous = 21
    dates = {}
    for line in records:
        if not isinstance(line, list) or len(line) != 2 or any(type(v) is not int for v in line):
            raise ValueError("引水收据缺少日期或畦数")
        day, beds = line
        if not previous < day <= 100 or not 1 <= beds <= 8:
            raise ValueError("引水日期或畦数不符")
        dates[day] = beds
        previous = day
    for i, act in enumerate(trace["acts"]):
        beds = [v for day, v in dates.items() if (day - 1) // 20 == i]
        if (act.get("irrigations", 0) != len(beds) or act.get("irrigated_beds", 0) != sum(beds)
                or act.get("spillway_plans", 0) != int(i == 1 and on)):
            raise ValueError("引水收据与分幕统计不符")
        # 井边的普通汲水与多挑一担使用不同的工时。含首日教学。
        if act.get("pump", 0) * 15 + act.get("haul", 0) * 90 != act.get("water_minutes", 0):
            raise ValueError("打水次数与工时不符")


def _trade_counts(trace: dict) -> None:
    """只接收从第 21 日留牌到百日的成对记录。代汲是井班的动作。"""
    total = trace["total"]
    if "trade_fee" not in trace:
        if "deliveries" in trace or any(total.get(k, 0) for k in ("water_plans", "paid_draws", "paid_water")):
            raise ValueError("代汲记录缺少换工牌")
        return
    fee, records = trace["trade_fee"], trace.get("deliveries")
    if (not isinstance(fee, str) or fee not in WATER_FEES or not isinstance(records, list) or not records
            or trace.get("well_plan") not in ("garden", "guard") or trace.get("spillway") is not True):
        raise ValueError("换工要先分水，注明工钱与逐笔收据")
    protected = set()
    if trace["well_plan"] == "garden":
        for start, _ in trace["receipts"]:
            protected.update(range(start + 1, start + 4))
    previous = 21
    paid = {}
    for rec in records:
        if (not isinstance(rec, dict) or set(rec) != {"day", "fee", "before", "water", "below"}
                or any(type(rec[k]) is not int for k in ("day", "before", "water", "below"))
                or rec["fee"] != fee or rec["below"] != 16 or not 0 <= rec["before"] < 16 or not 1 <= rec["water"] <= 5
                or not previous < rec["day"] <= 100 or rec["day"] in protected):
            raise ValueError("代汲日期、用料或水量不符")
        previous = rec["day"]
        paid[previous] = rec["water"]
    for i, act in enumerate(trace["acts"]):
        water = [n for d, n in paid.items() if (d - 1) // 20 == i]
        if (act.get("water_plans", 0) != int(i == 1) or act.get("paid_draws", 0) != len(water)
                or act.get("paid_water", 0) != sum(water)
                or act.get("pump", 0) + act.get("haul", 0) + len(water) > 20):
            raise ValueError("换工与分幕计数不符")
    if total["pump"] + total.get("haul", 0) + trace["well_mornings"] + len(records) > 100:
        raise ValueError("井次数超过百日")


def _order_counts(trace: dict) -> None:
    total = trace["total"]
    ep = trace.get("epilogue", {})
    if "order_style" not in trace:
        if "order_receipts" in trace or total.get("first_orders", 0) or (isinstance(ep, dict) and "orders_read" in ep):
            raise ValueError("头单未记经营走法")
        return
    style, receipts = trace["order_style"], trace.get("order_receipts")
    if (not isinstance(style, str) or style not in ORDERS or not isinstance(receipts, list)
            or not isinstance(ep, dict) or type(ep.get("orders_read")) is not int
            or trace.get("route", "hold") != "hold" or total.get("reopened") != 4 or ep.get("stalls") != 4
            or len(receipts) != {"skip": 0, "single": 4, "pair": 2}[style] or len(receipts) != ep["orders_read"]):
        raise ValueError("头单、开张与归市后话不符")
    shops = set()
    previous = 41
    per_act = [0] * 5
    for receipt in receipts:
        if not isinstance(receipt, dict) or set(receipt) != {"day", "stalls"}:
            raise ValueError("缺少头单日期或铺面")
        day, stalls = receipt["day"], receipt["stalls"]
        if (not isinstance(stalls, dict) or len(stalls) != (2 if style == "pair" else 1)
                or set(stalls) - {"market", "grocery", "smithy", "pawnshop"} or shops.intersection(stalls)
                or any(way not in ("basket", "pot") for way in stalls.values())):
            raise ValueError("头单里的招牌有误或店家重复")
        shops.update(stalls)
        if type(day) is not int or not max(previous, 41 + 5*(3*len(shops)-1)) <= day <= 100:
            raise ValueError("头单日期不合菜车顺序")
        previous = day
        per_act[(day - 1)//20] += 1
    opened = used = 0
    for act, n in zip(trace["acts"], per_act):
        opened += act.get("reopened", 0)
        used += n * (2 if style == "pair" else 1)
        if used > opened or act.get("first_orders", 0) != n:
            raise ValueError("头单数量超出当幕已开铺面或账目不符")


def _cargo_counts(trace: dict) -> None:
    total = trace["total"]
    if "cargo_plan" not in trace:
        if "cargo_receipts" in trace or total.get("cargo_trips", 0) or total.get("cargo_orders", 0):
            raise ValueError("缺少护车走法")
        return
    plan, receipts = trace["cargo_plan"], trace.get("cargo_receipts")
    if not isinstance(plan, str) or plan not in CARGO or not isinstance(receipts, list) or trace.get("route", "hold") != "hold":
        raise ValueError("护车走法或回执错误")
    # 和脚本预先约好的轮次、追兵数对照。没余粮或柴可以不接灯，不替空缺的夜晚计时。
    schedule = CART_NIGHTS
    if plan == "skip" and receipts:
        raise ValueError("只接人不能捎回货物")
    if plan != "skip" and not 5 <= len(receipts) <= len(schedule):
        raise ValueError("护车对照路线须交付五到六次回执")
    actions = {"order": ("", "lure", "shift"), "drill": ("", "lure", "shift", "charm")}.get(plan, ("",))
    last = 0
    for rec in receipts:
        if not isinstance(rec, dict) or any(type(rec.get(k)) is not int or rec[k] < 0
                                            for k in ("day", "round", "extra", "missed", "hit", "entered")):
            raise ValueError("护车回执缺项或计数错误")
        if rec["day"] <= last or schedule.get(rec["day"]) != (rec["round"], rec["extra"]):
            raise ValueError("护车日期、轮次或追兵不符")
        last = rec["day"]
        if (rec.get("kept") is not (rec["missed"] == 0) or rec["missed"] > rec["hit"] + rec["entered"]
                or rec.get("action") not in actions):
            raise ValueError("护车结果或调令无法与战报对账")
        if plan == "drill":
            tries, missing = rec.get("tries"), rec.get("shortfall")
            if (type(tries) is not int or not 0 <= tries <= 5 or type(missing) is not int or missing < 0
                    or rec.get("before") is not (missing == 0) or (not missing and tries)
                    or (rec["action"] and (not tries or not rec["kept"]))
                    or (not rec["action"] and rec["missed"] != missing)
                    or rec.get("item") not in (("talisman", "dog_blood", "glutinous") if rec["action"] == "charm" else ("",))):
                raise ValueError("试守缺口、试排次数或实付材料与护车不符")
        elif any(k in rec for k in ("tries", "shortfall", "before", "item")):
            raise ValueError("未试守的护车单带有试排记录")
    if receipts and last != 100:
        raise ValueError("护车对照路线未走到第百夜")
    for i, act in enumerate(trace["acts"]):
        group = [rec for rec in receipts if (rec["day"] - 1) // 20 == i]
        if (len(group) > min(act.get("lit", 0), act.get("waves", 0)) or len(group) != act.get("cargo_trips", 0)
                or sum(bool(rec["action"]) for rec in group) != act.get("cargo_orders", 0)):
            raise ValueError("接灯、护车或调令计数与当幕不符")
        if plan == "drill" and (act.get("drill_nights", 0) != len(group)
                                or act.get("drill_tries", 0) != sum(rec["tries"] for rec in group)):
            raise ValueError("逐晚试守与当幕不符")


def _story_counts(trace: dict) -> None:
    if trace.get("cargo_plan") != "drill":
        if "signatures" in trace or "verdict" in trace or any(
            trace["total"].get(k, 0) for k in ("writ_pages", "writ_sounds", "drill_nights", "drill_tries")
        ):
            raise ValueError("缺少查案与试守走法")
        return
    pages = trace.get("signatures")
    if not isinstance(pages, list) or len(pages) != 6 or trace["total"].get("drill_nights") != 6:
        raise ValueError("需要六页证词与六夜试守")
    evidence = set()
    # 这组路线在备荒时翻序页，回完指定来信当天落款。序页与第一筹一起计入第一幕。
    script = [(0, 3, ("opening",)), (1, 3, ("winch", "shift")), (29, 4, ("sign", "pair")),
              (49, 5, ("clinic", "turns")), (73, 5, ("proof", "purchase", "sample")), (97, 6, ("gap", "runner"))]
    for page, (day, sounds, replies) in zip(pages, script):
        if (not isinstance(page, list) or len(page) != 4 or type(page[0]) is not int or page[0] != day
                or type(page[3]) is not int or page[3] != sounds or page[2] not in replies
                or page[1] not in (("name", "mark") if day else ("open",))):
            raise ValueError("证词日期、落款、回信或声音数对不上")
        if day:
            evidence.add(page[1])
    title = "两下相认" if len(evidence) == 2 else ("一街同保" if "name" in evidence else "五物为凭")
    if trace.get("verdict") != title:
        raise ValueError("判词与五处落款不符")
    for i, act in enumerate(trace["acts"]):
        if act.get("writ_pages") != (1 if i else 2) or act.get("writ_sounds") != (6, 4, 5, 5, 6)[i]:
            raise ValueError("查案分幕计数缺失或重复")


STAMP_PLANS = {"old": "旧印", "new": "新印"}


def _inlay_counts(trace: dict) -> None:
    """核对每课的收据、选择和工时。拼图是否合法由 Godot 存档重放逐格验证。"""
    totals = trace["total"]
    if "stamp_plan" not in trace:
        if ("inlays" in trace or "farewell" in trace
                or any(totals.get(k, 0) for k in ("lessons", "patches", "inlay_minutes"))):
            raise ValueError("缺少师徒走法")
        return
    records = trace.get("inlays")
    if (trace["stamp_plan"] not in ("old", "new") or not isinstance(records, list) or len(records) != 4
            or not isinstance(trace.get("farewell"), str) or not trace["farewell"].strip()):
        raise ValueError("师徒未完成四课")
    previous, stamp = 0, ""
    ledger = [[0, 0, 0] for _ in range(5)]
    for i, (rec, first, size) in enumerate(zip(records, (27, 53, 77, 93), (12, 16, 20, 25))):
        n = 3 + i
        if (not isinstance(rec, dict) or set(rec) != {"role", "day", "keep", "steps"}
                or rec["role"] != trace["role"] or rec["keep"] not in ("old", "new")
                or type(rec["day"]) is not int or not max(previous, first) <= rec["day"] <= 100
                or not isinstance(rec["steps"], list) or len(rec["steps"]) != n):
            raise ValueError("缺少本课的留印或补片记录")
        pieces, anchors = set(), set()
        for step in rec["steps"]:
            if (not isinstance(step, list) or len(step) != 3 or any(type(x) is not int for x in step)
                    or not 0 <= step[0] < n or not 0 <= step[1] < 4 or not 0 <= step[2] < size
                    or step[0] in pieces or step[2] in anchors):
                raise ValueError("补片编号、朝向或落点异常")
            pieces.add(step[0])
            anchors.add(step[2])
        act = ledger[(rec["day"] - 1) // 20]
        act[0] += 1
        act[1] += n
        act[2] += 30 if stamp == rec["keep"] else 40
        previous, stamp = rec["day"], rec["keep"]
    for act, values in zip(trace["acts"], ledger):
        if ([act.get(k, 0) for k in ("lessons", "patches", "inlay_minutes")] != values
                or act.get("busy_minutes", 0) < values[2] + act.get("water_minutes", 0)):
            raise ValueError("师徒课数、补片或工时不符")


def _hound_counts(trace: dict) -> None:
    """按寻回、应事、备料各自发生的日期对账。线索和寻回路径由存档端按种子重放。"""
    keys = ("finds", "sniffs", "dog_feed", "dog_rescues", "bank")
    extras = ("dog_adopted", "dog_food", "dog_meetings", "kindling")
    if "dog_pages" not in trace:
        if any(k in trace for k in extras) or any(trace["total"].get(k, 0) for k in keys):
            raise ValueError("缺少阿黄寻物记录")
        return
    pages = trace["dog_pages"]
    adoption, food, meetings, jobs = (trace.get(k) for k in extras)
    if (not isinstance(pages, list) or len(pages) != 6 or type(adoption) is not int
            or not 1 <= adoption <= 100 or food not in ("", "jerky", "flatbread")
            or not isinstance(meetings, list) or not isinstance(jobs, list)):
        raise ValueError("阿黄的六回寻物、收留或应事记录不全")
    ledger = [[0] * len(keys) for _ in range(5)]
    if food:
        if adoption < 13:
            raise ValueError("还不能主动出门喂狗")
        ledger[(adoption - 1) // 20][2] = 1
    elif not 2 <= adoption <= 14 or not trace["acts"][0].get("events"):
        raise ValueError("清晨遇到饿犬的日期或应事记录不符")
    learned = {}
    last = adoption
    for i, (rec, start) in enumerate(zip(pages, (13, 25, 45, 65, 85, 95))):
        if (not isinstance(rec, dict) or set(rec) != {"day", "choice", "steps"}
                or type(rec["day"]) is not int or not max(start, last) <= rec["day"] <= 100
                or rec["choice"] != ("home", "road")[i % 2]
                or not isinstance(rec["steps"], list) or not 1 <= len(rec["steps"]) <= 3
                or any(type(x) is not int or not 0 <= x < 6 for x in rec["steps"])
                or len(set(rec["steps"])) != len(rec["steps"])):
            raise ValueError("寻回日期、脚印或约定的答复错误")
        last = rec["day"]
        learned.setdefault(rec["choice"], last)
        act = ledger[(last - 1) // 20]
        act[0] += 1
        act[1] += len(rec["steps"])
    skills = {"night_knock": "home", "drift_horde": "road"}
    last = 0
    for event in meetings:
        if (not isinstance(event, list) or len(event) != 2 or type(event[0]) is not int
                or not last < event[0] <= 99 or not isinstance(event[1], str)
                or event[1] not in skills or event[0] < learned[skills[event[1]]]):
            raise ValueError("阿黄应事早于习得、重复或不相符")
        last = event[0]
        ledger[(last - 1) // 20][3] += 1
    last = 0
    for job in jobs:
        if (not isinstance(job, list) or any(type(x) is not int for x in job)
                or job[1:] != [1, 60, 6] or job[0] not in CART_NIGHTS or job[0] <= last):
            raise ValueError("护车前备柴的日期、用料、工时或精力不符")
        last = job[0]
        ledger[(last - 1) // 20][4] += 1
    for act, values in zip(trace["acts"], ledger):
        effort = act.get("inlay_minutes", 0) + act.get("water_minutes", 0) + 60 * values[4]
        if ([act.get(k, 0) for k in keys] != values or act.get("events", 0) < values[3]
                or act.get("busy_minutes", 0) < effort):
            raise ValueError("寻物、喂食、应事或劈柴分幕账不符")


def validate(trace: dict) -> None:
    route = trace.get("route", "hold")
    sailing = route == "escape"
    if route not in ROUTES or trace.get("days") != (98 if sailing else 100) or trace.get("failed") != "" or len(trace.get("acts", [])) != 5:
        raise ValueError("需要从第一日走到百日合卷的五幕日志")
    if [a.get("through") for a in trace["acts"]] != [20, 40, 60, 80, 100]:
        raise ValueError("五幕日期有遗漏或重复")
    total = trace["total"]
    if total.get("letters") != 30 or total.get("waves") != (17 if sailing else 18):
        raise ValueError("缺少来信或守夜记录")
    audit = {"visitors", "right", "kites", "supply_rounds", "consumed", "water_minutes", "idle_minutes",
             "played", "street_runs", "labor", "stock", "wishes_met", "wish_meals", "album_pages",
             "auto_tables", "auto_uses", "irrigations", "irrigated_beds", "pump", "haul", "paid_draws", "paid_water",
             "inlay_minutes", "dog_rescues"}
    for key in ((SECONDS | FIXED).keys() | audit) - {"prep", "day"}:
        counts = [act.get(key, 0) for act in trace["acts"]]
        if type(total.get(key, 0)) is not int or any(type(v) is not int or v < 0 for v in counts) or sum(counts) != total.get(key, 0):
            raise ValueError(f"分幕计数与总数不符 {key}")
    if route != "hold" or "played" in total:
        if total.get("played") != trace["days"]:
            raise ValueError("实走天数不符")
        if route != "hold" and (total.get("commitments", 0) < 2 or not total.get("slow_field_minutes")):
            raise ValueError("分支缺少实地调查或选择")
    _well_counts(trace)
    _meal_counts(trace)
    _order_counts(trace)
    _spillway_counts(trace)
    _trade_counts(trace)
    _cargo_counts(trace)
    _story_counts(trace)
    _inlay_counts(trace)
    _hound_counts(trace)
    planned = trace.get("planned_wishes")
    if "planned_wishes" in trace:
        fulfilled = trace.get("fulfilled")
        if (type(planned) is not bool or not isinstance(fulfilled, dict)
                or any(type(v) is not int or v < 0 for v in fulfilled.values())
                or sum(fulfilled.values()) != total.get("wishes_met", 0)
                or fulfilled.get("read", 0) < total.get("album_pages", 0)):
            raise ValueError("百日心愿和各类完成记录不符")
    if total.get("relief", 0) > 12 or total.get("reopened", 0) * 3 > total.get("relief", 0):
        raise ValueError("菜车数量或开张次数不符")
    if total.get("seasonal", 0) > 20 or total.get("echoes", 0) * 2 > total.get("seasonal", 0):
        raise ValueError("时令差事或回访次数不符")
    detailed = {"supply_rounds", "quick_uses", "stock_uses", "stock_opens"}
    if "food_opens" in total and detailed.intersection(total):
        raise ValueError("取用回合不能同时按新旧两种口径计时")
    answered = pages = letters = 0
    for index, act in enumerate(trace["acts"]):
        day_count = 18 if sailing and index == 0 else 20
        if "played" in total:
            if act.get("played") != day_count:
                raise ValueError("各幕亲历日期与去路不符")
            count = [5, 7, 6, 6, 6][index] if sailing else 6
            if act.get("letters") != count:
                raise ValueError("来信应计在实际答复的那一幕")
            if index and (act.get("reserved") or act.get("commitments")):
                raise ValueError("行装和去路决定须在首卷")
        if "street_runs" in total and act.get("street_runs", 0) != act.get("labor", 0) + act.get("stock", 0):
            raise ValueError("配送次数与实付不符")
        met, views = act.get("wishes_met", 0), act.get("wish_views", 0)
        meals, read = act.get("wish_meals", 0), act.get("wish_stories", 0)
        if (max(views, met) > day_count or meals > min(met, act.get("consumed", 0)) or read > met
                or act.get("wish_cooks", 0) > views or (not planned and (views or read or meals))):
            raise ValueError("心愿、取用或阅读次数超出当天记录")
        bound, parts = act.get("album_pages", 0), act.get("pieces", 0)
        letters += act.get("letters", 0)
        pages += bound
        if (pages > letters or bound != act.get("album_started", 0) or meals + bound > met
                or bound > views or not 4 * bound <= parts <= 6 * bound
                or act.get("flips", 0) > (2 if index >= 4 else 1 if index >= 2 else 0) * bound):
            raise ValueError("补信、翻面次数和已答复来信不符")
        water = act.get("water_minutes", 0)
        if water > act.get("busy_minutes", 0) or act.get("water_extra_ms", 0) > 189 * water:
            raise ValueError("打水计时超出实际工时")
        if act.get("slow_field_minutes", 0) > act.get("field_minutes", 0):
            raise ValueError("慢速调查分钟多于现场总工时")
        measured = sum(act.get(k, 0) for k in ("walk_minutes", "busy_minutes", "sleep_minutes", "idle_minutes", "field_minutes"))
        if measured > day_count * 1440:
            raise ValueError("分幕实走时间超过日历")
        used = act.get("consumed", 0)
        if "food_opens" in total:
            rounds = act.get("food_opens", 0)
            if bool(rounds) != bool(used) or rounds > used:
                raise ValueError("旧日志取用回合数不符")
        else:
            direct, stock = act.get("quick_uses", 0), act.get("stock_uses", 0)
            opens, rounds = act.get("stock_opens", 0), act.get("supply_rounds", 0)
            if (used != direct + stock or bool(opens) != bool(stock) or bool(used) != bool(rounds)
                    or not opens <= rounds <= direct + opens or opens > stock):
                raise ValueError("取用份数、存货面板和实际消耗不符")
        answered += act.get("promises", 0)
        if answered > index:
            raise ValueError("旧约出现在重逢之前")
        visits, quizzes = act.get("visitors", 0), act.get("quizzes", 0)
        if not 0 <= visits <= min(act.get("events", 0), 15 if index else 0):
            raise ValueError("串门须计入当天事件，首卷没有串门")
        if not act.get("right", 0) <= quizzes <= min(5, visits // 2):
            raise ValueError("问答需有来访前情，不能多记答对次数")
        if act.get("kites", 0) > min(quizzes, visits - 2 * quizzes):
            raise ValueError("需要三次串门才能留下回礼")
    if "epilogue" in trace:
        ep = trace["epilogue"]
        if not isinstance(ep, dict) or any(type(ep.get(k)) is not int or ep[k] < 0
                                           for k in ("seen", "echoes", "visits", "stalls", "chars")):
            raise ValueError("归市统计字段缺失或无效")
        if ep["seen"] != total.get("seasonal", 0) or ep["echoes"] != total.get("echoes", 0):
            raise ValueError("尝试的差事和实际完成的差事不符")
        if "promises" in ep or answered:
            if (type(ep.get("promises")) is not int or ep["promises"] != answered
                    or type(ep.get("last_word")) is not int or not 0 <= ep["last_word"] <= int(answered == 4)):
                raise ValueError("旧约与归市叙旧次数不符")
        if total.get("visitors", 0) or any(k in ep for k in ("visitors", "kites", "news")):
            if (any(type(ep.get(k)) is not int or ep[k] != total.get(k, 0) for k in ("visitors", "kites"))
                    or type(ep.get("news")) is not int
                    or not 0 <= ep["news"] <= min(ep["visits"], trace["acts"][-1].get("kites", 0))):
                raise ValueError("串门记录、纸鸢和归市消息不能脱节")
        if not 1 <= ep["visits"] <= 5 or ep["stalls"] > min(4, total.get("relief", 0)) or not ep["chars"]:
            raise ValueError("走访人数、铺面或文本长度不符")
        if not isinstance(ep.get("keeper"), str) or not ep["keeper"]:
            raise ValueError("缺少托付记录")


def _mixed_groups(rows: list[dict], story: bool = False, trade: bool = False, craft: bool = False) -> None:
    """在逐局、逐幕对账之后检查完整配对。不把不同种子的差异归给一张水单。"""
    roles = {"scholar": 5000, "escort": 5001, "herbalist": 5002, "watchman": 5003}
    styles = ("single",) if story else ("single", "pair")
    fees = ("flatbread",) if craft else (tuple(WATER_FEES) if trade else (None,))
    marks = tuple(STAMP_PLANS) if craft else (None,)
    expected = {(role, seed, well, order, fee, stamp) for role, seed in roles.items()
                for well in ("garden", "guard") for order in styles for fee in fees for stamp in marks}
    for row in rows:
        if (any(row.get(flag) is not True for flag in ("guide", "planned_wishes", "meal_plan", "later_meals", "spillway"))
                or row.get("selective") is not False or row.get("refill_below") != 12
                or row.get("cargo_plan") != ("drill" if story else "order") or len(row.get("cargo_receipts", [])) != 6):
            raise ValueError("混合玩法缺少饭单、接槽、心愿或护车")
        key = tuple(row.get(k) for k in ("role", "seed", "well_plan", "order_style", "trade_fee", "stamp_plan"))
        if not isinstance(key[0], str) or type(key[1]) is not int or key not in expected:
            raise ValueError("混合玩法的身份、种子或走法重复或不符")
        expected.remove(key)
    if expected:
        raise ValueError("混合玩法缺少同身份同种子的交叉对照")


def parse(text: str) -> list[dict]:
    results = []
    current = None
    success = False
    for line in text.splitlines():
        line = line.strip()
        if not line:
            continue
        if line.startswith(("SCRIPT ERROR:", "ERROR:")):
            raise ValueError("实走日志含错误，先查游戏规则和脚本")
        if line.startswith("PACE "):
            if current is not None or success:
                raise ValueError("日志缺少对应的分幕内容")
            current = json.loads(line[5:])
        elif line.startswith("PACE_CH "):
            if current is None:
                raise ValueError("分幕统计之前没有整局统计")
            current["acts"] = json.loads(line[8:])
            validate(current)
            results.append(current)
            current = None
        elif match := MARK.fullmatch(line):
            expected = {"escape", "ritual"} if match[1] == "branch_journey" else {"hold"}
            if success or {row.get("route", "hold") for row in results} != expected:
                raise ValueError("成功标记与实际完成的去路不符")
            craft = match[1] in ("craft_journey", "hound_journey")
            if any(("dog_pages" in row) != (match[1] == "hound_journey") for row in results):
                raise ValueError("寻物记录与实际组别不符")
            if any(("stamp_plan" in row) != craft for row in results):
                raise ValueError("师徒留印与实际组别不符")
            trade = craft or match[1] == "water_journey"
            if any(("trade_fee" in row) != trade for row in results):
                raise ValueError("换工记录与实际组别不符")
            if trade or match[1] in ("mixed_journey", "story_journey"):
                _mixed_groups(results, story=match[1] != "mixed_journey", trade=trade, craft=craft)
                success = True
                continue
            for group, field, variants in (
                ("wish_journey", "planned_wishes", [False, True]),
                ("well_journey", "well_plan", sorted(WELL)),
                ("orders_journey", "order_style", sorted(ORDERS)),
                ("cargo_journey", "cargo_plan", sorted(CARGO_ONLY)),
                ("spillway_journey", "spillway", [(0, False), (0, True), (12, False), (12, True)]),
                ("meal_journey", "meal_plan", [(False, False), (False, True), (True, False), (True, True)]),
            ):
                if any((field in row) != (match[1] == group) for row in results):
                    raise ValueError(f"{group} 对照组标记不符")
                if match[1] != group:
                    continue
                groups = {}
                for row in results:
                    key = row["role"], row["seed"], row["guide"], row["selective"]
                    variant = row[field]
                    if group == "meal_journey":
                        variant = (row["later_meals"], variant)
                    if group == "spillway_journey":
                        variant = (row["refill_below"], variant)
                    groups.setdefault(key, []).append(variant)
                if any(sorted(records) != variants for records in groups.values()):
                    raise ValueError(f"{group} 缺少同身份同种子的对照组，或走法重复")
            success = True
    if current is not None or not success or not results:
        raise ValueError("缺少完整的 first_clear_pacing 成功标记或统计")
    return results


def estimate(trace: dict, weights: dict, scale: float = 1.0) -> dict:
    if not math.isfinite(scale) or scale <= 0:
        raise ValueError("节奏系数应为正数")
    validate(trace)
    assumptions = SECONDS.copy()
    for key, value in weights.items():
        if key not in assumptions or type(value) not in (int, float) or not math.isfinite(value) or value < 0:
            raise ValueError(f"无效的估计项 {key}")
        assumptions[key] = value
    parts = {"prep": assumptions["prep"] * scale}
    minutes = []
    for act in trace["acts"]:
        n = dict(act, day=act.get("played", 20))
        actions = {k: scale * v * n.get(k, 0) for k, v in assumptions.items() if k != "prep"}
        clock = {k: v * n.get(k, 0) for k, v in FIXED.items()}
        duration = actions | clock
        for k, seconds in duration.items():
            parts[k] = parts.get(k, 0) + seconds
        minutes.append(round(sum(duration.values()) / 60, 2))
    first_clear = sum(parts.values())
    extra = 0.0
    if "epilogue" in trace:
        extra = scale * sum(seconds * (1 if k == "keeper" else trace["epilogue"][k])
                            for k, seconds in AFTERWARDS.items())
    return {
        "role": trace["role"], "guide": trace["guide"], "selective": trace["selective"],
        "route": trace.get("route", "hold"), "days": trace["days"],
        "planned_wishes": trace.get("planned_wishes"), "wishes_met": trace["total"].get("wishes_met"),
        "album_pages": trace["total"].get("album_pages", 0),
        "well_plan": trace.get("well_plan"), "well_mornings": trace.get("well_mornings", 0),
        "well_nights": trace.get("well_nights", 0),
        "meal_plan": trace.get("meal_plan"), "later_meals": trace.get("later_meals"),
        "order_style": trace.get("order_style"), "order_receipts": trace.get("order_receipts", []),
        "cargo_plan": trace.get("cargo_plan"), "cargo_receipts": trace.get("cargo_receipts", []),
        "verdict": trace.get("verdict"), "signatures": trace.get("signatures", []),
        "drill_nights": trace["total"].get("drill_nights", 0), "drill_tries": trace["total"].get("drill_tries", 0),
        "spillway": trace.get("spillway"), "refill_below": trace.get("refill_below"),
        "irrigations": trace["total"].get("irrigations", 0),
        "dog_adopted": trace.get("dog_adopted"), "finds": trace["total"].get("finds", 0),
        "sniffs": trace["total"].get("sniffs", 0), "dog_rescues": trace["total"].get("dog_rescues", 0),
        "kindling": trace.get("kindling", []), "dog_food": trace.get("dog_food"),
        "stamp_plan": trace.get("stamp_plan"), "farewell": trace.get("farewell", ""),
        "lessons": trace["total"].get("lessons", 0), "patches": trace["total"].get("patches", 0),
        "inlay_minutes": trace["total"].get("inlay_minutes", 0),
        "trade_fee": trace.get("trade_fee"), "paid_draws": trace["total"].get("paid_draws", 0),
        "paid_water": trace["total"].get("paid_water", 0),
        "water_jobs": trace["total"].get("pump", 0) + trace["total"].get("haul", 0) if "spillway" in trace else None,
        "garden_jobs": trace.get("home", {}).get("garden") if "spillway" in trace else None,
        "manual_uses": trace["total"].get("consumed", 0), "auto_tables": trace["total"].get("auto_tables", 0),
        "auto_uses": trace["total"].get("auto_uses", 0), "auto_items": trace.get("auto_items", {}),
        "seed": trace["seed"], "prep_minutes": round(parts["prep"] / 60, 2), "acts_minutes": minutes,
        "total_minutes": round(first_clear / 60, 2),
        "epilogue_minutes": round(extra / 60, 2),
        "with_epilogue_minutes": round((first_clear + extra) / 60, 2),
        "contributions_minutes": {k: round(v / 60, 2) for k, v in parts.items()},
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path, help="首通、分支、心愿、井班、饭单、头单、溢水槽、护车、查案试守、师徒、寻物或混合玩法的百日实走日志")
    parser.add_argument("--scale", type=float, default=1.0, help="阅读和操作耗时倍率，计时规则保持原值")
    parser.add_argument("--seconds", default="{}", help="以 JSON 覆盖个别操作的秒数")
    parser.add_argument("--json", action="store_true", help="列出每一项耗时明细")
    args = parser.parse_args()
    try:
        traces = parse(args.log.read_text(encoding="utf-8-sig"))
        weights = json.loads(args.seconds)
        if not isinstance(weights, dict):
            raise ValueError("--seconds 需要 JSON 对象")
        rows = [estimate(t, weights, args.scale) for t in traces]
    except (OSError, KeyError, TypeError, ValueError, OverflowError) as exc:
        parser.error(str(exc))
    if args.json:
        print(json.dumps({"source": "model", "seconds": SECONDS | weights, "fixed": FIXED,
                          "afterwards_seconds": AFTERWARDS, "scale": args.scale, "runs": rows}, ensure_ascii=False, indent=2))
        return 0
    print("预计分钟（含备荒，不计空等与失败重开）。未经过真人首玩标定。")
    print("身份 / 种子 / 去路 / 亲历日数 / 手记备荒 / 支线  |  备荒  |  五幕  |  首通  |  可选归市")
    for r in rows:
        guide = "按手记" if r["guide"] else "自选"
        mode = "择做" if r["selective"] else "常参与"
        if r["well_plan"] is not None:
            mode += f" · {WELL[r['well_plan']]} · 代打水 {r['well_mornings']} · 守夜 {r['well_nights']}"
        if r["meal_plan"] is not None:
            style = "稍晚补给" if r["later_meals"] else "提早补给"
            rule = "留单" if r["meal_plan"] else "不留单"
            mode += f" · {style} · {rule} · 手动 {r['manual_uses']} 份 · 自动 {r['auto_tables']} 顿 {r['auto_uses']} 份"
        if r["order_style"] is not None:
            mode += f" · {ORDERS[r['order_style']]} · {len(r['order_receipts'])} 单"
        if r["cargo_plan"] is not None:
            trips = r["cargo_receipts"]
            mode += f" · {CARGO[r['cargo_plan']]}"
            if trips:
                mode += f" · 护住 {sum(x['kept'] for x in trips)}/{len(trips)} 趟"
                mode += f" · 托货当夜共挨撞 {sum(x['hit'] for x in trips)} 次 · 进院 {sum(x['entered'] for x in trips)} 只"
        if r["verdict"]:
            mode += f" · 试守 {r['drill_nights']} 夜，改排 {r['drill_tries']} 次 · 判词「{r['verdict']}」"
        if r["spillway"] is not None:
            habit = "不足十二瓢才补" if r["refill_below"] else "每日补水"
            pipe = f"引水 {r['irrigations']} 早" if r["spillway"] else "不接槽"
            mode += f" · {habit} · {pipe} · 汲水 {r['water_jobs']} 次 · 打理 {r['garden_jobs']} 次"
        if r["stamp_plan"] is not None:
            mode += (f" · 优先留{STAMP_PLANS[r['stamp_plan']]}，共教 {r['lessons']} 课、补 {r['patches']} 片，"
                     f"游戏内工时 {r['inlay_minutes']} 分钟")
        if r["dog_adopted"] is not None:
            mode += (f" · 第 {r['dog_adopted']} 日收留阿黄，走 {r['sniffs']} 处寻回 {r['finds']} 件，"
                     f"帮忙 {r['dog_rescues']} 次，护车前劈柴 {len(r['kindling'])} 次")
        if r["trade_fee"] is not None:
            mode += f" · 不足十六瓢交{WATER_FEES[r['trade_fee']]}换水 {r['paid_draws']} 次，得 {r['paid_water']} 瓢"
        if r["planned_wishes"] is not None:
            style = "专程" if r["planned_wishes"] else "顺带"
            mode += f" · {style}了愿 {r['wishes_met']} · 补信 {r['album_pages']}"
        acts = "  ".join(f"{m:.1f}" for m in r["acts_minutes"])
        print(f"{r['role']} / {r['seed']} / {ROUTES[r['route']]} / {r['days']} / {guide} / {mode}  |  {r['prep_minutes']:.1f}  |  {acts}  |  {r['total_minutes']:.1f}  |  +{r['epilogue_minutes']:.1f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
