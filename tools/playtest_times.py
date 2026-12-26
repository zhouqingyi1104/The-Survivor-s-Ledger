"""在本地汇总同一构建的百日用时单。只读点名的 JSON 文件，首次通关由玩家自述。"""
import argparse
import json
import re
import statistics
from collections import Counter
from pathlib import Path


FIELDS = {"schema", "build", "phase", "day", "route", "periods_ms", "partial", "previous", "first"}
BUILD = re.compile("[0-9a-f]{40}")
PERIODS = ("备荒", "第一幕", "第二幕", "第三幕", "第四幕", "第五幕")
ROUTES = {"hold": "留守", "escape": "乘船", "ritual": "封阵"}
MAX_BYTES = 4096
TARGET_MIN = 600


def _one_value(pairs):
    row = dict(pairs)
    if len(row) != len(pairs):
        raise ValueError("用时单字段重复")
    return row


def parse(raw: bytes) -> dict:
    if len(raw) > MAX_BYTES:
        raise ValueError("用时单过大")
    try:
        page = json.loads(raw.decode("utf-8-sig"), object_pairs_hook=_one_value)
    except (UnicodeError, json.JSONDecodeError, RecursionError) as exc:
        raise ValueError("用时单格式异常") from exc
    if (not isinstance(page, dict) or page.keys() != FIELDS
            or type(page["schema"]) is not int or page["schema"] != 1
            or any(type(page[k]) is not bool for k in ("partial", "previous", "first"))
            or not isinstance(page["build"], str) or (page["build"] and not BUILD.fullmatch(page["build"]))):
        raise ValueError("需要完整的第一版用时单")
    phase, day, route = page["phase"], page["day"], page["route"]
    if (phase not in ("pre", "post", "dead", "ending") or type(day) is not int or not 0 <= day <= 100
            or not isinstance(route, str) or (route and route not in ROUTES)
            or (phase == "pre" and (day or route)) or (phase == "ending" and (day != 100 or not route))):
        raise ValueError("日期、进度或去路不符")
    times = page["periods_ms"]
    if (not isinstance(times, list) or len(times) != len(PERIODS)
            or any(type(t) is not int or not 0 <= t <= 10**14 for t in times)):
        raise ValueError("需要六段非负整数毫秒数")
    if page["first"] and (phase != "ending" or page["partial"] or not all(times) or page["previous"]):
        raise ValueError("首次通关自述与本卷记录矛盾")
    return page


def summarize(samples: list[tuple[str, bytes]], build: str = "") -> dict:
    if not samples:
        raise ValueError("请指定用时单")
    if build and not BUILD.fullmatch(build):
        raise ValueError("请写完整的构建提交")
    users, pages = set(), []
    for code, raw in samples:
        code = code.upper()
        if not re.fullmatch("P[0-9]{1,6}", code) or int(code[1:]) in users:
            raise ValueError("每位玩家只选一份。请用不重复的 P01、P02 等临时代号")
        users.add(int(code[1:]))
        pages.append(parse(raw))
    known = {r["build"] for r in pages if r["build"]}
    if not build:
        if len(known) > 1:
            raise ValueError("有多个构建。请用 --build 选一个，不混算")
        build = next(iter(known), "")
    omitted, exits, routes = Counter(), Counter(), Counter()
    records = []
    seen = {}
    for page in pages:
        times = tuple(page["periods_ms"])
        if not page["build"]:
            omitted["构建不明"] += 1
        elif page["build"] != build:
            omitted["其他构建"] += 1
        elif page["phase"] != "ending":
            omitted["没有通关"] += 1
            state = {"pre": "备荒", "post": "进行中", "dead": "身死"}[page["phase"]]
            exits[f"{state} · 第 {page['day']} 日" if page["day"] else state] += 1
        elif page["partial"] or not all(times):
            omitted["计时不全"] += 1
        elif page["previous"]:
            omitted["已有旧卷"] += 1
        elif not page["first"]:
            omitted["未确认首次"] += 1
        elif times in seen:
            # 防止同一卷重复导出或换名后多算。无法凭文件证明实际有几位玩家。
            if seen[times] != page["route"]:
                raise ValueError("六段用时完全相同却选择了不同去路，请核对来源")
            omitted["六段时间相同"] += 1
        else:
            seen[times] = page["route"]
            records.append(times)
            routes[ROUTES[page["route"]]] += 1
    out = {"build": build, "received": len(samples), "included": len(records), "excluded": dict(omitted),
           "stops": dict(exits), "routes": dict(routes), "target_minutes": TARGET_MIN}
    if records:
        totals = [sum(rec) / 60000 for rec in records]
        middle = statistics.median(totals)
        out.update(median_minutes=round(middle, 2), difference_minutes=round(middle - TARGET_MIN, 2),
                   range_minutes=[round(min(totals), 2), round(max(totals), 2)],
                   period_medians={key: round(statistics.median(col) / 60000, 2)
                                   for key, col in zip(PERIODS, zip(*records))})
    return out


def display(out: dict) -> str:
    lines = [f"本次构建 {out['build'] or '未记录'}",
             f"收到 {out['received']} 份，计入 {out['included']} 份玩家自述的首次百日通关。"]
    if out["included"]:
        low, high = out["range_minutes"]
        lines.append(f"本卷中位用时 {out['median_minutes']:.2f} 分钟，距 10 小时 {out['difference_minutes']:+.2f} 分钟。"
                     f"范围 {low:.2f} 至 {high:.2f} 分钟。")
        lines.append("各段中位分钟　" + "　".join(f"{k} {v:.2f}" for k, v in out["period_medians"].items()))
    for key, label in (("routes", "首卷去路"), ("excluded", "单列"), ("stops", "未通关时的进度")):
        if out[key]:
            lines.append(label + "　" + "　".join(f"{k} {v} 份" for k, v in out[key].items()))
    lines.append("只统计这一卷，含回溯，不含另开新局之前花的时间。需人工核对是否独立首玩。")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cards", nargs="+", metavar="P01=路径", help="一人一份 play-time.json，用临时代号区分")
    parser.add_argument("--build", default="", help="只统计此提交的构建，需填全部 40 位")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    samples = []
    for i, arg in enumerate(args.cards, 1):
        code, _, path = arg.partition("=")
        try:
            source = Path(path)
            if not path or source.suffix.lower() != ".json" or not source.is_file():
                parser.error(f"请核对第 {i} 份文件，只读指定的 JSON 用时单")
            with source.open("rb") as file:
                samples.append((code, file.read(MAX_BYTES + 1)))
        except (OSError, ValueError):
            parser.error(f"第 {i} 份文件无法读取")
    try:
        out = summarize(samples, args.build)
    except ValueError as exc:
        parser.error(str(exc))
    print(json.dumps(out, ensure_ascii=False, indent=2) if args.json else display(out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
