extends RefCounted
## 随机人物工坊 · 部件兼容规则与冲突说明

const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")

const HAT_BLOCKS_HAIR := {
	"hat_douli": ["hair_high_bun"],
	"hat_straw": ["hair_high_bun"],
	"hat_headwrap": ["hair_high_bun"],
	"hat_scholar_scarf": ["hair_high_bun", "hair_long"],
}
const ALL_DIRECTIONS: Array = ["down", "up", "left", "right"]


static func _required_views(part: Dictionary, slot: String = "") -> Array:
	var pslot := String(part.get("slot", "")) if slot == "" else slot
	# 五官/胡须/面部贴花在背面被头发/头部挡住，本来就不绘制，只要求三向
	var face_only := ["eyes", "brows", "nose", "mouth", "beard", "face_decal", "expression_fx"]
	if pslot in face_only or pslot in ["ear", "eye_white", "iris", "pupil", "eye_highlight", "eyelid_upper", "eyelid_lower", "eyelash", "mouth_upper", "mouth_lower", "mouth_inner"]:
		return ["down", "left", "right"]
	return ALL_DIRECTIONS


static func check_views(part: Dictionary, slot: String = "") -> String:
	var views: Variant = part.get("views", [])
	for d in _required_views(part, slot):
		if not (views is Array) or not (d in views):
			return "部件 %s 缺少方向 %s" % [String(part.get("id", "?")), d]
	return ""


static func explain_slot_conflict(slots: Dictionary, archetype: String, slot: String, candidate_id: String) -> String:
	var part := PartLibrary.get_part(candidate_id)
	if part.is_empty():
		return "部件不存在：%s" % candidate_id
	var slot_ok := _part_fits_slot(part, slot)
	if not slot_ok:
		return "%s 不能装到 %s 槽" % [part.get("name", candidate_id), PartLibrary.slot_label(slot)]
	var v_err := check_views(part, slot)
	if v_err != "":
		return v_err
	if not bool(part.get("mirror_safe", true)) and candidate_id == "auto":
		return "左右不对称部件必须分别指定左/右素材"
	var blocked: Variant = part.get("blocked_archetypes", [])
	if blocked is Array and archetype in blocked:
		return "母版「%s」不能使用 %s（%s）" % [archetype, String(part.get("name", candidate_id)), _archetype_reason(part)]
	var allowed: Variant = part.get("allowed_archetypes", [])
	if allowed is Array and allowed.size() > 0 and archetype != "" and not (archetype in allowed):
		return "%s 只适用于：%s" % [String(part.get("name", candidate_id)), ", ".join(allowed)]
	var trial: Dictionary = slots.duplicate(true)
	trial[slot] = candidate_id
	# 换鞋时保持双脚本一致；换发型时同步派生层
	if slot == "foot_L" or slot == "foot_R":
		trial["foot_L"] = candidate_id
		trial["foot_R"] = candidate_id
		trial["shoes"] = candidate_id
	if slot == "hair":
		for sub in ["hair_back", "hair_front", "hair_top"]:
			trial[sub] = sub + "__" + candidate_id
	var errs := check_slots(trial, archetype)
	for e in errs:
		return String(e)
	return ""


static func _archetype_reason(part: Dictionary) -> String:
	if String(part.get("slot", "")) == "beard":
		return "儿童禁用胡须"
	return "角色身份限制"


static func _part_fits_slot(part: Dictionary, slot: String) -> bool:
	var pslot := String(part.get("slot", ""))
	if pslot == slot:
		return true
	if pslot == PartLibrary.base_slot(slot):
		return true
	# 派生衣片/发片：只接受与主件匹配的派生部件
	if slot in ["hair_back", "hair_front", "hair_top", "inner_collar", "top", "sleeves", "cuffs", "belt", "skirt_hem", "socks", "waist_item"]:
		var pid := String(part.get("id", ""))
		return pid.begins_with(slot + "__")
	return false


static func check_slots(slots: Dictionary, archetype: String = "") -> Array:
	var errs: Array = []
	# 关键槽位必须有部件
	for slot in ["hair", "hat", "eyes", "brows", "nose", "mouth", "beard", "outfit", "outerwear", "lower", "legwear", "foot_L", "foot_R", "hand_prop", "back_item"]:
		if not slots.has(slot) or String(slots[slot]) == "":
			errs.append("缺少槽位：%s" % slot)
	# 腿部 10 槽都要存在
	for slot in PartLibrary.LEG_SLOTS:
		if not slots.has(slot) or String(slots[slot]) == "":
			errs.append("缺少腿部槽位：%s" % slot)
	var hair := String(slots.get("hair", ""))
	var hat := String(slots.get("hat", ""))
	if HAT_BLOCKS_HAIR.has(hat) and hair in HAT_BLOCKS_HAIR[hat]:
		errs.append("%s 不能配 %s（发髻/发型会顶到帽子里）" % [_part_name(hat), _part_name(hair)])
	var outer := String(slots.get("outerwear", ""))
	var back := String(slots.get("back_item", ""))
	if outer == "outer_cape" and back != "back_none":
		errs.append("短披风与背挂 %s 冲突（背后空间打架）" % _part_name(back))
	var beard := String(slots.get("beard", "beard_none"))
	if beard != "beard_none":
		var bp := PartLibrary.get_part(beard)
		var blocked: Variant = bp.get("blocked_archetypes", [])
		if blocked is Array and archetype in blocked:
			errs.append("儿童禁用胡须：%s" % _part_name(beard))
	if hair == "hair_bald":
		var orn := String(slots.get("hair_ornament", "hair_ornament_none"))
		if orn != "hair_ornament_none":
			errs.append("光头/稀疏发型不能插 %s（没有可固定的头发）" % _part_name(orn))
	# 手持道具只能出现在允许的角色身份中
	var prop := String(slots.get("hand_prop", "prop_none"))
	if prop != "prop_none":
		var pp := PartLibrary.get_part(prop)
		var allowed: Variant = pp.get("allowed_archetypes", [])
		if allowed is Array and allowed.size() > 0 and archetype != "" and not (archetype in allowed):
			errs.append("%s 只适用于：%s" % [_part_name(prop), ", ".join(allowed)])
	# 腿/手左右必须各自有部件，且允许不同
	for slot in ["foot_L", "foot_R", "thigh_L", "thigh_R", "hand_L", "hand_R"]:
		var pid := String(slots.get(slot, ""))
		if pid == "" or not PartLibrary.has_part(pid) and not slots.has(slot):
			errs.append("槽位 %s 非法部件：%s" % [slot, pid])
	# 校验核心可见部件的方向覆盖
	for slot in ["hair", "hat", "eyes", "brows", "nose", "mouth", "outfit", "lower", "hand_prop"]:
		var pid := String(slots.get(slot, ""))
		if pid != "" and PartLibrary.has_part(pid):
			var ve := check_views(PartLibrary.get_part(pid), slot)
			if ve != "":
				errs.append(ve)
	return errs


static func _part_name(id: String) -> String:
	var p := PartLibrary.get_part(id)
	if p.is_empty():
		return id
	return String(p.get("name", id))


static func is_valid(slots: Dictionary, archetype: String = "") -> bool:
	return check_slots(slots, archetype).is_empty()