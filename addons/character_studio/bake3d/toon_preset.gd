extends RefCounted
## CharacterStudio v2.9 · 3D 三渲二预设（首版）
## 在烘焙前把 GLB/骨骼角色的表面材质替换为分阶卡通光照 ShaderMaterial，可附加反壳描边。
## 默认 pbr = 不改材质，保持 v2.8.2 旧烘焙逐像素行为。

const PRESETS := {
	"pbr": {"label": "保留原材质（默认）", "desc": "不替换材质，按原 PBR 贴图渲染", "steps": 0.0, "outline": 0.0, "shade_floor": 0.55, "sat": 1.0, "tint": Color(1, 1, 1), "ink": Color(0.10, 0.07, 0.06)},
	"guofeng_flat": {"label": "国风平涂", "desc": "2 段平涂 + 淡墨描边，偏宣纸国风", "steps": 2.0, "outline": 0.012, "shade_floor": 0.66, "sat": 1.02, "tint": Color(1.0, 0.98, 0.94), "ink": Color(0.13, 0.09, 0.07)},
	"soft_paper": {"label": "柔和纸感", "desc": "3 段柔和光照 + 细暖描边，阴影更浅", "steps": 3.0, "outline": 0.007, "shade_floor": 0.74, "sat": 0.92, "tint": Color(1.0, 0.97, 0.90), "ink": Color(0.25, 0.18, 0.13)},
	"clean_outline": {"label": "清晰描边", "desc": "3 段明快平涂 + 较粗深色描边", "steps": 3.0, "outline": 0.015, "shade_floor": 0.58, "sat": 1.12, "tint": Color(1, 1, 1), "ink": Color(0.06, 0.05, 0.06)},
}

const TOON_SHADER_CODE := """
shader_type spatial;
render_mode specular_disabled;
uniform sampler2D albedo_tex : source_color, hint_default_white;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec4 base_tint : source_color = vec4(1.0);
uniform float color_steps = 3.0;
uniform float shade_floor = 0.62;
uniform float saturation = 1.0;
uniform float use_alpha = 0.0;
void fragment() {
	vec4 texel = texture(albedo_tex, UV) * albedo_color * base_tint;
	vec3 base = texel.rgb;
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(vec3(lum), base, saturation);
	ALBEDO = base;
	if (use_alpha > 0.5) {
		ALPHA = texel.a;
	}
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
void light() {
	float ndl = dot(normalize(NORMAL), normalize(LIGHT));
	float lit = clamp(ndl * 0.5 + 0.5, 0.0, 1.0);
	float band = floor(lit * color_steps + 0.5) / color_steps;
	float shade = mix(shade_floor, 1.0, band);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * shade / PI;
}
"""

const OUTLINE_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
uniform float outline_width = 0.01;
uniform vec4 outline_color : source_color = vec4(0.1, 0.07, 0.06, 1.0);
void vertex() {
	VERTEX += NORMAL * outline_width;
}
void fragment() {
	ALBEDO = outline_color.rgb;
}
"""


static func preset_ids() -> Array:
	return ["pbr", "guofeng_flat", "soft_paper", "clean_outline"]


static func is_valid(id: String) -> bool:
	return PRESETS.has(id)


static func get_preset(id: String) -> Dictionary:
	var p: Dictionary = PRESETS.get(id, PRESETS["pbr"]).duplicate(true)
	p["id"] = id if PRESETS.has(id) else "pbr"
	return p


static func apply(inst: Node, preset_id: String, extra_tint: Color = Color(1, 1, 1)) -> Dictionary:
	## 遍历节点树下可见 MeshInstance3D，替换表面材质为三渲二 ShaderMaterial。返回 {ok, applied, surfaces, preset}
	if inst == null or not PRESETS.has(preset_id):
		return {"ok": false, "error": "无效的三渲二预设：%s" % preset_id, "applied": 0, "surfaces": 0, "preset": preset_id}
	if preset_id == "pbr":
		return {"ok": true, "applied": 0, "surfaces": 0, "preset": preset_id}
	var p: Dictionary = PRESETS[preset_id]
	var toon_shader := Shader.new()
	toon_shader.code = TOON_SHADER_CODE
	var outline_shader: Shader = null
	if float(p["outline"]) > 0.0:
		outline_shader = Shader.new()
		outline_shader.code = OUTLINE_SHADER_CODE
	var stack: Array[Node] = [inst]
	var applied_meshes := 0
	var surfaces := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if not (n is MeshInstance3D):
			continue
		var mi: MeshInstance3D = n as MeshInstance3D
		if not mi.visible or mi.mesh == null:
			continue
		var mesh: Mesh = mi.mesh
		var did_any := false
		for si in range(mesh.get_surface_count()):
			var src: Material = mi.get_active_material(si)
			var sm := ShaderMaterial.new()
			sm.shader = toon_shader
			var albedo_col := Color(0.78, 0.74, 0.68)
			var albedo_tex: Texture2D = null
			var transparent := false
			if src is StandardMaterial3D:
				var stdm: StandardMaterial3D = src as StandardMaterial3D
				albedo_col = stdm.albedo_color
				albedo_tex = stdm.albedo_texture
				transparent = stdm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
				if not transparent and albedo_tex != null:
					transparent = _texture_has_alpha(albedo_tex)
			elif src is ShaderMaterial:
				var old_sm: ShaderMaterial = src as ShaderMaterial
				if old_sm.get_shader_parameter("albedo_color") != null:
					albedo_col = old_sm.get_shader_parameter("albedo_color")
				if old_sm.get_shader_parameter("albedo_tex") != null:
					albedo_tex = old_sm.get_shader_parameter("albedo_tex")
				if albedo_tex != null:
					transparent = _texture_has_alpha(albedo_tex)
			sm.set_shader_parameter("albedo_color", albedo_col)
			sm.set_shader_parameter("base_tint", p["tint"] * extra_tint)
			sm.set_shader_parameter("color_steps", float(p["steps"]))
			sm.set_shader_parameter("shade_floor", float(p["shade_floor"]))
			sm.set_shader_parameter("saturation", float(p["sat"]))
			sm.set_shader_parameter("use_alpha", 1.0 if transparent else 0.0)
			if albedo_tex != null:
				sm.set_shader_parameter("albedo_tex", albedo_tex)
			# 透明/半透明贴图（发片、睫毛、薄纱）保留 alpha；反壳描边只给不透明表面，避免在透明面片外画出方框
			if outline_shader != null and not transparent:
				var om := ShaderMaterial.new()
				om.shader = outline_shader
				om.set_shader_parameter("outline_width", float(p["outline"]))
				om.set_shader_parameter("outline_color", p["ink"])
				sm.next_pass = om
			mi.set_surface_override_material(si, sm)
			surfaces += 1
			did_any = true
		if did_any:
			applied_meshes += 1
	return {"ok": true, "applied": applied_meshes, "surfaces": surfaces, "preset": preset_id}


static func _texture_has_alpha(tex: Texture2D) -> bool:
	if tex == null:
		return false
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return false
	if img.detect_alpha() == Image.ALPHA_NONE:
		return false
	# 全不透明 alpha 不切透明管线；有任意半透明/透明像素才启用
	for y in range(0, img.get_height(), maxi(1, img.get_height() / 32)):
		for x in range(0, img.get_width(), maxi(1, img.get_width() / 32)):
			if img.get_pixel(x, y).a < 0.999:
				return true
	return false