extends RefCounted
## 随机人物工坊 · 内置资料读取（带缓存）

static var _cache: Dictionary = {}


static func load_json(rel_path: String) -> Dictionary:
	if _cache.has(rel_path):
		return _cache[rel_path]
	var full := "res://addons/character_studio/paperdoll/library/" + rel_path
	if not FileAccess.file_exists(full):
		_cache[rel_path] = {}
		return {}
	var f := FileAccess.open(full, FileAccess.READ)
	if f == null:
		_cache[rel_path] = {}
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	var out: Dictionary = parsed if parsed is Dictionary else {}
	_cache[rel_path] = out
	return out


static func clear_cache() -> void:
	_cache.clear()


static func get_presets() -> Array:
	var d := load_json("presets.json")
	var arr: Variant = d.get("presets", [])
	return arr if arr is Array else []


static func get_preset(id: String) -> Dictionary:
	for p in get_presets():
		if p is Dictionary and String(p.get("id", "")) == id:
			return p
	return {}


static func get_preset_ids() -> Array:
	var out: Array = []
	for p in get_presets():
		if p is Dictionary:
			out.append(String(p.get("id", "")))
	return out


static func get_palettes() -> Array:
	var d := load_json("palettes.json")
	var arr: Variant = d.get("palettes", [])
	return arr if arr is Array else []


static func get_palette(id: String) -> Dictionary:
	for p in get_palettes():
		if p is Dictionary and String(p.get("id", "")) == id:
			return p
	return {}


static func get_palette_ids() -> Array:
	var out: Array = []
	for p in get_palettes():
		if p is Dictionary:
			out.append(String(p.get("id", "")))
	return out


static func get_parts_raw() -> Array:
	var d := load_json("parts.json")
	var arr: Variant = d.get("parts", [])
	return arr if arr is Array else []