extends Node2D
## CharacterStudio v3.0 · 运行时影子组件（CharacterShadow）
## 与 CharacterSprite 同挂在一个根节点下：角色在脚底原点，影子组件把单格影子对齐到相同锚点。
## 优先使用导出时单独烘出的 shadow/<方向>.png；没有时按 ShadowSpec 实时画软椭圆（回退）。

const ShadowRenderer := preload("res://addons/character_studio/paperdoll/shadow/shadow_renderer.gd")
const ShadowSpec := preload("res://addons/character_studio/paperdoll/shadow/shadow_spec.gd")

var shadow_spec: Dictionary = {}
var world_meta: Dictionary = {}
var scale_factor := 1.0
var anchor := Vector2(96, 270)
var current_action := "idle"
var current_direction := "down"
var current_frame := 0
var frames := 6
var runtime_enabled := true
var visible_by_action := true
var _export_pages: Dictionary = {}      # direction -> Array[{page, file, frame_start, frame_end, regions, tex}]
var _fallback_tex: Texture2D = null
var _fallback_key := ""
var _filtered_shadow: Dictionary = {}


func _ready() -> void:
	if shadow_spec.is_empty():
		shadow_spec = ShadowSpec.resolve({})
	queue_redraw()


func load_from_export(meta: Dictionary, dir_res: String) -> bool:
	## 读取 frames_meta.json 的 shadow 段；存在独立影子页时加载纹理，否则只保留 ShadowSpec 并实时回退绘制。
	world_meta = meta.get("world_meta", {}) if meta.get("world_meta", {}) is Dictionary else {}
	var cell := _arr2(meta.get("cell", [192, 288]), [192, 288])
	var anc := _arr2(meta.get("anchor", [96, 270]), [96, 270])
	anchor = Vector2(anc[0], anc[1])
	scale_factor = float(meta.get("scale", 1.0))
	var sh: Dictionary = meta.get("shadow", {}) if meta.get("shadow", {}) is Dictionary else {}
	shadow_spec = (sh.get("spec", {}) as Dictionary) if sh.get("spec", {}) is Dictionary else ShadowSpec.resolve({})
	var pages: Dictionary = sh.get("pages", {}) if sh.get("pages", {}) is Dictionary else {}
	_export_pages.clear()
	for d in pages.keys():
		var arr: Array = pages[d] if pages[d] is Array else []
		var plist: Array = []
		for pi in arr:
			if not (pi is Dictionary):
				continue
			var pd: Dictionary = pi as Dictionary
			var fpath := String(pd.get("file", ""))
			if fpath == "":
				continue
			var absf := fpath if (fpath.begins_with("res://") or fpath.begins_with("user://")) else ProjectSettings.globalize_path(fpath)
			var tex: Texture2D = null
			if fpath.begins_with("res://") and ResourceLoader.exists(fpath):
				tex = ResourceLoader.load(fpath) as Texture2D
			if tex == null and FileAccess.file_exists(absf):
				var img := Image.load_from_file(absf)
				if img != null:
					tex = ImageTexture.create_from_image(img)
			plist.append({
				"page": int(pd.get("page", 1)), "file": fpath, "tex": tex,
				"frame_start": int(pd.get("frame_start", 0)), "frame_end": int(pd.get("frame_end", 0)),
				"regions": pd.get("regions", []),
			})
		_export_pages[d] = plist
	# 没有烘出的影子页，但有 ShadowSpec：后续按需回退实时渲染
	_fallback_tex = null
	_fallback_key = ""
	queue_redraw()
	return not shadow_spec.is_empty()


func set_runtime_state(enabled: bool, action_id: String, frame: int, frame_count: int, direction: String) -> void:
	runtime_enabled = enabled
	current_action = action_id
	current_frame = frame
	frames = maxi(1, frame_count)
	current_direction = direction
	_filtered_shadow = ShadowSpec.resolve(shadow_spec, current_action, current_frame, frames)
	var mode := String(shadow_spec.get("mode", "vector_ellipse"))
	visible_by_action = runtime_enabled and String(_filtered_shadow.get("mode", "none")) != "none"
	visible = visible_by_action
	queue_redraw()


func set_shadow_spec(patch: Dictionary) -> void:
	for k in patch.keys():
		shadow_spec[String(k)] = patch[k]
	_fallback_key = ""
	queue_redraw()


func active_shadow_page(direction: String, frame: int) -> Dictionary:
	## 取该方向、该帧所属的影子页（含 tex 与局部帧号）；没有导出页返回空。
	if not _export_pages.has(direction):
		return {}
	for pi in (_export_pages[direction] as Array):
		var pd: Dictionary = pi as Dictionary
		if frame >= int(pd["frame_start"]) and frame <= int(pd["frame_end"]):
			var regs: Array = pd.get("regions", []) if pd.get("regions", []) is Array else []
			var local_i: int = frame - int(pd["frame_start"])
			if local_i < 0 or local_i >= regs.size():
				return {}
			return {"page": int(pd.get("page", 0)), "tex": pd.get("tex", null), "local_frame": local_i, "region": regs[local_i], "frame_start": int(pd["frame_start"]), "frame_end": int(pd["frame_end"])}
	return {}


func _draw() -> void:
	if not visible_by_action:
		return
	var mode := String(shadow_spec.get("mode", "vector_ellipse"))
	if mode == "none":
		return
	# 1) 有导出影子页：按当前帧所属页取该页纹理与区域（支持多页图集，如 60fps/高倍率）
	var pg := active_shadow_page(current_direction, current_frame)
	if not pg.is_empty():
		var tex: Texture2D = pg.get("tex", null)
		var r: Variant = pg.get("region", [])
		if tex != null and r is Array and (r as Array).size() >= 4:
			var reg := Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
			if reg.size.x > 0.0:
				draw_texture_rect_region(tex, Rect2(-anchor, reg.size), reg)
				return
	# 2) 回退：按 ShadowSpec 实时生成一张软椭圆贴图（缓存到参数变化）
	var key := "%s|%s|%d|%d|%s|%.2f|%.2f|%.2f|%.2f|%s" % [
		current_action, current_direction, current_frame, frames,
		String(_filtered_shadow.get("mode", "vector_ellipse")), float(_filtered_shadow.get("radius_x", 24.0)),
		float(_filtered_shadow.get("radius_y", 7.5)), float(_filtered_shadow.get("opacity", 0.30)),
		float(_filtered_shadow.get("offset_x", 0.0)), String(_filtered_shadow.get("color", "#1a1512"))
	]
	if _fallback_key != key or _fallback_tex == null:
		var spec_copy := {"shadow": _filtered_shadow}
		var sc := int(round(scale_factor))
		if sc <= 1:
			sc = 1
		var img: Image = ShadowRenderer.render_shadow(spec_copy, current_direction, {"scale": 1, "action": "", "frame": 0, "frames": 1})
		_fallback_tex = ImageTexture.create_from_image(img)
		_fallback_key = key
	if _fallback_tex != null:
		var base_anchor := Vector2(96, 270) * scale_factor
		draw_texture_rect(_fallback_tex, Rect2(-base_anchor, Vector2(192, 288) * scale_factor), false)


func _arr2(v: Variant, fallback: Array) -> Array:
	if v is Array and (v as Array).size() >= 2:
		return [float((v as Array)[0]), float((v as Array)[1])]
	return fallback.duplicate()