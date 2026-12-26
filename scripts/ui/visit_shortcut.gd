extends RefCounted
## 来自长卷或今日笺的同一个去处，打开同一页。调用方先重查入口，当事人自己确认花费。
const Places = preload("res://scripts/ui/dialogs/street_atlas.gd")
const Cases = preload("res://scripts/ui/dialogs/side_cases.gd")
const Goods = preload("res://scripts/ui/dialogs/found_goods.gd")
const Preview = preload("res://scripts/ui/dialogs/night_preview.gd")
const Lamps = preload("res://scripts/ui/dialogs/night_lights.gd")
const Lanes = preload("res://scripts/ui/dialogs/fog_patrol.gd")


static func open(kind: String, id: String) -> void:
	match kind:
		"well","inlay","hound":
			var screen: Node = preload("res://scripts/ui/ui_kit.gd").host.get("_screen")
			if screen != null and screen.has_method("perform"):
				if kind=="well": screen.perform("well","井边分水")
				elif kind=="hound": screen.perform("gate" if id=="feed" else "hound","门外的黄狗" if id=="feed" else "阿黄")
				else: screen.perform("desk","师徒补缺")
		"letter": Dialogs.chronicle()
		"witness": preload("res://scripts/ui/dialogs/witness_book.gd").open()
		"night": Preview.open()
		"light": Lamps.open(int(id))
		"case": Cases.open(id)
		"atlas": Places.open(id)
		"goods": Goods.open(id)
		"patrol": Lanes.open(id)
		"meal": Dialogs.shared_meals()
		"relief": preload("res://scripts/ui/dialogs/market_relief.gd").open(id)
		"order": preload("res://scripts/ui/dialogs/first_orders.gd").open(id)
		"promise": preload("res://scripts/ui/dialogs/old_promises.gd").open(int(id))
		"story": Dialogs.mainline()
		"stock": Dialogs.inventory()
		"agenda": Dialogs.agenda()
		"site": preload("res://scripts/ui/dialogs/worksite.gd").open(id)
		"debt": Dialogs.social_trade(id)
