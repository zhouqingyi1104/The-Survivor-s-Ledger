extends Node3D
## 人物：Quaternius 人形骨骼模型（CC0）+ 自制的衣色、冠帽、黄符、灯笼，动画用同一副骨骼的动画库（CC0）。
## 接口和旧的 figure.gd 一样：moving / working / lying / hopping / fall() / face()，换进来不用改别处。
## 衣服是 Blender 里从身体网格派生的（见 tools 里的 bl_dress.py），材质名 Robe / Pants / Shoes 可以按身份改色。

const K = preload("res://scripts/world/kit.gd")

const Gear = preload("res://scripts/world/character_gear.gd")
const WEAVE := preload("res://assets/models/folk/dyed_weave.png")
const WEAVE_NORMAL := preload("res://assets/models/folk/dyed_weave_normal.png")
const HERO_LOCOMOTION := preload("res://assets/models/folk/hero_locomotion.res")
const DAILY_QUATERNIUS := preload("res://assets/models/folk/daily_quaternius.res")
const DAILY_MIXAMO := preload("res://assets/models/folk/daily_mixamo.res")
const OPEN_BOOK := preload("res://assets/models/folk/open_reading_book.res")
const NIGHT_QUATERNIUS := preload("res://assets/models/folk/night_quaternius.res")
const NIGHT_MIXAMO := preload("res://assets/models/folk/night_mixamo.res")
const NIGHT_BLADE := preload("res://assets/models/folk/night_blade.res")
const COMBAT_HIT_BEAT := 0.105

const BODIES := {
	"male_short": "res://assets/models/characters/male_short.glb",
	"male_long": "res://assets/models/characters/male_long.glb",
	"female_short": "res://assets/models/characters/female_short.glb",
	"female_long": "res://assets/models/characters/female_long.glb",
	# 413games 的两套女身（CC0，见 assets/third_party/413games/NOTICE.txt）：女儿节的女仆和戴尖帽的月
	"maid": "res://assets/third_party/413games/base-motion-v7.glb",
	"moon": "res://assets/third_party/413games/moon-motion-v7.glb",
}
const ANIM_LIB := "res://assets/third_party/quaternius/ual/UAL1_Standard.glb"

## 两套骨骼：Quaternius 那套骨头叫 Head / spine_03 / pelvis，动作取 UAL 动画库；
## 413games 那套是 Mixamo 骨头（冒号被 Godot 换成下划线），自带 Camp_ 待机/互动，主角移动另用重定向的 UAL。
## top_bone 有的话用来量头顶，省得手调 head_top；own_hair / own_dress 是说模型自己有头发和衣饰，别再往上堆。
const RIGS := {
	"q": {"head": "Head", "chest": "spine_03", "hips": "pelvis", "hand_l": "hand_l", "hand_r": "hand_r",
		"top_bone": "", "head_top": 0.235, "scale": 1.0, "own_hair": false, "own_dress": false,
		"idle": "Idle", "walk": "Walk", "jog": "Jog_Fwd", "sprint": "Sprint", "work": "Interact", "death": "Death01"},
	"m": {"head": "mixamorig_Head", "chest": "mixamorig_Spine2", "hips": "mixamorig_Hips",
		"hand_l": "mixamorig_LeftHand", "hand_r": "mixamorig_RightHand",
		"top_bone": "", "head_top": 0.14, "scale": 0.92, "own_hair": true, "own_dress": true,
		"idle": "Camp_Idle", "walk": "Camp_Walk", "jog": "Camp_Walk", "sprint": "Camp_Walk",
		"work": "Camp_Wave", "death": "Camp_Idle"},
}
## 体型 → 骨骼
const BODY_RIG := {
	"male_short": "q", "male_long": "q", "female_short": "q", "female_long": "q",
	"maid": "m", "moon": "m",
}
## 动作原速时的步速（米/秒，tests/anim_speed.gd 量的）。按实际速度挑走 / 慢跑 / 快跑，再按比例调播放速度，脚不打滑。
const WALK_SPEED := 1.0
const JOG_SPEED := 3.4
const SPRINT_SPEED := 4.8

## 身份 → 体型、衣色、冠帽、走路 / 待机动作
const LOOKS := {
	"scholar":   {"body": "male_long",   "robe": Color("#5d7286"), "pants": Color("#2b2f36"), "hat": "scholar",   "walk": "Walk_Formal"},
	"escort":    {"body": "male_short",  "robe": Color("#3b3430"), "pants": Color("#22201e"), "hat": "escort"},
	"herbalist": {"body": "female_long", "robe": Color("#56735a"), "pants": Color("#2f3a30"), "hat": ""},
	"watchman":  {"body": "male_short",  "robe": Color("#6e5c40"), "pants": Color("#3a3226"), "hat": "watchman",  "idle": "Idle_Torch"},
	"jiangshi":  {"body": "male_long",   "robe": Color("#1f2c44"), "pants": Color("#161b26"), "hat": "jiangshi",  "skin": Color("#a3b59b"), "idle": "A_TPose"},
	"villager":  {"body": "male_short",  "robe": Color("#7a6a55"), "pants": Color("#3b342c"), "hat": "villager"},
	"villager_f": {"body": "female_short", "robe": Color("#8a5a4a"), "pants": Color("#3b342c"), "hat": ""},
}

## 主角（hero）：一律换成女身，加「仙气」这一套装束——披帛、腰绦、步摇、灵光，衣料改丝绸。
## moon = 戴尖帽那一套（仙气），maid = 女仆那一套，想换直接改这一个值。
const HERO_BODY := "moon"

## 仙气配色：月白的衣、青灰的绦、墨黑的发、冷白的光。身份色只用来染一点，别盖过去。
const FAIRY_ROBE := Color("#eef1f4")
const FAIRY_SASH := Color("#b9d6e2")
const FAIRY_HAIR := Color("#241f27")
const FAIRY_GLOW := Color("#cfeaff")

static var _scenes := {}
static var _lib: AnimationLibrary
static var _surface_finishes := {}

var kind := "villager"
## 主角用：换女身、上仙气装束。要在 setup() 之前设。
var hero := false
## 开发 / 出图用：直接指定体型（maid / moon 等），不看身份。
var force_body := ""
var moving := false
var hopping := false
var working := false
var work_aligned := true
var lying := false
var speed_scale := 1.0
## 实际移动速度（米/秒）。不设（< 0）就按每帧位置变化自己量。
var move_speed := -1.0
## 主角用：被墙、屋顶挡住时透出剪影。要在 setup() 之前设。
var xray := false
## 脚步声（step_stone / step_wood / step_snow），空串不出声。每半个走路循环（一步）响一下
var step_sound := ""
## 干活时放哪个动作（Interact / Fixing_Kneeling / Crouch_Idle / Sitting_Idle / Spell_Simple_Idle）
var work_anim := "Interact"
var lantern_light: OmniLight3D

var _look: Dictionary
var _rig: Dictionary
var _model: Node3D
var _skel: Skeleton3D
var _ap: AnimationPlayer
var _cur := ""
var _t := 0.0
var _fallen := false
var _last_pos := Vector3.INF
var _measured := 0.0
var _step_phase := -1
var _hero_gaits := false
var _in_conversation := false
var _work_occlusion := false
var _xray_materials: Array[BaseMaterial3D] = []
var _reading_book: MeshInstance3D
var _book_hand := -1
var combat_paused := false
var _battle_active := false
var _night: NightMotion
var _blade: MeshInstance3D
var _arms_forward: ArmsForward
var _hop_weight := 1.0
var _silk_wind := 0.42
## 仙气装束的活件，每帧要动
var _ribbons: Array = []
var _dangles: Array = []
var _motes: Node3D
## [BoneAttachment3D, 容器]：等着把缩放配回去的挂点
var _fixes: Array = []


static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]


static func _anim_library() -> AnimationLibrary:
	if _lib == null:
		var n: Node = _scene(ANIM_LIB).instantiate()
		var ap: AnimationPlayer = n.find_child("AnimationPlayer", true, false)
		_lib = ap.get_animation_library("")
		n.free()
	return _lib


func setup(k: String, robe := Color(0, 0, 0, 0)) -> Node3D:
	kind = k
	_t = randf() * 10.0
	_look = LOOKS.get(k, LOOKS.villager).duplicate()
	if robe.a > 0:
		_look.robe = robe
		if k == "villager" and robe.r > robe.b + 0.15:
			_look.body = "female_short"
			_look.hat = ""
	if hero:
		_hero_look()
	_rig = RIGS[BODY_RIG.get(_look.body, "q")]
	_model = _scene(BODIES[_look.body]).instantiate()
	_model.scale = Vector3.ONE * float(_rig.scale)
	add_child(_model)
	_skel = _model.find_child("Skeleton3D", true, false)
	# 女仆 / 月那两套模型里夹着一本读书动作用的书，平时藏起来
	var extra: Node3D = _model.find_child("ReadingBook", true, false)
	if extra != null:
		extra.visible = false
	_dress()
	_ap = _model.find_child("AnimationPlayer", true, false)
	if _ap == null:
		_ap = AnimationPlayer.new()
		_model.add_child(_ap)
		_ap.root_node = NodePath("..")
		_ap.add_animation_library("", _anim_library())
	_hero_gaits = hero and BODY_RIG.get(_look.body, "q") == "m"
	_ap.add_animation_library("daily", DAILY_MIXAMO if BODY_RIG.get(_look.body, "q") == "m" else DAILY_QUATERNIUS)
	_ap.deterministic = true
	if _hero_gaits:
		_ap.add_animation_library("locomotion", HERO_LOCOMOTION)
		_rig = _rig.duplicate()
		_rig.walk = "locomotion/Walk"
		_rig.jog = "locomotion/Jog_Fwd"
		_rig.sprint = "locomotion/Sprint"
	_look.idle = _pick(str(_look.get("idle", "")), "idle")
	if _look.idle in ["Idle", "Camp_Idle"]:
		_look.idle = "daily/Idle"
	_look.walk = _pick(str(_look.get("walk", "")), "walk")
	# Imported clips (notably Camp_Walk / Camp_Idle) may be one-shot.
	# These states must keep playing while movement or idle persists.
	for clip_name in [_look.idle, _look.walk, _rig.jog, _rig.sprint]:
		if _ap.has_animation(clip_name):
			_ap.get_animation(clip_name).loop_mode = Animation.LOOP_LINEAR
	_accessories()
	if hero:
		_fairy_wear()
		var bag := Gear.attach(_bone("hips"), "field_gear", "BeltSatchel", Vector3(0.145, 0.013, 0.101))
		bag.scale = Vector3.ONE * 0.72
		bag.rotation_degrees.y = 38
	if xray:
		_enable_xray()
	if kind == "jiangshi":
		_arms_forward = ArmsForward.new()
		_skel.add_child(_arms_forward)
	if _battle_active: set_battle_active(true)
	_play(_look.get("idle", "Idle"), 0.0)
	_ap.seek(randf() * _ap.current_animation_length, true)
	return self


## 主角：换成女身，身份色往月白里提一提。Quaternius 女身走端正步，Mixamo 女身用专有的三段步态。
func _hero_look() -> void:
	_look.fairy = true
	_look.body = force_body if force_body != "" else HERO_BODY
	_look.walk = "Walk_Formal"
	if _look.get("idle", "Idle") == "Idle_Torch":
		_look.idle = "Idle"
	if BODY_RIG.get(_look.body, "q") == "m":
		# 自带发型、尖帽和衣饰，冠帽、发髻、束腰都不用再堆
		_look.hat = ""
		return
	_look.hair = FAIRY_HAIR
	_look.skin = Color("#f2dbc6")
	_look.robe = (_look.robe as Color).lerp(FAIRY_ROBE, 0.32)
	_look.pants = (_look.pants as Color).lerp(FAIRY_ROBE, 0.05)
	# 男式的方冠罩在女身的头上会变成一块盖住额头的黑板，换成一支玉冠；斗笠留着，江湖气正好
	if _look.get("hat", "") != "watchman":
		_look.hat = "jade"


## 仙气装束：披帛（肩上两条长飘带）、腰绦、长发高髻、步摇、绕身的灵光。
## 飘带挂在骨头上，跟着人一起动；灵光挂在模型根上，不跟着动作抖。
func _fairy_wear() -> void:
	# 挂在脊柱 / 骨盆上，不挂锁骨：锁骨的骨头是横着的，飘带的"往下"会变成往外飞
	var sash := _silk(FAIRY_SASH)
	var chest := _bone("chest")
	var hips := _bone("hips")
	var s := float(_rig.scale)
	# 链长按身高配：从胸口垂到小腿，往后拖一点，别直愣愣地贴着身子
	for sx in [-1, 1]:
		_ribbons.append(Ribbon.make(chest, Vector3(sx * 0.185, 0.02, -0.06) / s, 0.145 / s, 0.085 / s, sash, 1.35, randf() * TAU, 0.055))
		_ribbons.append(Ribbon.make(hips, Vector3(sx * 0.075, -0.03, -0.05) / s, 0.105 / s, 0.05 / s, sash, 1.85, randf() * TAU, 0.07))
	if not _rig.get("own_hair", false):
		_hair()
	if not _rig.get("own_dress", false):
		_belt()
	_motes = Motes.make(_model, FAIRY_GLOW, 0.44 / s, 1.5 / s)
	K.light(self, FAIRY_GLOW, 0.16, 1.65, Vector3(0, 1.15, 0))


## 束腰：一圈青灰的带子，压在衣摆接缝上（那块模型的裙边是锯齿的，不遮一下像撕破了）。
func _belt() -> void:
	var pelvis := _bone("hips")
	var band := _silk(Color("#3f5a63"))
	K.cyl(pelvis, 0.168, 0.186, 0.075, band, Vector3(0, 0.02, 0), Vector3.ZERO, 20)
	K.cyl(pelvis, 0.176, 0.176, 0.018, K.mat(K.GOLD, 0.39), Vector3(0, 0.02, 0), Vector3.ZERO, 20)


## 高挽的发髻 + 垂到背心的长发。模型自带的双丫髻留着，这两件压在后面。
func _hair() -> void:
	var head := _bone("head")
	var top := Vector3(0, _head_top(), 0.015)
	var hc: Color = _look.get("hair", FAIRY_HAIR)
	var hair := K.mat(hc, 0.5)
	var gold := K.mat(K.GOLD, 0.39)
	# 高髻
	K.sphere(head, 0.078, hair, top + Vector3(0, 0.01, -0.075), Vector3(1.0, 0.86, 1.0))
	# 垂到背心的长发：贴着后背往下，别从侧面穿到胸前去
	var fall := K.capsule(head, 0.07, 0.38, hair, top + Vector3(0, -0.30, -0.155), Vector3(6, 0, 0))
	fall.scale = Vector3(1.1, 1.0, 0.5)
	# 步摇：金簪横插，坠一颗会晃的珠子
	K.cyl(head, 0.0055, 0.0055, 0.13, gold, top + Vector3(0.02, 0.03, -0.055), Vector3(0, 0, 74))
	var dangle := K.node(head, top + Vector3(0.088, 0.062, -0.055))
	K.sphere(dangle, 0.017, K.mat(FAIRY_GLOW, 0.25, 2.2), Vector3(0, -0.062, 0))
	_dangles.append(dangle)
	# 眉心一点朱砂
	K.sphere(head, 0.0075, K.mat(K.CINNABAR, 0.4, 0.6), top + Vector3(0, -0.062, 0.10))


## 丝绸细纹接住侧光；衣物贴近灯笼时才显出高光。
static func _silk(c: Color) -> StandardMaterial3D:
	var key := "silk|" + c.to_html()
	if K._mats.has(key):
		return K._mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.57
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.anisotropy_enabled = true
	m.anisotropy = 0.38
	m.normal_enabled = true
	m.normal_texture = WEAVE_NORMAL
	m.normal_scale = 0.16
	m.albedo_texture = WEAVE
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	K._mats[key] = m
	return m


## 衣服、鞋按身份上色；僵尸的皮肤发青。主角用丝绸料，头发按仙气配色。
func _dress() -> void:
	var fairy: bool = _look.get("fairy", false)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		if _look.body in ["male_long", "male_short", "female_long", "female_short"]:
			if m.name == "Skirt":
				m.visible = false
				continue
			if m.name == "Clothes":
				var cut := "street_cut_" if not hero and kind != "jiangshi" else "coat_"
				m.mesh = Gear.mesh(cut + str(_look.body), "TailoredCoat")
		for s in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(s)
			var mname := mat.resource_name if mat != null else ""
			if not hero and kind != "jiangshi" and not _rig.own_dress:
				var finish := preload("res://scripts/world/streetfolk_finish.gd").material(mat, m.name, kind, _look)
				if finish != null:
					m.set_surface_override_material(s, finish)
					continue
			match mname:
				"Robe":
					m.set_surface_override_material(s, _silk(_look.robe) if fairy else _cloth(_look.robe))
				"Pants":
					m.set_surface_override_material(s, _silk(_look.pants) if fairy else _cloth(_look.pants))
				"Binding":
					m.set_surface_override_material(s, _cloth((_look.robe as Color).darkened(0.08)))
				"Shoes":
					m.set_surface_override_material(s, _cloth(Color("#493b31")))
				_:
					if _rig.own_dress and mat is StandardMaterial3D:
						var finish := _finish_imported(mat, mname, m.mesh.get_aabb().size.length(), _look.body == "moon")
						if finish != mat:
							m.set_surface_override_material(s, finish)
					elif mname.begins_with("MI_Hair") and mat is StandardMaterial3D:
						var hair := mat.duplicate() as StandardMaterial3D
						hair.albedo_color = _look.get("hair", Color("#695947") if kind == "jiangshi" else Color("#514033"))
						hair.roughness = 0.72
						hair.normal_scale = 0.58
						m.set_surface_override_material(s, hair)
					elif _look.has("skin") and m.name == "Body" and mat is StandardMaterial3D:
						var skin: StandardMaterial3D = mat.duplicate()
						if kind == "jiangshi":
							skin.albedo_texture = preload("res://assets/models/folk/weathered_skin.jpg")
							skin.albedo_color = Color.WHITE
						else:
							skin.albedo_color = _look.skin
						m.set_surface_override_material(s, skin)


## 保留原画的衣饰镂空和发片轮廓；月装沿原角色的 UV 调整肤色、发束和褶裥。
static func _finish_imported(base: StandardMaterial3D, label: String, extent: float, moon: bool) -> StandardMaterial3D:
	var fiber := "_CLOTH" in label or label.begins_with("MC ") and "filigree" not in label
	if not fiber and "_SKIN" not in label and "_HAIR" not in label:
		return base
	var key := Vector3i(base.get_instance_id(), roundi(extent), int(moon))
	if not _surface_finishes.has(key):
		var mat := base.duplicate() as StandardMaterial3D
		if "Tops" in label and "_CLOTH" in label:
			var prefix := Gear.DIR + ("moon_gathered_dress" if moon else "base_tailoring")
			mat.albedo_texture = load(prefix + ".png")
			mat.normal_enabled = true
			mat.normal_texture = load(Gear.DIR + ("moon_gathered_dress_normal.png" if moon else "moon_tailoring_normal.png"))
			mat.normal_scale = 0.76 if moon else 0.46
			mat.roughness_texture = load(prefix + "_rough.png")
			mat.roughness = 1.0
			mat.albedo_color = mat.albedo_color * Color("#eee9e3")
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		elif "Shoes" in label:
			# The imported shoes share their texture with the stockings.
			# Keep the painted leather and bare mesh UVs across this small surface.
			mat.roughness = 0.70
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		elif label == "MC midnight purple silk":
			mat.albedo_texture = preload("res://assets/models/folk/moon_hat_brocade.png")
			mat.albedo_color = Color.WHITE
			mat.roughness = 0.76
			mat.normal_enabled = true
			mat.normal_texture = WEAVE_NORMAL
			mat.normal_scale = 0.18
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		elif fiber:
			mat.detail_enabled = true
			mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
			mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			mat.detail_albedo = WEAVE
			mat.detail_normal = WEAVE_NORMAL
			mat.uv2_triplanar = true
			mat.uv2_scale = Vector3.ONE * (5.0 / maxf(extent, 0.4))
			mat.roughness = 0.64 if "silk" in label or "ribbon" in label else 0.86
			mat.albedo_color = mat.albedo_color * Color("#eaded1")
		elif moon and "_HAIR" in label:
			var atlas := Gear.DIR + ("moon_locks_1" if "HairBack" in label else "moon_locks_2")
			mat.albedo_texture = load(atlas + ".png")
			mat.normal_enabled = true
			mat.normal_texture = load(atlas + "_normal.png")
			mat.normal_scale = 0.66
			mat.roughness = 0.62
			mat.metallic_specular = 0.36
			mat.anisotropy_enabled = true
			mat.anisotropy = 0.37
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		elif moon and "Face_00_SKIN" in label:
			mat.albedo_texture = load(Gear.DIR + "moon_visage.png")
			mat.albedo_color = Color("#f9e7df")
			mat.roughness_texture = load(Gear.DIR + "moon_visage_rough.png")
			mat.roughness = 1.0
			mat.metallic_specular = 0.31
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		elif "_HAIR" in label:
			mat.roughness = 0.70
			mat.anisotropy_enabled = true
			mat.anisotropy = 0.28
		else:
			mat.roughness = 0.79
			mat.metallic_specular = 0.25
			mat.albedo_color = mat.albedo_color * Color("#fae9df")
		_surface_finishes[key] = mat
	return _surface_finishes[key]


static func _cloth(c: Color) -> StandardMaterial3D:
	var key := "cloth|" + c.to_html()
	if K._mats.has(key):
		return K._mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.92
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = WEAVE
	m.normal_enabled = true
	m.normal_texture = WEAVE_NORMAL
	m.normal_scale = 0.30
	m.uv1_scale = Vector3(1.4, 1.4, 1)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.metallic_specular = 0.27
	K._mats[key] = m
	return m


func _bone_node(bone: String) -> BoneAttachment3D:
	var b := BoneAttachment3D.new()
	b.bone_name = bone
	_skel.add_child(b)
	return b


## 按骨骼取挂件用的容器：head / chest / hips / hand_l / hand_r
## 骨架可能带着缩放导进来（413games 那套是 MMD 单位，骨头上约 1/100），挂在骨头上的东西会被一起缩小。
## 所以在骨头下面垫一层容器，每帧按骨头的实际缩放配个反的，挂件就一律按米来写。
func _bone(key: String) -> Node3D:
	var b := BoneAttachment3D.new()
	b.bone_name = str(_rig.get(key, "Head"))
	_skel.add_child(b)
	var w := Node3D.new()
	b.add_child(w)
	_fixes.append([b, w])
	return w


## 把挂点容器的缩放配成骨头缩放的反数，抵消骨架自带的缩放。
func _fix_bone_scale() -> void:
	for pair in _fixes:
		var b: BoneAttachment3D = pair[0]
		var w: Node3D = pair[1]
		var s: Vector3 = b.global_transform.basis.get_scale()
		w.scale = Vector3(
			1.0 / s.x if absf(s.x) > 0.0001 else 1.0,
			1.0 / s.y if absf(s.y) > 0.0001 else 1.0,
			1.0 / s.z if absf(s.z) > 0.0001 else 1.0)


## 头顶离头骨原点有多高。有 HeadTop_End 的骨骼（Mixamo）直接量，量不到就按体型给的数。
## 注意量出来的是骨架自己的单位，要先乘骨架的缩放才是米。
func _head_top() -> float:
	var tb := str(_rig.get("top_bone", ""))
	if tb != "":
		var i := _skel.find_bone(tb)
		var h := _skel.find_bone(str(_rig.head))
		if i >= 0 and h >= 0:
			var s := _skeleton_scale()
			return (_skel.get_bone_global_pose(i).origin - _skel.get_bone_global_pose(h).origin).y * s
	return float(_rig.get("head_top", 0.235))


## 骨架自身带着的缩放（Mixamo 那套约 1/100）
func _skeleton_scale() -> float:
	var n: Node = _skel
	var s := 1.0
	while n != null and n != self:
		if n is Node3D:
			s *= (n as Node3D).scale.y
		n = n.get_parent()
	return s


## 动作名按骨骼选：这一套没有（比如 UAL 的 Interact）就退回本套的对应动作。
func _pick(name: String, key: String) -> String:
	if name != "" and _ap != null and _ap.has_animation(name):
		return name
	return str(_rig.get(key, "Idle"))


## 冠帽、黄符、灯笼：挂在头骨 / 手骨上。头骨原点在后脑勺下沿，头顶约在 +0.24。
func carry_lantern() -> void:
	if lantern_light != null: return
	var hand := _bone("hand_r")
	var lan := Gear.attach(hand, "field_gear", "HandLantern", Vector3(0, 0.02, 0.05))
	lantern_light = K.light(lan, Color("#ffbd82"), 0.63, 3.2, Vector3(0, -0.07, 0))


func _accessories() -> void:
	var head := _bone("head")
	var top := Vector3(0, _head_top(), 0.015)
	# 女身的头比男身小一圈：冠帽往下压、往里收，别悬在头发上面
	var hs := 0.88 if _look.get("fairy", false) else 1.0
	if hs < 1.0:
		top += Vector3(0, -0.05, 0)
	match _look.get("hat", ""):
		"scholar":
			Gear.attach(head, "headwear", "ScholarsCap", top + Vector3(0, -0.025, -0.014)).scale = Vector3.ONE * hs
		"escort":
			K.cyl(head, 0.112, 0.112, 0.05, K.CINNABAR, top + Vector3(0, -0.06, 0))
			K.sphere(head, 0.055, K.ROOF_EDGE, top + Vector3(0, 0.02, -0.03))
		"watchman":
			Gear.attach(head, "headwear", "PlaitedRainHat", top + Vector3(0, -0.017, 0))
			carry_lantern()
		"jiangshi":
			Gear.attach(head, "headwear", "OfficialCap", top + Vector3(0, -0.012, -0.010))
			var tal := Gear.sewn_panel(head, "ward_paper", Vector2(0.080, 0.166), Vector3(0.008, 0.142, 0.128))
			tal.rotation_degrees = Vector3(-10, 0, -4)
			var chest := _bone("chest")
			Gear.sewn_panel(chest, "rank_badge", Vector2(0.191, 0.183), Vector3(0, 0.058, 0.176))
		"villager":
			K.sphere(head, 0.05, K.ROOF_EDGE, top + Vector3(0, 0.0, -0.035))
		"jade":
			# 玉冠：一支横穿的玉管压在髻上，金簪从中间过去
			var jade := K.mat(Color("#8ec6ae"), 0.3, 0.18)
			K.cyl(head, 0.042, 0.042, 0.15, jade, top + Vector3(0, 0.02, -0.075), Vector3(0, 0, 90), 12)
			K.box(head, Vector3(0.05, 0.045, 0.05) * hs, jade, top + Vector3(0, 0.055, -0.075))
			K.cyl(head, 0.008, 0.008, 0.2, K.mat(K.GOLD, 0.39), top + Vector3(0, 0.03, -0.075), Vector3(0, 0, 90), 8)


## 材质的模板缓冲 X 光模式：挡住的部分画成淡金色剪影。材质复制一份，别的人不受影响。
func _enable_xray() -> void:
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		if mi.material_override is BaseMaterial3D:
			mi.material_override = _xray_mat(mi.material_override)
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat is BaseMaterial3D:
				mi.set_surface_override_material(s, _xray_mat(mat))


func _xray_mat(mat: BaseMaterial3D) -> BaseMaterial3D:
	var m: BaseMaterial3D = mat.duplicate()
	m.stencil_mode = BaseMaterial3D.STENCIL_MODE_XRAY
	m.stencil_color = Color(1.0, 0.86, 0.55, 0.5)
	_xray_materials.append(m)
	return m


func _set_work_occlusion(active: bool) -> void:
	if _work_occlusion == active: return
	_work_occlusion = active
	for mat in _xray_materials:
		mat.stencil_mode = BaseMaterial3D.STENCIL_MODE_DISABLED if active else BaseMaterial3D.STENCIL_MODE_XRAY


func _play(anim: String, blend := 0.2) -> void:
	if anim == _cur or _ap == null:
		return
	if not _ap.has_animation(anim):
		anim = str(_rig.get("idle", "Idle"))
	_cur = anim
	_ap.play(anim, blend)


## The two participants enter opposite halves of the speaking/listening cycle.
func set_conversation(active: bool) -> void:
	_in_conversation = active


func _prepare_night() -> void:
	if _night != null: return
	var library := NIGHT_MIXAMO if _rig.own_dress else NIGHT_QUATERNIUS
	_ap.add_animation_library("night", library)
	_night = NightMotion.new()
	# Runs after the jiangshi posture, so a recoil can interrupt its raised arms.
	_skel.add_child(_night)
	_night.configure(library, self)


func set_battle_active(enabled: bool) -> void:
	if _battle_active == enabled:
		if enabled and (_ap == null or _blade != null): return
		if not enabled and combat_action().is_empty(): return
	_battle_active = enabled
	combat_paused = false
	if _ap == null: return
	if enabled and not _fallen:
		_prepare_night()
		if _blade == null: _attach_blade()
	if _blade != null: _blade.visible = enabled and not _fallen
	if _night != null: _night.set_battle(enabled and not _fallen)


func _attach_blade() -> void:
	var hand := _skel.find_bone(_rig.hand_r)
	var middle := _skel.find_bone("mixamorig_RightHandMiddle1" if _rig.own_dress else "middle_01_r")
	var index := _skel.find_bone("mixamorig_RightHandIndex1" if _rig.own_dress else "index_01_r")
	var little := _skel.find_bone("mixamorig_RightHandPinky1" if _rig.own_dress else "pinky_01_r")
	var inverse := _skel.get_bone_global_rest(hand).affine_inverse()
	var fingers := inverse * _skel.get_bone_global_rest(middle).origin
	var across := inverse.basis * (_skel.get_bone_global_rest(index).origin - _skel.get_bone_global_rest(little).origin)
	var y := across.normalized()
	var x := fingers.slide(y).normalized()
	_blade = MeshInstance3D.new()
	_blade.name = "BattleBlade"
	_blade.mesh = NIGHT_BLADE
	_blade.transform = Transform3D(Basis(x, y, x.cross(y)), fingers * _skeleton_scale() * 0.78)
	_bone("hand_r").add_child(_blade)
	var tip := Marker3D.new()
	tip.name = "Tip"
	tip.position = Vector3(0.068, 0.72, 0)
	_blade.add_child(tip)
	_fix_bone_scale()


## Gameplay accepts the input before calling this. Repeated accepted inputs restart from the visible pose.
func play_combat(action: String) -> void:
	if _ap == null or _fallen or lying or combat_paused: return
	if action not in ["slash", "guard", "block", "hit", "stagger", "lunge", "bash"]: return
	if action in ["slash", "guard", "block"] and not _battle_active: return
	_prepare_night()
	_night.start(action)


func combat_action() -> String:
	return _night.action if _night != null else ""


func swing_contact_delay() -> float:
	return COMBAT_HIT_BEAT + (_night.pending_slash_delay() if _night != null else 0.0)


func aim_combat_at(point: Vector3, action := "slash") -> void:
	if _night != null: _night.aim_at(point, action)


## Keep travelling on the controller's velocity, but allow a bounded pivot for a side or rear hit.
func face_running(heading: Vector3, delta: float) -> void:
	var travel_yaw := atan2(heading.x, heading.z)
	if _night == null or not _night.aiming():
		face_travel(heading, delta)
		if _night != null and not is_zero_approx(_night.gait_turn):
			_night.gait_turn = rotate_toward(_night.gait_turn, angle_difference(rotation.y, travel_yaw), deg_to_rad(680) * delta)
			if absf(_night.gait_turn) < 0.001: _night.gait_turn = 0.0
		return
	var bias := clampf(_night.bearing(travel_yaw), -deg_to_rad(66), deg_to_rad(66))
	var release := Vector2(0.16, 0.34) if _night.action == "block" else Vector2(0.21, 0.46)
	bias *= 1.0 - smoothstep(release.x, release.y, _night.elapsed)
	rotation.y = rotate_toward(rotation.y, travel_yaw + bias, deg_to_rad(660) * delta)
	_night.gait_turn = clampf(angle_difference(rotation.y, travel_yaw), -deg_to_rad(66), deg_to_rad(66))


## Phase of the visible work stroke, for tools operated by the hands.
func work_phase() -> float:
	if _cur == "daily/TakeGrip" and working and not moving: return 0.0
	if _ap == null or not working or moving or _cur != "daily/" + work_anim or _ap.current_animation_length <= 0.0:
		return -1.0
	return _ap.current_animation_position / _ap.current_animation_length


func _work_pose() -> void:
	var action := "daily/" + work_anim
	if work_anim in ["Fixing_Kneeling", "Water_Draw"] and _cur != action:
		var enter := "daily/KneelDown" if work_anim == "Fixing_Kneeling" else "daily/TakeGrip"
		if _cur != enter:
			_play(enter, 0.34)
			return
		if _ap.is_playing(): return
	if not _ap.has_animation(action):
		action = work_anim if _ap.has_animation(work_anim) else "daily/Interact"
	var blend := 0.52 if work_anim in ["Crouch_Idle", "Sitting_Idle"] else 0.32
	_play(action, blend)


func _show_reading_book(active: bool) -> void:
	if _reading_book == null:
		if not active: return
		_reading_book = MeshInstance3D.new()
		_reading_book.mesh = OPEN_BOOK
		_reading_book.rotation.x = -0.42
		_reading_book.scale = Vector3.ONE * 0.70
		add_child(_reading_book)
		_book_hand = _skel.find_bone("mixamorig_LeftHandMiddle1" if _rig.own_dress else "middle_01_l")
	_reading_book.visible = active
	if active:
		var hand := to_local(_skel.to_global(_skel.get_bone_global_pose(_book_hand).origin))
		_reading_book.position = hand + Vector3(-0.105, 0.014, 0.018)


func _process(delta: float) -> void:
	if _ap == null or _fallen:
		return
	if _night != null and not combat_paused:
		_night.advance(delta)
		if not moving: _night.gait_turn = move_toward(_night.gait_turn, 0.0, 6.0 * delta)
	var hands_busy := not _battle_active and working and work_aligned and not moving and not lying and not hopping
	if xray: _set_work_occlusion(hands_busy)
	_show_reading_book(hands_busy and work_anim == "Sitting_Idle")
	_t += delta * speed_scale
	_ap.speed_scale = speed_scale
	_measure(delta)
	if lying:
		_model.rotation_degrees.x = lerpf(_model.rotation_degrees.x, -90.0, delta * 6.0)
		_model.position.y = lerpf(_model.position.y, 0.62, delta * 6.0)
		_play(str(_rig.get("idle", "Idle")))
		return
	_model.rotation_degrees.x = lerpf(_model.rotation_degrees.x, 0.0, delta * 8.0)
	if hopping:
		var ph := fmod(_t * 2.2, 1.0)
		_hop_weight = move_toward(_hop_weight, 1.0 if combat_action() == "" else 0.0, 8.0 * delta)
		_model.position.y = sin(ph * PI) * 0.32 * _hop_weight
		_play(_look.idle)
		return
	_model.position.y = lerpf(_model.position.y, 0.0, delta * 10.0)
	if moving:
		var gait := _gait(move_speed if move_speed >= 0.0 else _measured)
		if _hero_gaits and _cur != gait[0]:
			# All three loops open on the left lead. Keep the stance leg through a change of gait.
			var phase := _ap.current_animation_position / _ap.current_animation_length if _cur.begins_with("locomotion/") else 0.0
			_play(gait[0], 0.13)
			_ap.seek(phase * _ap.current_animation_length)
		else:
			_play(gait[0])
		_ap.speed_scale = gait[1]
		_footstep()
	elif hands_busy:
		_work_pose()
	elif _in_conversation and not _battle_active:
		if _cur != "daily/Talk":
			_play("daily/Talk", 0.32)
			if hero: _ap.seek(_ap.current_animation_length * 0.5)
	elif _cur == "daily/Fixing_Kneeling" or (_cur == "daily/StandUp" and _ap.is_playing()):
		_play("daily/StandUp", 0.28)
	else:
		_play(_look.idle, 0.34 if _cur.begins_with("daily/") else 0.20)
		if _hero_gaits: _step_phase = -1
	_tick_fairy(delta, moving)


## 飘带、灵光、步摇坠子的每帧摆动。站着摆得小，走起来摆得开。
func _tick_fairy(delta: float, walking: bool) -> void:
	_fix_bone_scale()
	if _ribbons.is_empty() and _dangles.is_empty() and _motes == null:
		return
	var speed := move_speed if move_speed >= 0.0 else _measured
	var wind := lerpf(0.42, 1.0, clampf(speed / JOG_SPEED, 0.0, 1.0)) if walking else 0.42
	_silk_wind = lerpf(_silk_wind, wind, 1.0 - exp(-8.0 * delta))
	for r in _ribbons:
		r.tick(_t, _silk_wind)
	for d in _dangles:
		d.rotation.z = sin(_t * 2.1) * 0.22 * _silk_wind
		d.rotation.x = sin(_t * 1.5 + 0.8) * 0.14 * _silk_wind
	if _motes != null:
		_motes.tick(_t, delta)


func _footstep() -> void:
	if step_sound == "" or _ap.current_animation_length <= 0.0:
		return
	var cycle := _ap.current_animation_position / _ap.current_animation_length
	# The heel settles just after each half-cycle. An initial negative phase keeps
	# starting the clock from making a footstep before a shoe touches down.
	var phase := floori((cycle - 0.04) * 2.0) if _hero_gaits else floori(cycle * 2.0)
	if _hero_gaits and phase < 0: return
	if phase != _step_phase:
		_step_phase = phase
		Sfx.play(step_sound, -9.0, 0.08)


func _measure(delta: float) -> void:
	var pos := global_position
	if _last_pos != Vector3.INF and delta > 0.0:
		var v := minf(Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length() / delta, 20.0)
		_measured = lerpf(_measured, v, 1.0 - exp(-delta * 8.0))
	_last_pos = pos


## [动作, 播放速度]
func _gait(v: float) -> Array:
	if _hero_gaits:
		# The custom clips' contact travel was fitted on the scaled 413 Games shoes.
		if v >= (4.1 if _cur == _rig.sprint else 4.45):
			return [_rig.sprint, v / SPRINT_SPEED]
		if v >= (1.65 if _cur == _rig.jog else 1.95):
			return [_rig.jog, v / JOG_SPEED]
		return [_rig.walk, maxf(0.18, v / 1.25)]
	if v < 1.9:
		return [_look.walk, clampf(v / WALK_SPEED, 0.6, 1.9)]
	if v < 4.2:
		return [str(_rig.jog), clampf(v / JOG_SPEED, 0.6, 1.3)]
	return [str(_rig.sprint), clampf(v / SPRINT_SPEED, 0.7, 2.4)]


## 倒地。
func fall() -> void:
	if _fallen or _ap == null: return
	hopping = false
	moving = false
	set_battle_active(false)
	_prepare_night()
	_night.set_battle(false)
	if _arms_forward != null: _arms_forward.active = false
	_fallen = true
	if xray: _set_work_occlusion(false)
	_show_reading_book(false)
	_model.position.y = 0.0
	_ap.speed_scale = 1.0
	_cur = "night/Fall"
	_ap.play(_cur, 0.1)


func face(dir: Vector3, weight := 1.0) -> void:
	if dir.length() < 0.001:
		return
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), weight)


## Travelling heroes have a finite turn rate, including when the next waypoint is behind them.
func face_travel(dir: Vector3, delta: float) -> void:
	if Vector2(dir.x, dir.z).length_squared() < 0.000001:
		return
	var target := atan2(dir.x, dir.z)
	var eased := lerp_angle(rotation.y, target, 1.0 - exp(-14.0 * delta))
	rotation.y = rotate_toward(rotation.y, eased, deg_to_rad(660.0) * delta)


## 披帛沿长度渐窄。七段骨骼共同带动一片连续的丝面，折边和下摆随着身体摆动。
class Ribbon extends Node3D:
	const SEGS := 7
	var _bones := Skeleton3D.new()
	var _freq := 1.5
	var _phase := 0.0
	var _lean := 0.035

	static func make(parent: Node3D, pos: Vector3, seg_len: float, width: float, mat: Material,
			freq: float, phase: float, lean: float) -> Ribbon:
		var r := Ribbon.new()
		r.position = pos
		r._freq = freq
		r._phase = phase
		r._lean = lean
		parent.add_child(r)
		r.add_child(r._bones)
		for i in SEGS:
			r._bones.add_bone("Silk_%d" % i)
			if i > 0:
				r._bones.set_bone_parent(i, i - 1)
				r._bones.set_bone_rest(i, Transform3D(Basis.IDENTITY, Vector3.DOWN * seg_len))
		r._bones.reset_bone_poses()
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var cross_section := [-0.5, -0.43, 0.00, 0.43, 0.5]
		for row in range(SEGS * 2 + 1):
			var t := float(row) / (SEGS * 2)
			var prev := mini(row / 2, SEGS - 1)
			var next := mini(prev + 1, SEGS - 1)
			var w := 0.5 if row % 2 else 0.0
			for col in cross_section.size():
				var x: float = cross_section[col]
				var edge := absf(x) > 0.45
				surface.set_normal(Vector3(-x * 0.17, 0, 1).normalized())
				surface.set_uv(Vector2(x + 0.5, t))
				surface.set_color(Color("#94a9af") if edge or row == SEGS * 2 - 1 else Color.WHITE)
				surface.set_bones(PackedInt32Array([prev, next, 0, 0]))
				surface.set_weights(PackedFloat32Array([1.0 - w, w, 0, 0]))
				surface.add_vertex(Vector3(x * width * (1.0 - t * 0.52), -t * SEGS * seg_len,
					(0.16 - x * x) * width * 0.42))
				if row > 0 and col > 0:
					var v := row * cross_section.size() + col
					for index in [v - 6, v - 1, v, v - 6, v, v - 5]:
						surface.add_index(index)
		surface.generate_tangents()
		var face := MeshInstance3D.new()
		face.mesh = surface.commit()
		face.material_override = mat
		face.skeleton = NodePath("..")
		face.skin = r._bones.create_skin_from_rest_transforms()
		r._bones.add_child(face)
		return r

	func tick(t: float, wind: float) -> void:
		for i in SEGS:
			var k := float(i) / (SEGS - 1)
			var ph := t * _freq - k * 0.45 + _phase
			var turn := Vector3(_lean + 0.05 * wind * sin(ph) * (0.25 + 0.75 * k), 0,
				0.035 * wind * sin(ph * 0.8 + 1.1) * (0.25 + 0.75 * k))
			_bones.set_bone_pose_rotation(i, Quaternion.from_euler(turn))


## 灵光：绕着人慢慢转的一圈小光点，各自上下浮、忽明忽暗。
class Motes extends Node3D:
	const COUNT := 8

	var _pts: Array[MeshInstance3D] = []
	var _spin := 0.3

	static func make(parent: Node3D, color: Color, radius: float, height: float) -> Motes:
		var m := Motes.new()
		parent.add_child(m)
		var glow := K.mat(color, 0.42, 0.65, 0.36)
		for i in COUNT:
			var a := TAU * float(i) / float(COUNT) + randf() * 0.4
			var pivot := Node3D.new()
			var r := radius * (0.45 + randf() * 0.55)
			pivot.position = Vector3(cos(a) * r, 0.12 + randf() * height, sin(a) * r)
			pivot.set_meta("a", a)
			m.add_child(pivot)
			var mi := K.sphere(pivot, 0.005 + randf() * 0.006, glow, Vector3.ZERO)
			m._pts.append(mi)
		m._spin = 0.22 + randf() * 0.16
		return m

	func tick(t: float, delta: float) -> void:
		rotation.y += delta * _spin
		for mi in _pts:
			var a: float = mi.get_parent().get_meta("a", 0.0)
			mi.position.y = sin(t * 0.9 + a * 2.0) * 0.16
			var s := 0.7 + 0.4 * sin(t * 2.1 + a * 3.0)
			mi.scale = Vector3(s, s, s)


## Upper-body overlay; the animation player retains sole control of the hips, feet and locomotion clock.
class NightMotion extends SkeletonModifier3D:
	const BLOCK_BEFORE_INPUT := 0.045
	const BLOCK_BEFORE_HIT := 0.12
	const HIT_BEFORE_INPUT := 0.11
	var action := ""
	var elapsed := 0.0
	var _battle := false
	var _ready_time := 0.0
	var _ready_weight := 0.0
	var _library: AnimationLibrary
	var _ready_clip: Animation
	var _clip: Animation
	var _bones := PackedInt32Array()
	var _visible_pose: Array[Quaternion] = []
	var _previous: Array[Quaternion] = []
	var _queued := ""
	var _pending_hit := false
	var _show_hit := false
	var _target := Vector3.INF
	var _queued_target := Vector3.INF
	var _turn_sign := 1.0
	var _figure: Node3D
	var gait_turn := 0.0
	var _thighs := PackedInt32Array()

	func configure(library: AnimationLibrary, figure: Node3D) -> void:
		_library = library
		_figure = figure
		_ready_clip = library.get_animation("ready")
		for track in _ready_clip.get_track_count():
			var bone := get_skeleton().find_bone(_ready_clip.track_get_path(track).get_concatenated_subnames())
			_bones.append(bone)
		var rig := get_skeleton()
		for bone in (["thigh_l", "thigh_r"] if rig.find_bone("thigh_l") >= 0 else ["mixamorig_LeftUpLeg", "mixamorig_RightUpLeg"]):
			_thighs.append(rig.find_bone(bone))
		active = false

	func set_battle(enabled: bool) -> void:
		_battle = enabled
		_ready_weight = 0.0
		_ready_time = 0.0
		gait_turn = 0.0
		action = ""
		_queued = ""
		_pending_hit = false
		_show_hit = false
		_target = Vector3.INF
		_queued_target = Vector3.INF
		_visible_pose.clear()
		_previous.clear()
		active = enabled

	func start(key: String) -> void:
		if action == "block" and elapsed < BLOCK_BEFORE_HIT and key == "hit":
			_pending_hit = true
			return
		var confirming := action == "block" and (elapsed < BLOCK_BEFORE_INPUT or _pending_hit)
		if (confirming or (_show_hit and elapsed < HIT_BEFORE_INPUT)) and key in ["slash", "guard"]:
			_queued = key
			_queued_target = Vector3.INF
			return
		_queued = ""
		_pending_hit = false
		_show_hit = false
		_begin(key)

	func _begin(key: String) -> void:
		_previous = _visible_pose.duplicate()
		_target = Vector3.INF
		action = key
		_clip = _library.get_animation(key)
		elapsed = 0.0
		active = true

	func aim_at(point: Vector3, requested: String) -> void:
		if _queued == requested:
			_queued_target = point
			return
		if action != requested or requested not in ["slash", "block"]: return
		var toward := point - _figure.global_position
		var angle := angle_difference(_figure.rotation.y, atan2(toward.x, toward.z))
		if absf(angle) > deg_to_rad(42) and Vector2(toward.x, toward.z).length_squared() > 0.001:
			_target = point
			_turn_sign = signf(angle)

	func aiming() -> bool:
		return action in ["slash", "block"] and _target != Vector3.INF

	func pending_slash_delay() -> float:
		if _queued != "slash": return 0.0
		if _pending_hit: return maxf(0.0, BLOCK_BEFORE_HIT - elapsed) + HIT_BEFORE_INPUT
		return maxf(0.0, (HIT_BEFORE_INPUT if _show_hit else BLOCK_BEFORE_INPUT) - elapsed)

	func bearing(yaw: float) -> float:
		var toward := _target - _figure.global_position
		var angle := angle_difference(yaw, atan2(toward.x, toward.z))
		# Lock the chosen shoulder at the 180-degree seam as the two actors keep moving.
		if absf(angle) > deg_to_rad(145) and signf(angle) != _turn_sign:
			return _turn_sign * (TAU - absf(angle))
		return angle

	func advance(delta: float) -> void:
		if _battle:
			_ready_time = fmod(_ready_time + delta, _ready_clip.length)
			_ready_weight = move_toward(_ready_weight, 1.0, delta * 5.0)
		if action.is_empty(): return
		elapsed += delta
		if _pending_hit and elapsed >= BLOCK_BEFORE_HIT:
			var remainder := elapsed - BLOCK_BEFORE_HIT
			_pending_hit = false
			_show_hit = true
			_begin("hit")
			elapsed = remainder
		var confirm_time := HIT_BEFORE_INPUT if _show_hit else BLOCK_BEFORE_INPUT
		if not _queued.is_empty() and not _pending_hit and elapsed >= confirm_time:
			var remainder := elapsed - confirm_time
			var key := _queued
			_queued = ""
			_show_hit = false
			_begin(key)
			elapsed = remainder
			if _queued_target != Vector3.INF: aim_at(_queued_target, key)
			_queued_target = Vector3.INF
		elif elapsed >= _clip.length:
			action = ""
			_show_hit = false
			_previous.clear()
			active = _battle
			if not active: _visible_pose.clear()

	func _process_modification() -> void:
		var rig := get_skeleton()
		var blend_in := smoothstep(0.0, 0.065, elapsed)
		var weight := 0.0
		var twist := 0.0
		if not action.is_empty():
			var release := 0.16 if action in ["slash", "guard", "stagger"] else 0.10
			weight = 1.0 - smoothstep(_clip.length - release, _clip.length, elapsed)
		if aiming():
			twist = clampf(bearing(_figure.rotation.y), -deg_to_rad(109), deg_to_rad(109))
			if action == "block":
				twist *= smoothstep(0.0, 0.075, elapsed) * (1.0 - smoothstep(0.17, 0.34, elapsed))
			else:
				twist *= smoothstep(0.0, 0.105, elapsed) * (1.0 - smoothstep(0.23, 0.45, elapsed))
		_visible_pose.resize(_bones.size())
		for track in _bones.size():
			var bone := _bones[track]
			var base := rig.get_bone_pose_rotation(bone)
			if _battle:
				base = base.slerp(_ready_clip.rotation_track_interpolate(track, _ready_time), _ready_weight * 0.76)
			var pose := base
			if not action.is_empty():
				var from := _previous[track] if _previous.size() == _bones.size() else base
				var target := _clip.rotation_track_interpolate(track, elapsed)
				pose = base.slerp(from.slerp(target, blend_in), weight)
			# The first three tracks are the waist, middle spine and chest, in parent-first order.
			if track < 3 and not is_zero_approx(twist):
				var parent := rig.global_basis * rig.get_bone_global_pose(rig.get_bone_parent(bone)).basis
				var up := (parent.inverse() * Vector3.UP).normalized()
				pose = Quaternion(up, twist * [0.38, 0.34, 0.28][track]) * pose
			rig.set_bone_pose_rotation(bone, pose)
			_visible_pose[track] = pose
		# During the brief pivot, keep the stride pointed along the actual path.
		# The two hip sockets still follow the turn; neither shoe reverses in one frame.
		if not is_zero_approx(gait_turn):
			for thigh in _thighs:
				var parent := rig.global_basis * rig.get_bone_global_pose(rig.get_bone_parent(thigh)).basis
				var up := (parent.inverse() * Vector3.UP).normalized()
				rig.set_bone_pose_rotation(thigh, Quaternion(up, gait_turn) * rig.get_bone_pose_rotation(thigh))


## 僵尸：动画之后再把两臂掰成平举向前（骨骼的 +Y 是骨头朝向）。
class ArmsForward extends SkeletonModifier3D:
	const BONES := ["upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r"]
	const TARGET := Vector3(0.0, -0.08, 1.0)

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null:
			return
		var target := TARGET.normalized()
		for bone_name in BONES:
			var i := sk.find_bone(bone_name)
			if i < 0:
				continue
			var parent := sk.get_bone_parent(i)
			var pg := sk.get_bone_global_pose(parent)
			var cur := pg * sk.get_bone_pose(i)
			var dir := cur.basis.y.normalized()
			var q := Quaternion(dir, target)
			var new_basis := Basis(q) * cur.basis
			var local := pg.basis.inverse() * new_basis
			sk.set_bone_pose_rotation(i, local.get_rotation_quaternion())
