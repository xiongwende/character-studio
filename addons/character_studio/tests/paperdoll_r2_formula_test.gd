extends SceneTree
## 随机人物工坊 R2 · 人体参数系统测试（脸型母版混合 / 曲线腿型 / 手型 / 身形轮廓 / 骨架点）
## 用法：godot --headless --path <工程根> --script res://addons/character_studio/tests/paperdoll_r2_formula_test.gd

const CharacterFactory := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const ParamSchema := preload("res://addons/character_studio/paperdoll/spec/param_schema.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const FaceShapes := preload("res://addons/character_studio/paperdoll/formula/face_shapes.gd")
const FaceFormula := preload("res://addons/character_studio/paperdoll/formula/face_formula.gd")
const BodyFormula := preload("res://addons/character_studio/paperdoll/formula/body_formula.gd")
const LegFormula := preload("res://addons/character_studio/paperdoll/formula/leg_formula.gd")
const CharacterRenderer := preload("res://addons/character_studio/paperdoll/render/character_renderer.gd")
const PoseLibrary := preload("res://addons/character_studio/paperdoll/motion/pose_library.gd")

const REPORT := "res://build/stage_studio/paperdoll_test/r2/paperdoll_r2_formula_report.txt"
const SEED := 20261220

var _lines: Array[String] = []
var _pass := 0
var _fail := 0


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	_lines.append(s)
	print("[r2_formula] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _spec_for(pid: String) -> Dictionary:
	## 取某母版的种子人物，并把槽位按母版展开；返回 {spec, params, slots}
	var s: Dictionary = CharacterFactory.make_from_preset(pid, SEED)
	var p: Dictionary = (s.get("params", {}) as Dictionary).duplicate(true)
	p["archetype"] = pid
	var sl: Dictionary = (s.get("slots", {}) as Dictionary).duplicate(true)
	sl = PartLibrary.expand_slots(sl, pid)
	return {"spec": s, "params": p, "slots": sl}


func _face_for(pid: String, slots_override: Dictionary = {}) -> Dictionary:
	var ctx := _spec_for(pid)
	var p: Dictionary = ctx["params"]
	var sl: Dictionary = ctx["slots"]
	for k in slots_override.keys():
		sl[k] = slots_override[k]
	var info: Dictionary = BodyFormula.compute(p)
	info["__slots"] = sl
	var f: Dictionary = FaceFormula.compute(p, info, sl)
	return {"face": f, "info": info, "params": p, "slots": sl, "spec": ctx["spec"]}


func _bytes(img: Image) -> PackedByteArray:
	return img.get_data()


func _run() -> void:
	var presets: Array = LibraryData.get_preset_ids()
	_log("=== 0. 母版与参数表 ===")
	_check(presets.size() == 8, "8 个母版可读", str(presets))

	# ---------- A. 脸型母版库 FaceShapes ----------
	_log("=== A. 脸型母版库（6 套轮廓 + 混合权重） ===")
	var FS := FaceShapes
	_check((FS.PROFILE_KEYS as Array).size() == 6, "6 套脸型母版键齐全（round/oval/square/long/heart/diamond）", str(FS.PROFILE_KEYS))
	var labels_ok := true
	for k in FS.PROFILE_KEYS:
		if not FS.SHAPE_LABELS.has(k) or String(FS.SHAPE_LABELS[k]) == "":
			labels_ok = false
	_check(labels_ok, "6 套脸型都有中文标签")
	_check((FS.PROFILES as Dictionary).size() == 6, "PROFILES 6 套轮廓定义存在")
	var proto_ok := true
	var proto_names: Array = (FS.PROTOTYPES as Dictionary).keys()
	for k in FS.PROFILE_KEYS:
		if not (FS.PROTOTYPES as Dictionary).has(k):
			proto_ok = false
	_check(proto_ok and proto_names.size() == 6, "PROTOTYPES 6 套原型特征齐全", str(proto_names))
	# 6 套原型两两不同
	var proto_dup := 0
	for i in range(FS.PROFILE_KEYS.size()):
		for j in range(i + 1, FS.PROFILE_KEYS.size()):
			var a: Array = FS.PROTOTYPES[FS.PROFILE_KEYS[i]]
			var b: Array = FS.PROTOTYPES[FS.PROFILE_KEYS[j]]
			var d := 0.0
			for m in range(mini(a.size(), b.size())):
				d += absf(float(a[m]) - float(b[m]))
			if d < 0.05:
				proto_dup += 1
	_check(proto_dup == 0, "6 套原型特征向量两两不同（不是同一模板换名）", "重复对=%d" % proto_dup)
	var bias_ok := true
	for pid in presets:
		if not (FS.ARCHETYPE_BIAS as Dictionary).has(String(pid)):
			bias_ok = false
	_check(bias_ok, "ARCHETYPE_BIAS 覆盖全部 8 母版")

	# 权重：非负、和为 1、主导 = 最大权重
	var weight_bad: Array = []
	var dom_bad: Array = []
	for pid in presets:
		var p: Dictionary = _spec_for(String(pid))["params"]
		var w: Dictionary = FS.weights(p, String(pid))
		var sum := 0.0
		var mx := -1.0
		var mxk := ""
		for k in FS.PROFILE_KEYS:
			var v := float(w.get(k, -1.0))
			if v < -0.000001:
				weight_bad.append("%s.%s=%f" % [pid, k, v])
			sum += maxf(0.0, v)
			if v > mx:
				mx = v
				mxk = String(k)
		if absf(sum - 1.0) > 0.0001:
			weight_bad.append("%s sum=%f" % [pid, sum])
		if mxk != FS.dominant_shape(p, String(pid)) or not (mxk in FS.PROFILE_KEYS):
			dom_bad.append("%s dom=%s mx=%s" % [pid, FS.dominant_shape(p, String(pid)), mxk])
	_check(weight_bad.is_empty(), "8 母版权重非负且归一化（和为 1）", str(weight_bad.slice(0, 4)))
	_check(dom_bad.is_empty(), "8 母版主导脸型 = 权重最大项", str(dom_bad.slice(0, 4)))
	# 30 个随机种子权重也合法
	var rw_bad: Array = []
	for i in range(30):
		var spec: Dictionary = CharacterFactory.make_random_spec(7000 + i * 13, "random", 0, {}, false)
		var p2: Dictionary = (spec["params"] as Dictionary).duplicate(true)
		var arch2 := String(spec["archetype"])
		p2["archetype"] = arch2
		var w2: Dictionary = FS.weights(p2, arch2)
		var s2 := 0.0
		for k in FS.PROFILE_KEYS:
			var v2 := float(w2.get(k, 0.0))
			if v2 < -0.000001:
				rw_bad.append("%d.%s" % [i, k])
			s2 += maxf(0.0, v2)
		if absf(s2 - 1.0) > 0.0001:
			rw_bad.append("%d sum=%f" % [i, s2])
	_check(rw_bad.is_empty(), "30 个随机种子：脸型权重全部非负归一", str(rw_bad.slice(0, 4)))

	# 母版偏置确实拉开脸型（不是 8 个母版同一张脸）
	var w_clean: Dictionary = FS.weights(_spec_for("clean_youth")["params"], "clean_youth")
	var w_aunt: Dictionary = FS.weights(_spec_for("round_aunt")["params"], "round_aunt")
	var w_strong: Dictionary = FS.weights(_spec_for("strong_man")["params"], "strong_man")
	var w_elder: Dictionary = FS.weights(_spec_for("elder")["params"], "elder")
	var w_scholar: Dictionary = FS.weights(_spec_for("tall_scholar")["params"], "tall_scholar")
	_check(float(w_aunt["round"]) > float(w_clean["round"]) + 0.15, "圆脸妇人 round 权重明显高于清瘦少年", "aunt=%.3f clean=%.3f" % [float(w_aunt["round"]), float(w_clean["round"])])
	_check(float(w_strong["square"]) > float(w_aunt["square"]) + 0.15, "方脸壮汉 square 权重明显高于圆脸妇人", "strong=%.3f aunt=%.3f" % [float(w_strong["square"]), float(w_aunt["square"])])
	_check(FS.dominant_shape(_spec_for("strong_man")["params"], "strong_man") == "square", "方脸壮汉主导脸型 = square", str(FS.dominant_shape(_spec_for("strong_man")["params"], "strong_man")))
	_check(FS.dominant_shape(_spec_for("elder")["params"], "elder") == "long", "瘦削老者主导脸型 = long", str(FS.dominant_shape(_spec_for("elder")["params"], "elder")))
	_check(FS.dominant_shape(_spec_for("tall_scholar")["params"], "tall_scholar") == "long", "高挑书生主导脸型 = long", str(FS.dominant_shape(_spec_for("tall_scholar")["params"], "tall_scholar")))
	_check(float(w_scholar["long"]) > float(w_clean["long"]), "高挑书生 long 权重高于清瘦少年", "scholar=%.3f clean=%.3f" % [float(w_scholar["long"]), float(w_clean["long"])])

	# 轮廓半宽函数：6 套形状各不相同，且各母版下脸/中脸比例明显不同
	var prof_bad: Array = []
	for pid in presets:
		var pr: Array = FS.build_front_profile(_spec_for(String(pid))["params"], String(pid))
		if pr.size() != 15:
			prof_bad.append("%s n=%d" % [pid, pr.size()])
	_check(prof_bad.is_empty(), "build_front_profile 每个母版返回 15 点控制轮廓", str(prof_bad))
	# 用 6 套原型直接驱动（同一个参数底子 + 不同 archetype 偏置不足以纯隔离），这里对比真实母版的半宽曲线
	var hw_strong: Array = []
	var hw_elder: Array = []
	for v in [0.14, 0.30, 0.45, 0.62, 0.80, 0.92]:
		hw_strong.append(FS.half_width_at_v(_spec_for("strong_man")["params"], "strong_man", float(v)))
		hw_elder.append(FS.half_width_at_v(_spec_for("elder")["params"], "elder", float(v)))
	var jaw_ratio_strong := float(hw_strong[5]) / maxf(0.001, float(hw_strong[2]))
	var jaw_ratio_elder := float(hw_elder[5]) / maxf(0.001, float(hw_elder[2]))
	_check(jaw_ratio_strong > jaw_ratio_elder + 0.15, "方脸壮汉下颌/颧骨宽度比明显大于瘦削老者（下颌方 vs 下巴收窄）", "strong=%.3f elder=%.3f" % [jaw_ratio_strong, jaw_ratio_elder])
	var hw_aunt_cheek: Array = []
	var hw_scholar_cheek: Array = []
	for v in [0.35, 0.55, 0.75]:
		hw_aunt_cheek.append(FS.half_width_at_v(_spec_for("round_aunt")["params"], "round_aunt", float(v)))
		hw_scholar_cheek.append(FS.half_width_at_v(_spec_for("tall_scholar")["params"], "tall_scholar", float(v)))
	var cheek_delta := absf(float(hw_aunt_cheek[1]) - float(hw_scholar_cheek[1])) / maxf(0.001, float(hw_scholar_cheek[1]))
	_check(cheek_delta > 0.10, "圆脸妇人中脸半宽比高挑书生宽 10% 以上（圆脸 vs 长脸）", "delta=%.1f%%" % (cheek_delta * 100.0))

	# 参数直接调脸型：改 jaw_width / cheek_width 权重与半宽跟着变
	var base_p: Dictionary = _spec_for("clean_youth")["params"].duplicate(true)
	var w_base: Dictionary = FS.weights(base_p, "")
	var p_wide := base_p.duplicate(true)
	p_wide["jaw_width"] = 1.14
	p_wide["cheek_width"] = 1.10
	p_wide["forehead_width"] = 1.06
	var w_wide: Dictionary = FS.weights(p_wide, "")
	var p_round := base_p.duplicate(true)
	p_round["jaw_width"] = 0.86
	p_round["cheek_width"] = 1.10
	p_round["chin_width"] = 0.90
	p_round["forehead_width"] = 0.94
	var w_round: Dictionary = FS.weights(p_round, "")
	_check(w_wide != w_base and float(w_wide["square"]) > float(w_base["square"]), "调高 jaw/cheek/forehead 宽度 → square 权重上升", "base=%.3f wide=%.3f" % [float(w_base["square"]), float(w_wide["square"])])
	_check(w_round != w_base and float(w_round["round"]) > float(w_base["round"]) + 0.01, "调高 cheek 并收窄下颌 → round 权重上升", "base=%.3f round=%.3f" % [float(w_base["round"]), float(w_round["round"])])
	var hw_low := FS.half_width_at_v(p_wide, "", 0.8)
	var hw_high := FS.half_width_at_v(p_round, "", 0.8)
	_check(hw_low > 0.0 and hw_high > 0.0 and absf(hw_low - hw_high) > 0.02, "参数改变后同一位置的半宽实际改变（不是只改标签）", "wide=%.3f round=%.3f" % [hw_low, hw_high])

	# ---------- B. 脸型公式 FaceFormula ----------
	_log("=== B. 脸型公式（多母版轮廓 / 眼型 / 鼻型 / 嘴型 / 侧面） ===")
	var f_clean: Dictionary = _face_for("clean_youth")["face"]
	_check((f_clean.get("face_shape_weights", {}) as Dictionary).size() == 6, "FaceFormula 返回 6 项脸型权重")
	_check((f_clean.get("front_ctrl_pts", []) as Array).size() >= 20, "正面控制点扩充为多母版加密轮廓", "n=%d" % (f_clean.get("front_ctrl_pts", []) as Array).size())
	_check((f_clean.get("front_contour", PackedVector2Array()) as PackedVector2Array).size() > (f_clean.get("front_ctrl_pts", []) as Array).size(), "正面轮廓经 Catmull-Rom 平滑加密", "contour=%d ctrl=%d" % [(f_clean.get("front_contour", PackedVector2Array()) as PackedVector2Array).size(), (f_clean.get("front_ctrl_pts", []) as Array).size()])
	_check((f_clean.get("side_ctrl_pts", []) as Array).size() >= 10, "侧面轮廓控制点存在", "n=%d" % (f_clean.get("side_ctrl_pts", []) as Array).size())
	_check(f_clean.has("face_guard_rect") and (f_clean["face_guard_rect"] as Rect2).size.x > 0.0 and (f_clean["face_guard_rect"] as Rect2).size.y > 0.0, "脸部保护区矩形返回有效", str(f_clean.get("face_guard_rect", Rect2())))
	var guard_ratio := (f_clean["face_guard_rect"] as Rect2).size.y / maxf(0.001, float(f_clean["H"]))
	_check(guard_ratio > 0.55 and guard_ratio < 0.80, "脸部保护区高度约占头高 55%–80%（罩住脸颊下巴，不罩头顶头发）", "ratio=%.2f" % guard_ratio)
	var dom_mismatch: Array = []
	for pid in presets:
		var ctx := _spec_for(String(pid))
		var info: Dictionary = BodyFormula.compute(ctx["params"])
		info["__slots"] = ctx["slots"]
		var f: Dictionary = FaceFormula.compute(ctx["params"], info, ctx["slots"])
		if String(f.get("face_shape", "")) != FS.dominant_shape(ctx["params"], String(pid)):
			dom_mismatch.append("%s: %s vs %s" % [pid, f.get("face_shape", ""), FS.dominant_shape(ctx["params"], String(pid))])
	_check(dom_mismatch.is_empty(), "FaceFormula 的 face_shape 与 FaceShapes 主导脸型一致", str(dom_mismatch.slice(0, 3)))

	# 正面轮廓逐母版对比：8 个母版里至少 6 种明显不同的轮廓曲线
	var ctrl_by_preset: Dictionary = {}
	for pid in presets:
		var ctx2 := _spec_for(String(pid))
		var info2: Dictionary = BodyFormula.compute(ctx2["params"])
		info2["__slots"] = ctx2["slots"]
		var f2: Dictionary = FaceFormula.compute(ctx2["params"], info2, ctx2["slots"])
		ctrl_by_preset[String(pid)] = f2["front_ctrl_pts"]
	var distinct_cnt := 0
	for i in range(presets.size()):
		var unique := true
		for j in range(i):
			if _pts_dist(ctrl_by_preset[presets[i]], ctrl_by_preset[presets[j]]) < 0.4:
				unique = false
				break
		if unique:
			distinct_cnt += 1
	_check(distinct_cnt >= 6, "8 个母版中至少 6 个正面脸型轮廓互相明显不同（平均点距 ≥ 0.4px）", "distinct=%d" % distinct_cnt)

	# 眼型：四套眼型真正改变眼睛宽高/外眼角下垂
	var eye_round: Dictionary = _face_for("clean_youth", {"eyes": "eyes_round"})["face"]
	var eye_almond: Dictionary = _face_for("clean_youth", {"eyes": "eyes_almond"})["face"]
	var eye_narrow: Dictionary = _face_for("clean_youth", {"eyes": "eyes_narrow"})["face"]
	var eye_droopy: Dictionary = _face_for("clean_youth", {"eyes": "eyes_droopy"})["face"]
	_check(String(eye_round["eye_style"]) == "round" and String(eye_almond["eye_style"]) == "almond" and String(eye_narrow["eye_style"]) == "narrow" and String(eye_droopy["eye_style"]) == "droopy", "四套眼型部件 → eye_style 正确切换")
	var er: Dictionary = eye_round["eyes"]["L"]
	var ea: Dictionary = eye_almond["eyes"]["L"]
	var en: Dictionary = eye_narrow["eyes"]["L"]
	var ed: Dictionary = eye_droopy["eyes"]["L"]
	_check(float(er["h"]) > float(ea["h"]) + 0.3 and float(ea["h"]) > float(en["h"]) + 0.8, "眼型高度：圆眼 > 杏眼 > 细长眼（几何轮廓真变化）", "round=%.2f almond=%.2f narrow=%.2f" % [float(er["h"]), float(ea["h"]), float(en["h"])])
	_check(float(ed["outer_drop"]) > 0.1 and float(er["outer_drop"]) < 0.01, "垂眼角有 outer_drop 下垂量，圆眼没有", "droopy=%.2f round=%.2f" % [float(ed["outer_drop"]), float(er["outer_drop"])])
	_check(float(en["w"]) > float(er["w"]) + 0.5, "细长眼比圆眼更窄长（w 更大、h 更小）", "narrow w=%.2f round w=%.2f" % [float(en["w"]), float(er["w"])])

	# 鼻型 / 嘴型：样式切换 + 渲染像素确实不同
	var face_nose_dot: Dictionary = _face_for("clean_youth", {"nose": "nose_dot"})
	var face_nose_line: Dictionary = _face_for("clean_youth", {"nose": "nose_line"})
	_check(String(face_nose_dot["face"]["nose_style"]) == "dot" and String(face_nose_line["face"]["nose_style"]) == "line", "点鼻/线鼻部件 → nose_style 切换")
	var img_nose_dot: Image = CharacterRenderer.render(_spec_with_slot("clean_youth", "nose", "nose_dot"), "down", {"scale": 1, "supersample": 1})
	var img_nose_line: Image = CharacterRenderer.render(_spec_with_slot("clean_youth", "nose", "nose_line"), "down", {"scale": 1, "supersample": 1})
	_check(_bytes(img_nose_dot) != _bytes(img_nose_line), "点鼻与线鼻渲染画面不同")
	var face_mouth_smile: Dictionary = _face_for("clean_youth", {"mouth": "mouth_smile"})
	var face_mouth_neutral: Dictionary = _face_for("clean_youth", {"mouth": "mouth_neutral"})
	var lift_smile := float((face_mouth_smile["face"]["mouth"] as Dictionary)["corner_lift"])
	var lift_neutral := float((face_mouth_neutral["face"]["mouth"] as Dictionary)["corner_lift"])
	_check(lift_smile > lift_neutral + 0.3, "微笑嘴角上扬量大于平静嘴", "smile=%.2f neutral=%.2f" % [lift_smile, lift_neutral])

	# 侧面轮廓：不同脸型侧面也不同
	var side_strong: Array = _face_for("strong_man")["face"]["side_ctrl_pts"]
	var side_elder: Array = _face_for("elder")["face"]["side_ctrl_pts"]
	_check(_pts_dist(side_strong, side_elder) > 0.4, "方脸壮汉与瘦削老者的侧面轮廓点明显不同", "d=%.2f" % _pts_dist(side_strong, side_elder))

	# ---------- C. 腿型 / 手型 / 身形 ----------
	_log("=== C. 曲线腿型 / 手型 / 身形轮廓 / 骨架点 ===")
	var ctx_leg := _spec_for("clean_youth")
	var info_leg: Dictionary = BodyFormula.compute(ctx_leg["params"])
	var leg_res: Dictionary = LegFormula.compute(info_leg, ctx_leg["slots"], "down")
	_check(leg_res.has("legs") and (leg_res["legs"] as Dictionary).has("L") and (leg_res["legs"] as Dictionary).has("R"), "LegFormula 返回左右腿数据")
	var leg_l: Dictionary = leg_res["legs"]["L"]
	_check(leg_l.has("thigh_control") and (leg_l["thigh_control"] as Array).size() >= 3, "大腿轮廓带曲线控制点 thigh_control（≥3 点）", str(leg_l.get("thigh_control", [])))
	_check(leg_l.has("shin_control") and (leg_l["shin_control"] as Array).size() >= 3, "小腿轮廓带曲线控制点 shin_control（≥3 点）", str(leg_l.get("shin_control", [])))
	_check(leg_l.has("thigh_style") and leg_l.has("shin_style") and leg_l.has("knee_style"), "腿型带 thigh_style / shin_style / knee_style（可被槽位部件切换）")
	var tp_strong: Dictionary = _leg_for("strong_man")
	var tp_elder: Dictionary = _leg_for("elder")
	_check(float_array_diff(tp_strong["thigh_control"], tp_elder["thigh_control"]) > 0.05, "方脸壮汉与瘦削老者大腿曲线控制点不同（不只是放大缩小）", "diff=%.3f" % float_array_diff(tp_strong["thigh_control"], tp_elder["thigh_control"]))
	_check(float_array_diff(tp_strong["shin_control"], tp_elder["shin_control"]) > 0.03, "方脸壮汉与瘦削老者小腿曲线控制点不同", "diff=%.3f" % float_array_diff(tp_strong["shin_control"], tp_elder["shin_control"]))
	var poly_a: PackedVector2Array = LegFormula.profiled_limb_polygon(Vector2(0, 100), Vector2(0, 50), tp_strong["thigh_control"], 10)
	var poly_b: PackedVector2Array = LegFormula.profiled_limb_polygon(Vector2(0, 100), Vector2(0, 50), tp_elder["thigh_control"], 10)
	_check(poly_a.size() > 12 and poly_b.size() > 12 and poly_a != poly_b, "profiled_limb_polygon 曲线放样：控制点不同 → 腿轮廓多边形不同", "n=%d/%d" % [poly_a.size(), poly_b.size()])

	# 换大腿部件（thigh_slim vs thigh_strong）→ 渲染不同
	var s_thin := _spec_with_slot("clean_youth", "thigh_L", "thigh_slim")
	s_thin["slots"]["lower"] = "lower_trousers"
	var s_strong := _spec_with_slot("clean_youth", "thigh_L", "thigh_strong")
	s_strong["slots"]["lower"] = "lower_trousers"
	var img_thin: Image = CharacterRenderer.render(s_thin, "down", {"scale": 1, "supersample": 1})
	var img_strong: Image = CharacterRenderer.render(s_strong, "down", {"scale": 1, "supersample": 1})
	_check(_bytes(img_thin) != _bytes(img_strong), "左大腿换 thigh_slim / thigh_strong 渲染不同（腿型部件生效）")
	var s_shin_a := _spec_with_slot("clean_youth", "shin_L", "shin_slim")
	s_shin_a["slots"]["lower"] = "lower_trousers"
	var s_shin_b := _spec_with_slot("clean_youth", "shin_L", "shin_strong")
	s_shin_b["slots"]["lower"] = "lower_trousers"
	_check(_bytes(CharacterRenderer.render(s_shin_a, "down", {"scale": 1, "supersample": 1})) != _bytes(CharacterRenderer.render(s_shin_b, "down", {"scale": 1, "supersample": 1})), "左小腿换 shin_slim / shin_strong 渲染不同")

	# 躯干平滑轮廓
	var info_clean: Dictionary = BodyFormula.compute(ctx_leg["params"])
	var y_lo := float(info_clean["y_hip"])
	var y_hi := float(info_clean["y_shoulder_joint"])
	var torso_vals: Array = []
	for i in range(9):
		var y := lerpf(y_lo, y_hi, float(i) / 8.0)
		torso_vals.append(BodyFormula.torso_half_at(info_clean, y))
	var torso_finite := true
	for v in torso_vals:
		if not is_finite(float(v)) or float(v) <= 0.0:
			torso_finite = false
	_check(torso_finite, "torso_half_at 在髋→肩 9 个高度都返回正的有限半宽", str(torso_vals.slice(0, 3)))
	var info_belly: Dictionary = BodyFormula.compute(_spec_for("rich_shopkeeper")["params"])
	var belly_pt := float(info_belly.get("y_belly", info_belly["y_hip"]))
	_check(BodyFormula.belly_bump(info_belly, belly_pt) > 0.0, "富态掌柜腹部凸起 belly_bump > 0（肚子参数走平滑曲线）", "%.2f" % BodyFormula.belly_bump(info_belly, belly_pt))

	# 手型：姿态可直接指定 7 种手型，渲染像素不同
	var img_open: Image = CharacterRenderer.render(ctx_leg["spec"], "down", {"scale": 1, "supersample": 1, "pose": {"hand_L": "open", "hand_R": "hold"}})
	var img_fist: Image = CharacterRenderer.render(ctx_leg["spec"], "down", {"scale": 1, "supersample": 1, "pose": {"hand_L": "fist", "hand_R": "grip"}})
	var img_small: Image = CharacterRenderer.render(ctx_leg["spec"], "down", {"scale": 1, "supersample": 1, "pose": {"hand_L": "small", "hand_R": "broad"}})
	_check(_bytes(img_open) != _bytes(img_fist), "手型 open/hold 与 fist/grip 渲染不同")
	_check(_bytes(img_open) != _bytes(img_small), "手型 small/broad 与 open/hold 渲染不同")
	var hand_pose_variants := 0
	var hand_seen: Array = []
	for hn in ["open", "grip", "fist", "hold", "relaxed", "small", "broad"]:
		var im: Image = CharacterRenderer.render(ctx_leg["spec"], "down", {"scale": 1, "supersample": 1, "pose": {"hand_L": hn, "hand_R": hn}})
		var b := _bytes(im)
		var dup := false
		for hb in hand_seen:
			if hb == b:
				dup = true
				break
		if not dup:
			hand_seen.append(b)
			hand_pose_variants += 1
	_check(hand_pose_variants >= 5, "7 种手型里至少 5 种渲染像素互不相同", "distinct=%d" % hand_pose_variants)

	# 骨架：核心 20 点保留，总点数扩充到 ≥ 50，次级点随姿态变化
	var sk_down: Dictionary = BodyFormula.build_skeleton(info_clean, "down")
	var sk_left: Dictionary = BodyFormula.build_skeleton(info_clean, "left")
	_check((sk_down.get("core_names", []) as Array).size() == 20, "核心骨架点保持 20 个（R1 兼容）", "core=%d" % (sk_down.get("core_names", []) as Array).size())
	var all_n := (sk_down.get("all_names", []) as Array).size()
	_check(all_n >= 50, "骨架总点数扩充到 ≥ 50（含肩胛/肘/腕/手指/髋/膝/踝/脚趾/脊柱等次级点）", "all=%d" % all_n)
	_check((sk_down.get("joints", {}) as Dictionary).size() == all_n, "joints 字典覆盖全部骨架点", "joints=%d" % (sk_down.get("joints", {}) as Dictionary).size())
	_check((sk_down.get("secondary", {}) as Dictionary).size() >= 10, "次级骨架点字典 ≥ 10 项", "secondary=%d" % (sk_down.get("secondary", {}) as Dictionary).size())
	var sk_view_diff := 0
	for v in ["down", "up", "left", "right"]:
		var skv: Dictionary = BodyFormula.build_skeleton(info_clean, String(v))
		if String(skv.get("view", "")) == String(v):
			sk_view_diff += 1
	_check(sk_view_diff == 4, "四向骨架都能生成且 view 标记正确")
	var sk_raise_info: Dictionary = BodyFormula.compute(ctx_leg["params"], PoseLibrary.pose("raise", 0, "down"))
	var sk_raise: Dictionary = BodyFormula.build_skeleton(sk_raise_info, "down")
	var jr0: Dictionary = sk_down["joints"]
	var jr1: Dictionary = sk_raise["joints"]
	var moved_names: Array = []
	for jn in jr0.keys():
		if jr1.has(jn) and jn != "root":
			var a: Vector2 = jr0[jn]
			var b: Vector2 = jr1[jn]
			if a.distance_to(b) > 0.5:
				moved_names.append(String(jn))
	_check(moved_names.size() >= 3, "抬手动作用到的骨架点随姿态移动（≥3 个关节位移 > 0.5px）", str(moved_names.slice(0, 6)))

	# ---------- D. 四向整体渲染差异 ----------
	_log("=== D. 四向渲染差异与回归 ===")
	var hashes: Dictionary = {}
	for pid in presets:
		var ss: Dictionary = _spec_for(String(pid))["spec"]
		for d in ["down", "up", "left", "right"]:
			var img: Image = CharacterRenderer.render(ss, String(d), {"scale": 1, "supersample": 1})
			if img == null or img.get_width() != 192 or img.get_height() != 288:
				hashes["BAD_" + String(pid) + "_" + String(d)] = true
			else:
				hashes["%s_%s_%d" % [pid, d, hash(img.get_data())]] = true
	_check(hashes.size() == 32, "8 母版 × 4 向全部渲染成功且 32 张画面互不相同", "unique=%d" % hashes.size())
	# 同一角色 1× vs 2× 超采样尺寸与变化
	var im1: Image = CharacterRenderer.render(ctx_leg["spec"], "down", {"scale": 1, "supersample": 1})
	var im2: Image = CharacterRenderer.render(ctx_leg["spec"], "down", {"scale": 1, "supersample": 2})
	_check(im2.get_width() == 192 and im2.get_height() == 288 and _bytes(im1) != _bytes(im2), "2× 超采样仍输出 192×288 但边缘像素更平滑（与 1× 不同）")
	# 7 项动作都能渲染，不报错且同动作不同帧像素不同
	var ctx_act := _spec_for("clean_youth")
	var action_missing: Array = []
	for aid in ["stand", "walk", "injured_walk", "injured_hold", "carry", "cane", "raise"]:
		var frames_hash: Dictionary = {}
		for fi in range(6):
			var ia: Image = CharacterRenderer.render(ctx_act["spec"], "down", {"scale": 1, "supersample": 1, "action": String(aid), "frame": fi})
			if ia == null or ia.get_width() != 192:
				action_missing.append("%s#%d" % [aid, fi])
			else:
				frames_hash[hash(ia.get_data())] = true
		if frames_hash.size() < 3:
			action_missing.append("%s:只有%d种画面" % [aid, frames_hash.size()])
	_check(action_missing.is_empty(), "7 套动作 × 6 帧全部可渲染，且每套动作 6 帧里至少 3 种不同画面（不是静止图凑数）", str(action_missing.slice(0, 5)))

	_finish()


func _finish() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REPORT.get_base_dir()))
	var tail := "=== SUMMARY paperdoll_r2_formula_test: PASS=%d FAIL=%d ===" % [_pass, _fail]
	_lines.append(tail)
	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)


func _spec_with_slot(pid: String, slot: String, part: String) -> Dictionary:
	var ctx := _spec_for(pid)
	var s: Dictionary = ctx["spec"]
	var slots: Dictionary = (s.get("slots", {}) as Dictionary).duplicate(true)
	slots[slot] = part
	s["slots"] = slots
	return s


func _leg_for(pid: String) -> Dictionary:
	var ctx := _spec_for(pid)
	var info: Dictionary = BodyFormula.compute(ctx["params"])
	var legs: Dictionary = LegFormula.compute(info, ctx["slots"], "down")
	return legs["legs"]["L"]


func _pts_dist(a: Variant, b: Variant) -> float:
	if not (a is Array) or not (b is Array):
		return 0.0
	var aa: Array = a
	var bb: Array = b
	var n := mini(aa.size(), bb.size())
	if n == 0:
		return 0.0
	var total := 0.0
	for i in range(n):
		var pa: Variant = aa[i]
		var pb: Variant = bb[i]
		if pa is Vector2 and pb is Vector2:
			total += (pa as Vector2).distance_to(pb as Vector2)
	return total / float(n)


func _num_of(v: Variant) -> float:
	## 曲线控制点形如 [[t, r], ...]：取半径分量 r；纯数字直接取值
	if v is Array or v is PackedFloat32Array:
		var arr: Array = Array(v)
		if arr.size() >= 2:
			return float(arr[1])
		if arr.size() == 1:
			return float(arr[0])
		return 0.0
	if v is Vector2:
		return (v as Vector2).y
	return float(v)


func float_array_diff(a: Variant, b: Variant) -> float:
	if not (a is Array) or not (b is Array):
		return 0.0
	var aa: Array = a
	var bb: Array = b
	var n := mini(aa.size(), bb.size())
	if n == 0:
		return 0.0
	var total := 0.0
	for i in range(n):
		total += absf(_num_of(aa[i]) - _num_of(bb[i]))
	return total / float(n)
