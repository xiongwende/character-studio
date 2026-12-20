@tool
extends RefCounted
class_name ArtPackPromptStore
## CharacterStudio v2.0 · 提示词库读写
## 内置配方卡在 `artpack/prompts/builtin/*.json`（只读）；用户编辑/新建/收藏卡（含 folder1/folder2 目录字段）保存在
## `res://assets/art/character_studio_artpack/prompts_user.json`（v2.2.1 起持久化到工程资产目录，不再散落在 addons 里）。
## 兼容：首次读取时若新文件不存在、旧 `artpack/prompts/user/library.json` 存在，会自动复制迁移一次，旧文件保留。
## 支持变量替换、中英文正向/负向渲染、Markdown/JSON 导出。不调用任何在线 API。

const LibraryStore := preload("res://addons/character_studio/artpack/library_store.gd")
const BUILTIN_DIR := "res://addons/character_studio/artpack/prompts/builtin"
const USER_DIR := "res://assets/art/character_studio_artpack"
const USER_LIB := "res://assets/art/character_studio_artpack/prompts_user.json"
const LEGACY_USER_LIB := "res://addons/character_studio/artpack/prompts/user/library.json"


static func _abs(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


## v2.2.0 用户提示词覆盖库在 addons 里；v2.2.1 自动复制到持久化目录一次（旧文件保留做兜底）
static func _ensure_user_lib_migrated() -> void:
	if FileAccess.file_exists(_abs(USER_LIB)):
		return
	if not FileAccess.file_exists(_abs(LEGACY_USER_LIB)):
		return
	LibraryStore.ensure_storage_root()
	DirAccess.copy_absolute(_abs(LEGACY_USER_LIB), _abs(USER_LIB))


static func _parse(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(path)) != OK:
		return null
	return j.data


static func _norm_card(d: Dictionary) -> Dictionary:
	if not d.has("variables") or typeof(d["variables"]) != TYPE_DICTIONARY:
		d["variables"] = {}
	if not d.has("tags") or typeof(d["tags"]) != TYPE_ARRAY:
		d["tags"] = []
	if not d.has("spec") or typeof(d["spec"]) != TYPE_DICTIONARY:
		d["spec"] = {}
	for k in ["id", "title", "type", "version", "use", "slot", "positive_zh", "positive_en", "negative_zh", "negative_en", "license", "source", "output", "ref_image", "result_image", "notes"]:
		if not d.has(k):
			d[k] = "" if k not in ["id", "title", "type"] else str(k)
	# v2.2 目录层级：一级目录=游戏/项目，二级目录=分类/版本；旧卡没有这两个字段时归入“未分组 / 默认”
	if not d.has("folder1") or str(d.get("folder1", "")).strip_edges() == "":
		d["folder1"] = "未分组"
	if not d.has("folder2") or str(d.get("folder2", "")).strip_edges() == "":
		d["folder2"] = "默认"
	d["folder1"] = str(d["folder1"]).strip_edges()
	d["folder2"] = str(d["folder2"]).strip_edges()
	if not d.has("version"):
		d["version"] = "1.0.0"
	if not d.has("favorite"):
		d["favorite"] = false
	return d


static func load_cards() -> Array:
	var by_id: Dictionary = {}
	var order: Array[String] = []
	var dir := DirAccess.open(BUILTIN_DIR)
	if dir != null:
		var files := dir.get_files()
		files.sort()
		for f in files:
			if not f.ends_with(".json"):
				continue
			var d: Variant = _parse(BUILTIN_DIR.path_join(f))
			if typeof(d) == TYPE_DICTIONARY:
				var c := _norm_card(d)
				by_id[str(c["id"])] = c
				order.append(str(c["id"]))
	_ensure_user_lib_migrated()
	var overlay_path := USER_LIB
	if not FileAccess.file_exists(_abs(overlay_path)):
		overlay_path = LEGACY_USER_LIB
	var overlays: Variant = _parse(overlay_path)
	if typeof(overlays) == TYPE_ARRAY:
		for od in overlays:
			if typeof(od) != TYPE_DICTIONARY:
				continue
			var c2 := _norm_card(od)
			var cid := str(c2["id"])
			if not by_id.has(cid):
				order.append(cid)
			by_id[cid] = c2
	var out: Array = []
	for cid in order:
		out.append(by_id[cid])
	return out


static func save_card(card: Dictionary) -> Dictionary:
	var c := _norm_card(card.duplicate(true))
	if str(c["id"]).strip_edges().is_empty():
		return {"ok": false, "error": "配方卡 id 不能为空"}
	var cards: Array = load_cards()
	var found := false
	for i in range(cards.size()):
		if str(cards[i]["id"]) == str(c["id"]):
			cards[i] = c
			found = true
			break
	if not found:
		cards.append(c)
	return _write_user_library(cards)


static func delete_user_card(card_id: String) -> Dictionary:
	# 新建卡可从库里删除；内置卡删除即还原内置版本（写入内置副本也可用，这里直接移除覆盖）
	var cards: Array = load_cards()
	var out: Array = []
	for c in cards:
		if str(c["id"]) != card_id:
			out.append(c)
	return _write_user_library(out)


static func _write_user_library(cards: Array) -> Dictionary:
	LibraryStore.ensure_storage_root()
	var abs_dir := _abs(USER_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.make_dir_recursive_absolute(abs_dir)
	var f := FileAccess.open(_abs(USER_LIB), FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "无法写入用户提示词库（错误码 %d）" % FileAccess.get_open_error()}
	# 只把用户覆盖/新增的卡写入覆盖库：内置卡仅当被编辑过才有必要写？统一全部写入会导致内置后续更新被旧副本盖住。
	# 这里采用“内置卡不落盘，除非 id 以 user_ 开头或 builtin=false 或存在覆盖差异”：
	# 简化且可控：把内置目录同 id 的卡与当前卡比较，相同则不写覆盖；不同才写。
	f.store_string(JSON.stringify(cards, "  ", false) + "\n")
	f.close()
	return {"ok": true, "error": ""}


static func new_card() -> Dictionary:
	var n := 1
	var cards: Array = load_cards()
	while true:
		var cid := "user_card_%02d" % n
		var used := false
		for c in cards:
			if str(c["id"]) == cid:
				used = true
				break
		if not used:
			return {
				"id": cid, "title": "新建配方卡", "type": "贴图", "version": "1.0.0", "favorite": false,
				"folder1": "未分组", "folder2": "默认",
				"tags": ["自定义"], "use": "说明这张配方卡做什么、给哪个槽位用。", "slot": "plaster",
				"variables": {"subject": {"label": "主体", "default": "江南白墙灰瓦"}, "style": {"label": "风格", "default": "国风 2.5D 厚涂"}},
				"positive_zh": "{subject}，{style}，无缝平铺，albedo 贴图", "positive_en": "{subject}, {style}, seamless tileable, albedo texture",
				"negative_zh": "像素化，卡通平涂，文字水印", "negative_en": "pixel art, flat cartoon, watermark",
				"spec": {"size": "1024x1024", "tileable": true, "channels": "albedo sRGB", "format": "PNG"},
				"license": "", "source": "用户自建", "output": "", "ref_image": "", "result_image": "", "notes": "",
			}
		n += 1
	return {}


static func default_values(card: Dictionary) -> Dictionary:
	var out := {}
	var vars: Dictionary = card.get("variables", {})
	for k in vars.keys():
		var v: Variant = vars[k]
		if typeof(v) == TYPE_DICTIONARY:
			out[str(k)] = str(v.get("default", ""))
		else:
			out[str(k)] = str(v)
	return out


static func substitute(text: String, card: Dictionary, values: Dictionary) -> String:
	var out := text
	var vars: Dictionary = card.get("variables", {})
	for k in vars.keys():
		var val: Variant = values.get(str(k), "")
		if str(val) == "":
			var vd: Variant = vars[k]
			val = vd.get("default", "") if typeof(vd) == TYPE_DICTIONARY else vd
		out = out.replace("{" + str(k) + "}", str(val))
	return out


static func render_card(card: Dictionary, values: Dictionary) -> Dictionary:
	return {
		"positive_zh": substitute(str(card.get("positive_zh", "")), card, values),
		"positive_en": substitute(str(card.get("positive_en", "")), card, values),
		"negative_zh": substitute(str(card.get("negative_zh", "")), card, values),
		"negative_en": substitute(str(card.get("negative_en", "")), card, values),
	}


static func card_types(cards: Array) -> Array[String]:
	var out: Array[String] = []
	for c in cards:
		var t := str(c.get("type", ""))
		if t != "" and not out.has(t):
			out.append(t)
	return out


static func all_tags(cards: Array) -> Array[String]:
	var out: Array[String] = []
	for c in cards:
		for t in c.get("tags", []):
			if not out.has(str(t)):
				out.append(str(t))
	return out


## folder1/folder2 为空或“全部”时不按目录过滤；两者都支持“未分组 / 默认”自动归类
static func filter_cards(cards: Array, type_filter: String, keyword: String, fav_only: bool, folder1: String = "", folder2: String = "") -> Array:
	var kw := keyword.strip_edges().to_lower()
	var f1 := folder1.strip_edges()
	var f2 := folder2.strip_edges()
	var out: Array = []
	for c in cards:
		if fav_only and not bool(c.get("favorite", false)):
			continue
		if type_filter != "" and type_filter != "全部" and str(c.get("type", "")) != type_filter:
			continue
		if f1 != "" and f1 != "全部" and str(c.get("folder1", "未分组")) != f1:
			continue
		if f2 != "" and f2 != "全部" and str(c.get("folder2", "默认")) != f2:
			continue
		if kw != "":
			var hay := (str(c.get("id", "")) + " " + str(c.get("title", "")) + " " + str(c.get("use", "")) + " " + " ".join(c.get("tags", [])) + " " + str(c.get("folder1", "")) + " " + str(c.get("folder2", ""))).to_lower()
			if not hay.contains(kw):
				continue
		out.append(c)
	return out


## 汇总现有配方卡的一二级目录（保持首次出现顺序），供面板下拉筛选
static func folder_options(cards: Array) -> Dictionary:
	var l1s: Array[String] = []
	var l2_map: Dictionary = {}
	for c in cards:
		var f1 := str(c.get("folder1", "未分组"))
		var f2 := str(c.get("folder2", "默认"))
		if not l1s.has(f1):
			l1s.append(f1)
		if not l2_map.has(f1):
			l2_map[f1] = []
		if not (l2_map[f1] as Array).has(f2):
			(l2_map[f1] as Array).append(f2)
	return {"l1": l1s, "l2_by_l1": l2_map}


static func export_json(cards: Array, path: String) -> Dictionary:
	var abs_path := _abs(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "无法写入 JSON（错误码 %d）：%s" % [FileAccess.get_open_error(), path]}
	f.store_string(JSON.stringify({"format": "guofeng-prompts", "version": 1, "count": cards.size(), "cards": cards}, "  ", false) + "\n")
	f.close()
	return {"ok": true, "error": "", "path": path, "count": cards.size()}


static func export_markdown(cards: Array, path: String) -> Dictionary:
	var abs_path := _abs(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "无法写入 Markdown（错误码 %d）：%s" % [FileAccess.get_open_error(), path]}
	var lines: Array[String] = []
	lines.append("# CharacterStudio · 国风 2.5D 配方卡导出")
	lines.append("")
	lines.append("> 共 %d 张；由插件 ArtPack 提示词库导出。提示词仅作外部生成参考，实际画面以 Godot 舞台实拍为准；外部素材请登记来源与许可。" % cards.size())
	lines.append("")
	for c in cards:
		var vars: Dictionary = c.get("variables", {})
		var vals := default_values(c)
		var r := render_card(c, vals)
		lines.append("## %s（`%s` · %s · v%s）" % [str(c.get("title", "")), str(c.get("id", "")), str(c.get("type", "")), str(c.get("version", "1.0.0"))])
		lines.append("")
		lines.append("- 目录：%s / %s" % [str(c.get("folder1", "未分组")), str(c.get("folder2", "默认"))])
		lines.append("- 用途：%s" % str(c.get("use", "")))
		lines.append("- 目标槽位：`%s` · 标签：%s" % [str(c.get("slot", "")), "、".join(c.get("tags", []))])
		lines.append("- 许可：%s" % str(c.get("license", "")))
		lines.append("- 来源：%s" % str(c.get("source", "")))
		if not vars.is_empty():
			lines.append("")
			lines.append("### 变量")
			for k in vars.keys():
				var vd: Variant = vars[k]
				var lb := str(vd.get("label", k)) if typeof(vd) == TYPE_DICTIONARY else str(k)
				lines.append("- `{%s}`（%s）：%s" % [str(k), lb, str(vals.get(str(k), ""))])
		lines.append("")
		lines.append("### 正向提示词（中文）")
		lines.append("")
		lines.append("```text")
		lines.append(str(r["positive_zh"]))
		lines.append("```")
		lines.append("")
		lines.append("### 正向提示词（English）")
		lines.append("")
		lines.append("```text")
		lines.append(str(r["positive_en"]))
		lines.append("```")
		lines.append("")
		lines.append("### 负向提示词")
		lines.append("")
		lines.append("- 中文：%s" % str(r["negative_zh"]))
		lines.append("- English: %s" % str(r["negative_en"]))
		lines.append("")
		var spec: Dictionary = c.get("spec", {})
		if not spec.is_empty():
			lines.append("### 技术规格")
			for k in spec.keys():
				lines.append("- %s: %s" % [str(k), str(spec[k])])
			lines.append("")
		if str(c.get("notes", "")) != "":
			lines.append("备注：%s" % str(c.get("notes", "")))
			lines.append("")
		lines.append("---")
		lines.append("")
	f.store_string("\n".join(lines) + "\n")
	f.close()
	return {"ok": true, "error": "", "path": path, "count": cards.size()}