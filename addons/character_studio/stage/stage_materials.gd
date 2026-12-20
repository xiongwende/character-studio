@tool
extends RefCounted
## 舞台材质与贴图槽：
## 1) 程序化/随包示例贴图兜底；2) 外部槽位 res://assets/art/stage/textures/<slot>.png 优先；
## 3) 统一 StandardMaterial3D 参数（三平面世界贴图 / UV 平铺 / 自发光 / 水 shader），供舞台与资源包共用。

const WATER_SHADER := preload("res://addons/character_studio/stage/shaders/water.gdshader")
const BACKDROP_SKY_SHADER := preload("res://addons/character_studio/stage/shaders/backdrop_sky.gdshader")
const MOUNTAIN_SHADER := preload("res://addons/character_studio/stage/shaders/mountain_card.gdshader")
const MIST_BAND_SHADER := preload("res://addons/character_studio/stage/shaders/mist_band.gdshader")
const PLUGIN_DIR := "res://addons/character_studio"
const EXT_DIR := "res://assets/art/stage/textures"
const SLOT_DIR := "res://addons/character_studio/stage/materials/slots"

var _tex_cache: Dictionary = {}
var _mat_cache: Dictionary = {}
var named: Dictionary = {}
var _lane_names := ["plaster", "roof_tile", "stone_slab", "ground_grass", "earth", "wood_dark", "wood_warm",
	"paper_lantern", "window_lattice", "banner_red", "banner_teal", "mountain_far", "mountain_near",
	"cloud_mist", "willow_branch", "bamboo_cluster", "shadow_blob",
	"sign_tea", "sign_shop", "sign_paper", "sign_clinic", "sign_gate"]

func _plugin_path(name: String) -> String:
	if name.begins_with("char_"):
		return PLUGIN_DIR.path_join("stage/textures/characters/%s.png" % name)
	if name.begins_with("sign_"):
		return PLUGIN_DIR.path_join("stage/textures/signs/%s.png" % name)
	return PLUGIN_DIR.path_join("stage/textures/procedural/%s.png" % name)

func texture_path(name: String) -> Dictionary:
	## 返回 {path, source, is_sample}
	var ext := EXT_DIR.path_join(name + ".png")
	if FileAccess.file_exists(ext):
		return {"path": ext, "source": "外部贴图槽", "is_sample": false}
	var slot := SLOT_DIR.path_join(name + ".png")
	if FileAccess.file_exists(slot):
		return {"path": slot, "source": "插件材质槽", "is_sample": false}
	var ins := _plugin_path(name)
	if FileAccess.file_exists(ins):
		return {"path": ins, "source": "随包示例", "is_sample": true}
	return {"path": "", "source": "缺失（程序化纯色兜底）", "is_sample": true}

func slot_status(name: String) -> String:
	return str(texture_path(name).get("source", "缺失"))

func _abs(p: String) -> String:
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p)
	return p

func load_image_tex(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _tex_cache.has(path):
		return _tex_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			tex = res
	if tex == null and FileAccess.file_exists(path):
		var img := Image.new()
		var err := img.load(_abs(path))
		if err == OK:
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	return tex

func load_texture(name: String) -> Texture2D:
	var info := texture_path(name)
	var p := str(info.get("path", ""))
	if p.is_empty():
		return null
	return load_image_tex(p)

func _std(name: String, cache_key: String, opts: Dictionary = {}) -> StandardMaterial3D:
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key]
	var m := StandardMaterial3D.new()
	var tex := load_texture(name)
	m.albedo_color = opts.get("tint", Color.WHITE)
	if tex != null:
		m.albedo_texture = tex
	else:
		m.albedo_color = opts.get("fallback", Color(0.55, 0.55, 0.55)) * opts.get("tint", Color.WHITE)
	m.roughness = float(opts.get("roughness", 0.85))
	m.metallic = float(opts.get("metallic", 0.0))
	m.metallic_specular = float(opts.get("specular", 0.35))
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if bool(opts.get("triplanar", true)):
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		var s := float(opts.get("tri_scale", 0.35))
		m.uv1_scale = Vector3(s, s, s)
	else:
		var uv := opts.get("uv_scale", Vector3.ONE)
		m.uv1_scale = uv
	if opts.has("emission_tex") and bool(opts["emission_tex"]):
		m.emission_enabled = true
		m.emission = opts.get("emission_color", Color.WHITE)
		m.emission_texture = tex
		m.emission_energy_multiplier = float(opts.get("emission", 0.5))
	if bool(opts.get("unshaded", false)):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if bool(opts.get("alpha", false)):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	if bool(opts.get("scissor", false)):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = float(opts.get("scissor_threshold", 0.35))
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if bool(opts.get("no_fog", false)):
		m.disable_fog = true
	if bool(opts.get("no_shadow", false)):
		m.disable_receive_shadows = true
	if bool(opts.get("cull_disabled", false)):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.resource_name = cache_key
	_mat_cache[cache_key] = m
	return m

func get_mat(key: String) -> Material:
	if named.has(key):
		return named[key]
	var m: Material = null
	match key:
		"plaster":
			m = _std("plaster", "plaster", {"tri_scale": 0.30, "roughness": 0.94, "specular": 0.22})
		"plaster_dim":
			m = _std("plaster", "plaster_dim", {"tri_scale": 0.30, "roughness": 0.95, "tint": Color(0.86, 0.88, 0.90), "specular": 0.2})
		"roof":
			m = _std("roof_tile", "roof", {"triplanar": false, "roughness": 0.72, "specular": 0.45, "cull_disabled": true})
			(m as StandardMaterial3D).uv1_scale = Vector3(1.0, 1.0, 1.0)
		"stone_slab":
			m = _std("stone_slab", "stone_slab", {"tri_scale": 0.55, "roughness": 0.72, "specular": 0.42})
		"stone_wall":
			m = _std("stone_slab", "stone_wall", {"tri_scale": 0.75, "roughness": 0.86, "tint": Color(0.82, 0.86, 0.86), "specular": 0.25})
		"stone_light":
			m = _std("stone_slab", "stone_light", {"tri_scale": 0.7, "roughness": 0.8, "tint": Color(1.0, 0.96, 0.88), "specular": 0.3})
		"ground_grass":
			m = _std("ground_grass", "ground_grass", {"tri_scale": 0.22, "roughness": 0.96, "specular": 0.15})
		"earth":
			m = _std("earth", "earth", {"tri_scale": 0.25, "roughness": 0.95, "specular": 0.15})
		"wood_dark":
			m = _std("wood_dark", "wood_dark", {"tri_scale": 0.8, "roughness": 0.7, "specular": 0.35})
		"wood_warm":
			m = _std("wood_warm", "wood_warm", {"tri_scale": 0.8, "roughness": 0.72, "specular": 0.35})
		"bark":
			m = _std("earth", "bark", {"tri_scale": 0.9, "roughness": 0.95, "tint": Color(0.55, 0.46, 0.38), "specular": 0.1})
		"lantern":
			m = _std("paper_lantern", "lantern", {"triplanar": false, "roughness": 0.62, "emission_tex": true, "emission_color": Color(1.0, 0.46, 0.20), "emission": 0.6, "tint": Color(1.0, 0.74, 0.54), "specular": 0.25})
		"window":
			m = _std("window_lattice", "window", {"triplanar": false, "roughness": 0.55, "emission_tex": true, "emission_color": Color(1.0, 0.72, 0.38), "emission": 0.25, "tint": Color(0.96, 0.93, 0.85)})
		"banner_red":
			m = _std("banner_red", "banner_red", {"triplanar": false, "roughness": 0.86, "specular": 0.15, "cull_disabled": true})
		"banner_teal":
			m = _std("banner_teal", "banner_teal", {"triplanar": false, "roughness": 0.86, "specular": 0.15, "cull_disabled": true})
		"sign_tea", "sign_shop", "sign_paper", "sign_clinic", "sign_gate":
			m = _std(key, key, {"triplanar": false, "roughness": 0.55, "specular": 0.35, "emission_tex": true, "emission": 0.12})
		"mountain_far":
			m = _make_mountain_mat("mountain_far", -10)
		"mountain_near":
			m = _make_mountain_mat("mountain_near", -9)
		"cloud":
			m = _std("cloud_mist", "cloud", {"triplanar": false, "unshaded": true, "alpha": true, "no_fog": true, "no_shadow": true, "tint": Color(0.9, 0.94, 0.92, 0.55)})
			(m as StandardMaterial3D).render_priority = -8
		"willow":
			m = _std("willow_branch", "willow", {"triplanar": false, "scissor": true, "scissor_threshold": 0.25, "roughness": 0.95, "specular": 0.1, "cull_disabled": true})
		"bamboo":
			m = _std("bamboo_cluster", "bamboo", {"triplanar": false, "scissor": true, "scissor_threshold": 0.25, "roughness": 0.95, "specular": 0.1, "cull_disabled": true})
		"shadow_blob":
			m = _std("shadow_blob", "shadow_blob", {"triplanar": false, "unshaded": true, "alpha": true, "no_shadow": true, "no_fog": true})
		"solid_dark":
			m = _std("", "solid_dark", {"fallback": Color(0.06, 0.06, 0.065), "triplanar": false, "roughness": 0.9})
		"solid_gold":
			m = _std("", "solid_gold", {"fallback": Color(0.76, 0.58, 0.26), "triplanar": false, "roughness": 0.35, "metallic": 0.55})
		_:
			m = _std("stone_slab", "fallback_" + key, {"tri_scale": 0.6, "roughness": 0.85})
	named[key] = m
	return m

func make_water() -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = WATER_SHADER
	named["water"] = sm
	return sm

func make_backdrop_sky() -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = BACKDROP_SKY_SHADER
	sm.render_priority = -12
	sm.resource_name = "backdrop_sky"
	named["backdrop_sky"] = sm
	return sm

func _make_mountain_mat(tex_name: String, priority: int) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = MOUNTAIN_SHADER
	sm.set_shader_parameter("tex", load_texture(tex_name))
	sm.render_priority = priority
	sm.resource_name = tex_name
	return sm

func make_mist_band() -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = MIST_BAND_SHADER
	sm.render_priority = -6
	sm.resource_name = "mist_band"
	named["mist_band"] = sm
	return sm

func make_character_material(path: String, region := Rect2()) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var tex := load_image_tex(path)
	if tex != null and region.size.x > 0.0:
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = region
		m.albedo_texture = atlas
	else:
		m.albedo_texture = tex
	m.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.32
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.95
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.resource_name = "char_billboard"
	return m

func make_card_material(tex_name: String, alpha := true, scissor := true) -> StandardMaterial3D:
	## 固定朝向的半透明/镂空卡片（远山、雾、前景叶）
	var key := "card_%s_%s_%s" % [tex_name, alpha, scissor]
	return _std(tex_name, key, {"triplanar": false, "unshaded": true, "alpha": alpha and not scissor, "scissor": scissor,
		"scissor_threshold": 0.22, "no_fog": true, "no_shadow": true, "cull_disabled": true})

func set_named_emission(key: String, energy: float) -> void:
	if named.has(key) and named[key] is StandardMaterial3D:
		var sm := named[key] as StandardMaterial3D
		sm.emission_enabled = energy > 0.0
		sm.emission_energy_multiplier = energy

func slot_names() -> Array:
	return _lane_names.duplicate()