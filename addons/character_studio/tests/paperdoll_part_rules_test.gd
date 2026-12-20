extends SceneTree
## 随机人物工坊 R1 · 部件库与兼容规则验收测试
## 用法：godot --headless --path <工程根> --script res://addons/character_studio/tests/paperdoll_part_rules_test.gd

const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const CompatRules := preload("res://addons/character_studio/paperdoll/parts/compat_rules.gd")

const OUT := "res://build/stage_studio/paperdoll_test/r1"
const REPORT := "res://build/stage_studio/paperdoll_test/r1/paperdoll_part_rules_report.txt"
const EDITABLE_SLOTS: Array = [
	"thigh_L", "thigh_R", "knee_L", "knee_R", "shin_L", "shin_R", "ankle_L", "ankle_R", "foot_L", "foot_R",
	"upper_arm_L", "upper_arm_R", "forearm_L", "forearm_R", "hand_L", "hand_R",
	"hair", "hat", "hair_ornament", "eyes", "brows", "nose", "mouth", "beard", "face_decal", "expression_fx",
	"outfit", "outerwear", "lower", "legwear", "apron", "decal", "back_item", "hand_prop",
]
var _lines: Array[String] = []
var _pass := 0
var _fail := 0


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	_lines.append(s)
	print("[pd_rules] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _run() -> void:
	_test_registry()
	_test_catalog_meta()
	_test_candidates()
	_test_conflicts()
	_test_presets_clean()
	_finish()


func _test_registry() -> void:
	_log("=== 1. 槽位登记表 ===")
	var req := PartLibrary.required_slots()
	_check(req.size() == PartLibrary.REQUIRED_SLOTS.size() and req.size() >= 70, "完整槽位登记表存在", "共 %d 个验收/派生槽" % req.size())
	var leg_in_req := true
	for s in PartLibrary.LEG_SLOTS:
		if not (String(s) in req):
			leg_in_req = false
	_check(leg_in_req, "腿部 5 段×左右共 10 槽全部在完整槽位表内", str(PartLibrary.LEG_SLOTS))
	_check(PartLibrary.LEG_SLOTS.size() == 10, "腿部槽位常量正好 10 项")
	# 扩展后的槽位表覆盖全部 REQUIRED_SLOTS
	var spec := CharacterSpec.blank("clean_youth", 20261220, 0)
	var ex: Dictionary = spec["slots"]
	var missing: Array = []
	for s2 in req:
		if not ex.has(String(s2)) or String(ex[String(s2)]) == "":
			missing.append(s2)
	_check(missing.is_empty(), "扩展槽位表对空白底模补齐全部槽位（无缺键/空值）", str(missing.slice(0, 6)))
	_check(ex.has("shoes") and String(ex["shoes"]) == String(ex["foot_L"]), "派生展示槽 shoes 与 foot_L 一致")
	_check(String(ex["hair_top"]) == "hair_top__" + String(ex["hair"]), "派生发片 hair_top 跟随主发型", String(ex["hair_top"]))
	_check(String(ex["top"]) == "top__" + String(ex["outfit"]), "派生衣片 top 跟随主衣服", String(ex["top"]))
	# 左右腿槽在槽组 legs 里
	var groups := PartLibrary.slot_groups()
	_check(groups.has("legs") and (groups["legs"] as Array).size() == 10, "槽组分法 legs 含 10 个腿部槽")
	_check(PartLibrary.slot_label("thigh_L") == "大腿·左" and PartLibrary.slot_label("foot_R") == "脚·右", "腿部槽位中英文标签正确")


func _test_catalog_meta() -> void:
	_log("=== 2. 部件库元数据完整性 ===")
	var ids := PartLibrary.ordered_ids()
	var seen := {}
	var dup: Array = []
	var bad: Array = []
	var non_auto := 0
	for pid_v in ids:
		var pid := String(pid_v)
		if seen.has(pid):
			dup.append(pid)
		seen[pid] = true
		var p := PartLibrary.get_part(pid)
		if String(p.get("slot", "")) == "" or String(p.get("name", "")) == "" or String(p.get("layer", "")) == "":
			bad.append(pid + ":缺字段")
		if not bool(p.get("auto", false)) and not bool(p.get("derived", false)):
			non_auto += 1
			var ve := CompatRules.check_views(p, String(p.get("slot", "")))
			if ve != "":
				bad.append(ve)
	_check(dup.is_empty(), "部件 id 无重复", str(dup.slice(0, 5)))
	_check(bad.is_empty(), "所有可见部件都有 slot/name/layer 且方向视图齐全", str(bad.slice(0, 5)))
	_check(non_auto == 94, "首期可见主件 94 件（v2.8 92 + v2.9 表情槽 fx_sweat/fx_anger；另有发片/衣片/自动占位派生件）", "主件=%d total=%d" % [non_auto, ids.size()])
	_check(ids.size() == 173, "登记部件总数 173 件（v2.9 新增 2 个表情槽）", str(ids.size()))
	var face_only_ok := true
	for pid2 in ["eyes_almond", "brow_soft", "nose_line", "mouth_smile", "beard_full"]:
		var fp := PartLibrary.get_part(pid2)
		if fp.is_empty() or CompatRules.check_views(fp, String(fp.get("slot", ""))) != "":
			face_only_ok = false
	var broken_face := {"id": "x", "slot": "eyes", "views": ["down", "left"]}
	if CompatRules.check_views(broken_face, "eyes") == "":
		face_only_ok = false
	_check(face_only_ok, "五官类部件只要求三向（背面不画五官），缺右侧则报缺方向")
	var bad_fit: Array = []
	for pid3 in ids:
		var p3 := PartLibrary.get_part(String(pid3))
		if bool(p3.get("auto", false)) or bool(p3.get("derived", false)):
			continue
		var pslot := String(p3.get("slot", ""))
		if not pslot in PartLibrary.MIRRORED_BASES:
			var cands := PartLibrary.candidates_for_slot(pslot, "", false)
			if not (String(pid3) in cands):
				bad_fit.append("%s 不在槽 %s 的候选表" % [pid3, pslot])
	_check(bad_fit.is_empty(), "每个主件都能在自身基础槽位的候选列表里查到", str(bad_fit.slice(0, 5)))


func _test_candidates() -> void:
	_log("=== 3. 候选列表与身份过滤 ===")
	var empty_slots: Array = []
	for sl in EDITABLE_SLOTS:
		var c := PartLibrary.candidates_for_slot(String(sl), "clean_youth", false)
		if c.is_empty():
			empty_slots.append(sl)
	_check(empty_slots.is_empty(), "34 个可编辑槽位对 clean_youth 都至少有 1 个候选", str(empty_slots))
	var all_no_auto := true
	for sl2 in EDITABLE_SLOTS:
		for cid in PartLibrary.candidates_for_slot(String(sl2), "", false):
			if bool(PartLibrary.get_part(String(cid)).get("auto", false)):
				all_no_auto = false
	_check(all_no_auto, "候选列表默认不含自动占位部件")
	var child_parts := PartLibrary.candidates_for_slot("beard", "child", false)
	_check(child_parts.size() == 1 and String(child_parts[0]) == "beard_none", "儿童（child）胡须候选只有 beard_none", str(child_parts))
	var adult_parts := PartLibrary.candidates_for_slot("beard", "elder", false)
	_check(adult_parts.size() >= 5, "elder 胡须候选含全部 5 种", str(adult_parts))
	var youth_props := PartLibrary.candidates_for_slot("hand_prop", "clean_youth", false)
	var early_props := PartLibrary.candidates_for_slot("hand_prop", "elder", false)
	_check(not ("prop_hoe" in youth_props) and not ("prop_cane" in youth_props), "clean_youth 不出现 锄头/拐杖（身份过滤）", str(youth_props))
	_check("prop_cane" in early_props and not ("prop_hoe" in early_props), "elder 只出现拐杖、不出现锄头", str(early_props))
	var prof_props := PartLibrary.candidates_for_slot("hand_prop", "tall_scholar", false)
	_check("prop_book" in prof_props and not ("prop_basket" in prof_props), "tall_scholar 只出现书卷、不出现提篮", str(prof_props))
	var arch_mismatch: Array = []
	for arch in LibraryData.get_preset_ids():
		for sl3 in EDITABLE_SLOTS:
			for c3 in PartLibrary.candidates_for_slot(String(sl3), String(arch), false):
				var reason := CompatRules.explain_slot_conflict(CharacterSpec.blank(String(arch), 1, 0)["slots"], String(arch), String(sl3), String(c3))
				if reason.find("不能使用") >= 0 or reason.find("只适用于") >= 0:
					arch_mismatch.append("%s/%s/%s:%s" % [arch, sl3, c3, reason])
	_check(arch_mismatch.is_empty(), "候选列表已预先排除身份不符部件（explain_slot_conflict 不再报身份冲突）", str(arch_mismatch.slice(0, 4)))


func _base_slots() -> Dictionary:
	return CharacterSpec.blank("clean_youth", 20261220, 0)["slots"].duplicate(true)


func _test_conflicts() -> void:
	_log("=== 4. 兼容规则与冲突说明 ===")
	# 斗笠 × 高发髻
	var s := _base_slots()
	s["hat"] = "hat_douli"
	s["hair"] = "hair_high_bun"
	_check(not CompatRules.is_valid(s, "clean_youth"), "斗笠 + 高发髻 → 判为冲突")
	_check(int(CompatRules.check_slots(s, "clean_youth").size()) >= 1 and String(CompatRules.check_slots(s, "clean_youth")[0]).find("发髻") >= 0, "冲突说明解释原因（发髻顶到帽子）", str(CompatRules.check_slots(s, "clean_youth")))
	s["hair"] = "hair_low_bun"
	_check(CompatRules.is_valid(s, "clean_youth"), "斗笠 + 低发髻 → 合法")
	var r1 := CompatRules.explain_slot_conflict(s, "clean_youth", "hair", "hair_high_bun")
	_check(r1 != "" and (r1.find("不能配") >= 0 or r1.find("发髻") >= 0), "换发型时 explain_slot_conflict 阻止高发髻并说明原因", r1)
	var s_straw := _base_slots()
	s_straw["hat"] = "hat_straw"
	s_straw["hair"] = "hair_high_bun"
	_check(not CompatRules.is_valid(s_straw, "sturdy_farmer"), "草帽 + 高发髻 → 冲突")
	var s_scarf := _base_slots()
	s_scarf["hat"] = "hat_scholar_scarf"
	s_scarf["hair"] = "hair_long"
	_check(not CompatRules.is_valid(s_scarf, "tall_scholar"), "书生巾 + 长发 → 冲突")
	# 短披风 × 背篓
	var s2 := _base_slots()
	s2["outerwear"] = "outer_cape"
	s2["back_item"] = "back_basket"
	_check(not CompatRules.is_valid(s2, "clean_youth"), "短披风 + 背篓 → 冲突（背后空间打架）")
	_check(CompatRules.explain_slot_conflict(s2, "clean_youth", "back_item", "back_bundle").find("短披风") >= 0, "已有短披风时换背挂会提示冲突原因")
	var s_ok := _base_slots()
	s_ok["outerwear"] = "outer_vest"
	s_ok["back_item"] = "back_basket"
	_check(CompatRules.is_valid(s_ok, "clean_youth"), "坎肩 + 背篓 → 合法")
	# 儿童胡须
	var s3 := _base_slots()
	s3["beard"] = "beard_full"
	_check(not CompatRules.is_valid(s3, "child"), "儿童 + 络腮胡 → 冲突")
	var r3 := CompatRules.explain_slot_conflict(CharacterSpec.blank("child", 1, 0)["slots"], "child", "beard", "beard_full")
	_check(r3.find("只适用于") >= 0 or r3.find("不能使用") >= 0 or r3.find("儿童") >= 0, "儿童换胡须给出身份原因", r3)
	_check(CompatRules.is_valid(s3, "elder"), "老丈 + 络腮胡 → 合法")
	# 光头 × 发饰
	var s4 := _base_slots()
	s4["hair"] = "hair_bald"
	s4["hair_ornament"] = "hair_ornament_pin"
	_check(not CompatRules.is_valid(s4, "clean_youth"), "光头 + 发簪 → 冲突（没有可固定的头发）")
	var r4 := CompatRules.explain_slot_conflict(s4, "clean_youth", "hair_ornament", "hair_ornament_ribbon")
	_check(r4.find("光头") >= 0, "换发饰给出“光头不能插发饰”的原因", r4)
	# 拿锄头的身份规则
	var s5 := _base_slots()
	s5["hand_prop"] = "prop_hoe"
	_check(not CompatRules.is_valid(s5, "clean_youth"), "清瘦少年 + 锄头 → 冲突（身份限制）")
	_check(CompatRules.is_valid(s5, "sturdy_farmer"), "结实农夫 + 锄头 → 合法")
	# 槽族不匹配 / 部件不存在
	var s6 := _base_slots()
	var r6 := CompatRules.explain_slot_conflict(s6, "clean_youth", "thigh_L", "foot_boot")
	_check(r6.find("不能装到") >= 0, "把短靴装到大腿槽 → 报“不能装到”", r6)
	var r7 := CompatRules.explain_slot_conflict(s6, "clean_youth", "thigh_L", "no_such_part")
	_check(r7.find("部件不存在") >= 0, "不存在的部件 → 报“部件不存在”", r7)
	var r8 := CompatRules.explain_slot_conflict(s6, "clean_youth", "foot_L", "foot_boot")
	_check(r8 == "", "合法候选 → 无冲突", r8)
	# 缺少槽位
	var s7 := _base_slots()
	s7.erase("shin_L")
	var errs7 := CompatRules.check_slots(s7, "clean_youth")
	var has_leg_msg := false
	for e in errs7:
		if String(e).find("缺少腿部槽位") >= 0:
			has_leg_msg = true
	_check(has_leg_msg, "缺小腿槽 → check_slots 报“缺少腿部槽位”", str(errs7))
	var s8 := _base_slots()
	s8["hair"] = ""
	var errs8 := CompatRules.check_slots(s8, "clean_youth")
	var has_key_msg := false
	for e2 in errs8:
		if String(e2).find("缺少槽位") >= 0:
			has_key_msg = true
	_check(has_key_msg, "缺发型 → check_slots 报“缺少槽位”", str(errs8))


func _test_presets_clean() -> void:
	_log("=== 5. 八母版默认槽位全部通过部件兼容规则 ===")
	var bad: Array = []
	for pid in LibraryData.get_preset_ids():
		var arch := String(pid)
		var spec := CharacterSpec.blank(arch, 20261220, 0)
		var errs := CompatRules.check_slots(spec["slots"], arch)
		if not errs.is_empty():
			bad.append("%s:%s" % [arch, str(errs.slice(0, 2))])
	_check(bad.is_empty(), "8 母版默认搭配 check_slots 全部为空", str(bad))
	# 随机 50 种子也全部合法
	var rnd_bad: Array = []
	var CF := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
	for i in range(50):
		var spec2 := CF.make_random_spec(9000 + i * 37, "random", 0, {}, false)
		var e2 := CompatRules.check_slots(spec2["slots"], String(spec2["archetype"]))
		if not e2.is_empty():
			rnd_bad.append("%d:%s" % [9000 + i * 37, str(e2.slice(0, 2))])
	_check(rnd_bad.is_empty(), "50 个随机种子生成的槽位搭配全部通过兼容规则", str(rnd_bad.slice(0, 4)))


func _finish() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var tail := "=== SUMMARY paperdoll_part_rules_test: PASS=%d FAIL=%d ===" % [_pass, _fail]
	_lines.append(tail)
	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)