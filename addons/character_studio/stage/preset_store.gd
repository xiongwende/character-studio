@tool
extends RefCounted
class_name StagePresetStore
## CharacterStudio v2.0 · 舞台预设 JSON 存取与校验
## 预设字段与 `stage_lighting.gd` 的 apply() 输入一致；额外附加 `_meta`（相机/种子/显示开关）由 stage_panel 读写，
## 光照应用会忽略未知键，不会破坏三套内置预设。

const PRESET_DIR := "res://addons/character_studio/stage/presets"
const DEFAULT_SAVE_DIR := "res://build/stage_studio/presets"

const REQUIRED_SECTIONS: Array[String] = ["sky", "ambient", "sun", "fog", "glow"]


static func ensure_dir(path: String) -> void:
	var abs_path := ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path
	if not DirAccess.dir_exists_absolute(abs_path):
		DirAccess.make_dir_recursive_absolute(abs_path)


## 校验预设结构；返回中文错误列表（空数组=通过）
static func validate(data: Variant) -> Array[String]:
	var errs: Array[String] = []
	if typeof(data) != TYPE_DICTIONARY:
		errs.append("预设根节点必须是 JSON 对象")
		return errs
	var d: Dictionary = data
	if str(d.get("id", "")).strip_edges().is_empty():
		errs.append("缺少预设 id")
	for sec in REQUIRED_SECTIONS:
		if not d.has(sec) or typeof(d[sec]) != TYPE_DICTIONARY:
			errs.append("缺少必需段落：%s" % sec)
	if d.has("sun") and typeof(d["sun"]) == TYPE_DICTIONARY:
		var sun: Dictionary = d["sun"]
		if not sun.has("color") or not sun.has("energy"):
			errs.append("sun 段落缺少 color / energy")
	if d.has("fog") and typeof(d["fog"]) == TYPE_DICTIONARY:
		var fog: Dictionary = d["fog"]
		if not fog.has("density"):
			errs.append("fog 段落缺少 density")
	if d.has("glow") and typeof(d["glow"]) == TYPE_DICTIONARY:
		var glow: Dictionary = d["glow"]
		if not glow.has("intensity"):
			errs.append("glow 段落缺少 intensity")
	if d.has("_meta") and typeof(d["_meta"]) != TYPE_DICTIONARY:
		errs.append("_meta 必须是 JSON 对象")
	return errs


static func save_to_path(data: Dictionary, path: String) -> Dictionary:
	var errs := validate(data)
	if not errs.is_empty():
		return {"ok": false, "error": "预设校验失败：" + "；".join(errs), "path": path}
	if path.strip_edges().is_empty():
		return {"ok": false, "error": "保存路径为空", "path": path}
	var abs_path := path
	if path.begins_with("res://") or path.begins_with("user://"):
		abs_path = ProjectSettings.globalize_path(path)
	ensure_dir(abs_path.get_base_dir())
	var txt := JSON.stringify(data, "  ", false)
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "无法写入文件（错误码 %d）：%s" % [FileAccess.get_open_error(), abs_path], "path": path}
	f.store_string(txt + "\n")
	f.close()
	return {"ok": true, "error": "", "path": path, "bytes": txt.length() + 1}


static func load_from_path(path: String) -> Dictionary:
	if path.strip_edges().is_empty():
		return {"ok": false, "error": "加载路径为空", "data": {}}
	var abs_path := path
	if not FileAccess.file_exists(abs_path):
		abs_path = ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(abs_path):
		return {"ok": false, "error": "找不到预设文件：%s" % path, "data": {}}
	var txt := FileAccess.get_file_as_string(abs_path)
	var j := JSON.new()
	if j.parse(txt) != OK:
		return {"ok": false, "error": "JSON 解析失败（第 %d 行）：%s" % [j.get_error_line(), path], "data": {}}
	var errs := validate(j.data)
	if not errs.is_empty():
		return {"ok": false, "error": "预设校验失败：" + "；".join(errs), "data": {}}
	return {"ok": true, "error": "", "data": j.data}


## 从舞台当前状态组装可保存的预设字典（深拷贝，不污染舞台内部引用）
static func collect_preset(world: Node) -> Dictionary:
	var out: Dictionary = {}
	if world == null:
		return out
	var cur: Variant = world.get("current_preset_data")
	if typeof(cur) == TYPE_DICTIONARY and not (cur as Dictionary).is_empty():
		out = (cur as Dictionary).duplicate(true)
	else:
		out = {"id": "custom", "name": "自定义预设"}
	if str(out.get("id", "")).is_empty():
		out["id"] = "custom"
	if str(out.get("name", "")).is_empty():
		out["name"] = "自定义预设"
	var sun: Variant = world.get("sun")
	if sun is DirectionalLight3D:
		var s: Dictionary = out.get("sun", {})
		if typeof(s) != TYPE_DICTIONARY:
			s = {}
		var rot: Vector3 = (sun as DirectionalLight3D).rotation_degrees
		s["pitch"] = snappedf(rot.x, 0.01)
		s["yaw"] = snappedf(rot.y, 0.01)
		s["energy"] = snappedf((sun as DirectionalLight3D).light_energy, 0.001)
		s["color"] = "#" + (sun as DirectionalLight3D).light_color.to_html(false)
		out["sun"] = s
	var env: Variant = world.get("env")
	if env is Environment:
		var e: Environment = env
		var f: Dictionary = out.get("fog", {}) if typeof(out.get("fog")) == TYPE_DICTIONARY else {}
		f["density"] = snappedf(e.fog_density, 0.0001)
		out["fog"] = f
		var gl: Dictionary = out.get("glow", {}) if typeof(out.get("glow")) == TYPE_DICTIONARY else {}
		gl["intensity"] = snappedf(e.glow_intensity, 0.001)
		out["glow"] = gl
		out["exposure"] = snappedf(e.tonemap_exposure, 0.001)
		var ad: Dictionary = out.get("adjust", {}) if typeof(out.get("adjust")) == TYPE_DICTIONARY else {}
		ad["brightness"] = snappedf(e.adjustment_brightness, 0.001)
		ad["contrast"] = snappedf(e.adjustment_contrast, 0.001)
		ad["saturation"] = snappedf(e.adjustment_saturation, 0.001)
		out["adjust"] = ad
	var meta := {
		"preset_id": str(world.get("current_preset")),
		"seed": int(world.get("current_seed")),
		"ortho": snappedf(float(world.get("cam_ortho_size")), 0.01),
		"yaw": snappedf(float(world.get("cam_yaw")), 0.01),
		"pitch": snappedf(float(world.get("cam_pitch")), 0.01),
		"show_flags": (world.get("show_flags") as Dictionary).duplicate(true) if world.get("show_flags") != null else {},
		"camera_target": [float(world.get("cam_target").x), float(world.get("cam_target").y), float(world.get("cam_target").z)] if world.get("cam_target") != null else [],
	}
	out["_meta"] = meta
	return out


static func list_builtin() -> Array:
	return [{"id": "morning", "name": "晨雾"}, {"id": "dusk", "name": "黄昏"}, {"id": "rain_night", "name": "雨夜"}]