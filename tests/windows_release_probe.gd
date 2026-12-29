extends Node
## QA-copy probe only; keep this file outside the production PCK.
## Godot 4.7.2 official templates disable CLI --script/--path overrides.
## Copy the unchanged final exe/PCK/licenses to a separate QA directory and
## place an override.cfg there selecting an external Node scene with this script.
## The production directory must never contain that override or test scene.
## Each mode needs a fresh isolated APPDATA:
##   -- --only=headless --user-root=<absolute isolation ancestor>
##   -- --only=visual --user-root=<fresh isolation ancestor> --output=<absolute dir>
##   -- --only=onboarding --user-root=<fresh isolation ancestor> --output=<absolute dir>
##   -- --only=journey --user-root=<fresh isolation ancestor> --output=<absolute dir> --preview=<shipped samples>
## The supplied root is verified before default user:// save paths are exercised.

const GLYPHS := "劫余录尸潮炊饼糯米守夜Ⅱ▶←→子丑寅卯辰巳午未申酉戌亥0123456789，。！？"
const WEIGHT_AXIS := 0x77676874
var _checks := 0
var _completed := false
var _only := "headless"
var _user_root := ""
var _output := ""
var _preview := ""
var root: Window


func _ready() -> void:
	root = get_tree().root
	_start.call_deferred()


func quit(code := 0) -> void:
	get_tree().quit(code)


func create_timer(seconds: float) -> SceneTreeTimer:
	return get_tree().create_timer(seconds)


func _require(ok: bool, message: String) -> bool:
	_checks += 1
	if not ok:
		push_error("[windows_release_probe] FAIL: " + message)
		quit(1)
	return ok


func _normalized(path: String) -> String:
	return path.replace("\\", "/").simplify_path().trim_suffix("/").to_lower()


func _inside(path: String, parent: String) -> bool:
	return _normalized(path).begins_with(_normalized(parent) + "/")


func _frames(count := 6) -> void:
	for index in count:
		await get_tree().process_frame


func _start() -> void:
	var budget := 300 if "--only=journey" in OS.get_cmdline_user_args() else 30
	if "--only=onboarding" in OS.get_cmdline_user_args(): budget = 120
	create_timer(budget).timeout.connect(func():
		if not _completed:
			push_error("[windows_release_probe] FAIL: %d second timeout before completion" % budget)
			quit(1))
	for arg in OS.get_cmdline_user_args():
		if arg == "--visual":
			_only = "visual"
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=")
		elif arg.begins_with("--user-root="):
			_user_root = arg.trim_prefix("--user-root=")
		elif arg.begins_with("--output="):
			_output = arg.trim_prefix("--output=")
		elif arg.begins_with("--preview="):
			_preview = arg.trim_prefix("--preview=")
		else:
			_require(false, "unknown argument: " + arg)
			return
	if not _require(_only in ["headless", "visual", "journey", "onboarding"], "unrecognized probe mode"):
		return
	if not _require((_only=="journey")==("--only=journey" in OS.get_cmdline_user_args()),"mixed probe modes"): return
	if "--only=onboarding" in OS.get_cmdline_user_args():
		if not _require(_only == "onboarding" and _preview.is_empty(), "mixed onboarding mode"): return
	# A development editor or a portable editor renamed to the game must fail.
	if not _require(OS.has_feature("template") and not OS.has_feature("editor") and not OS.is_debug_build(), "actual release template required"):
		return
	if not _require(OS.get_name() == "Windows", "actual Windows release executable required"):
		return
	if not _require(_user_root.is_absolute_path() and not _normalized(_user_root).ends_with(":"), "explicit isolated --user-root required"):
		return
	if not _require(_inside(OS.get_user_data_dir(), _user_root), "user:// escapes the declared isolated root"):
		return
	await _frames(3)
	var game = root.get_node_or_null("Game")
	var director = root.get_node_or_null("StoryDirector")
	if not _require(game != null and director != null, "packaged autoloads missing"):
		return
	if not _require(director.offline_build() and director.offline_override == -1, "genuine offline build detection required"):
		return
	if not _require(not game.no_save and game.save_path == "user://save.json" and game.meta_path == "user://meta.json" and game.memory_path == "", "default save paths must be exercised without overrides"):
		return
	if not _require(game.resolved_memory_path() == "user://Memory.md", "template Memory must resolve to user://"):
		return
	for path in [game.save_path, game.meta_path, "user://Memory.md"]:
		if not _require(_inside(ProjectSettings.globalize_path(path), _user_root), "save target escapes isolation: " + path):
			return
		if not _require(not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"), "fresh isolated user directory required: " + path):
			return
	if not _require(not FileAccess.file_exists("res://project.godot"), "development project.godot leaked into package"):
		return
	for path in ["res://tests", "res://tools", "res://docs", "res://build", "res://.workbuddy"]:
		if not _require(not DirAccess.dir_exists_absolute(path), "development directory leaked into package: " + path):
			return
	for path in ["res://tests/windows_release_probe.gd", "res://tests/check_scripts.tscn", "res://tools/build_windows.ps1", "res://docs/50-windows-release.md"]:
		if not _require(not FileAccess.file_exists(path), "development file leaked into package: " + path):
			return
	if not _difficulty_rules():
		return
	if _only == "headless":
		game.speed = 0
		if not _resources():
			return
		if not _require(game.quick_start() == "", "new game could not persist to default save path"):
			return
		var first_event := _first_offline_event(game)
		if first_event.is_empty():
			return
		var events = load("res://scripts/core/events.gd")
		if not _require(events != null and game.act(func(): return events.choose(game.run, int(first_event.choice))) == "", "packaged offline fallback choice failed"):
			return
		if not _offline_receipt(game, first_event):
			return
		if not _require(_travel_clock(game, 30), "answered packaged event lost its remaining outbound travel"):
			return
		if not _roundtrip(game, "post"):
			return
		if not _finish_trip(game):
			return
		if not _roundtrip(game, "post"):
			return
		print("[windows_release_probe] HEADLESS PASS: template/release/offline; difficulty wave multipliers 0.85/1/3.6/4.1 and day11 counts 20/24/86/98; release table inventory; 59 textures/57 atlas; 2 fonts actual 400/700; 2 OFL; 72 events/60 active/49 new; first-day 08:00 offline decision resolved; 07:30 departure/08:30 arrival/09:30 return; saved remaining travel; default save roundtrip; Memory=user://")
	elif _only == "onboarding":
		if not await _onboarding(game): return
	elif _only == "journey":
		await _journey(game)
		return
	else:
		if not await _visual(game):
			return
		print("[windows_release_probe] VISUAL PASS: four difficulty cards with real multipliers/descriptions; title mouse quick-start; first-day 08:00 offline event mouse choice; visible remaining travel/08:30 arrival/09:30 return; courtyard HUD/clock; 59 inventory cards; 6 screenshots; default save roundtrip")
	# Like the chapter journey, test the real window's shutdown. Direct SceneTree.quit()
	# skips mixer and render queue cleanup on a cold first visit.
	if _only != "headless":
		var session = get_tree().current_scene
		if not _require(session != null and session != self and session.has_method("quit_game"), "main window cannot close normally"):
			return
		session.quit_game()
		var sound = root.get_node_or_null("Sfx")
		if not _require(session.process_mode == Node.PROCESS_MODE_DISABLED and sound != null
				and sound._closing and sound._streams.is_empty(),
				"normal quit must stop input and release active audio streams"):
			return
	_completed = true
	print("[windows_release_probe] COMPLETE PASS only=%s checks=%d" % [_only, _checks])
	if _only == "headless": quit(0)


## Start on a new player's default title. Keep the initial tutorial, clocks, walking,
## prices and autosaves intact. A2 measures the click to the first usable guide action.
func _onboarding(game) -> bool:
	if not _require(DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus", "onboarding requires the shipped Forward+ window"): return false
	if not _require(_output.is_absolute_path() and DirAccess.make_dir_recursive_absolute(_output) == OK, "onboarding output directory"): return false
	if not _require(game.screen == "title" and not game.has_save() and game.run.is_empty(), "onboarding must begin without an active game"): return false
	root.size = Vector2i(1280, 720)
	var scene = load("res://scenes/main.tscn")
	if not _require(scene is PackedScene, "packaged main scene missing"): return false
	var main = scene.instantiate()
	root.add_child(main)
	get_tree().current_scene = main
	await create_timer(1.2).timeout
	await _frames(12)
	if not _require(main._screen.modulate.a >= 0.999, "title is not yet fully visible"): return false
	if not await _shot("01-title"): return false
	var start := _button(main._screen, "新开一卷")
	var click_ms := Time.get_ticks_msec()
	if not await _click(start): return false
	if not _require(game.screen == "pre" and game.run.get("phase") == "pre" and game.run.get("hundred_days") is Dictionary, "fresh title click must start a hundred-day game"): return false
	var run: Dictionary = game.run
	if not _require(run.role == "scholar" and run.difficulty == "normal" and run.silver == 22000 and run.attrs.hp_max == 100, "quick start role or initial supplies changed"): return false
	if not _require(game.has_save() and game.speed == 1 and run.day == 1, "fresh game did not start on day one at normal speed with an autosave"): return false
	for destination in ["rice_shop", "grocery", "home"]:
		var guide: Button = main._screen.find_child("FirstStepsAction", true, false)
		if not _require(is_instance_valid(guide) and guide.get_meta("first_step", "") == destination and guide.is_visible_in_tree()
			and not guide.disabled and root.get_visible_rect().encloses(guide.get_global_rect()), "guide action not usable: " + destination): return false
		if destination == "rice_shop":
			var ready_ms := Time.get_ticks_msec()
			print("[windows_release_probe] ONBOARDING title_click_ms=%d city_guide_ms=%d click_to_guide_ms=%d" % [click_ms, ready_ms, ready_ms-click_ms])
			if not _require(ready_ms-click_ms <= 60000, "A2 title click to usable city guide exceeded 60 seconds"): return false
			if not await _shot("02-city"): return false
		var before_hour := int(run.hour)
		if not await _click(guide): return false
		for frame in 900:
			if not main._screen.world.walking: break
			await get_tree().physics_frame
		await _frames()
		if not _require(not main._screen.world.walking and run.loc == destination and run.hour > before_hour, "guide trip failed to arrive or charge travel: " + destination): return false
		if destination == "home": break
		if not _require(main.has_modal("shop"), "counter did not open: " + destination): return false
		var buy: Button = main._modals.shop.find_child("FirstStepsBuy", true, false)
		var grain: bool = destination == "rice_shop"
		if not _require(is_instance_valid(buy) and buy.is_visible_in_tree() and root.get_visible_rect().encloses(buy.get_global_rect()), "first offer clipped: " + destination): return false
		if not await _shot("03-rice" if grain else "04-wood"): return false
		var before_money := int(run.silver)
		if not await _click(buy): return false
		var item := "rice" if grain else "firewood"
		if not _require(before_money - int(run.silver) == (600 if grain else 120), "wrong price for first purchase: " + item): return false
		if not _require(run.silver < before_money and run.cart.get(item) == (2 if grain else 3) and run.home.get(item, 0) == 0, "offer must debit silver and load the cart: " + item): return false
		if not await _click(_button(main._modals.shop, "合上")): return false
		if not _require(not main.has_modal("shop"), "shop close button did not work"): return false
	if not _require(run.cart.is_empty() and run.home.get("rice") == 2 and run.home.get("firewood") == 3, "first trip did not unload both purchases"): return false
	if not _require(run.silver == 21280 and run.day == 1 and run.hour == 6, "first load should cost 720 coins and three trips"): return false
	if not await _shot("05-home"): return false
	var saved := FileAccess.get_file_as_bytes(game.save_path)
	if not _require(not saved.is_empty(), "fresh autosave is empty"): return false
	if not await _click(_button(main._screen, "回家歇息，明日再说")): return false
	if not _require(main.has_modal("confirm"), "first-night supply preview did not open"): return false
	var preview: Control = main._modals.confirm
	var lines := PackedStringArray()
	for label in preview.find_children("*", "Label", true, false):
		if label.is_visible_in_tree(): lines.append(label.text)
	var copy := "\n".join(lines)
	for phrase in ["算算第一夜", "米 2 斗", "柴 3 捆", "先生火做饭", "先不下锅"]:
		if not _require(copy.contains(phrase), "first-night preview missing: " + phrase): return false
	if not await _shot("06-night"): return false
	if not await _click(_button(preview, "再想想")): return false
	if not _require(not main.has_modal("confirm") and run.day == 1 and run.hour == 6 and run.silver == 21280
		and run.home.get("rice") == 2 and run.home.get("firewood") == 3
		and saved == FileAccess.get_file_as_bytes(game.save_path), "preview changed the first day or its autosave"): return false
	return true


## Run on a clean copy with the shipped rendering method. Read the generated .jyz files
## through the player's import API, then continue from disk and check the actual route.
func _journey(game) -> void:
	if not _require(DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="forward_plus","Forward+ window required"): return
	if not _require(_output.is_absolute_path() and DirAccess.make_dir_recursive_absolute(_output)==OK,"screen output path"): return
	if not _require(_preview.is_absolute_path() and DirAccess.dir_exists_absolute(_preview),"chapter sample directory"): return
	if not _resources(): return
	root.size = Vector2i(1280,720)
	game.speed = 0
	game.go("title")
	var scene = load("res://scenes/main.tscn")
	if not _require(scene is PackedScene,"title scene"): return
	var main = scene.instantiate()
	root.add_child(main)
	get_tree().current_scene = main
	await _frames(12)
	if not await _click(_button(main._screen,"玩法说明")): return
	if not _require(main.has_modal("manual"),"handbook did not open"): return
	var manual = main._modals.manual.find_child("Handbook",true,false)
	var lessons := ["cart","heat","repair","watch","fog","route","meal","claim","light","inlay"]
	if not _require(manual!=null and manual._tabs.keys()==["start","day","keys"]+lessons,"expected ten practices and three reference pages"): return
	if not await _click(manual._tabs.fog): return
	if not await _click(_button(manual,"牵上小春")): return
	if not _require(manual._pages.get_child(0).board.paper.field.group==[0] and game.run.is_empty(),"interactive tutorial must be isolated from play"): return
	if not await _shot("day-000-handbook"): return
	if not await _click(manual._tabs.inlay): return
	var desk = manual._pages.get_child(0).board
	if not await _click(desk.find_child("Spin",true,false)): return
	if not await _click(desk.find_child("KeepNew",true,false)): return
	if not await _click(desk.find_child("Hole0",true,false)): return
	if not _require(desk.board.keep=="new" and desk.board.moves==[[0,1,0]] and game.run.is_empty(),"plate practice did not fit independently"): return
	if not await _shot("day-000-inlay"): return
	main.close_modal("manual")
	await _frames(5)
	if not await _click(_button(main._screen,"存档备份")): return
	if not await _click(_button(main,"百日试读")): return
	if not _require(main.has_modal("reading_room"),"packaged shelf unavailable"): return
	var room = main._modals.reading_room.find_child("ReadingRoom",true,false)
	var shelf = load("res://scripts/core/reading_room.gd")
	if not _require(shelf!=null and room!=null and room._pages.size()==52 and room._tabs.size()==8 and room._picks.size()==8,"incomplete packaged shelf"): return
	var samples := ["001","002","004","004-fog","006","006-map","017","020",
		"004-proof","005-pack","012-way","012-altar","018-boat","021-bank","021","021-market",
		"022-ruin","026","026-night","029-guest","030-fog","040","041","042-ruin","046","054","060",
		"062-ruin","067","080","081","082-ruin","096","096-fog","100","100-ending","100-homecoming",
		"097-witness","001-fire","001-witness","003-cook","008-meal","009-well","013-hound","027-inlay","033-lamps","080-review","093-inlay","096-order","099-well","100-drill","100-watch"]
	var screens := {"fog":"fog","market":"old_street","ruin":"explore","proof":"explore","altar":"explore",
		"ending":"ending","homecoming":"homecoming"}
	for i in samples.size():
		var row: Dictionary = room._pages[i]
		if not _require(row.code==samples[i] and _normalized(row.path)==_normalized(_preview.path_join("day-"+row.code+".jyz")),"wrong path on shelf: "+str(row.code)): return
	if not await _click(room._tabs[6]): return
	if not _require(room._picks.keys()==samples.slice(8,14),"missing or misordered forks"): return
	if not await _click(room._picks["012-altar"]): return
	if not await _shot("day-000-forks"): return
	if not await _click(room._tabs[7]): return
	if not _require(room._picks.keys()==samples.slice(38) and not room._picks.has("097-witness"),"missing or misordered practice bookmarks"): return
	if not await _click(room._tabs[5]): return
	if not _require(room._picks.keys()==samples.slice(35,38),"spoilers must stay together"): return
	if not await _click(room._tabs[7]): return
	if not await _click(room._picks["100-watch"]): return
	if not await _shot("day-000-practice"): return
	if not await _click(room._tabs[0]): return
	if not await _click(room._picks["004-fog"]): return
	if not await _shot("day-000-shelf"): return
	if not await _click(_button(room,"从这页试读")): return
	if not _require(game.reading() and game.no_save and game.screen=="fog" and game.run.pday==4,"did not enter a temporary reading"): return
	if not await _click(_button(main._screen,"试读 · 返回")): return
	if not await _click(_button(main,"结束试读")): return
	if not _require(not game.reading() and not game.no_save and game.screen=="title" and not game.has_save() and game.run.is_empty(),"trial must not create a campaign"): return
	for key in samples:
		var filename := "day-"+str(key)
		var src := _preview.path_join(filename+".jyz")
		game.go("title")
		await _frames(2)
		game.speed = 0
		var result: Dictionary = game.import_save_from(src)
		if not _require(result.ok,filename+" failed import: "+str(result.note)): return
		if key!="001":
			var backup := str(result.info.get("backup",""))
			if not _require(backup!="" and FileAccess.file_exists(backup) and _inside(ProjectSettings.globalize_path(backup),_user_root),filename+" missing pre-import backup"): return
		var issued := int(game.run.t)
		var home: Dictionary = game.run.home.duplicate(true)
		var choices: Dictionary = game.run.hundred_days.choices.duplicate(true)
		game.run = {}
		if key=="001":
			game.go("title")
			game.speed = 3
			await _frames(6)
			if not _require(main._screen.has_node("LedgerBookmark"),"continue bookmark missing"): return
			if not await _click(_button(main._screen,"续写此录")): return
			if not _require(game.screen=="post" and game.speed==0,"continue from cover must wait for the player"): return
			if not _require(not main._toast_entries.has("试读已合上，原卷未动。"),"trial receipt followed the player into the campaign"): return
		elif not _require(game.continue_game(),filename+" failed to reopen"): return
		game.speed = 0
		await _frames(12)
		var dest: String = screens.get(str(key).get_slice("-",1),"post")
		if not _require(game.screen==dest and main._screen.is_inside_tree(),filename+" unexpected screen "+str(game.screen)): return
		if not _require(int(game.run.pday)==int(str(key).left(3)) and int(game.run.t)==issued,filename+" incorrect date after reloading"): return
		if not _require(game.run.home==home and game.run.hundred_days.choices==choices,filename+" state changed on load"): return
		if key=="026-night" and not _require(game.run.plan_due and main.modal_count()>0,"wave choice must survive reload"): return
		if key=="080-review" and not _require(main.has_modal("wave_report") and _button(main,"重排这一轮")!=null,"review of the third round missing"): return
		if key=="100-watch" and not _require(game.run.night.round==2 and not main.has_modal("night"),"a regular import must not trigger the guided page"): return
		if key=="013-hound" and not _require(not main.has_modal("hound") and shelf.Practice.Hound.can_feed(game.run),"a regular import must leave the dog outside"): return
		if key=="033-lamps" and not _require(not main.has_modal("night_lights") and shelf.matches(game.run,key),"a regular import must not spend or draft lamps"): return
		if str(key).ends_with("-inlay") and not _require(not main.has_modal("apprentice") and game.Post.Craft.history(game.run).size()==(0 if key=="027-inlay" else 3),"wrong lesson or forced tutorial on regular import"): return
		if str(key).ends_with("-witness") and not _require(not main.has_modal("witness_book") and shelf.Practice.Witness.record(game.run).size()==(1 if key=="001-witness" else 5),"regular import kept the wrong signed pages"): return
		if key=="100-drill" and not _require(main.has_modal("night_plan") and not main.has_modal("night_drill") and _button(main,"试守三轮")!=null,"policy choice must precede a rehearsal"): return
		if key=="029-guest":
			if not _require(main.has_modal("event") and game.Post.Events.entry(game.run).get("memory","")!="","guest must remember earlier choice"): return
			if not await _click(_button(main._modals.event,"回想上回")): return
			var recall = main._modals.event.find_child("EarlierWords",true,false)
			if not _require(recall!=null and recall.is_visible_in_tree() and recall.text==game.Post.Events.entry(game.run).memory,"earlier words did not open"): return
		if key=="006-map" and not _require(game.Post.Atlas.phase(game.run,"waterline")=="route","a route must be ready to draw"): return
		if not _require(shelf.matches(game.run,key),filename+" no longer matches its promised choice"): return
		if key in ["004-proof","012-altar"]:
			var stage := "mortuary" if key=="004-proof" else "ritual_ready"
			if not _require(game.run.mainline.stage==stage and game.run.explore.point==("mortuary" if key=="004-proof" else "taoist_temple"),filename+" wrong objective or site"): return
		elif dest=="explore" and not _require(game.Post.Atlas.access(game.run,game.run.explore.point)=="survey","survey in progress"): return
		if key=="005-pack" and not _require(game.Post.Mainline.Bundle.view(game.run,"prepare_escape").missing=={"nails":1},"wrong shortfall after import"): return
		if key=="021-bank" and not _require(game.run.hundred_days.first_route=="escape" and game.run.hundred_days.choices.size()==5,"letters after the crossing must be unread"): return
		if dest=="post" and not _require(main._screen.hud.find_child("YardOverview",true,false)!=null,filename+" yard overview missing"): return
		if key=="100-ending" and not _require(choices.size()==30,"missing choices at the final day"): return
		if not await _shot(filename): return
		print("[windows_release_probe] resumed ",filename," ",dest)
	_completed = true
	print("[windows_release_probe] COMPLETE PASS only=%s checks=%d"%[_only,_checks])
	main.quit_game()


func _difficulty_rules() -> bool:
	var state = load("res://scripts/core/state.gd")
	var defense = load("res://scripts/core/defense.gd")
	if not _require(state != null and defense != null, "packaged difficulty rules missing"):
		return false
	var expected := {"mild": [0.85, 20], "normal": [1.0, 24], "harsh": [3.6, 86], "doom": [4.1, 98]}
	for id in expected:
		var probe: Dictionary = state.new_run("scholar", state.new_meta(), 77, id)
		if not _require(is_equal_approx(float(state.diff(probe).wave_mul), float(expected[id][0])), "packaged difficulty multiplier mismatch: " + id):
			return false
		if not _require(int(defense.wave_for_run(probe, 11).count) == int(expected[id][1]), "packaged actual day11 wave mismatch: " + id):
			return false
	return true


func _resources() -> bool:
	var fonts = load("res://scripts/ui/fonts.gd")
	var data = load("res://scripts/core/data.gd")
	var art = load("res://scripts/ui/inventory_art.gd")
	if not _require(fonts != null and data != null and art != null, "runtime resource entry missing"):
		return false
	var seen := {}
	for font in [fonts.book(), fonts.body(), fonts.bold()]:
		var base: Font = font.base_font if font is FontVariation else font
		if not _require(base is FontFile and not base.allow_system_fallback and base.fallbacks.is_empty() and not base.data.is_empty(), "font is empty or uses system fallback"):
			return false
		seen[base.resource_path] = true
		for character in GLYPHS:
			if not _require(font.has_char(character.unicode_at(0)), "missing native glyph " + character):
				return false
	var server := TextServerManager.get_primary_interface()
	var weight_rids := []
	for pair in [[fonts.body(), 400], [fonts.bold(), 700]]:
		var rids: Array[RID] = pair[0].get_rids()
		if not _require(not rids.is_empty(), "font variation has no native RID"):
			return false
		var coordinates := server.font_get_variation_coordinates(rids[0])
		if not _require(int(coordinates.get(WEIGHT_AXIS, -1)) == pair[1], "actual font weight is not %d" % pair[1]):
			return false
		weight_rids.append(rids[0])
	if not _require(seen.size() == 2 and weight_rids[0] != weight_rids[1], "two embedded fonts and distinct weight RIDs required"):
		return false
	var package_dir := OS.get_executable_path().get_base_dir()
	if package_dir.get_file() == "runtime":
		package_dir = package_dir.get_base_dir()
	var license_path := package_dir.path_join("字体许可.txt")
	if not _require(FileAccess.file_exists(license_path), "adjacent font license missing"):
		return false
	var license_text := FileAccess.get_file_as_string(license_path)
	if not _require(license_text.count("SIL OPEN FONT LICENSE Version 1.1") == 2 and "LXGW" in license_text and "Google" in license_text, "two complete OFL font licenses missing"):
		return false
	var expected_tables := ["items", "shops", "facilities", "roles", "talents", "recipes", "crops",
		"devices", "map_points", "waves", "weather", "omens", "wishes", "events", "clues",
		"furniture", "difficulty", "challenge", "companions", "chores"]
	var version := str(ProjectSettings.get_setting("application/config/version")).split(".")
	if int(version[0]) > 0 or int(version[1]) >= 12:
		expected_tables.append("hundred_days")
	if int(version[0]) > 0 or int(version[1]) >= 13:
		expected_tables.append("side_cases")
	var journeys := {}
	if int(version[0]) > 0 or int(version[1]) >= 14:
		journeys = {"street_atlas":5,"shared_meals":16,"found_goods":16,"night_lights":11,
			"fog_lanes":20,"homecoming":5,"seasonal_work":10,"market_relief":4,"old_promises":3,"morning_calls":4}
		if int(version[0]) > 0 or int(version[1]) >= 15:
			journeys.merge({"well_turns":10,"first_orders":14,"witness_book":3,"apprentices":4,"hound":2})
		expected_tables.append_array(journeys.keys())
	var actual_tables: Array = data.TABLES.duplicate()
	expected_tables.sort()
	actual_tables.sort()
	if not _require(actual_tables == expected_tables, "unexpected data table inventory"):
		return false
	for table_name in data.TABLES:
		var path := "res://data/%s.json" % table_name
		if not _require(FileAccess.file_exists(path), "packaged table file missing: " + path):
			return false
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not _require((parsed is Dictionary or parsed is Array) and not parsed.is_empty() and not data.table(table_name).is_empty(), "invalid or empty data table: " + path):
			return false
		if journeys.has(table_name) and not _require(parsed.size()==journeys[table_name] and data.table(table_name).size()==journeys[table_name], "incomplete journey content: "+path):
			return false
	if journeys.has("hound"):
		if not _require(data.table("witness_book").get("pages",[]).size()==5,"missing witness testimony"): return false
		if not _require(data.table("hound").get("episodes",[]).size()==6 and data.table("hound").get("endings",{}).size()==3,"incomplete hound story"): return false
		for role in ["scholar","escort","herbalist","watchman"]:
			if not _require(data.table("apprentices").get(role,{}).get("lessons",[]).size()==4,"missing lessons for "+role): return false
		var carts := []
		for night in data.table("night_lights"):
			if night.has("cargo"):
				if not _require(night.cargo.size()==2,"each cart night needs two offers"): return false
				carts.append(int(night.day))
		if not _require(carts==[33,48,64,80,94,100],"missing cart evening"): return false
	var entries: Dictionary = data.table("events")
	var active_events := 0
	var new_events := 0
	for id in entries:
		var entry: Dictionary = entries[id]
		var active: bool = str(entry.get("story", "")) == "" and not id in ["neighbor_girl", "girl_gift", "paper_crane", "paper_crane_wood", "taoist"]
		if active:
			active_events += 1
		if str(id).begins_with("oe_") or str(id).begins_with("os_"):
			if not _require(active, "new offline event cannot be selected: " + id):
				return false
			new_events += 1
	if not _require(entries.size() == 72 and active_events == 60 and new_events == 49, "packaged event pool must contain 72 total, 60 active, 49 new offline decisions"):
		return false
	var expected: Array = data.table("items").keys()
	var actual: Array = art.ids()
	expected.sort()
	actual.sort()
	if not _require(expected.size() == 59 and actual == expected, "59 item textures must exactly match packaged items"):
		return false
	var atlases := 0
	for id in expected:
		var texture: Texture2D = art.texture(id)
		if not _require(texture != null and texture.get_width() > 0 and texture.get_height() > 0, "missing texture: " + id):
			return false
		if texture is AtlasTexture:
			if not _require(texture.atlas != null and texture.filter_clip and texture.region.has_area(), "invalid atlas texture: " + id):
				return false
			atlases += 1
	if not _require(atlases == 57, "57 atlas regions required"):
		return false
	return true


func _first_offline_event(game) -> Dictionary:
	var pre = load("res://scripts/core/pre.gd")
	var post = load("res://scripts/core/post.gd")
	var events = load("res://scripts/core/events.gd")
	if not _require(pre != null and post != null and events != null, "packaged first-day event rules missing"):
		return {}
	if str(game.run.get("phase", "")) == "pre":
		pre.start_disaster(game.run)
	if not _require(game.run.get("phase", "") == "post" and int(game.run.get("pday", -1)) == 1 and int(game.run.get("t", -1)) == 0 and game.run.get("pending_event", "") == "", "offline decision must begin at the real first-day dawn"):
		return {}
	if not _require(str(post.advance(game.run, 90)) == "" and int(game.run.t) == 90 and game.run.get("busy", {}).is_empty()
		and game.run.get("explore", {}).is_empty(), "real first-day advance did not reach 07:30 ready to depart"):
		return {}
	if not _require(str(game.act(func(): return post.act_explore(game.run, "rice_ruin"))) == "", "packaged 07:30 departure failed"):
		return {}
	game.refresh()
	var id: String = str(game.run.get("pending_event", ""))
	if not _require(int(game.run.get("pday", -1)) == 1 and int(game.run.get("t", -1)) == 120 and id.begins_with("oe_")
		and _travel_clock(game, 30), "real first-day 08:00 did not interrupt outbound travel with a new offline event"):
		return {}
	var entry: Dictionary = events.entry(game.run)
	if not _require(not str(entry.get("title", "")).is_empty() and not str(entry.get("text", "")).is_empty() and entry.get("choices", []).size() >= 2, "packaged offline event presentation is incomplete"):
		return {}
	var fallback := -1
	for index in entry.choices.size():
		var choice: Dictionary = entry.choices[index]
		if choice.get("req", {}).is_empty() and events.choice_ok(game.run, choice):
			fallback = index
	if not _require(fallback >= 0, "first-day event has no affordable choice without material requirements"):
		return {}
	return {"id": id, "title": str(entry.title), "text": str(entry.text), "choice": fallback, "choice_text": str(entry.choices[fallback].text), "result": str(entry.choices[fallback].get("result", ""))}


func _offline_receipt(game, event: Dictionary) -> bool:
	if not _require(str(game.run.get("pending_event", "")) == "" and event.id in game.run.get("seen_events", []) and not str(game.run.get("event_result", "")).is_empty(), "offline choice did not resolve, record its result, and enter seen events"):
		return false
	if not _require(str(game.run.event_result) == str(event.result), "offline fallback result differs from its packaged choice receipt"):
		return false
	return true


func _travel_clock(game, remaining: int) -> bool:
	var busy: Dictionary = game.run.get("busy", {})
	var field: Dictionary = game.run.get("explore", {})
	return str(game.run.get("phase", "")) == "post" and int(game.run.get("pday", -1)) == 1 \
		and int(game.run.get("t", -1)) == 150 - remaining and str(busy.get("kind", "")) == "travel" \
		and int(busy.get("start", -1)) == 90 and int(busy.get("end", -1)) == 150 \
		and str(busy.get("data", {}).get("direction", "")) == "out" \
		and str(busy.get("data", {}).get("point", "")) == "rice_ruin" \
		and not field.is_empty() and str(field.get("point", "")) == "rice_ruin"


func _same_value(left: Variant, right: Variant) -> bool:
	var data = load("res://scripts/core/data.gd")
	return data.normalize(left) == data.normalize(right)


## The same packaged core rules must pay the remaining journey before any field work.
func _finish_trip(game) -> bool:
	var post = load("res://scripts/core/post.gd")
	if not _require(post != null and _travel_clock(game, 30) and str(game.run.get("pending_event", "")) == "", "trip continuation needs an answered event and 30 real minutes remaining"):
		return false
	var before: Dictionary = game.run.duplicate(true)
	if not _require(post.search(game.run, 0).is_empty() and str(post.act_rest(game.run)) != ""
		and str(post.act_explore(game.run, "rice_ruin")) != "" and post.finish_explore(game.run).is_empty()
		and _same_value(game.run, before), "remaining outbound travel allowed search/housework/new departure/early return or changed state"):
		return false
	if not _require(str(post.advance(game.run, 29)) == "" and _travel_clock(game, 1), "29 minutes did not retain the last outbound minute"):
		return false
	before = game.run.duplicate(true)
	if not _require(post.search(game.run, 0).is_empty() and _same_value(game.run, before), "08:29 permitted search before real arrival"):
		return false
	if not _require(str(post.advance(game.run, 1)) == "" and int(game.run.t) == 150 and game.run.busy.is_empty()
		and not game.run.explore.is_empty(), "08:30 did not complete packaged outbound travel exactly once"):
		return false
	game.refresh()
	if not _require(game.screen == "explore", "arrived trip did not retain the actual exploration screen"):
		return false
	var home: Dictionary = game.run.home.duplicate(true)
	var returned: Variant = game.act(func(): return post.finish_explore(game.run))
	if not _require(returned is Dictionary and not returned.is_empty() and int(game.run.t) == 210
		and game.run.explore.is_empty() and game.run.busy.is_empty() and not game.run.get("neighbor_travel", false)
		and game.screen == "post" and _same_value(game.run.home, home), "empty packaged return did not pay 60 minutes once and restore the courtyard"):
		return false
	return true


func _roundtrip(game, expected_phase: String) -> bool:
	game.run.flags["windows_release_probe"] = "default-path-roundtrip"
	game.meta["seen_manual"] = true
	game.save_game()
	for path in ["user://save.json", "user://meta.json", "user://Memory.md"]:
		if not _require(FileAccess.file_exists(path) and not FileAccess.get_file_as_string(path).is_empty(), "default save did not reach disk: " + path):
			return false
	var disk_save: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
	var disk_meta: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://meta.json"))
	if not _require(disk_save is Dictionary and disk_save.get("run", {}).get("flags", {}).get("windows_release_probe", "") == "default-path-roundtrip", "saved run marker missing"):
		return false
	if not _require(disk_meta is Dictionary and bool(disk_meta.get("seen_manual", false)), "default meta did not persist"):
		return false
	if not _require("survivors-memory:v1" in FileAccess.get_file_as_string("user://Memory.md") and game.memory_status == "updated", "runtime Memory archive not written to user://"):
		return false
	var before: Dictionary = game.run.duplicate(true)
	game.run = {}
	game.snapshots = {}
	if not _require(game.continue_game(), "saved game could not reload"):
		return false
	if not _require(str(game.run.get("phase", "")) == expected_phase and str(game.run.get("role", "")) == str(before.role) and int(game.run.get("t", -1)) == int(before.t) and game.run.get("flags", {}).get("windows_release_probe", "") == "default-path-roundtrip", "reloaded run differs from saved phase/role/time/marker"):
		return false
	if not _require(game.run.get("seen_events", []) == before.get("seen_events", []) and str(game.run.get("event_result", "")) == str(before.get("event_result", "")), "resolved offline event receipt did not survive the default save roundtrip"):
		return false
	if not _require(_same_value(game.run.get("busy", {}), before.get("busy", {}))
		and _same_value(game.run.get("explore", {}), before.get("explore", {}))
		and bool(game.run.get("neighbor_travel", false)) == bool(before.get("neighbor_travel", false)), "remaining travel start/end/direction/field state did not survive the default save roundtrip"):
		return false
	return true


func _button(parent: Node, text: String) -> Button:
	for candidate in parent.find_children("*", "Button", true, false):
		if candidate.text == text and candidate.is_visible_in_tree():
			return candidate
	return null


func _click(target: Button) -> bool:
	if not _require(target != null and not target.disabled, "mouse target button missing or disabled"):
		return false
	var point := target.get_global_rect().get_center()
	if not _require(root.get_visible_rect().has_point(point), "mouse target is outside viewport"):
		return false
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion,true)
	await _frames(2)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)
		await _frames(2)
	await _frames(8)
	return true


func _shot(name: String) -> bool:
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	if not _require(picture != null and not picture.is_empty() and picture.get_width() >= 1280 and picture.get_height() >= 720, "actual viewport image missing: " + name):
		return false
	if not _require(picture.save_png(_output.path_join(name + ".png")) == OK, "could not save viewport PNG: " + name):
		return false
	return true


func _difficulty_cards(game, main) -> bool:
	var data = load("res://scripts/core/data.gd")
	var state = load("res://scripts/core/state.gd")
	game.pick_difficulty("scholar")
	await _frames(8)
	if not _require(game.screen == "difficulty", "packaged difficulty screen did not open"):
		return false
	for difficulty in data.table("difficulty"):
		var card: Control = null
		for control in main._screen.find_children("*", "Control", true, false):
			if str(control.get_meta("difficulty_pick", "")) == str(difficulty.id):
				card = control
				break
		if not _require(is_instance_valid(card) and card.is_visible_in_tree(), "packaged difficulty card missing: " + str(difficulty.id)):
			return false
		var text := ""
		var description: Label = null
		for label in card.find_children("*", "Label", true, false):
			text += label.text + "\n"
			if label.text == str(difficulty.desc): description = label
		if not _require(is_instance_valid(description) and description.is_visible_in_tree()
			and root.get_visible_rect().encloses(description.get_global_rect()), "packaged difficulty description missing/clipped: " + str(difficulty.id)):
			return false
		var multiplier: float = state.diff_params(str(difficulty.id)).wave_mul
		if not is_equal_approx(multiplier, 1.0):
			if not _require(text.contains("尸潮") and text.contains("%d%%" % roundi(multiplier * 100.0)), "packaged difficulty card contradicts real wave multiplier: " + str(difficulty.id)):
				return false
	if not await _shot("difficulty-cards"):
		return false
	game.go("title")
	await _frames(8)
	return _require(game.screen == "title", "difficulty probe did not restore title for real quick-start")


func _visual(game) -> bool:
	if not _require(DisplayServer.get_name() != "headless", "visual mode requires an actual rendered window"):
		return false
	if not _require(_output.is_absolute_path(), "visual --output must be an absolute directory"):
		return false
	if not _require(DirAccess.make_dir_recursive_absolute(_output) == OK, "cannot create screenshot output directory"):
		return false
	root.size = Vector2i(1280, 720)
	game.speed = 0
	game.meta["seen_manual"] = true
	game.go("title")
	var scene = load("res://scenes/main.tscn")
	if not _require(scene is PackedScene, "packaged main scene missing"):
		return false
	var main = scene.instantiate()
	root.add_child(main)
	get_tree().current_scene = main
	await create_timer(1.2).timeout
	await _frames(10)
	if not _require(game.screen == "title", "main scene did not display title"):
		return false
	if not await _shot("title"):
		return false
	if not await _difficulty_cards(game, main):
		return false
	if not await _click(_button(main._screen, "新开一卷")):
		return false
	if not _require(game.screen == "pre" and game.run.get("phase", "") == "pre", "actual title mouse click did not start a game"):
		return false
	var pre = load("res://scripts/core/pre.gd")
	if not _require(pre != null, "packaged pre-disaster rules missing"):
		return false
	pre.start_disaster(game.run)
	game.refresh()
	await _frames(16)
	if not _require(game.screen == "post" and game.run.get("phase", "") == "post", "disaster transition did not build courtyard HUD"):
		return false
	var first_event := _first_offline_event(game)
	if first_event.is_empty():
		return false
	await _frames(8)
	if not _require(main.has_modal("event"), "first-day offline event modal did not open"):
		return false
	var body_visible := false
	for label in main._modals["event"].find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text == first_event.text:
			body_visible = true
	if not _require(body_visible, "actual offline event text was not presented in the rendered modal"):
		return false
	if not await _shot("offline-event"):
		return false
	if not await _click(_button(main._modals["event"], str(first_event.choice_text))):
		return false
	if not _offline_receipt(game, first_event):
		return false
	if not _require(main.has_modal("event"), "offline event result modal disappeared before acknowledgement"):
		return false
	if not await _click(_button(main._modals["event"], "知道了")):
		return false
	if not _require(not main.has_modal("event"), "offline event result did not close through real mouse input"):
		return false
	await _frames(8)
	if not _require(_travel_clock(game, 30) and game.screen == "explore", "mouse-answered event lost the real remaining outbound trip"):
		return false
	var field_screen = main._screen
	if not _require(is_instance_valid(field_screen._work_label) and field_screen._work_label.is_visible_in_tree()
		and field_screen._work_label.text.contains("赶路") and field_screen._work_label.text.contains("30 分钟")
		and field_screen._hint.is_visible_in_tree() and field_screen._hint_label.text.contains("仍在赶路")
		and field_screen._hint_label.text.contains("30 分钟") and field_screen._return_button.disabled,
		"actual rendered field screen lacks accurate remaining travel/blocked return"):
		return false
	for label in [field_screen._work_label, field_screen._hint_label]:
		if not _require(root.get_visible_rect().encloses(label.get_global_rect()), "remaining-travel text is clipped at 1280x720"):
			return false
	if not await _shot("travel-remaining"):
		return false
	if not _finish_trip(game):
		return false
	await _frames(16)
	var clocks := 0
	for control in main._screen.find_children("*", "Control", true, false):
		if control.get_script() != null and control.get_script().resource_path == "res://scripts/ui/widgets/clock_dial.gd" and control.is_visible_in_tree():
			clocks += 1
	if not _require(clocks == 1, "courtyard must display one real clock dial"):
		return false
	if not await _shot("courtyard-hud"):
		return false
	var data = load("res://scripts/core/data.gd")
	if not _require(data != null and data.table("items").size() == 59, "inventory fixture needs the actual packaged 59 items"):
		return false
	var stock := {}
	for id in data.table("items"):
		stock[id] = 2
	game.run.home = stock
	if not _roundtrip(game, "post"):
		return false
	await _frames(8)
	var dialogs = root.get_node_or_null("Dialogs")
	if not _require(dialogs != null, "packaged dialogs autoload missing"):
		return false
	dialogs.inventory()
	await _frames(8)
	if not _require(main.has_modal("inventory"), "inventory modal did not open"):
		return false
	var cards := {}
	var illustrations := {}
	for control in main._modals["inventory"].find_children("*", "Control", true, false):
		if control.has_meta("inventory_item"):
			cards[str(control.get_meta("inventory_item"))] = true
		if control is TextureRect and control.has_meta("inventory_art"):
			if not _require(control.texture != null and control.texture.get_width() > 0, "inventory control has an empty texture"):
				return false
			illustrations[str(control.get_meta("inventory_art"))] = true
	if not _require(cards.size() == 59 and illustrations.size() == 59, "rendered inventory must construct all 59 illustrated item cards"):
		return false
	if not await _shot("inventory"):
		return false
	return true
