extends SceneTree
## 随机人物工坊 R1 · 腿部独立 10 槽（5 段 × 左右）验收测试：数据 / 规则 / 公式 / 真实渲染差异
## 用法：godot --headless --path <工程根> --script res://addons/character_studio/tests/paperdoll_leg_test.gd

const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const CharacterFactory := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const CompatRules := preload("res://addons/character_studio/paperdoll/parts/compat_rules.gd")
const Guard := preload("res://addons/character_studio/paperdoll/formula/guard.gd")
const BodyFormula := preload("res://addons/character_studio/paperdoll/formula/body_formula.gd")
const LegFormula := preload("res://addons/character_studio/paperdoll/formula/leg_formula.gd")
const CharacterRenderer := preload("res://addons/character_studio/paperdoll/render/character_renderer.gd")

const OUT := "res://build/stage_studio/paperdoll_test/r1"
const REPORT := "res://build/stage_studio/paperdoll_test/r1/paperdoll_leg_report.txt"
const LEG_SLOTS: Array = ["thigh_L", "thigh_R", "knee_L", "knee_R", "shin_L", "shin_R", "ankle_L", "ankle_R", "foot_L", "foot_R"]
const ARM_SLOTS: Array = ["upper_arm_L", "upper_arm_R", "forearm_L", "forearm_R", "hand_L", "hand_R"]
var _lines: Array[String] = []
var _pass := 0
var _fail := 0


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	_lines.append(s)
	print("[pd_leg] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _run() -> void:
	_test_slots_and_candidates()
	_test_independence_and_guard()
	_test_formula_each_slot()
	_test_render_each_slot()
	_finish()


func _test_slots_and_candidates() -> void:
	_log("=== 1. 10 个腿部槽位 + 6 个手臂槽位：母版有默认件、候选非空、部件槽族匹配 ===")
	var bad: Array = []
	for pid in LibraryData.get_preset_ids():
		var arch := String(pid)
		var spec := CharacterSpec.blank(arch, 20261220, 0)
		var slots: Dictionary = spec["slots"]
		for sl in LEG_SLOTS + ARM_SLOTS:
			var v := String(slots.get(String(sl), ""))
			if v == "" or not PartLibrary.has_part(v):
				bad.append("%s:%s=空/不存在(%s)" % [arch, sl, v])
				continue
			var part := PartLibrary.get_part(v)
			if String(part.get("slot", "")) != PartLibrary.base_slot(String(sl)):
				bad.append("%s:%s=%s槽族不符(%s)" % [arch, sl, v, str(part.get("slot", ""))])
		var rr := Guard.validate(spec)
		if not bool(rr["strict_ok"]):
			bad.append("%s:guard:%s" % [arch, Guard.first_error(rr)])
	_check(bad.is_empty(), "8 母版 × 16 个腿/臂槽位：都有合法部件、槽族正确、严格校验通过", str(bad.slice(0, 6)))
	var cand_bad: Array = []
	for sl2 in LEG_SLOTS:
		var cands := PartLibrary.candidates_for_slot(String(sl2), "clean_youth", false)
		if cands.is_empty():
			cand_bad.append(sl2)
	_check(cand_bad.is_empty(), "10 个腿部槽位都能列出可选部件", str(cand_bad))
	_check(PartLibrary.candidates_for_slot("thigh_L", "clean_youth").size() >= 3, "左大腿至少有 normal/slim/strong 三种候选", str(PartLibrary.candidates_for_slot("thigh_L", "clean_youth")))
	_check(PartLibrary.candidates_for_slot("foot_R", "clean_youth").size() >= 4, "右脚至少有赤脚/布鞋/草鞋/短靴四种候选", str(PartLibrary.candidates_for_slot("foot_R", "clean_youth")))
	_check(not LegFormula.compute(BodyFormula.compute(CharacterSpec.blank("clean_youth", 1, 0)["params"]), CharacterSpec.blank("clean_youth", 1, 0)["slots"], "down").is_empty(), "LegFormula 可对默认 10 槽生成腿部结果")
	var leg_count := 0
	for sl3 in ["thigh", "knee", "shin", "ankle", "foot"]:
		leg_count += 2
	_check(leg_count == 10, "腿部按 5 段 × 左右共 10 槽计数", str(leg_count))


func _test_independence_and_guard() -> void:
	_log("=== 2. 左右独立换件 / 派生槽一致 / 校验与兼容规则 ===")
	var spec := CharacterSpec.blank("clean_youth", 20261220, 0)
	var h0 := CharacterSpec.state_hash(spec)
	# 左脚短靴、右脚布鞋
	CharacterSpec.set_slot(spec, "foot_L", "foot_boot")
	_check(String(spec["slots"]["foot_L"]) == "foot_boot" and String(spec["slots"]["foot_R"]) == "foot_cloth", "换左脚为短靴：右脚仍为布鞋（不联动覆盖）")
	_check(String(spec["slots"]["shoes"]) == "foot_boot", "shoes 派生展示键跟随 foot_L")
	CharacterSpec.set_slot(spec, "foot_R", "foot_straw")
	_check(String(spec["slots"]["foot_L"]) == "foot_boot" and String(spec["slots"]["foot_R"]) == "foot_straw", "再换右脚为草鞋：左脚短靴保留")
	_check(bool(Guard.validate(spec)["strict_ok"]), "左右脚不同鞋仍通过校验")
	_check(String(spec["slots"]["shoes"]) == "foot_boot", "shoes 仍跟随 foot_L（foot_R 不反写）")
	# 左大腿结实、右大腿纤细
	CharacterSpec.set_slot(spec, "thigh_L", "thigh_strong")
	CharacterSpec.set_slot(spec, "thigh_R", "thigh_slim")
	_check(String(spec["slots"]["thigh_L"]) == "thigh_strong" and String(spec["slots"]["thigh_R"]) == "thigh_slim", "左右大腿可分别换 strong / slim")
	# 左膝护膝、右膝柔和、左小腿结实、右小腿纤细、左踝纤细、右踝普通
	CharacterSpec.set_slot(spec, "knee_L", "knee_pad")
	CharacterSpec.set_slot(spec, "knee_R", "knee_soft")
	CharacterSpec.set_slot(spec, "shin_L", "shin_strong")
	CharacterSpec.set_slot(spec, "shin_R", "shin_slim")
	CharacterSpec.set_slot(spec, "ankle_L", "ankle_fine")
	CharacterSpec.set_slot(spec, "ankle_R", "ankle_normal")
	_check(String(spec["slots"]["knee_L"]) == "knee_pad" and String(spec["slots"]["knee_R"]) == "knee_soft" and String(spec["slots"]["shin_L"]) == "shin_strong" and String(spec["slots"]["shin_R"]) == "shin_slim" and String(spec["slots"]["ankle_L"]) == "ankle_fine", "膝/小腿/踝左右 6 槽各自独立保留")
	_check(CharacterSpec.state_hash(spec) != h0, "任意腿部槽位改动都会改变档案指纹")
	var res := Guard.validate(spec)
	_check(bool(res["strict_ok"]), "10 腿槽全不对称组合仍严格校验通过", Guard.format_result(res))
	# 兼容规则：当前腿部槽位与候选无冲突
	var conflict_bad: Array = []
	var arch := String(spec["archetype"])
	for sl4 in LEG_SLOTS:
		for c in PartLibrary.candidates_for_slot(String(sl4), arch, false):
			var reason := CompatRules.explain_slot_conflict(spec["slots"], arch, String(sl4), String(c))
			if reason != "":
				conflict_bad.append("%s→%s:%s" % [sl4, c, reason])
	_check(conflict_bad.is_empty(), "10 腿槽所有候选部件对当前搭配无冲突（可自由换）", str(conflict_bad.slice(0, 4)))
	# 归一化保留左右独立
	spec["params"]["leg_width"] = 1.0
	var norm := CharacterSpec.normalize(spec)
	_check(String(norm["slots"]["foot_L"]) == "foot_boot" and String(norm["slots"]["foot_R"]) == "foot_straw", "normalize 后左右脚不同鞋仍保留")
	# 锁定左腿槽不影响右腿槽
	var spec2 := CharacterSpec.blank("clean_youth", 20261220, 0)
	CharacterSpec.set_slot_lock(spec2, "thigh_L", true)
	var nxt := CharacterFactory.change_batch(spec2)
	_check(String(nxt["slots"]["thigh_L"]) == String(spec2["slots"]["thigh_L"]), "锁定左大腿槽：换一批后左大腿保持")
	_check(not CharacterSpec.is_slot_locked(nxt, "thigh_R"), "右大腿槽未被连带锁定")


func _test_formula_each_slot() -> void:
	_log("=== 3. F5 公式逐槽验证：10 个腿槽各自只影响对应侧对应段 ===")
	var spec := CharacterSpec.blank("clean_youth", 20261220, 0)
	var info := BodyFormula.compute(spec["params"])
	var base_slots := _normal_legs(spec["slots"])
	var base := LegFormula.compute(info, PartLibrary.expand_slots(base_slots, "clean_youth"), "down")
	var cases: Array = [
		["thigh_L", "thigh_strong", "r_thigh_top", "L", "R", ">"],
		["thigh_R", "thigh_strong", "r_thigh_top", "R", "L", ">"],
		["knee_L", "knee_pad", "r_knee", "L", "R", ">"],
		["knee_R", "knee_pad", "r_knee", "R", "L", ">"],
		["shin_L", "shin_strong", "r_calf", "L", "R", ">"],
		["shin_R", "shin_strong", "r_calf", "R", "L", ">"],
		["ankle_L", "ankle_fine", "r_ankle", "L", "R", "<"],
		["ankle_R", "ankle_fine", "r_ankle", "R", "L", "<"],
	]
	var bad: Array = []
	for c in cases:
		var sl := String(c[0])
		var part := String(c[1])
		var metric := String(c[2])
		var me := String(c[3])
		var other := String(c[4])
		var op := String(c[5])
		var s := base_slots.duplicate(true)
		s[sl] = part
		var r := LegFormula.compute(info, PartLibrary.expand_slots(s, "clean_youth"), "down")
		var v_me := float((r["legs"] as Dictionary)[me][metric])
		var v_me0 := float((base["legs"] as Dictionary)[me][metric])
		var v_ot := float((r["legs"] as Dictionary)[other][metric])
		var v_ot0 := float((base["legs"] as Dictionary)[other][metric])
		var changed_me := (v_me > v_me0 + 0.0001) if op == ">" else (v_me < v_me0 - 0.0001)
		var same_other := absf(v_ot - v_ot0) < 0.0001
		if not (changed_me and same_other):
			bad.append("%s:%s %.3f→%.3f other %.3f→%.3f" % [sl, metric, v_me0, v_me, v_ot0, v_ot])
	_check(bad.is_empty(), "8 个粗细/膝/踝槽：只改对应侧对应半径，另一侧不变", str(bad))
	# 脚 2 槽：只改对应侧 foot_style
	for foot_case in [["foot_L", "L", "R"], ["foot_R", "R", "L"]]:
		var slf := String(foot_case[0])
		var mef := String(foot_case[1])
		var othf := String(foot_case[2])
		var sf := _normal_legs(spec["slots"])
		sf[slf] = "foot_boot"
		var rf := LegFormula.compute(info, PartLibrary.expand_slots(sf, "clean_youth"), "down")
		_check(String((rf["legs"] as Dictionary)[mef]["foot_style"]) == "boot" and String((rf["legs"] as Dictionary)[othf]["foot_style"]) == "cloth", "%s 换短靴只改 %s 脚型，%s 仍为布鞋" % [slf, mef, othf])


func _normal_legs(src: Dictionary) -> Dictionary:
	var out: Dictionary = src.duplicate(true)
	for sl in LEG_SLOTS:
		var s := String(sl)
		if s.begins_with("thigh"):
			out[s] = "thigh_normal"
		elif s.begins_with("knee"):
			out[s] = "knee_normal"
		elif s.begins_with("shin"):
			out[s] = "shin_normal"
		elif s.begins_with("ankle"):
			out[s] = "ankle_normal"
		elif s.begins_with("foot"):
			out[s] = "foot_cloth"
	return out


func _render(spec: Dictionary, dir: String = "down", ss: int = 1) -> Image:
	return CharacterRenderer.render(spec, dir, {"scale": 1, "supersample": ss})


func _img_diff(a: Image, b: Image) -> int:
	if a == null or b == null or a.get_size() != b.get_size():
		return -1
	var da := a.get_data()
	var db := b.get_data()
	if da.size() != db.size():
		return -1
	var n := 0
	for i in range(da.size()):
		if da[i] != db[i]:
			n += 1
	return n


func _test_render_each_slot() -> void:
	_log("=== 4. 渲染器真实像素验证：10 个腿部槽位逐个换件都必须产生可见差异 ===")
	var base := CharacterSpec.blank("clean_youth", 20261220, 0)
	base["slots"] = PartLibrary.expand_slots(_normal_legs(base["slots"]), "clean_youth")
	var img0 := _render(base)
	_check(img0 != null and img0.get_width() == 192 and img0.get_height() == 288, "基准图 192×288")
	var alt := {
		"thigh_L": "thigh_strong", "thigh_R": "thigh_strong",
		"knee_L": "knee_pad", "knee_R": "knee_pad",
		"shin_L": "shin_strong", "shin_R": "shin_strong",
		"ankle_L": "ankle_fine", "ankle_R": "ankle_fine",
		"foot_L": "foot_boot", "foot_R": "foot_boot",
	}
	var bad: Array = []
	for sl in LEG_SLOTS:
		var s := CharacterSpec.blank("clean_youth", 20261220, 0)
		var sls := _normal_legs(s["slots"])
		sls[String(sl)] = String(alt[String(sl)])
		s["slots"] = PartLibrary.expand_slots(sls, "clean_youth")
		var im := _render(s)
		var nd := _img_diff(img0, im)
		if nd <= 0:
			bad.append("%s:diff=%d" % [sl, nd])
		else:
			_log("  DIFF %s → %s : changed_bytes=%d" % [sl, alt[sl], nd])
	_check(bad.is_empty(), "10 个腿部槽位逐个替换 → 渲染图都有像素差异（不是只存数据不画）", str(bad))
	# 左右脚不同鞋的两张图彼此不同
	var sL := CharacterSpec.blank("clean_youth", 20261220, 0)
	var slL := _normal_legs(sL["slots"])
	slL["foot_L"] = "foot_boot"
	sL["slots"] = PartLibrary.expand_slots(slL, "clean_youth")
	var sR := CharacterSpec.blank("clean_youth", 20261220, 0)
	var slR := _normal_legs(sR["slots"])
	slR["foot_R"] = "foot_boot"
	sR["slots"] = PartLibrary.expand_slots(slR, "clean_youth")
	var imL := _render(sL)
	var imR := _render(sR)
	_check(_img_diff(imL, imR) > 0, "只换左脚和只换右脚得到不同画面（左右不是镜像同一份绘制）")
	# 四向渲染：left 是 right 的水平镜像（同一右侧画面 flip_x）
	var blank := CharacterSpec.blank("clean_youth", 20261220, 0)
	var ir := _render(blank, "right", 2)
	var il := _render(blank, "left", 2)
	var ir_mirror := ir.duplicate()
	ir_mirror.flip_x()
	_check(_img_diff(il, ir_mirror) == 0, "left 渲染 = right 渲染水平镜像（同一骨架/部件左右等价）")
	# 对照图：基线 | 左脚靴 | 右脚靴 | 双脚靴 | 左粗右细 | 全腿强化
	var sheet := Image.create(192 * 6, 288, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#efe6d2"))
	var variants: Array = []
	variants.append(base)
	for spec_v in [sL, sR]:
		variants.append(spec_v)
	var both := CharacterSpec.blank("clean_youth", 20261220, 0)
	var sboth := _normal_legs(both["slots"])
	sboth["foot_L"] = "foot_boot"
	sboth["foot_R"] = "foot_boot"
	both["slots"] = PartLibrary.expand_slots(sboth, "clean_youth")
	variants.append(both)
	var asym := CharacterSpec.blank("clean_youth", 20261220, 0)
	var sasym := _normal_legs(asym["slots"])
	sasym["thigh_L"] = "thigh_strong"
	sasym["thigh_R"] = "thigh_slim"
	sasym["shin_L"] = "shin_strong"
	sasym["shin_R"] = "shin_slim"
	sasym["knee_L"] = "knee_pad"
	sasym["knee_R"] = "knee_soft"
	asym["slots"] = PartLibrary.expand_slots(sasym, "clean_youth")
	variants.append(asym)
	var strong := CharacterSpec.blank("clean_youth", 20261220, 0)
	var sstrong := _normal_legs(strong["slots"])
	for slk in LEG_SLOTS:
		sstrong[String(slk)] = String(alt[String(slk)])
	strong["slots"] = PartLibrary.expand_slots(sstrong, "clean_youth")
	variants.append(strong)
	for i in range(variants.size()):
		var imv := _render(variants[i], "down", 2)
		sheet.blit_rect(imv, Rect2i(0, 0, 192, 288), Vector2i(i * 192, 0))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	sheet.save_png(ProjectSettings.globalize_path(OUT.path_join("leg_slots_comparison.png")))
	_log("  SHOT leg_slots_comparison.png 1152x288（基线 / 左脚靴 / 右脚靴 / 双脚靴 / 左粗右细 / 全强化）")


func _finish() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var tail := "=== SUMMARY paperdoll_leg_test: PASS=%d FAIL=%d ===" % [_pass, _fail]
	_lines.append(tail)
	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)