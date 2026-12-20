extends SceneTree
## 随机人物工坊 R1 · 默认区间（防怪胎）/ 单参数解除与恢复 / 硬区间不可越过 验收测试
## 用法：godot --headless --path <工程根> --script res://addons/character_studio/tests/paperdoll_guard_test.gd

const ParamSchema := preload("res://addons/character_studio/paperdoll/spec/param_schema.gd")
const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const CharacterFactory := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
const Guard := preload("res://addons/character_studio/paperdoll/formula/guard.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")

const OUT := "res://build/stage_studio/paperdoll_test/r1"
const REPORT := "res://build/stage_studio/paperdoll_test/r1/paperdoll_guard_report.txt"
var _lines: Array[String] = []
var _pass := 0
var _fail := 0


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	_lines.append(s)
	print("[pd_guard] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _run() -> void:
	_test_default_on()
	_test_unlock_restore()
	_test_guard_off()
	_test_hard_ceiling_all_params()
	_test_range_endpoints()
	_test_random_and_restore_all()
	_finish()


func _test_range_endpoints() -> void:
	_log("=== 3b. 区间端点可达性：8 母版 × 67 参数单参端点全部有效；极端组合仍被拦 ===")
	var sf: Array = []
	var hf: Array = []
	for arch_v in LibraryData.get_preset_ids():
		var arch := String(arch_v)
		for id in ParamSchema.all_ids():
			var pid := String(id)
			var ps := ParamSchema.get_spec(pid)
			for which in ["soft_min", "soft_max"]:
				var s := CharacterSpec.blank(arch, 20261220, 0)
				CharacterSpec.set_param(s, pid, float(ps[String(which)]))
				var r := Guard.validate(s)
				if not bool(r["strict_ok"]):
					sf.append("%s/%s@%s=%s" % [arch, pid, which, Guard.first_error(r)])
			for which2 in ["hard_min", "hard_max"]:
				var s2 := CharacterSpec.blank(arch, 20261220, 0)
				CharacterSpec.set_guard_default(s2, false)
				CharacterSpec.set_param(s2, pid, float(ps[String(which2)]))
				var r2 := Guard.validate(s2)
				if not bool(r2["ok"]):
					hf.append("%s/%s@%s=%s" % [arch, pid, which2, Guard.first_error(r2)])
	_check(sf.is_empty(), "8 母版 × 67 参数逐项拉到默认区间上下限（1072 例）：全部严格校验通过（滑杆无死区）", str(sf.slice(0, 5)))
	_check(hf.is_empty(), "8 母版 × 67 参数逐项拉到硬区间上下限（1072 例，默认区间关）：全部通过硬校验", str(hf.slice(0, 5)))
	# 组合极端仍会被硬规则拦住（不是把守卫关掉）
	var combo := CharacterSpec.blank("clean_youth", 20261220, 0)
	CharacterSpec.set_guard_default(combo, false)
	CharacterSpec.set_param(combo, "jaw_width", 1.22)
	CharacterSpec.set_param(combo, "cheek_width", 0.80)
	CharacterSpec.set_param(combo, "chin_width", 1.25)
	var cr := Guard.validate(combo)
	_check(not bool(cr["ok"]) and not (cr["hard_errors"] as Array).is_empty(), "极端组合（下颌最大+颧骨最小+下巴最大）仍被硬校验 C1/C2 拦住", str(cr["hard_errors"]))


func _test_default_on() -> void:
	_log("=== 1. 默认开启：超出默认区间会被挡住/夹回，随机只落在默认区间 ===")
	var spec := CharacterSpec.blank("clean_youth", 20261220, 0)
	_check(bool(spec.get("guard_default", true)) and (spec.get("unlocked", []) as Array).is_empty(), "新底模默认：guard_default=true 且 unlocked 为空")
	_check(CharacterSpec.is_guarded(spec, "belly"), "默认区间开启时 belly 受保护")
	# set_param 守卫开启：直接夹回软区间
	var got := CharacterSpec.set_param(spec, "belly", 9.0)
	_check(absf(got - 0.45) < 0.0001, "默认开启：belly 设 9.0 被夹回默认上限 0.45", "got=%.4f" % got)
	# try_set_param_safe：越界保持原值并返回 ok=false
	var before_v := CharacterSpec.get_param(spec, "belly")
	var safe := CharacterSpec.try_set_param_safe(spec, "belly", 0.60)
	_check(not bool(safe.get("ok", true)), "默认开启：try_set_param_safe(0.60) 拒绝", str(safe))
	_check(absf(CharacterSpec.get_param(spec, "belly") - before_v) < 0.0001, "默认开启：被拒绝后保持原值不变", "v=%.4f" % CharacterSpec.get_param(spec, "belly"))
	# 在默认区间内允许
	var safe2 := CharacterSpec.try_set_param_safe(spec, "belly", 0.20)
	_check(bool(safe2.get("ok", false)) and absf(CharacterSpec.get_param(spec, "belly") - 0.20) < 0.0001, "默认区间内（belly=0.20）允许写入", str(safe2))
	# 随机 30 次全部在默认区间内、零硬错误、严格校验通过
	var bad: Array = []
	for i in range(30):
		var s := CharacterFactory.make_random_spec(20261220 + i, "random", 0, {}, false)
		if not Guard.strict_ok(s):
			bad.append("seed%d:strict:%s" % [20261220 + i, Guard.first_error(Guard.validate(s))])
			continue
		for id in ParamSchema.all_ids():
			var pid := String(id)
			if not ParamSchema.within(pid, CharacterSpec.get_param(s, pid), true):
				bad.append("seed%d:%s=%f" % [20261220 + i, pid, CharacterSpec.get_param(s, pid)])
				break
	_check(bad.is_empty(), "30 个随机种子：严格校验通过且所有参数都在默认区间内", str(bad))


func _test_unlock_restore() -> void:
	_log("=== 2. 单参数解除 / 恢复默认区间：可放宽到硬区间，仍不可越硬区间 ===")
	var spec := CharacterSpec.blank("clean_youth", 20261220, 0)
	CharacterSpec.set_param(spec, "belly", 0.0)
	var hard_max := float(ParamSchema.get_spec("belly")["hard_max"])
	var soft_max := float(ParamSchema.get_spec("belly")["soft_max"])
	_check(CharacterSpec.can_unlock(spec, "belly"), "belly 默认区间与硬区间不同，可解除")
	_check(CharacterSpec.unlock_param(spec, "belly"), "解锁 belly 成功")
	_check(not CharacterSpec.is_guarded(spec, "belly"), "解锁后 belly 不再受默认区间限制")
	_check(absf(CharacterSpec.get_param(spec, "belly")) < 0.0001, "解锁本身不改当前值（仍为 0）")
	var v1 := CharacterSpec.set_param(spec, "belly", 0.60)
	_check(absf(v1 - 0.60) < 0.0001, "解锁后可设 belly=0.60（超过默认上限 0.45）", "v=%.4f" % v1)
	var r1 := Guard.validate(spec)
	_check(bool(r1["strict_ok"]), "解锁后 0.60 仍通过严格校验（unlocked 豁免默认区间检查）", Guard.format_result(r1))
	var out := CharacterSpec.export_dict(spec)
	_check((out.get("unlocked", []) as Array).has("belly"), "导出档案记录 unlocked 包含 belly")
	_check((out.get("out_of_default", {}) as Dictionary).has("belly"), "导出档案 out_of_default 记录 belly 出界值", str(out.get("out_of_default", {})))
	# 仍不可越过硬区间
	var v2 := CharacterSpec.set_param(spec, "belly", 99.0)
	_check(absf(v2 - hard_max) < 0.0001, "解锁后设 99 仍被夹到硬上限 0.75", "v=%.4f" % v2)
	spec["params"]["belly"] = 88.0
	spec = CharacterSpec.normalize(spec)
	_check(absf(CharacterSpec.get_param(spec, "belly") - hard_max) < 0.0001, "normalize 也把越硬区间值夹到硬上限", "v=%.4f" % CharacterSpec.get_param(spec, "belly"))
	# 恢复默认区间
	var restored := CharacterSpec.restore_param(spec, "belly")
	_check(not (spec.get("unlocked", []) as Array).has("belly"), "恢复默认后 unlocked 移除 belly")
	_check(restored <= soft_max + 0.0001 and restored >= float(ParamSchema.get_spec("belly")["soft_min"]) - 0.0001, "恢复默认后数值夹回默认区间上限 %.2f" % soft_max, "v=%.4f" % restored)
	_check(bool(Guard.validate(spec)["strict_ok"]), "恢复默认后严格校验通过")
	var out2 := CharacterSpec.export_dict(spec)
	_check(not (out2.get("out_of_default", {}) as Dictionary).has("belly"), "恢复默认后 out_of_default 不再包含 belly")


func _test_guard_off() -> void:
	_log("=== 3. 总开关关闭：放宽到硬区间；重新打开收回未解除项 ===")
	var spec := CharacterSpec.blank("clean_youth", 20261220, 0)
	CharacterSpec.set_guard_default(spec, false)
	_check(not bool(spec.get("guard_default", true)), "总开关可关闭（guard_default=false）")
	_check(not CharacterSpec.is_guarded(spec, "belly"), "关闭总开关后 belly 不受默认区间保护")
	var v := CharacterSpec.set_param(spec, "belly", 0.60)
	_check(absf(v - 0.60) < 0.0001, "关闭后可设 belly=0.60", "v=%.4f" % v)
	_check(bool(Guard.validate(spec)["strict_ok"]), "关闭后 0.60 严格校验通过")
	var v_hard := CharacterSpec.set_param(spec, "belly", 999.0)
	_check(absf(v_hard - 0.75) < 0.0001, "关闭后硬上限 0.75 仍不可越过", "v=%.4f" % v_hard)
	# 设定 0.60 再重新打开：未解除项被收回软区间
	CharacterSpec.set_param(spec, "belly", 0.60)
	CharacterSpec.set_guard_default(spec, true)
	_check(absf(CharacterSpec.get_param(spec, "belly") - 0.45) < 0.0001, "重新打开总开关：未解除的 belly 被夹回 0.45", "v=%.4f" % CharacterSpec.get_param(spec, "belly"))
	# 已解除项重新打开时保持硬区间内的值
	var spec2 := CharacterSpec.blank("clean_youth", 20261220, 0)
	CharacterSpec.unlock_param(spec2, "belly")
	CharacterSpec.set_param(spec2, "belly", 0.60)
	CharacterSpec.set_guard_default(spec2, false)
	CharacterSpec.set_guard_default(spec2, true)
	_check(absf(CharacterSpec.get_param(spec2, "belly") - 0.60) < 0.0001, "已解除项在总开关重开后保持 0.60", "v=%.4f" % CharacterSpec.get_param(spec2, "belly"))
	_check(bool(Guard.validate(spec2)["strict_ok"]), "已解除项在总开关重开后严格校验通过")
	# 全关时随机仍只抽默认区间（随机永不抽到硬区间）
	var r := CharacterFactory.make_random_spec(20261221, "round_aunt", 0, {}, false)
	_check(Guard.strict_ok(r), "随机角色严格校验通过")


func _test_hard_ceiling_all_params() -> void:
	_log("=== 4. 全部参数硬区间天花板/地板检查（默认开与解除后都不可越过） ===")
	var bad: Array = []
	for id in ParamSchema.all_ids():
		var pid := String(id)
		var ps := ParamSchema.get_spec(pid)
		var hmin := float(ps["hard_min"])
		var hmax := float(ps["hard_max"])
		var smin := float(ps["soft_min"])
		var smax := float(ps["soft_max"])
		var s1 := CharacterSpec.blank("clean_youth", 1, 0)
		var a := CharacterSpec.set_param(s1, pid, 1.0e9)
		if a > hmax + 0.0001 or a < hmin - 0.0001:
			bad.append(pid + ":guard_hi=" + str(a))
		var b := CharacterSpec.set_param(s1, pid, -1.0e9)
		if b > hmax + 0.0001 or b < hmin - 0.0001:
			bad.append(pid + ":guard_lo=" + str(b))
		# 默认开启时不能直接越过软区间
		if absf(float(ps["soft_min"]) - smin) < 0.00001 and smax > smin + 0.00001:
			if b < smin - 0.0001:
				bad.append(pid + ":soft_lo=" + str(b))
		var s2 := CharacterSpec.blank("clean_youth", 1, 0)
		CharacterSpec.unlock_param(s2, pid)
		var c := CharacterSpec.set_param(s2, pid, 1.0e9)
		if absf(c - hmax) > 0.0002:
			bad.append("%s:unlock_hi=%f want=%f" % [pid, c, hmax])
		var d := CharacterSpec.set_param(s2, pid, -1.0e9)
		if absf(d - hmin) > 0.0002:
			bad.append("%s:unlock_lo=%f want=%f" % [pid, d, hmin])
	_check(bad.is_empty(), "全部 %d 个参数：受保护/解除后都夹在硬区间内，解除后正好到硬边界" % ParamSchema.all_ids().size(), str(bad.slice(0, 8)))


func _test_random_and_restore_all() -> void:
	_log("=== 5. 随机 50 种子严格通过 + 全部恢复默认 ===")
	var bad: Array = []
	for i in range(50):
		var s := CharacterFactory.make_random_spec(20261220 + i, "random", 0, {}, false)
		var res := Guard.validate(s)
		if not bool(res["strict_ok"]):
			bad.append("seed%d:%s" % [20261220 + i, Guard.first_error(res)])
	_check(bad.is_empty(), "50 个随机种子全部严格校验通过、0 非法", str(bad))
	# 制造一个解除+出界+锁定+关闭总开关的档案，再一键恢复
	var spec := CharacterSpec.blank("clean_youth", 20261220, 0)
	CharacterSpec.unlock_param(spec, "height")
	CharacterSpec.set_param(spec, "height", 1.10)
	CharacterSpec.set_param_lock(spec, "height", true)
	CharacterSpec.set_guard_default(spec, false)
	CharacterSpec.set_param(spec, "belly", 0.65)
	CharacterSpec.restore_all_defaults(spec)
	_check(bool(spec.get("guard_default", true)), "全部恢复默认：guard_default=true")
	_check((spec.get("unlocked", []) as Array).is_empty(), "全部恢复默认：unlocked 清空")
	var ood := CharacterSpec.out_of_default(spec)
	_check(ood.is_empty(), "全部恢复默认：所有参数回到默认区间", str(ood))
	_check(bool(Guard.strict_ok(spec)), "全部恢复默认后严格校验通过")
	_check(CharacterSpec.is_param_locked(spec, "height"), "全部恢复默认不擅自清掉用户锁定")
	# 恢复后再随机：锁定 height 保持当前默认区间值
	var cur_h := CharacterSpec.get_param(spec, "height")
	var next := CharacterFactory.change_batch(spec)
	_check(absf(CharacterSpec.get_param(next, "height") - cur_h) < 0.0001, "换一批保留锁定参数 height", "%.4f vs %.4f" % [CharacterSpec.get_param(next, "height"), cur_h])
	_check(bool(Guard.strict_ok(next)), "带锁换一批结果仍严格校验通过")


func _finish() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var tail := "=== SUMMARY paperdoll_guard_test: PASS=%d FAIL=%d ===" % [_pass, _fail]
	_lines.append(tail)
	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)