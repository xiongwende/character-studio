extends RefCounted
## 随机人物工坊 R1 · 随机/换一批/母版切换生成器
## 确定性：所有随机都从 seed / batch_index / 字段名 / 尝试次数 哈希派生；
## 锁定项保持原值，未锁定项重抽；随机永不抽到硬区间，只抽默认区间并做完整校验重试。

const ParamSchema := preload("res://addons/character_studio/paperdoll/spec/param_schema.gd")
const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const CompatRules := preload("res://addons/character_studio/paperdoll/parts/compat_rules.gd")
const Guard := preload("res://addons/character_studio/paperdoll/formula/guard.gd")
const PaletteFormula := preload("res://addons/character_studio/paperdoll/formula/palette_formula.gd")

const MAX_ATTEMPTS := 28

static var last_attempts: int = 0
static var last_errors: Array = []


static func make_seed_int(text: String) -> int:
	return text.sha256_text().substr(0, 15).hex_to_int()


static func _seed_for(seed_value: int, batch: int, key: String, attempt: int = 0) -> int:
	return make_seed_int("%d|%d|%s|%d" % [seed_value, batch, key, attempt])


static func _rng_for(seed_value: int, batch: int, key: String, attempt: int = 0) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed_for(seed_value, batch, key, attempt)
	return rng


static func _tri(rng: RandomNumberGenerator) -> float:
	return rng.randf() + rng.randf() - 1.0


static func sample_params(preset: Dictionary, seed_value: int, batch: int, locked_params: Array, prev_params: Dictionary, attempt: int) -> Dictionary:
	var params := ParamSchema.new_defaults()
	var preset_params: Dictionary = preset.get("params", {})
	for k in preset_params.keys():
		var pid := String(k)
		if ParamSchema.has_param(pid):
			params[pid] = float(preset_params[k])
	var ranges_raw: Variant = preset.get("ranges", {})
	var ranges: Dictionary = ranges_raw if ranges_raw is Dictionary else {}
	for id in ParamSchema.all_ids():
		var pid := String(id)
		if pid in locked_params and prev_params.has(pid):
			params[pid] = float(prev_params[pid])
			continue
		var s: Dictionary = ParamSchema.get_spec(pid)
		var lo := float(s["soft_min"])
		var hi := float(s["soft_max"])
		if ranges.has(pid) and ranges[pid] is Array and (ranges[pid] as Array).size() == 2:
			var rg: Array = ranges[pid]
			lo = maxf(lo, float(rg[0]))
			hi = minf(hi, float(rg[1]))
		if hi < lo:
			lo = float(s["soft_min"])
			hi = float(s["soft_max"])
		var center := float(preset_params.get(pid, params.get(pid, float(s["default"]))))
		center = clampf(center, lo, hi)
		var rng := _rng_for(seed_value, batch, "param:" + pid, attempt)
		var spread := (hi - lo) * 0.36
		var val := center + _tri(rng) * spread
		# palette_variation 在母版已给 0 附近时偏向小浮动，但每次仍可能有变化
		val = clampf(val, lo, hi)
		params[pid] = val
	return params


static func _apply_slot(slots: Dictionary, slot: String, part_id: String) -> void:
	slots[slot] = part_id
	if slot == "hair":
		for sub in ["hair_back", "hair_front", "hair_top"]:
			slots[sub] = sub + "__" + part_id
	if slot == "outfit":
		for sub in ["inner_collar", "top", "sleeves", "cuffs", "belt", "skirt_hem", "socks", "waist_item"]:
			slots[sub] = sub + "__" + part_id
	if slot == "foot_L":
		slots["shoes"] = part_id


static func _pick_slot(slots: Dictionary, slot: String, arch: String, preferred: String, seed_value: int, batch: int, attempt: int, vary_chance: float, force_other: bool = false) -> String:
	var cands := PartLibrary.candidates_for_slot(slot, arch)
	if cands.is_empty():
		return preferred
	if preferred == "" or not (preferred in cands):
		preferred = String(cands[0])
	var rng := _rng_for(seed_value, batch, "slot:" + slot, attempt)
	if not force_other and rng.randf() > vary_chance:
		# 保持偏好，但确认兼容；不兼容时继续挑可用的
		if preferred != "" and CompatRules.explain_slot_conflict(slots, arch, slot, preferred) == "":
			return preferred
	# 打乱候选顺序，偏好项有额外权重（先放前面，但 force_other 时排除）
	var pool: Array = cands.duplicate()
	var pick := ""
	if force_other and pool.size() > 1:
		pool.erase(preferred)
	# 用 RNG 做确定性洗牌
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	for cand in pool:
		var cid := String(cand)
		if CompatRules.explain_slot_conflict(slots, arch, slot, cid) == "":
			pick = cid
			break
	if pick == "":
		# 偏好项可能是唯一兼容项
		if CompatRules.explain_slot_conflict(slots, arch, slot, preferred) == "":
			pick = preferred
	return pick if pick != "" else preferred


static func build_slots(preset: Dictionary, seed_value: int, batch: int, arch: String, locked_slots: Array, prev_slots: Dictionary, attempt: int) -> Dictionary:
	var slots := PartLibrary.default_slots_for_preset(preset)
	# 1) 先继承锁定槽位（若与新母版/其他槽位冲突，则跳过，避免锁死非法组合）
	for slot in locked_slots:
		var s := String(slot)
		if s == "hair_back" or s == "hair_front" or s == "hair_top" or s.begins_with("inner_") or s in ["top", "sleeves", "cuffs", "belt", "skirt_hem", "socks", "waist_item", "shoes"]:
			continue
		if not prev_slots.has(s):
			continue
		var val := String(prev_slots[s])
		var reason := CompatRules.explain_slot_conflict(slots, arch, s, val)
		if reason == "":
			_apply_slot(slots, s, val)
	# 2) 发型先于帽子决定，避免帽子随机到与锁定发型冲突
	var preset_hair := String(preset.get("hair", "hair_low_bun"))
	if "hair" in locked_slots and prev_slots.has("hair"):
		_apply_slot(slots, "hair", String(prev_slots["hair"]))
	else:
		var h := _pick_slot(slots, "hair", arch, preset_hair, seed_value, batch, attempt, 0.18)
		_apply_slot(slots, "hair", h)
	if "hair_ornament" in locked_slots and prev_slots.has("hair_ornament"):
		_apply_slot(slots, "hair_ornament", String(prev_slots["hair_ornament"]))
	else:
		var ho := _pick_slot(slots, "hair_ornament", arch, String(slots.get("hair_ornament", "hair_ornament_none")), seed_value, batch, attempt, 0.20)
		_apply_slot(slots, "hair_ornament", ho)
	if "hat" in locked_slots and prev_slots.has("hat"):
		var locked_hat := String(prev_slots["hat"])
		if CompatRules.explain_slot_conflict(slots, arch, "hat", locked_hat) == "":
			_apply_slot(slots, "hat", locked_hat)
		# 锁定帽子与当前发型冲突：换一个兼容同顶帽子的发型（不破坏帽子锁定）
		else:
			var hair_cands := PartLibrary.candidates_for_slot("hair", arch)
			var fixed_hair := ""
			for hc in hair_cands:
				var trial_slots := slots.duplicate(true)
				_apply_slot(trial_slots, "hair", String(hc))
				if CompatRules.explain_slot_conflict(trial_slots, arch, "hat", locked_hat) == "":
					fixed_hair = String(hc)
					break
			if fixed_hair != "":
				_apply_slot(slots, "hair", fixed_hair)
				_apply_slot(slots, "hat", locked_hat)
	else:
		var ht := _pick_slot(slots, "hat", arch, String(preset.get("hat", "hat_none")), seed_value, batch, attempt, 0.22)
		_apply_slot(slots, "hat", ht)
	# 3) 其余主槽位
	var main_slots := [
		["eyes", 0.22], ["brows", 0.22], ["nose", 0.18], ["mouth", 0.20], ["beard", 0.16],
		["face_decal", 0.14], ["expression_fx", 0.16], ["decal", 0.28],
		["outfit", 0.0], ["outerwear", 0.22], ["lower", 0.20], ["legwear", 0.18],
		["apron", 0.16], ["back_item", 0.20], ["hand_prop", 0.18],
	]
	for item in main_slots:
		var slot := String(item[0])
		var vary := float(item[1])
		if slot in locked_slots and prev_slots.has(slot):
			var lv := String(prev_slots[slot])
			if CompatRules.explain_slot_conflict(slots, arch, slot, lv) == "":
				_apply_slot(slots, slot, lv)
			continue
		var pref := String(preset.get(slot, slots.get(slot, "")))
		var chosen := _pick_slot(slots, slot, arch, pref, seed_value, batch, attempt, vary)
		if chosen != "":
			_apply_slot(slots, slot, chosen)
	# 4) 腿 10 槽、臂 6 槽（左右独立）
	var pair_slots := [
		["thigh_L", 0.22], ["thigh_R", 0.28], ["knee_L", 0.12], ["knee_R", 0.12],
		["shin_L", 0.20], ["shin_R", 0.26], ["ankle_L", 0.12], ["ankle_R", 0.12],
		["foot_L", 0.16], ["foot_R", 0.28],
		["upper_arm_L", 0.16], ["upper_arm_R", 0.22], ["forearm_L", 0.10], ["forearm_R", 0.10],
		["hand_L", 0.18], ["hand_R", 0.24],
	]
	for item2 in pair_slots:
		var slot2 := String(item2[0])
		var vary2 := float(item2[1])
		if slot2 in locked_slots and prev_slots.has(slot2):
			var lv2 := String(prev_slots[slot2])
			if CompatRules.explain_slot_conflict(slots, arch, slot2, lv2) == "":
				_apply_slot(slots, slot2, lv2)
			continue
		var pref2 := String(slots.get(slot2, ""))
		var chosen2 := _pick_slot(slots, slot2, arch, pref2, seed_value, batch, attempt, vary2)
		if chosen2 != "":
			_apply_slot(slots, slot2, chosen2)
	# 保持鞋派生槽一致
	slots["shoes"] = String(slots.get("foot_L", "foot_cloth"))
	return PartLibrary.expand_slots(slots, arch)


static func pick_archetype(seed_value: int, batch: int) -> String:
	var ids := LibraryData.get_preset_ids()
	if ids.is_empty():
		return "clean_youth"
	var rng := _rng_for(seed_value, batch, "archetype", 0)
	return String(ids[rng.randi_range(0, ids.size() - 1)])


static func make_random_spec(seed_value: int = 0, archetype_id: String = "random", batch: int = 0, prev: Dictionary = {}, batch_mode: bool = false) -> Dictionary:
	last_attempts = 0
	last_errors.clear()
	if seed_value <= 0:
		seed_value = int(Time.get_unix_time_from_system()) & 0x7fffffff
		if seed_value <= 0:
			seed_value = 1
	var arch := archetype_id
	var palette_id := ""
	var guard_on := true
	var unlocked: Array = []
	var lock_params: Array = []
	var lock_slots: Array = []
	var prev_params := {}
	var prev_slots := {}
	if not prev.is_empty():
		var pnorm := CharacterSpec.normalize(prev)
		prev_params = pnorm["params"]
		prev_slots = pnorm["slots"]
		guard_on = bool(pnorm.get("guard_default", true))
		unlocked = pnorm.get("unlocked", []).duplicate()
		var locks: Dictionary = pnorm.get("locks", {})
		lock_params = locks.get("params", []).duplicate()
		lock_slots = locks.get("slots", []).duplicate()
		if batch_mode:
			seed_value = int(pnorm.get("seed", seed_value))
			batch = int(pnorm.get("batch_index", 0)) + 1
			if arch == "random" or arch == "":
				arch = String(pnorm.get("archetype", "clean_youth"))
			palette_id = String(pnorm.get("palette", ""))
	if arch == "random" or arch == "":
		arch = pick_archetype(seed_value, batch)
	var preset := LibraryData.get_preset(arch)
	if preset.is_empty():
		var ids := LibraryData.get_preset_ids()
		arch = String(ids[0]) if ids.size() > 0 else "clean_youth"
		preset = LibraryData.get_preset(arch)
	if palette_id == "" or LibraryData.get_palette(palette_id).is_empty():
		palette_id = String(preset.get("palette", "qinghe"))
		if LibraryData.get_palette(palette_id).is_empty():
			var pals := LibraryData.get_palette_ids()
			palette_id = String(pals[0]) if pals.size() > 0 else "qinghe"

	var best_spec := {}
	var best_score := -1
	for attempt in range(MAX_ATTEMPTS):
		last_attempts = attempt + 1
		var params := sample_params(preset, seed_value, batch, lock_params, prev_params, attempt)
		var slots := build_slots(preset, seed_value, batch, arch, lock_slots, prev_slots, attempt)
		var cand := CharacterSpec.normalize({
			"schema": CharacterSpec.SCHEMA_VERSION,
			"ruleset_version": ParamSchema.RULESET_VERSION,
			"seed": seed_value,
			"batch_index": batch,
			"archetype": arch,
			"palette": palette_id,
			"guard_default": guard_on,
			"unlocked": unlocked.duplicate(),
			"locks": {"params": lock_params.duplicate(), "slots": lock_slots.duplicate()},
			"params": params,
			"slots": slots,
		})
		# 若某锁定参数在归一化时被默认区间夹回，说明旧值不在当前允许范围，属于预期保护
		var res := Guard.validate(cand)
		if bool(res["strict_ok"]):
			return cand
		var score := -int(res["hard_errors"].size()) * 10 - int(res["soft_errors"].size())
		if score > best_score:
			best_score = score
			best_spec = cand
		last_errors = res["hard_errors"] + res["soft_errors"]
	# 理论上不会到这里：若到达则返回最接近通过的结果（仍保留校验结果供外部判断）
	if not best_spec.is_empty():
		best_spec["batch_index"] = batch
		return best_spec
	# 极端兜底：用母版默认值
	return CharacterSpec.blank(arch, seed_value, batch, palette_id)


static func change_batch(prev: Dictionary) -> Dictionary:
	return make_random_spec(int(prev.get("seed", 0)), String(prev.get("archetype", "clean_youth")), int(prev.get("batch_index", 0)) + 1, prev, true)


static func apply_archetype(prev: Dictionary, preset_id: String) -> Dictionary:
	var seed_value := int(prev.get("seed", 1))
	var batch := int(prev.get("batch_index", 0))
	return make_random_spec(seed_value, preset_id, batch, prev, false)


static func new_random(archetype_id: String = "random", seed_value: int = 0) -> Dictionary:
	return make_random_spec(seed_value, archetype_id, 0, {}, false)


static func make_from_preset(preset_id: String, seed_value: int = 1, batch: int = 0) -> Dictionary:
	return make_random_spec(seed_value, preset_id, batch, {}, false)