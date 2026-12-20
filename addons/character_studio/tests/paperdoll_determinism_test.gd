extends SceneTree
## 随机人物工坊 R1 · 确定性与可复现验收测试
## 同一档案 = 同参数/同槽位/同指纹/同渲染像素；换种子/换批/改单参 = 换指纹
## 用法：godot --headless --path <工程根> --script res://addons/character_studio/tests/paperdoll_determinism_test.gd

const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const CharacterFactory := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
const Guard := preload("res://addons/character_studio/paperdoll/formula/guard.gd")
const CharacterRenderer := preload("res://addons/character_studio/paperdoll/render/character_renderer.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")

const OUT := "res://build/stage_studio/paperdoll_test/r1"
const REPORT := "res://build/stage_studio/paperdoll_test/r1/paperdoll_determinism_report.txt"
const MANIFEST := "res://build/stage_studio/paperdoll_test/r1/determinism_50_seeds.json"
var _lines: Array[String] = []
var _pass := 0
var _fail := 0


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	_lines.append(s)
	print("[pd_det] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _run() -> void:
	_test_factory_repeat()
	_test_key_order_and_json()
	_test_render_repeat()
	_test_50_seeds()
	_finish()


func _test_factory_repeat() -> void:
	_log("=== 1. 工厂确定性：同种子/同母版/同批次反复生成完全一致 ===")
	var bad: Array = []
	for i in range(10):
		var seed_v := 20261220 + i * 101
		var a := CharacterFactory.make_random_spec(seed_v, "random", 0, {}, false)
		var b := CharacterFactory.make_random_spec(seed_v, "random", 0, {}, false)
		if CharacterSpec.state_hash(a) != CharacterSpec.state_hash(b) or a["params"] != b["params"] or a["slots"] != b["slots"]:
			bad.append("random seed=%d" % seed_v)
		if String(a["archetype"]) != String(b["archetype"]) or int(a["seed"]) != seed_v:
			bad.append("random meta seed=%d" % seed_v)
	_check(bad.is_empty(), "10 个随机种子各自调用两次：母版/参数/槽位/指纹逐字节相同", str(bad))
	var bad2: Array = []
	for pid in LibraryData.get_preset_ids():
		var pa := CharacterFactory.make_from_preset(String(pid), 777, 0)
		var pb := CharacterFactory.make_from_preset(String(pid), 777, 0)
		if CharacterSpec.state_hash(pa) != CharacterSpec.state_hash(pb):
			bad2.append(String(pid))
	_check(bad2.is_empty(), "8 个母版按种子 777 生成两次：指纹一致", str(bad2))
	var a0 := CharacterFactory.make_random_spec(20261220, "random", 0, {}, false)
	var h0 := CharacterSpec.state_hash(a0)
	var b0 := CharacterFactory.make_random_spec(20261220, "random", 1, {}, false)
	_check(CharacterSpec.state_hash(b0) != h0, "同种子换一批（batch 0→1）指纹变化")
	var c0 := CharacterFactory.make_random_spec(20261221, "random", 0, {}, false)
	_check(CharacterSpec.state_hash(c0) != h0, "换种子（20261220→20261221）指纹变化")
	var d0 := CharacterFactory.change_batch(a0)
	var d1 := CharacterFactory.change_batch(a0)
	_check(CharacterSpec.state_hash(d0) == CharacterSpec.state_hash(d1) and CharacterSpec.state_hash(d0) != h0, "同一档案点两次“换一批”结果相同，且不等于原档案")
	_check(bool(Guard.validate(a0)["strict_ok"]) and bool(Guard.validate(b0)["strict_ok"]) and bool(Guard.validate(c0)["strict_ok"]), "上述随机结果全部严格校验通过")
	var ma := CharacterFactory.make_seed_int("20261220")
	var mb := CharacterFactory.make_seed_int("20261220")
	var mc := CharacterFactory.make_seed_int("20261221")
	_check(ma == mb and ma != mc and ma >= 0, "种子文本哈希：同文本稳定、不同文本不同、非负", "%d" % ma)


func _reversed_dict(d: Dictionary) -> Dictionary:
	var keys: Array = d.keys()
	keys.reverse()
	var out := {}
	for k in keys:
		var v: Variant = d[k]
		if v is Dictionary:
			out[k] = _reversed_dict(v)
		else:
			out[k] = v
	return out


func _test_key_order_and_json() -> void:
	_log("=== 2. 键顺序无关 / JSON 往返 / 指纹稳定 ===")
	var spec := CharacterFactory.make_random_spec(20261220, "random", 0, {}, false)
	spec["guard_default"] = false
	spec["unlocked"] = ["belly", "waist_width"]
	spec["params"]["belly"] = 0.58
	spec["locks"] = {"params": ["height"], "slots": ["foot_L", "hair"]}
	CharacterSpec.set_slot(spec, "thigh_L", "thigh_strong")
	CharacterSpec.set_slot(spec, "thigh_R", "thigh_slim")
	var h0 := CharacterSpec.state_hash(spec)
	var cj0 := CharacterSpec.canonical_json(spec)
	var rev := _reversed_dict(spec)
	_check(CharacterSpec.state_hash(rev) == h0 and CharacterSpec.canonical_json(rev) == cj0, "参数字典/槽位字典键顺序完全反转后，规范 JSON 与指纹不变")
	var j1 := CharacterSpec.to_json(spec)
	var j2 := CharacterSpec.to_json(rev)
	_check(j1 == j2, "to_json 文本键顺序固定（反转字典输出逐字符相同）", "len=%d" % j1.length())
	var back := CharacterSpec.from_json(j1)
	_check(not back.is_empty(), "to_json → from_json 可回读")
	_check(CharacterSpec.state_hash(back) == h0, "JSON 回读后指纹一致", h0.substr(0, 12))
	_check(CharacterSpec.to_json(back) == j1, "回读后再次导出 JSON 与首次逐字符一致")
	var ed := CharacterSpec.export_dict(spec)
	_check(String(ed.get("hash", "")) == h0, "export_dict 携带的 hash 字段等于 state_hash")
	_check(ed.has("unlocked") and ed.has("out_of_default") and (ed["out_of_default"] as Dictionary).has("belly"), "导出包含 unlocked 与 out_of_default（解除默认区间记录不丢）")
	var empty := CharacterSpec.from_json("not a json")
	_check(empty.is_empty(), "非法 JSON 回读返回空字典（不崩溃）")
	var empty2 := CharacterSpec.from_json("{\"params\": 123}")
	_check(empty2.is_empty(), "结构不对的 JSON 回读返回空字典（不崩溃）")
	# 改单参 / 改单槽 / 改锁定 / 改色板 → 指纹都变
	var h_base := CharacterSpec.state_hash(spec)
	var s_param := spec.duplicate(true)
	s_param["params"]["waist_width"] = float(s_param["params"]["waist_width"]) + 0.01
	_check(CharacterSpec.state_hash(s_param) != h_base, "微调 waist_width +0.01 → 指纹变化")
	var s_slot := spec.duplicate(true)
	s_slot["slots"]["thigh_L"] = "thigh_normal"
	_check(CharacterSpec.state_hash(s_slot) != h_base, "只改左大腿一个槽 → 指纹变化")
	var s_lock := spec.duplicate(true)
	s_lock["locks"]["params"] = []
	_check(CharacterSpec.state_hash(s_lock) != h_base, "只改参数锁定列表 → 指纹变化")
	var s_guard := spec.duplicate(true)
	s_guard["guard_default"] = true
	_check(CharacterSpec.state_hash(s_guard) != h_base, "只改默认区间总开关 → 指纹变化")
	var s_pal := spec.duplicate(true)
	s_pal["palette"] = "ink"
	_check(CharacterSpec.state_hash(s_pal) != h_base, "只换色板 → 指纹变化")
	# 同参数不同母版：blank 应可区分母版
	var b1 := CharacterSpec.blank("clean_youth", 1, 0)
	var b2 := CharacterSpec.blank("strong_man", 1, 0)
	_check(CharacterSpec.state_hash(b1) != CharacterSpec.state_hash(b2), "不同母版空白底模指纹不同")


func _test_render_repeat() -> void:
	_log("=== 3. 渲染确定性：同档案反复渲染 / JSON 往返后渲染 / 键序反转后渲染像素完全一致 ===")
	var spec := CharacterFactory.make_random_spec(20261220, "random", 0, {}, false)
	var back := CharacterSpec.from_json(CharacterSpec.to_json(spec))
	var rev := _reversed_dict(spec)
	var bad: Array = []
	for dir in ["down", "up", "left", "right"]:
		var i1 := CharacterRenderer.render(spec, String(dir), {"scale": 1, "supersample": 1})
		var i2 := CharacterRenderer.render(spec, String(dir), {"scale": 1, "supersample": 1})
		var i3 := CharacterRenderer.render(back, String(dir), {"scale": 1, "supersample": 1})
		var i4 := CharacterRenderer.render(rev, String(dir), {"scale": 1, "supersample": 1})
		if i1 == null or i1.get_width() != 192 or i1.get_height() != 288:
			bad.append("%s:size" % dir)
			continue
		if i1.get_data() != i2.get_data():
			bad.append("%s:repeat" % dir)
		if i1.get_data() != i3.get_data():
			bad.append("%s:json_roundtrip" % dir)
		if i1.get_data() != i4.get_data():
			bad.append("%s:key_reverse" % dir)
	_check(bad.is_empty(), "四向渲染：重复渲染 / JSON 往返 / 键序反转 像素逐字节一致", str(bad))
	# 换一个参数必须改变画面（不是固定图片）
	var s2 := spec.duplicate(true)
	s2["params"]["height"] = clampf(float(s2["params"]["height"]) + 0.08, 0.86, 1.08)
	var ia := CharacterRenderer.render(spec, "down", {"scale": 1, "supersample": 1})
	var ib := CharacterRenderer.render(s2, "down", {"scale": 1, "supersample": 1})
	_check(ia.get_data() != ib.get_data(), "改身高参数 → 渲染像素变化（拒绝固定图占位）")
	# 四向画面互不相同
	var dirs := {}
	var same_dir := false
	for dir2 in ["down", "up", "left", "right"]:
		var im := CharacterRenderer.render(spec, String(dir2), {"scale": 1, "supersample": 1})
		var key: String = str(im.get_data())
		if dirs.has(key):
			same_dir = true
		dirs[key] = String(dir2)
	_check(not same_dir and dirs.size() == 4, "四个方向生成四张互不相同的画面", str(dirs.size()))


func _test_50_seeds() -> void:
	_log("=== 4. 50 个连续种子：两轮生成哈希/画面一致，无重复种子、无失败 ===")
	var manifest: Array = []
	var bad: Array = []
	var hashes := {}
	for i in range(50):
		var seed_v := 20261220 + i
		var s1 := CharacterFactory.make_random_spec(seed_v, "random", 0, {}, false)
		var s2 := CharacterFactory.make_random_spec(seed_v, "random", 0, {}, false)
		var h1 := CharacterSpec.state_hash(s1)
		var h2 := CharacterSpec.state_hash(s2)
		var ok := bool(Guard.validate(s1)["strict_ok"])
		if h1 != h2 or not ok:
			bad.append("seed=%d dup_hash=%s strict=%s" % [seed_v, str(h1 == h2), str(ok)])
		if hashes.has(h1):
			bad.append("seed=%d 与 seed=%d 指纹重复" % [seed_v, hashes[h1]])
		hashes[h1] = seed_v
		# 只抽前 10 个种子做像素双跑（覆盖多种母版即可，其余已在工厂层双跑）
		var px_same := true
		if i < 10:
			var im1 := CharacterRenderer.render(s1, "down", {"scale": 1, "supersample": 1})
			var im2 := CharacterRenderer.render(s2, "down", {"scale": 1, "supersample": 1})
			px_same = (im1.get_data() == im2.get_data())
			if not px_same:
				bad.append("seed=%d 像素双跑不一致" % seed_v)
		manifest.append({
			"seed": seed_v, "archetype": String(s1["archetype"]), "hash": h1,
			"strict_ok": ok, "repeat_hash_equal": h1 == h2, "render_down_equal": px_same if i < 10 else null,
		})
	_check(bad.is_empty(), "50 个种子：两轮生成指纹全部一致、严格校验全过、彼此不重复", str(bad.slice(0, 6)))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var mf := FileAccess.open(MANIFEST, FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify({"generated_for": "paperdoll R1 determinism", "count": manifest.size(), "seeds": manifest}, "  ", true, true) + "\n")
		mf.close()
	_log("  MANIFEST determinism_50_seeds.json (%d 条)" % manifest.size())


func _finish() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var tail := "=== SUMMARY paperdoll_determinism_test: PASS=%d FAIL=%d ===" % [_pass, _fail]
	_lines.append(tail)
	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)