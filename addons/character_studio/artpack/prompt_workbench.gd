@tool
extends RefCounted
class_name ArtPackPromptWorkbench
## CharacterStudio v2.5 · T4 提示词工作台数据层
## 负责：变量记忆、最近使用、全文筛选、多卡拼装、生成结果回填记录（卡 → 结果图 → 资源槽来源链）。
## 只读写 `assets/art/character_studio_artpack/prompt_workbench.json`，不调用任何在线接口。

const Prompts := preload("res://addons/character_studio/artpack/prompt_store.gd")
const LibraryStore := preload("res://addons/character_studio/artpack/library_store.gd")
const DATA_DIR := "res://assets/art/character_studio_artpack"
const DATA_PATH := "res://assets/art/character_studio_artpack/prompt_workbench.json"
const RECENT_MAX := 12
const ASSEMBLY_MAX := 40
const RESULT_MAX_PER_CARD := 40


static func _abs(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


static func _now() -> String:
	return Time.get_datetime_string_from_system(false, false)


static func empty_state() -> Dictionary:
	return {
		"version": 1,
		"values": {},
		"recent": [],
		"assemblies": [],
		"results": {},
	}


static func normalize_state(raw: Variant) -> Dictionary:
	var st := empty_state()
	if typeof(raw) != TYPE_DICTIONARY:
		return st
	var d: Dictionary = raw
	if typeof(d.get("values", null)) == TYPE_DICTIONARY:
		for cid in (d["values"] as Dictionary).keys():
			if typeof(d["values"][cid]) == TYPE_DICTIONARY:
				var one := {}
				for k in (d["values"][cid] as Dictionary).keys():
					one[str(k)] = str(d["values"][cid][k])
				st["values"][str(cid)] = one
	if typeof(d.get("recent", null)) == TYPE_ARRAY:
		for rid in d["recent"]:
			var s := str(rid)
			if s != "" and not (st["recent"] as Array).has(s) and (st["recent"] as Array).size() < RECENT_MAX:
				(st["recent"] as Array).append(s)
	if typeof(d.get("assemblies", null)) == TYPE_ARRAY:
		for a in d["assemblies"]:
			if typeof(a) == TYPE_DICTIONARY and typeof(a.get("items", null)) == TYPE_ARRAY:
				st["assemblies"].append((a as Dictionary).duplicate(true))
	if typeof(d.get("results", null)) == TYPE_DICTIONARY:
		for cid in (d["results"] as Dictionary).keys():
			if typeof(d["results"][cid]) == TYPE_ARRAY:
				var arr: Array = []
				for r in d["results"][cid]:
					if typeof(r) == TYPE_DICTIONARY:
						arr.append((r as Dictionary).duplicate(true))
				st["results"][str(cid)] = arr
	return st


static func load_state(path: String = DATA_PATH) -> Dictionary:
	var ap := _abs(path)
	if not FileAccess.file_exists(ap):
		return empty_state()
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(ap)) != OK:
		return empty_state()
	return normalize_state(j.data)


static func save_state(state: Dictionary, path: String = DATA_PATH) -> Dictionary:
	LibraryStore.ensure_storage_root()
	var ap := _abs(path)
	DirAccess.make_dir_recursive_absolute(ap.get_base_dir())
	var f := FileAccess.open(ap, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "无法写入提示词工作台数据（错误码 %d）：%s" % [FileAccess.get_open_error(), path]}
	f.store_string(JSON.stringify(normalize_state(state), "  ", false) + "\n")
	f.close()
	return {"ok": true, "error": "", "path": path}


## 默认值 + 已保存变量值合并；只保留卡里声明过的变量
static func card_values(card: Dictionary, state: Dictionary) -> Dictionary:
	var out: Dictionary = Prompts.default_values(card)
	var cid := str(card.get("id", ""))
	var saved: Variant = (state.get("values", {}) as Dictionary).get(cid, {})
	if typeof(saved) == TYPE_DICTIONARY:
		for k in (saved as Dictionary).keys():
			if out.has(str(k)):
				out[str(k)] = str(saved[k])
	return out


static func save_card_values(state: Dictionary, card_id: String, vals: Dictionary) -> Dictionary:
	if card_id.strip_edges() == "":
		return {"ok": false, "error": "card_id 为空"}
	var one := {}
	for k in vals.keys():
		one[str(k)] = str(vals[k])
	state["values"][card_id] = one
	return {"ok": true, "values": one}


static func touch_recent(state: Dictionary, card_id: String) -> void:
	if card_id.strip_edges() == "":
		return
	var arr: Array = state.get("recent", [])
	arr.erase(card_id)
	arr.push_front(card_id)
	while arr.size() > RECENT_MAX:
		arr.pop_back()
	state["recent"] = arr


static func is_recent(state: Dictionary, card_id: String) -> bool:
	return (state.get("recent", []) as Array).has(card_id)


## T4 全文筛选：标题 / 类型 / 槽位 / 标签 / 目录 / 用途 / 中英文正负提示词 / 变量名
static func filter_cards_adv(cards: Array, type_filter: String, keyword: String, fav_only: bool, folder1: String, folder2: String, slot_filter: String = "", recent_only: bool = false, state: Dictionary = {}) -> Array:
	var kw := keyword.strip_edges().to_lower()
	var f1 := folder1.strip_edges()
	var f2 := folder2.strip_edges()
	var slot_f := slot_filter.strip_edges()
	var out: Array = []
	for c in cards:
		if fav_only and not bool(c.get("favorite", false)):
			continue
		if recent_only and not is_recent(state, str(c.get("id", ""))):
			continue
		if type_filter != "" and type_filter != "全部" and str(c.get("type", "")) != type_filter:
			continue
		if slot_f != "" and slot_f != "全部" and str(c.get("slot", "")) != slot_f:
			continue
		if f1 != "" and f1 != "全部" and str(c.get("folder1", "未分组")) != f1:
			continue
		if f2 != "" and f2 != "全部" and str(c.get("folder2", "默认")) != f2:
			continue
		if kw != "":
			var vars: Dictionary = c.get("variables", {})
			var vkeys: Array = []
			vkeys.assign(vars.keys())
			var hay := " ".join([
				str(c.get("id", "")), str(c.get("title", "")), str(c.get("type", "")), str(c.get("slot", "")),
				str(c.get("use", "")), str(c.get("folder1", "")), str(c.get("folder2", "")),
				str(c.get("positive_zh", "")), str(c.get("positive_en", "")),
				str(c.get("negative_zh", "")), str(c.get("negative_en", "")),
				" ".join(c.get("tags", [])), " ".join(vkeys),
			]).to_lower()
			if not hay.contains(kw):
				continue
		out.append(c)
	return out


static func copy_text_full(card: Dictionary, vals: Dictionary, lang: String = "en") -> String:
	var r: Dictionary = Prompts.render_card(card, vals)
	if lang == "zh":
		return "%s\n\n负向提示词：%s" % [str(r["positive_zh"]), str(r["negative_zh"])]
	return "%s\n\nNegative prompt: %s" % [str(r["positive_en"]), str(r["negative_en"])]


## 拼装块：保存卡与变量值快照，卡后续改动不破坏已拼方案
static func make_block(card: Dictionary, vals: Dictionary) -> Dictionary:
	var r: Dictionary = Prompts.render_card(card, vals)
	return {
		"card_id": str(card.get("id", "")),
		"title": str(card.get("title", "")),
		"type": str(card.get("type", "")),
		"slot": str(card.get("slot", "")),
		"values": vals.duplicate(true),
		"positive_zh": str(r["positive_zh"]),
		"positive_en": str(r["positive_en"]),
		"negative_zh": str(r["negative_zh"]),
		"negative_en": str(r["negative_en"]),
	}


static func render_blocks(blocks: Array, lang: String = "en") -> Dictionary:
	var pos: Array[String] = []
	var neg: Array[String] = []
	for b in blocks:
		if typeof(b) != TYPE_DICTIONARY:
			continue
		var blk: Dictionary = b
		if lang == "zh":
			var pz := str(blk.get("positive_zh", "")).strip_edges()
			var nz := str(blk.get("negative_zh", "")).strip_edges()
			if pz != "":
				pos.append(pz)
			if nz != "" and not neg.has(nz):
				neg.append(nz)
		else:
			var pe := str(blk.get("positive_en", "")).strip_edges()
			var ne := str(blk.get("negative_en", "")).strip_edges()
			if pe != "":
				pos.append(pe)
			if ne != "" and not neg.has(ne):
				neg.append(ne)
	var positive := ", ".join(pos)
	var negative := ", ".join(neg)
	var text := ""
	if lang == "zh":
		text = "%s\n\n负向提示词：%s" % [positive, negative]
	else:
		text = "%s\n\nNegative prompt: %s" % [positive, negative]
	return {"positive": positive, "negative": negative, "text": text, "block_count": blocks.size()}


static func save_assembly(state: Dictionary, title: String, blocks: Array) -> Dictionary:
	if blocks.is_empty():
		return {"ok": false, "error": "拼装台还是空的，先从左侧添加配方卡"}
	var arr: Array = state.get("assemblies", [])
	var n := 1
	var used := {}
	for a in arr:
		used[str(a.get("id", ""))] = true
	while used.has("asm_%02d" % n):
		n += 1
	var rec := {
		"id": "asm_%02d" % n,
		"title": title.strip_edges() if title.strip_edges() != "" else ("拼装方案 %02d" % n),
		"created": _now(),
		"items": blocks.duplicate(true),
	}
	arr.append(rec)
	while arr.size() > ASSEMBLY_MAX:
		arr.pop_front()
	state["assemblies"] = arr
	return {"ok": true, "id": rec["id"], "assembly": rec}


static func delete_assembly(state: Dictionary, asm_id: String) -> bool:
	var arr: Array = state.get("assemblies", [])
	for i in range(arr.size()):
		if str(arr[i].get("id", "")) == asm_id:
			arr.remove_at(i)
			state["assemblies"] = arr
			return true
	return false


static func make_result(card: Dictionary, vals: Dictionary, image_path: String, note: String, target_slot: String) -> Dictionary:
	var r: Dictionary = Prompts.render_card(card, vals)
	return {
		"id": "",
		"card_id": str(card.get("id", "")),
		"card_title": str(card.get("title", "")),
		"image_path": image_path.strip_edges(),
		"note": note.strip_edges(),
		"values": vals.duplicate(true),
		"date": _now(),
		"target_slot": target_slot.strip_edges(),
		"slot_written": false,
		"slot_written_at": "",
		"prompt_positive_en": str(r["positive_en"]),
		"prompt_negative_en": str(r["negative_en"]),
		"source_card_id": str(card.get("id", "")),
		"source_card_title": str(card.get("title", "")),
	}


static func add_result(state: Dictionary, card_id: String, rec: Dictionary) -> Dictionary:
	if card_id.strip_edges() == "":
		return {"ok": false, "error": "card_id 为空"}
	if str(rec.get("image_path", "")).strip_edges() == "":
		return {"ok": false, "error": "请先选择一张结果图"}
	var results: Dictionary = state.get("results", {})
	var arr: Array = results.get(card_id, [])
	var n := 1
	var used := {}
	for r in arr:
		used[str(r.get("id", ""))] = true
	while used.has("res_%03d" % n):
		n += 1
	var item: Dictionary = rec.duplicate(true)
	item["id"] = "res_%03d" % n
	item["card_id"] = card_id
	if str(item.get("date", "")) == "":
		item["date"] = _now()
	arr.push_front(item)
	while arr.size() > RESULT_MAX_PER_CARD:
		arr.pop_back()
	results[card_id] = arr
	state["results"] = results
	return {"ok": true, "result": item}


static func list_results(state: Dictionary, card_id: String) -> Array:
	return ((state.get("results", {}) as Dictionary).get(card_id, []) as Array).duplicate(true)


static func remove_result(state: Dictionary, card_id: String, result_id: String) -> bool:
	var results: Dictionary = state.get("results", {})
	var arr: Array = results.get(card_id, [])
	for i in range(arr.size()):
		if str(arr[i].get("id", "")) == result_id:
			arr.remove_at(i)
			results[card_id] = arr
			state["results"] = results
			return true
	return false


static func mark_result_written(state: Dictionary, card_id: String, result_id: String, slot_key: String, slot_path: String) -> Dictionary:
	var results: Dictionary = state.get("results", {})
	var arr: Array = results.get(card_id, [])
	for i in range(arr.size()):
		if str(arr[i].get("id", "")) == result_id:
			var r: Dictionary = arr[i]
			r["slot_written"] = true
			r["slot_written_at"] = _now()
			r["target_slot"] = slot_key
			r["slot_path"] = slot_path
			r["source_chain"] = "%s → %s → 资源槽 %s" % [str(r.get("card_title", card_id)), str(r.get("image_path", "")), slot_key]
			arr[i] = r
			results[card_id] = arr
			state["results"] = results
			return {"ok": true, "result": r}
	return {"ok": false, "error": "找不到结果记录"}