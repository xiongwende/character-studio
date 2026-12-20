extends SceneTree
## 随机人物工坊 R1 · 参数表 / 档案模型 / 母版与色板 验收测试
## 用法：godot --headless --path <工程根> --script res://addons/character_studio/tests/paperdoll_schema_test.gd

const ParamSchema := preload("res://addons/character_studio/paperdoll/spec/param_schema.gd")
const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const CharacterFactory := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const Guard := preload("res://addons/character_studio/paperdoll/formula/guard.gd")
const PaletteFormula := preload("res://addons/character_studio/paperdoll/formula/palette_formula.gd")
const CharacterRenderer := preload("res://addons/character_studio/paperdoll/render/character_renderer.gd")

const OUT := "res://build/stage_studio/paperdoll_test/r1"
const REPORT := "res://build/stage_studio/paperdoll_test/r1/paperdoll_schema_report.txt"
var _lines: Array[String] = []
var _pass := 0
var _fail := 0


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	_lines.append(s)
	print("[pd_schema] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _run() -> void:
	_test_schema()
	_test_presets_and_spec()
	_test_canonical_and_json()
	_test_library()
	_finish()


func _test_schema() -> void:
	_log("=== 1. 参数登记表（默认区间 / 硬区间 / 步长 / 分组 / 核心 12 项） ===")
	var errs := ParamSchema.validate_schema()
	_check(errs.is_empty(), "参数表结构校验通过（默认值在软区间、软区间不越硬区间、步长>0、标签和分组齐全）", str(errs))
	var ids: Array = ParamSchema.all_ids()
	_check(ids.size() >= 60, "参数数量 ≥ 60", "count=%d" % ids.size())
	_check(ParamSchema.CORE_SLIDERS.size() == 12, "常用核心滑杆 12 项", str(ParamSchema.CORE_SLIDERS.size()))
	var miss_core: Array = []
	for pid in ParamSchema.CORE_SLIDERS:
		if not ParamSchema.has_param(String(pid)):
			miss_core.append(pid)
	_check(miss_core.is_empty(), "12 项核心滑杆都在参数登记表里", str(miss_core))
	_check(ParamSchema.GROUP_ORDER.size() == 6, "6 个参数分组", str(ParamSchema.GROUP_ORDER))
	var empty_groups: Array = []
	for g in ParamSchema.GROUP_ORDER:
		if ParamSchema.ids_in_group(String(g)).is_empty():
			empty_groups.append(g)
	_check(empty_groups.is_empty(), "每个分组都有参数", str(empty_groups))
	_check(ParamSchema.RULESET_VERSION == "pd-r1-1.0.0", "规则版本号 pd-r1-1.0.0", ParamSchema.RULESET_VERSION)
	var hard_bad: Array = []
	for id in ids:
		var s: Dictionary = ParamSchema.get_spec(String(id))
		var d: float = float(s["default"])
		if d < float(s["soft_min"]) - 0.00001 or d > float(s["soft_max"]) + 0.00001:
			hard_bad.append(id)
		if float(s["soft_min"]) < float(s["hard_min"]) - 0.00001 or float(s["soft_max"]) > float(s["hard_max"]) + 0.00001:
			hard_bad.append(id)
	_check(hard_bad.is_empty(), "所有参数：默认值在默认区间内，默认区间包在硬区间内", str(hard_bad))
	# 默认区间确实比硬区间更紧（防怪胎有实际空间）
	var tight_n := 0
	for id2 in ids:
		var s2: Dictionary = ParamSchema.get_spec(String(id2))
		if absf(float(s2["soft_max"]) - float(s2["hard_max"])) > 0.00001 or absf(float(s2["soft_min"]) - float(s2["hard_min"])) > 0.00001:
			tight_n += 1
	_check(tight_n >= 50, "绝大多数参数默认区间比硬区间更紧（可解除但不锁死）", "tight=%d/%d" % [tight_n, ids.size()])
	_check(ParamSchema.format_value("height", 1.0).find("倍") >= 0, "参数数值带单位格式化", ParamSchema.format_value("height", 1.0))


func _test_presets_and_spec() -> void:
	_log("=== 2. 8 母版空白档案 / 字段 / 指纹 ===")
	var pids: Array = LibraryData.get_preset_ids()
	_check(pids.size() == 8, "首期 8 个母版", str(pids))
	var bad: Array = []
	for pid in pids:
		var arch := String(pid)
		var a := CharacterSpec.blank(arch, 20261220, 0)
		var b := CharacterSpec.blank(arch, 20261220, 0)
		if a.is_empty():
			bad.append(arch + ":empty")
			continue
		if int(a.get("schema", 0)) != CharacterSpec.SCHEMA_VERSION or String(a.get("ruleset_version", "")) != ParamSchema.RULESET_VERSION:
			bad.append(arch + ":version")
		if String(a.get("archetype", "")) != arch or int(a.get("seed", 0)) != 20261220 or int(a.get("batch_index", 0)) != 0:
			bad.append(arch + ":head")
		if not bool(a.get("guard_default", false)) or not (a.get("unlocked", []) as Array).is_empty():
			bad.append(arch + ":guard")
		var params: Dictionary = a.get("params", {})
		for id in ParamSchema.all_ids():
			if not params.has(String(id)):
				bad.append(arch + ":missing_" + String(id))
				break
		var slots: Dictionary = a.get("slots", {})
		for sl in ["hair", "hat", "outfit", "outerwear", "lower", "legwear", "apron", "back_item", "hand_prop",
			"thigh_L", "thigh_R", "knee_L", "knee_R", "shin_L", "shin_R", "ankle_L", "ankle_R", "foot_L", "foot_R",
			"upper_arm_L", "upper_arm_R", "forearm_L", "forearm_R", "hand_L", "hand_R"]:
			if String(slots.get(sl, "")) == "":
				bad.append(arch + ":slot_" + sl)
				break
		var res := Guard.validate(a)
		if not bool(res["strict_ok"]):
			bad.append(arch + ":guard_fail:" + Guard.first_error(res))
		if CharacterSpec.state_hash(a) != CharacterSpec.state_hash(b):
			bad.append(arch + ":hash_unstable")
		if String(a.get("palette", "")) == "" or LibraryData.get_palette(String(a.get("palette", ""))).is_empty():
			bad.append(arch + ":palette")
	_check(bad.is_empty(), "8 母版：字段齐全、默认区间开启、锁定/解除为空、校验通过、同输入指纹一致", str(bad))
	var s1 := CharacterSpec.blank("clean_youth", 1, 0)
	var s2 := CharacterSpec.blank("clean_youth", 2, 0)
	_check(CharacterSpec.state_hash(s1) != CharacterSpec.state_hash(s2), "种子不同 → 档案指纹不同")
	var s3 := CharacterSpec.blank("round_aunt", 1, 0)
	_check(CharacterSpec.state_hash(s1) != CharacterSpec.state_hash(s3), "母版不同 → 档案指纹不同")


func _test_canonical_and_json() -> void:
	_log("=== 3. 导出 JSON / 稳定指纹 / 回读 ===")
	var spec := CharacterSpec.blank("clean_youth", 20261220, 0)
	CharacterSpec.set_param(spec, "height", 0.99)
	var out := CharacterSpec.export_dict(spec)
	for k in ["schema", "ruleset_version", "seed", "batch_index", "archetype", "palette", "guard_default", "unlocked", "locks", "params", "slots", "out_of_default", "hash"]:
		_check(out.has(k), "导出字典包含字段 %s" % k)
	var txt := CharacterSpec.to_json(spec)
	var parsed: Variant = JSON.parse_string(txt)
	_check(parsed is Dictionary, "to_json 输出可解析 JSON")
	if parsed is Dictionary:
		var pd: Dictionary = parsed
		for k2 in ["guard_default", "unlocked", "out_of_default", "hash", "params", "slots", "ruleset_version"]:
			_check(pd.has(k2), "character_spec.json 包含 %s" % k2)
		_check(String(pd.get("hash", "")) == String(out.get("hash", "")), "JSON 里的 hash 与 state_hash 一致")
		_check((pd.get("unlocked", []) as Array).is_empty(), "未解除时 unlocked 为空数组")
	var back := CharacterSpec.from_json(txt)
	_check(CharacterSpec.state_hash(back) == CharacterSpec.state_hash(spec), "to_json → from_json 回读指纹一致")
	# 参数键顺序不影响指纹
	var spec_b := spec.duplicate(true)
	var rev := {}
	var keys: Array = (spec["params"] as Dictionary).keys()
	keys.reverse()
	for k3 in keys:
		rev[k3] = spec["params"][k3]
	spec_b["params"] = rev
	_check(CharacterSpec.state_hash(spec_b) == CharacterSpec.state_hash(spec), "参数键顺序变化不影响稳定指纹")


func _test_library() -> void:
	_log("=== 4. 色板 / 部件库基础 ===")
	var pal_ids: Array = LibraryData.get_palette_ids()
	_check(pal_ids.size() >= 8, "至少 8 组平涂色板", str(pal_ids.size()))
	var pal_bad: Array = []
	for pid in pal_ids:
		var res := PaletteFormula.validate(String(pid), 0.5, "20261220")
		if not (res.get("soft_errors", []) as Array).is_empty():
			pal_bad.append("%s:%s" % [pid, str(res.get("soft_errors", []))])
		var cols := PaletteFormula.resolve(String(pid), 0.0, "")
		if cols.is_empty() or cols.size() < 4:
			pal_bad.append("%s:resolve" % pid)
	_check(pal_bad.is_empty(), "8 色板 variation=0.5 通过对比度/色数校验", str(pal_bad))
	var parts: Dictionary = PartLibrary.all_parts()
	_check(parts.size() >= 60, "首期最小部件库 ≥ 60 件", str(parts.size()))
	# 1× 输出与确定性（仅生成一张正面，确认数据与渲染链路一致）
	var img: Image = CharacterRenderer.render(CharacterSpec.blank("clean_youth", 20261220, 0), "down", {"scale": 1})
	_check(img != null and img.get_width() == 192 and img.get_height() == 288, "默认底模正面渲染为 192×288", "size=%s" % (str(img.get_size()) if img != null else "null"))


func _finish() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var tail := "=== SUMMARY paperdoll_schema_test: PASS=%d FAIL=%d ===" % [_pass, _fail]
	_lines.append(tail)
	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)