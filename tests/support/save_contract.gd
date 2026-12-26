extends RefCounted
## 独立于写档代码的确切目标版本，防止实现与测试一同误退。旧档的输入版本各由用例固定。
const CURRENT := 49


static func upgraded(run: Dictionary) -> bool:
	return run.version == CURRENT and not run.has("meal_schedule") and not run.get("today",{}).has("served") \
		and not run.get("today",{}).has("watch_plan") \
		and not run.get("hundred_days",{}).has("first_orders") \
		and not run.get("hundred_days",{}).has("witness") \
		and not run.get("hundred_days",{}).has("hound") \
		and not run.get("hundred_days",{}).has("well_trade") and not run.get("hundred_days",{}).has("well_deliveries") \
		and "well_trade" not in run.get("today",{}).get("actions",[]) \
		and not run.get("hundred_days",{}).has("lessons") and "inlay" not in run.get("today",{}).get("actions",[]) \
		and run.get("busy",{}).get("kind") != "inlay" \
		and not run.get("hundred_days",{}).get("lights",{}).values().any(func(rec): return rec.has("cargo") or rec.has("kept")) \
		and not run.has("spillway") and not run.get("today",{}).has("irrigated")
