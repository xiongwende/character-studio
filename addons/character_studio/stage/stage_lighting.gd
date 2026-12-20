@tool
extends RefCounted
## 光照与氛围：三套内置预设（晨雾 / 黄昏 / 雨夜）+ 自定义 JSON。
## 只操作 stage_world 暴露出来的环境、灯光、材质与粒子引用，不创建新的场景结构。

const PRESET_DIR := "res://addons/character_studio/stage/presets"

func list_presets() -> Array:
	var out: Array = []
	var dir := DirAccess.open(PRESET_DIR)
	if dir == null:
		return out
	var files := dir.get_files()
	files.sort()
	for f in files:
		if f.ends_with(".json"):
			var id := f.get_basename()
			var d := load_preset(id)
			out.append({"id": id, "name": str(d.get("name", id))})
	return out

func load_preset(id_or_path: String) -> Dictionary:
	var path := id_or_path
	if not path.contains("/"):
		path = PRESET_DIR.path_join(id_or_path + ".json")
	if not FileAccess.file_exists(path):
		push_warning("舞台预设不存在：" + path)
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var j := JSON.new()
	if j.parse(txt) != OK or not (j.data is Dictionary):
		push_warning("舞台预设 JSON 解析失败：" + path)
		return {}
	return j.data

func apply(world: Node, preset: Dictionary) -> void:
	if world == null or preset.is_empty():
		return
	var env: Environment = world.get("env")
	var sky: Sky = world.get("sky")
	var sky_mat: ProceduralSkyMaterial = world.get("sky_mat")
	_apply_sky(sky_mat, env, preset.get("sky", {}), sky)
	_apply_env(env, preset)
	var sun: DirectionalLight3D = world.get("sun")
	if sun != null:
		_apply_dir_light(sun, preset.get("sun", {}))
	var fill: DirectionalLight3D = world.get("fill_light")
	if fill != null:
		_apply_dir_light(fill, preset.get("fill", {}), false)
	var spot: SpotLight3D = world.get("spot_light")
	_apply_spot(spot, preset.get("spot", {}))
	var lantern_p: Dictionary = preset.get("lantern", {})
	var mats = world.get("mats")
	if mats != null:
		_apply_materials(world, mats, preset)
	# 灯笼点光
	var lights: Array = world.get("lantern_lights")
	var lc := _col(str(lantern_p.get("light_color", "#ffb36a")))
	for l in lights:
		if l is OmniLight3D:
			var om := l as OmniLight3D
			om.light_color = lc
			om.light_energy = float(lantern_p.get("light_energy", 1.2))
			om.omni_range = float(lantern_p.get("light_range", 6.0))
			om.visible = float(lantern_p.get("light_energy", 1.2)) > 0.01
	# 粒子切换
	_apply_particles(world, str(preset.get("particles", "dust")))
	world.set("current_preset", str(preset.get("id", "")))

func _apply_sky(sky_mat: ProceduralSkyMaterial, env: Environment, s: Dictionary, sky: Sky) -> void:
	if sky_mat != null and not s.is_empty():
		sky_mat.sky_top_color = _col(str(s.get("top", "#6f97ad")))
		sky_mat.sky_horizon_color = _col(str(s.get("horizon", "#f2dcc0")))
		sky_mat.sky_curve = float(s.get("curve", 0.18))
		sky_mat.sky_energy_multiplier = float(s.get("energy", 1.0))
		sky_mat.ground_bottom_color = _col(str(s.get("ground_bottom", "#596a63")))
		sky_mat.ground_horizon_color = _col(str(s.get("ground_horizon", "#aab8ae")))
	if env != null:
		env.background_mode = Environment.BG_SKY
		if sky != null:
			env.sky = sky

func _apply_env(env: Environment, p: Dictionary) -> void:
	if env == null:
		return
	var amb: Dictionary = p.get("ambient", {})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = _col(str(amb.get("color", "#a9c4cc")))
	env.ambient_light_energy = float(amb.get("energy", 0.6))
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(p.get("exposure", 1.0))
	env.tonemap_white = 1.1
	var fog: Dictionary = p.get("fog", {})
	env.fog_enabled = bool(fog.get("enabled", true))
	env.fog_light_color = _col(str(fog.get("color", "#c6d8d3")))
	env.fog_light_energy = float(fog.get("energy", 1.0))
	env.fog_density = float(fog.get("density", 0.01))
	env.fog_sky_affect = float(fog.get("sky_affect", 0.7))
	env.fog_sun_scatter = float(fog.get("sun_scatter", 0.3))
	var vf: Dictionary = p.get("vol_fog", {})
	var forward := str(RenderingServer.get_current_rendering_method()) == "forward_plus"
	env.volumetric_fog_enabled = bool(vf.get("enabled", true)) and forward
	if env.volumetric_fog_enabled:
		env.volumetric_fog_density = float(vf.get("density", 0.02))
		env.volumetric_fog_albedo = _col(str(vf.get("albedo", "#e4ede6")))
		env.volumetric_fog_emission = _col(str(vf.get("emission", "#7f9ea2")))
		env.volumetric_fog_emission_energy = float(vf.get("emission_energy", 0.12))
		env.volumetric_fog_length = float(vf.get("length", 70.0))
		env.volumetric_fog_detail_spread = float(vf.get("detail_spread", 1.6))
		env.volumetric_fog_ambient_inject = float(vf.get("ambient_inject", 0.35))
		env.volumetric_fog_sky_affect = float(vf.get("sky_affect", 0.5))
		env.volumetric_fog_anisotropy = float(vf.get("anisotropy", 0.45))
	var gl: Dictionary = p.get("glow", {})
	env.glow_enabled = bool(gl.get("enabled", true))
	env.glow_intensity = float(gl.get("intensity", 0.6))
	env.glow_strength = float(gl.get("strength", 1.0))
	env.glow_bloom = float(gl.get("bloom", 0.12))
	env.glow_hdr_threshold = float(gl.get("threshold", 1.0))
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	var ss: Dictionary = p.get("ssao", {})
	env.ssao_enabled = bool(ss.get("enabled", true)) and forward
	env.ssao_radius = float(ss.get("radius", 1.1))
	env.ssao_intensity = float(ss.get("intensity", 1.7))
	var ad: Dictionary = p.get("adjust", {})
	env.adjustment_enabled = bool(ad.get("enabled", true))
	env.adjustment_brightness = float(ad.get("brightness", 1.0))
	env.adjustment_contrast = float(ad.get("contrast", 1.05))
	env.adjustment_saturation = float(ad.get("saturation", 1.05))

func _apply_dir_light(l: DirectionalLight3D, d: Dictionary, shadow := true) -> void:
	if l == null:
		return
	l.light_color = _col(str(d.get("color", "#ffd2a0")))
	l.light_energy = float(d.get("energy", 1.0))
	l.rotation_degrees = Vector3(float(d.get("pitch", -35.0)), float(d.get("yaw", -45.0)), 0.0)
	l.light_volumetric_fog_energy = float(d.get("volumetric", 1.0))
	l.shadow_enabled = shadow and bool(d.get("shadow", true))
	l.visible = l.light_energy > 0.001
	if shadow and l.shadow_enabled:
		l.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		l.directional_shadow_max_distance = 80.0
		l.directional_shadow_fade_start = 0.82
		l.shadow_bias = 0.035
		l.shadow_normal_bias = 1.2
		l.shadow_blur = 1.4
		l.light_angular_distance = 1.1

func _apply_spot(l: SpotLight3D, d: Dictionary) -> void:
	if l == null:
		return
	l.visible = bool(d.get("enabled", true))
	l.light_color = _col(str(d.get("color", "#ffe0ae")))
	l.light_energy = float(d.get("energy", 8.0))
	l.light_volumetric_fog_energy = float(d.get("volumetric", 4.0))

func _apply_materials(world: Node, mats, p: Dictionary) -> void:
	var lantern_p: Dictionary = p.get("lantern", {})
	var w_p: Dictionary = p.get("window", {})
	var named: Dictionary = mats.named
	# 灯笼与窗格自发光
	for key in ["lantern"]:
		if named.has(key) and named[key] is StandardMaterial3D:
			var m := named[key] as StandardMaterial3D
			m.emission_enabled = true
			m.emission_energy_multiplier = float(lantern_p.get("mesh_emission", 1.5))
	if named.has("window") and named["window"] is StandardMaterial3D:
		var wm := named["window"] as StandardMaterial3D
		wm.emission_enabled = true
		wm.emission_energy_multiplier = float(w_p.get("emission", 0.5))
	# 地面 / 石材湿度
	var wet := float((p.get("ground", {}) as Dictionary).get("wetness", 0.2))
	if named.has("stone_slab") and named["stone_slab"] is StandardMaterial3D:
		var st := named["stone_slab"] as StandardMaterial3D
		st.roughness = lerp(0.76, 0.24, wet)
		st.albedo_color = Color(1, 1, 1).lerp(Color(0.74, 0.84, 0.90), wet * 0.6)
		st.metallic = lerp(0.0, 0.18, wet)
	if named.has("stone_wall") and named["stone_wall"] is StandardMaterial3D:
		var sw := named["stone_wall"] as StandardMaterial3D
		sw.roughness = lerp(0.88, 0.55, wet)
		sw.albedo_color = Color(0.82, 0.86, 0.86).lerp(Color(0.62, 0.72, 0.78), wet * 0.5)
	if named.has("ground_grass") and named["ground_grass"] is StandardMaterial3D:
		var gm := named["ground_grass"] as StandardMaterial3D
		gm.roughness = lerp(0.97, 0.72, wet)
		gm.albedo_color = Color(1, 1, 1).lerp(Color(0.76, 0.86, 0.86), wet * 0.45)
	if named.has("earth") and named["earth"] is StandardMaterial3D:
		var em := named["earth"] as StandardMaterial3D
		em.roughness = lerp(0.95, 0.62, wet)
		em.albedo_color = Color(1, 1, 1).lerp(Color(0.80, 0.82, 0.84), wet * 0.4)
	# 水面
	var wtr: Dictionary = p.get("water", {})
	if named.has("water") and named["water"] is ShaderMaterial:
		var sm := named["water"] as ShaderMaterial
		sm.set_shader_parameter("deep_color", _col(str(wtr.get("deep", "#173a3c"))))
		sm.set_shader_parameter("shallow_color", _col(str(wtr.get("shallow", "#5e8f86"))))
		sm.set_shader_parameter("foam_color", _col(str(wtr.get("foam", "#e6eee4"))))
		sm.set_shader_parameter("foam_strength", float(wtr.get("foam_strength", 0.35)))
		sm.set_shader_parameter("emission_strength", float(wtr.get("emission", 0.16)))
	var sky_p: Dictionary = p.get("sky", {})
	var fog_p: Dictionary = p.get("fog", {})
	if named.has("backdrop_sky") and named["backdrop_sky"] is ShaderMaterial:
		var bm := named["backdrop_sky"] as ShaderMaterial
		bm.set_shader_parameter("top_color", _col(str(sky_p.get("top", "#628ea8"))))
		bm.set_shader_parameter("horizon_color", _col(str(sky_p.get("horizon", "#f0d8bc"))))
		bm.set_shader_parameter("mist_color", _col(str(sky_p.get("ground_horizon", "#a9b6aa"))))
		bm.set_shader_parameter("haze_color", _col(str(fog_p.get("color", "#cdd9d0"))))
	# 远山 / 云 / 前景
	var mt: Dictionary = p.get("mountain", {})
	var haze_c := _col(str(mt.get("haze_tint", fog_p.get("color", "#cdd9d0"))))
	for key in ["mountain_far", "mountain_near"]:
		if named.has(key) and named[key] is ShaderMaterial:
			var ms := named[key] as ShaderMaterial
			var far_side: bool = key == "mountain_far"
			ms.set_shader_parameter("tint_color", _col(str(mt.get("far_tint" if far_side else "near_tint", "#ffffff"))))
			ms.set_shader_parameter("haze_color", haze_c)
			ms.set_shader_parameter("tint_mix", float(mt.get("tint_mix", 0.55)))
			ms.set_shader_parameter("haze_strength", float(mt.get("haze_strength", 0.55)))
			ms.set_shader_parameter("opacity", float(mt.get("far_opacity" if far_side else "near_opacity", 0.9)))
			if not far_side:
				ms.set_shader_parameter("haze_strength", float(mt.get("near_haze_strength", 0.45)))
	if named.has("mist_band") and named["mist_band"] is ShaderMaterial:
		var mb := named["mist_band"] as ShaderMaterial
		mb.set_shader_parameter("mist_color", _col(str(mt.get("mist_tint", fog_p.get("color", "#cdd9d0")))))
		mb.set_shader_parameter("opacity", float(mt.get("mist_opacity", 0.6)))
	if named.has("cloud") and named["cloud"] is StandardMaterial3D:
		var cm := named["cloud"] as StandardMaterial3D
		var ct := _col(str(mt.get("cloud_tint", "#eef4ef")))
		ct.a = float(mt.get("cloud_alpha", 0.3))
		cm.albedo_color = ct
	var fg_alpha := float((p.get("foreground", {}) as Dictionary).get("alpha", 0.88))
	for key in ["willow", "bamboo"]:
		if named.has(key) and named[key] is StandardMaterial3D:
			var fm := named[key] as StandardMaterial3D
			fm.albedo_color = Color(1, 1, 1, fg_alpha)
	# 角色纸片人略随环境染色（避免夜里过亮）
	var chars: Array = world.get("character_mats")
	var amb: Dictionary = p.get("ambient", {})
	var tint_c := _col(str(amb.get("color", "#ffffff")))
	var tint_e := clampf(float(amb.get("energy", 0.6)), 0.25, 1.0)
	var ch_tint := Color(1, 1, 1).lerp(tint_c, 0.35 * (1.0 - tint_e)) * lerpf(0.72, 1.0, clampf(tint_e * 1.4, 0.0, 1.0))
	ch_tint.a = 1.0
	for cmat in chars:
		if cmat is StandardMaterial3D:
			(cmat as StandardMaterial3D).albedo_color = ch_tint

func _apply_particles(world: Node, kind: String) -> void:
	var parts: Dictionary = world.get("particles_by_kind")
	for k in parts.keys():
		var n = parts[k]
		if n is Node3D:
			(n as Node3D).visible = (str(k) == kind) and bool((world.get("show_flags") as Dictionary).get("particles", true))

func _col(hex: String) -> Color:
	if hex.is_empty():
		return Color.WHITE
	var c := Color.html(hex)
	return c