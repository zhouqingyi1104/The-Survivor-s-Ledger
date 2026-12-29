extends RefCounted
## Shared material variants for the Quaternius people seen in the streets.

const LOCKS := [
	preload("res://assets/models/folk/street_male_locks.png"),
	preload("res://assets/models/folk/street_female_locks.png"),
]
const COMPLEXION := [
	preload("res://assets/models/folk/street_male_complexion.png"),
	preload("res://assets/models/folk/street_female_complexion.png"),
]
const SKIN_ROUGH := [
	preload("res://assets/models/folk/street_male_roughness.png"),
	preload("res://assets/models/folk/street_female_roughness.png"),
]
const HANDLOOM := preload("res://assets/models/folk/street_handloom.png")
const THREAD_NORMAL := preload("res://assets/models/folk/street_handloom_normal.png")
const BRAID := preload("res://assets/models/folk/street_tablet_braid.png")
const LEATHER := preload("res://assets/models/folk/hide_grain_normal.png")

# Hair tint, rebound collar and subtle undertone are independent of robe dye.
const DYES := {
	"scholar": [Color("#4e4040"), Color("#aa9c83"), Color("#fff6ef")],
	"herbalist": [Color("#554038"), Color("#baa778"), Color("#fff5f2")],
	"watchman": [Color("#645143"), Color("#87908b"), Color("#f6e9db")],
	"escort": [Color("#4b4144"), Color("#93948a"), Color("#f4e5da")],
	"villager_f": [Color("#5c443d"), Color("#bbb0a0"), Color("#fae9dd")],
	"villager": [Color("#51453e"), Color("#9e927b"), Color("#faeada")],
}
static var _materials := {}


static func material(base: Material, part: StringName, role: String, look: Dictionary) -> StandardMaterial3D:
	if not base is StandardMaterial3D:
		return null
	var label := base.resource_name
	if part != &"Hair" and part != &"Eyebrows" and part != &"Eyes" and not label.begins_with("MI_Superhero") and label not in ["Robe", "Pants", "Binding", "Shoes"]:
		return null
	# 顾客的袍色各异，只有外袍材质需要跟着染色。肤色、眼睛、滚边等同款共用。
	var dye: Color = look.robe if label == "Robe" else (look.pants if label == "Pants" else Color.WHITE)
	var key := [base.get_instance_id(), part, role, look.body, dye]
	if _materials.has(key):
		return _materials[key]
	var mat := base.duplicate() as StandardMaterial3D
	var sex := int(str(look.body).begins_with("female"))
	var palette: Array = DYES.get(role, DYES.villager)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if part == &"Hair":
		mat.albedo_texture = LOCKS[sex]
		mat.albedo_color = palette[0]
		mat.normal_scale = 0.38
		mat.roughness = 0.64
		mat.metallic_specular = 0.29
	elif part == &"Eyebrows":
		mat.albedo_color = (palette[0] as Color).lightened(0.025)
		mat.roughness = 0.89
		mat.normal_scale = 0.32
		mat.metallic_specular = 0.15
	elif part == &"Eyes":
		mat.roughness = 0.36
		mat.metallic_specular = 0.32
	elif label.begins_with("MI_Superhero"):
		mat.albedo_color = palette[2]
		mat.detail_enabled = true
		mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		mat.detail_albedo = COMPLEXION[sex]
		mat.roughness_texture = SKIN_ROUGH[sex]
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.roughness = 0.99
		mat.normal_scale = 0.62
		mat.metallic_specular = 0.28
	elif label == "Shoes":
		mat.albedo_color = Color("#4e3930")
		mat.vertex_color_use_as_albedo = true
		mat.normal_enabled = true
		mat.normal_texture = LEATHER
		mat.normal_scale = 0.23
		mat.roughness = 0.69
	else:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = HANDLOOM
		mat.normal_enabled = true
		mat.normal_texture = THREAD_NORMAL
		mat.normal_scale = 0.26
		mat.uv1_scale = Vector3(2.2, 2.2, 1.0)
		mat.roughness = 0.88
		mat.metallic_specular = 0.24
		match label:
			"Robe":
				mat.albedo_color = look.robe
			"Pants":
				mat.albedo_color = look.pants
			"Binding":
				mat.albedo_color = palette[1]
				mat.detail_enabled = true
				mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
				mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
				mat.detail_albedo = BRAID
	_materials[key] = mat
	return mat
