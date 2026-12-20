extends RefCounted
## 随机人物工坊 R1 · 部件库与槽位登记
## 说明：首期素材为“可参数化矢量部件模板”，部件元数据在 library/parts.json；
## 其余细分层槽位（躯干分段、脸部细分层、衣片）由本文件补齐登记，后续 R2/R3 可逐槽替换成独立 SVG 素材。

const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")

const LEG_SLOTS: Array = [
	"thigh_L", "thigh_R", "knee_L", "knee_R", "shin_L", "shin_R",
	"ankle_L", "ankle_R", "foot_L", "foot_R",
]
const LEG_SLOT_LABELS := {
	"thigh_L": "大腿·左", "thigh_R": "大腿·右", "knee_L": "膝盖·左", "knee_R": "膝盖·右",
	"shin_L": "小腿·左", "shin_R": "小腿·右", "ankle_L": "脚踝·左", "ankle_R": "脚踝·右",
	"foot_L": "脚·左", "foot_R": "脚·右",
}
const ARM_SLOTS: Array = [
	"shoulder_L", "shoulder_R", "upper_arm_L", "upper_arm_R", "elbow_L", "elbow_R",
	"forearm_L", "forearm_R", "wrist_L", "wrist_R", "hand_L", "hand_R",
]
const BODY_SLOTS: Array = ["chest", "belly", "hip", "shoulder_base"]
const FACE_SUB_SLOTS: Array = [
	"head_base", "neck", "ear_L", "ear_R", "eye_white_L", "eye_white_R",
	"iris_L", "iris_R", "pupil_L", "pupil_R", "eye_highlight_L", "eye_highlight_R",
	"eyelid_upper_L", "eyelid_upper_R", "eyelid_lower_L", "eyelid_lower_R",
	"eyelash_L", "eyelash_R", "brows", "nose", "mouth_upper", "mouth_lower", "mouth_inner",
	"beard", "face_decal", "expression_fx",
]
const HAIR_SLOTS: Array = ["hair", "hair_back", "hair_front", "hair_top", "hair_ornament", "hat"]
const OUTFIT_INTERNAL_SLOTS: Array = [
	"inner_collar", "top", "sleeves", "cuffs", "belt", "skirt_hem", "socks", "waist_item",
]
const OUTFIT_MAIN_SLOTS: Array = [
	"outfit", "outerwear", "lower", "legwear", "apron", "shoes", "back_item", "hand_prop", "decal",
]
const FACE_MAIN_SLOTS: Array = ["eyes", "mouth"]

## 验收要求检查的完整槽位表
const REQUIRED_SLOTS: Array = [
	"thigh_L", "thigh_R", "knee_L", "knee_R", "shin_L", "shin_R", "ankle_L", "ankle_R", "foot_L", "foot_R",
	"shoulder_L", "shoulder_R", "upper_arm_L", "upper_arm_R", "elbow_L", "elbow_R",
	"forearm_L", "forearm_R", "wrist_L", "wrist_R", "hand_L", "hand_R",
	"chest", "belly", "hip", "shoulder_base",
	"head_base", "neck", "ear_L", "ear_R", "eye_white_L", "eye_white_R", "iris_L", "iris_R",
	"pupil_L", "pupil_R", "eye_highlight_L", "eye_highlight_R",
	"eyelid_upper_L", "eyelid_upper_R", "eyelid_lower_L", "eyelid_lower_R", "eyelash_L", "eyelash_R",
	"eyes", "brows", "nose", "mouth", "mouth_upper", "mouth_lower", "mouth_inner", "beard", "face_decal", "expression_fx",
	"hair", "hair_back", "hair_front", "hair_top", "hair_ornament", "hat",
	"outfit", "inner_collar", "top", "outerwear", "sleeves", "cuffs", "belt", "apron", "lower", "skirt_hem",
	"legwear", "socks", "shoes", "back_item", "waist_item", "hand_prop", "decal",
]

const SLOT_GROUP_ORDER: Array = ["legs", "arms", "body", "face", "hair", "outfit", "extras"]
const SLOT_GROUP_LABELS := {
	"legs": "腿部（5 段 × 左右）",
	"arms": "手臂（6 段 × 左右）",
	"body": "躯干分段",
	"face": "头面（含细分层）",
	"hair": "头发与帽子",
	"outfit": "衣服与下装",
	"extras": "配饰与贴花",
}

const MIRRORED_BASES: Array = [
	"thigh", "knee", "shin", "ankle", "foot", "shoulder", "upper_arm", "elbow",
	"forearm", "wrist", "hand", "ear", "eye_white", "iris", "pupil", "eye_highlight",
	"eyelid_upper", "eyelid_lower", "eyelash", "brow",
]

static var _parts: Dictionary = {}
static var _ordered_ids: Array = []
static var _loaded: bool = false


static func _base_slot(slot: String) -> String:
	for base in MIRRORED_BASES:
		if slot == base + "_L" or slot == base + "_R":
			return String(base)
	return slot


static func _layer_for_slot(slot: String) -> String:
	if slot in LEG_SLOTS:
		return "legs"
	if slot in ["thigh", "knee", "shin", "ankle", "foot"]:
		return "legs"
	if slot in ARM_SLOTS or slot in ["shoulder", "upper_arm", "elbow", "forearm", "wrist", "hand"]:
		return "arms"
	if slot in BODY_SLOTS:
		return "body"
	if slot in FACE_SUB_SLOTS or slot in FACE_MAIN_SLOTS:
		return "face"
	if slot in HAIR_SLOTS:
		return "hair"
	if slot in OUTFIT_INTERNAL_SLOTS or slot in OUTFIT_MAIN_SLOTS:
		return "outfit"
	return "extras"


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_parts.clear()
	_ordered_ids.clear()
	for raw in LibraryData.get_parts_raw():
		if raw is Dictionary and raw.has("id"):
			var d: Dictionary = raw.duplicate(true)
			if not d.has("views"):
				d["views"] = ["down", "up", "left", "right"]
			if not d.has("mirror_safe"):
				d["mirror_safe"] = true
			if not d.has("attrs"):
				d["attrs"] = {}
			if not d.has("layer"):
				d["layer"] = _layer_for_slot(String(d.get("slot", "")))
			_parts[String(d["id"])] = d
			_ordered_ids.append(String(d["id"]))
	# 发型/衣服主件的细分派生槽：发片、衣片跟随主件存在，便于逐槽锁定与查询。
	for pid in _ordered_ids.duplicate():
		var p: Dictionary = _parts[pid]
		var pslot := String(p.get("slot", ""))
		if pslot == "hair":
			for sub in ["hair_back", "hair_front", "hair_top"]:
				var sub_s := String(sub)
				var did: String = sub_s + "__" + String(pid)
				_parts[did] = {
					"id": did, "slot": sub, "name": String(p.get("name", pid)) + "·" + slot_label(sub),
					"layer": "hair", "views": ["down", "up", "left", "right"], "mirror_safe": true,
					"style": String(p.get("style", "auto")), "attrs": {"parent": pid}, "derived": true,
				}
				_ordered_ids.append(did)
		elif pslot == "outfit":
			for sub in ["inner_collar", "top", "sleeves", "cuffs", "belt", "skirt_hem", "socks", "waist_item"]:
				var sub2 := String(sub)
				var did2: String = sub2 + "__" + String(pid)
				_parts[did2] = {
					"id": did2, "slot": sub, "name": String(p.get("name", pid)) + "·" + slot_label(sub),
					"layer": "outfit", "views": ["down", "up", "left", "right"], "mirror_safe": true,
					"style": String(p.get("style", "auto")), "attrs": {"parent": pid}, "derived": true,
				}
				_ordered_ids.append(did2)
	# 为所有验收槽位补齐“自动/占位”细分层部件，保证槽位表完整可查询。
	for slot in REQUIRED_SLOTS:
		var base := _base_slot(String(slot))
		var has_family := false
		for pid2 in _parts.keys():
			if String(_parts[pid2].get("slot", "")) == base:
				has_family = true
				break
		if has_family:
			continue
		var aid := "auto__" + base
		if _parts.has(aid):
			continue
		_parts[aid] = {
			"id": aid, "slot": base, "name": "自动·" + slot_label(String(slot)),
			"layer": _layer_for_slot(String(slot)), "views": ["down", "up", "left", "right"],
			"mirror_safe": true, "style": "auto", "attrs": {}, "auto": true,
		}
		_ordered_ids.append(aid)


static func all_parts() -> Dictionary:
	_ensure_loaded()
	return _parts


static func ordered_ids() -> Array:
	_ensure_loaded()
	return _ordered_ids


static func get_part(id: String) -> Dictionary:
	_ensure_loaded()
	if _parts.has(id):
		return _parts[id]
	return {}


static func has_part(id: String) -> bool:
	_ensure_loaded()
	return _parts.has(id)


static func required_slots() -> Array:
	return REQUIRED_SLOTS.duplicate()


static func slot_groups() -> Dictionary:
	return {
		"legs": LEG_SLOTS.duplicate(),
		"arms": ARM_SLOTS.duplicate(),
		"body": BODY_SLOTS.duplicate(),
		"face": FACE_MAIN_SLOTS.duplicate(),
		"hair": ["hair", "hat", "hair_ornament"],
		"outfit": ["outfit", "outerwear", "lower", "legwear", "apron", "back_item", "hand_prop"],
		"extras": ["face_decal", "expression_fx", "decal"],
	}


static func slot_label(slot: String) -> String:
	if LEG_SLOT_LABELS.has(slot):
		return String(LEG_SLOT_LABELS[slot])
	var nice := {
		"hair": "发型", "hat": "帽子/头饰", "hair_ornament": "发饰",
		"eyes": "眼型", "brows": "眉型", "nose": "鼻型", "mouth": "嘴型", "beard": "胡须",
		"outfit": "衣服款式", "outerwear": "外搭", "lower": "下装", "legwear": "腿部覆盖",
		"apron": "围裙", "back_item": "背挂", "hand_prop": "手持道具", "face_decal": "面部贴花",
		"expression_fx": "腮红/表情", "decal": "衣服贴花", "shoes": "鞋",
		"upper_arm_L": "上臂·左", "upper_arm_R": "上臂·右",
		"forearm_L": "前臂·左", "forearm_R": "前臂·右", "hand_L": "手·左", "hand_R": "手·右",
		"chest": "胸部", "belly": "腹部", "hip": "骨盆", "shoulder_base": "肩颈",
		"inner_collar": "内领", "top": "衣身", "sleeves": "衣袖", "cuffs": "袖口", "belt": "腰带",
		"skirt_hem": "衣摆/裙摆", "socks": "袜子", "waist_item": "腰挂",
	}
	return String(nice.get(slot, slot))


static func base_slot(slot: String) -> String:
	return _base_slot(slot)


static func candidates_for_slot(slot: String, archetype: String = "", include_auto: bool = false) -> Array:
	_ensure_loaded()
	var base := _base_slot(slot)
	var out: Array = []
	# 自动占位槽不是可换件槽
	if REQUIRED_SLOTS.has(slot) and not ["hair", "hat", "hair_ornament", "eyes", "brows", "nose", "mouth", "beard",
		"outfit", "outerwear", "lower", "legwear", "apron", "back_item", "hand_prop", "face_decal",
		"expression_fx", "decal"].has(slot) and base != slot:
		# 腿/臂/耳等左右共用族的可换部件
		pass
	for pid in _ordered_ids:
		var p: Dictionary = _parts[pid]
		if String(p.get("slot", "")) != base:
			continue
		if bool(p.get("auto", false)) and not include_auto:
			continue
		if archetype != "" and not _archetype_ok(p, archetype):
			continue
		out.append(pid)
	return out


static func _archetype_ok(p: Dictionary, archetype: String) -> bool:
	var blocked: Variant = p.get("blocked_archetypes", [])
	if blocked is Array and archetype in blocked:
		return false
	var allowed: Variant = p.get("allowed_archetypes", [])
	if allowed is Array and allowed.size() > 0 and not (archetype in allowed):
		return false
	return true


static func default_slots_for_preset(preset: Dictionary) -> Dictionary:
	var age := String(preset.get("age_group", "adult"))
	var arch := String(preset.get("id", ""))
	var slots := {
		"outfit": String(preset.get("outfit", "outfit_farmer")),
		"outerwear": String(preset.get("outerwear", "outer_none")),
		"lower": String(preset.get("lower", "lower_trousers")),
		"legwear": String(preset.get("legwear", "legwear_none")),
		"apron": String(preset.get("apron", "apron_none")),
		"hair": String(preset.get("hair", "hair_low_bun")),
		"hat": String(preset.get("hat", "hat_none")),
		"hair_ornament": String(preset.get("hair_ornament", "hair_ornament_none")),
		"eyes": String(preset.get("eyes", "eyes_almond")),
		"brows": String(preset.get("brows", "brow_soft")),
		"nose": String(preset.get("nose", "nose_line")),
		"mouth": String(preset.get("mouth", "mouth_neutral")),
		"beard": String(preset.get("beard", "beard_none")),
		"face_decal": String(preset.get("face_decal", "decal_none")),
		"expression_fx": String(preset.get("expression_fx", "fx_none")),
		"decal": String(preset.get("decal", "decal_none")),
		"back_item": String(preset.get("back_item", "back_none")),
		"hand_prop": String(preset.get("hand_prop", "prop_none")),
		"shoes": "",
	}
	var foot_id := String(preset.get("foot", "foot_cloth"))
	slots["foot_L"] = foot_id
	slots["foot_R"] = foot_id
	slots["thigh_L"] = "thigh_normal"
	slots["thigh_R"] = "thigh_normal"
	slots["knee_L"] = "knee_normal"
	slots["knee_R"] = "knee_normal"
	slots["shin_L"] = "shin_normal"
	slots["shin_R"] = "shin_normal"
	slots["ankle_L"] = "ankle_normal"
	slots["ankle_R"] = "ankle_normal"
	# 体型与母版联动：壮实角色默认结实肢体，清瘦角色默认纤细肢体
	var params: Dictionary = preset.get("params", {})
	if float(params.get("arm_width", 1.0)) >= 1.06:
		slots["upper_arm_L"] = "upper_arm_sturdy"
		slots["upper_arm_R"] = "upper_arm_sturdy"
	else:
		slots["upper_arm_L"] = "upper_arm_normal"
		slots["upper_arm_R"] = "upper_arm_normal"
	slots["forearm_L"] = "forearm_normal"
	slots["forearm_R"] = "forearm_normal"
	var legw := float(params.get("leg_width", 1.0))
	var thigh_id := "thigh_strong" if legw >= 1.05 else ("thigh_slim" if legw <= 0.94 else "thigh_normal")
	var shin_id := "shin_strong" if legw >= 1.05 else ("shin_slim" if legw <= 0.94 else "shin_normal")
	slots["thigh_L"] = thigh_id
	slots["thigh_R"] = thigh_id
	slots["shin_L"] = shin_id
	slots["shin_R"] = shin_id
	var hsz := float(params.get("hand_size", 1.0))
	var hand_id := "hand_broad" if hsz >= 1.04 else ("hand_small" if hsz <= 0.97 else "hand_relaxed")
	slots["hand_L"] = hand_id
	slots["hand_R"] = hand_id
	if age == "child":
		slots["beard"] = "beard_none"
		slots["hand_prop"] = "prop_none"
	slots["shoes"] = foot_id
	return expand_slots(slots, arch)


static func expand_slots(slots: Dictionary, archetype: String = "") -> Dictionary:
	_ensure_loaded()
	var out: Dictionary = slots.duplicate(true)
	# 腿/臂/脸左右缺失时从单侧或默认补齐
	var defaults := {
		"thigh_L": "thigh_normal", "thigh_R": "thigh_normal", "knee_L": "knee_normal", "knee_R": "knee_normal",
		"shin_L": "shin_normal", "shin_R": "shin_normal", "ankle_L": "ankle_normal", "ankle_R": "ankle_normal",
		"foot_L": "foot_cloth", "foot_R": "foot_cloth",
		"upper_arm_L": "upper_arm_normal", "upper_arm_R": "upper_arm_normal",
		"forearm_L": "forearm_normal", "forearm_R": "forearm_normal",
		"hand_L": "hand_relaxed", "hand_R": "hand_relaxed",
		"eyes": "eyes_almond", "brows": "brow_soft", "nose": "nose_line", "mouth": "mouth_neutral",
		"beard": "beard_none", "face_decal": "decal_none", "expression_fx": "fx_none",
		"hair": "hair_low_bun", "hat": "hat_none", "hair_ornament": "hair_ornament_none",
		"outfit": "outfit_farmer", "outerwear": "outer_none", "lower": "lower_trousers",
		"legwear": "legwear_none", "apron": "apron_none", "back_item": "back_none",
		"hand_prop": "prop_none", "decal": "decal_none",
	}
	for k in defaults.keys():
		if not out.has(k) or String(out[k]) == "":
			out[k] = defaults[k]
	# 左右部件若只填一边，另一侧跟随
	for base in ["thigh", "knee", "shin", "ankle", "foot", "upper_arm", "forearm", "hand", "shoulder", "elbow", "wrist"]:
		var bs := String(base)
		var l: String = bs + "_L"
		var r: String = bs + "_R"
		if out.has(l) and String(out[l]) != "" and (not out.has(r) or String(out[r]) == ""):
			out[r] = out[l]
		elif out.has(r) and String(out[r]) != "" and (not out.has(l) or String(out[l]) == ""):
			out[l] = out[r]
	# 自动派生槽位（左右共用族名对应的自动占位件为 auto__<族名>）
	for slot in ARM_SLOTS:
		if not out.has(slot) or String(out[slot]) == "":
			out[slot] = "auto__" + _base_slot(String(slot))
	for slot in BODY_SLOTS:
		out[slot] = "auto__" + String(slot)
	for slot in ["head_base", "neck", "ear_L", "ear_R", "eye_white_L", "eye_white_R", "iris_L", "iris_R",
		"pupil_L", "pupil_R", "eye_highlight_L", "eye_highlight_R", "eyelid_upper_L", "eyelid_upper_R",
		"eyelid_lower_L", "eyelid_lower_R", "eyelash_L", "eyelash_R", "mouth_upper", "mouth_lower", "mouth_inner"]:
		out[slot] = "auto__" + _base_slot(String(slot))
	var hair_style := String(out.get("hair", "hair_low_bun"))
	for slot in ["hair_back", "hair_front", "hair_top"]:
		out[slot] = slot + "__" + hair_style
	var outfit_style := String(out.get("outfit", "outfit_farmer"))
	for slot in ["inner_collar", "top", "sleeves", "cuffs", "belt", "skirt_hem", "socks", "waist_item"]:
		out[slot] = slot + "__" + outfit_style
	out["shoes"] = String(out.get("foot_L", "foot_cloth"))
	if not out.has("shoulder_base"):
		out["shoulder_base"] = "auto__shoulder_base"
	# 补齐所有验收槽位，避免字典缺键
	for slot in REQUIRED_SLOTS:
		if not out.has(slot) or String(out[slot]) == "":
			var base := _base_slot(String(slot))
			out[slot] = "auto__" + base
	return out


static func slot_value_style(slots: Dictionary, slot: String) -> String:
	var pid := String(slots.get(slot, ""))
	var p := get_part(pid)
	if p.is_empty():
		return ""
	return String(p.get("style", ""))


static func slot_part_attr(slots: Dictionary, slot: String, key: String, default_value: Variant = null) -> Variant:
	var pid := String(slots.get(slot, ""))
	var p := get_part(pid)
	if p.is_empty():
		return default_value
	var attrs: Dictionary = p.get("attrs", {})
	return attrs.get(key, default_value)


static func reset_cache() -> void:
	_loaded = false
	_parts.clear()
	_ordered_ids.clear()