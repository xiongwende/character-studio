extends SceneTree
## 随机人物工坊 R2 · 动作姿态库 / 骨架点 / 遮挡修复（脸不被衣饰头发穿透）测试
## 用法：godot --headless --path <工程根> --script res://addons/character_studio/tests/paperdoll_r2_motion_test.gd

const CharacterFactory := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const BodyFormula := preload("res://addons/character_studio/paperdoll/formula/body_formula.gd")
const FaceFormula := preload("res://addons/character_studio/paperdoll/formula/face_formula.gd")
const PaletteFormula := preload("res://addons/character_studio/paperdoll/formula/palette_formula.gd")
const PoseLibrary := preload("res://addons/character_studio/paperdoll/motion/pose_library.gd")
const CharacterRenderer := preload("res://addons/character_studio/paperdoll/render/character_renderer.gd")

const REPORT := "res://build/stage_studio/paperdoll_test/r2/paperdoll_r2_motion_report.txt"
const ANCHOR_X := 96.0
const ANCHOR_Y := 270.0
const ACTIONS := ["stand", "walk", "injured_walk", "injured_hold", "carry", "cane", "raise"]

var _lines: Array[String] = []
var _pass := 0
var _fail := 0


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	_lines.append(s)
	print("[r2_motion] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _spec_preset(pid: String, seed_value: int = 20261220) -> Dictionary:
	return CharacterFactory.make_from_preset(pid, seed_value)


func _colors(spec: Dictionary) -> Dictionary:
	var params: Dictionary = spec.get("params", {})
	var palette_id := String(spec.get("palette", "qinghe"))
	var variation := float(params.get("palette_variation", 0.0))
	var seed_i := int(spec.get("seed", 1))
	return PaletteFormula.resolve(palette_id, variation, "%d|%s" % [seed_i, palette_id])


func _face_geom(spec: Dictionary) -> Dictionary:
	var p: Dictionary = (spec.get("params", {}) as Dictionary).duplicate(true)
	p["archetype"] = String(spec.get("archetype", ""))
	var slots: Dictionary = PartLibrary.expand_slots(spec.get("slots", {}), String(spec.get("archetype", "")))
	var info: Dictionary = BodyFormula.compute(p)
	info["archetype"] = String(spec.get("archetype", ""))
	info["__slots"] = slots
	var face: Dictionary = FaceFormula.compute(p, info, slots)
	return {"face": face, "info": info}


func _color_close(a: Color, b: Color, tol: float = 0.06) -> bool:
	return absf(a.r - b.r) <= tol and absf(a.g - b.g) <= tol and absf(a.b - b.b) <= tol


func _count_color_in_local_rect(img: Image, rect: Rect2, col: Color, tol: float = 0.06, step: int = 1) -> int:
	## 局部坐标（y 向上）矩形内，与 col 接近的像素数；只统计不透明像素
	var x0: int = maxi(0, int(floor(ANCHOR_X + rect.position.x)))
	var x1: int = mini(img.get_width() - 1, int(ceil(ANCHOR_X + rect.end.x)))
	var y0: int = maxi(0, int(floor(ANCHOR_Y - rect.end.y)))
	var y1: int = mini(img.get_height() - 1, int(ceil(ANCHOR_Y - rect.position.y)))
	var n := 0
	for py in range(y0, y1 + 1, step):
		for px in range(x0, x1 + 1, step):
			var c := img.get_pixel(px, py)
			if c.a > 0.6 and _color_close(c, col, tol):
				n += 1
	return n


func _count_color_total_in_local_rect(img: Image, rect: Rect2, step: int = 1) -> int:
	var x0: int = maxi(0, int(floor(ANCHOR_X + rect.position.x)))
	var x1: int = mini(img.get_width() - 1, int(ceil(ANCHOR_X + rect.end.x)))
	var y0: int = maxi(0, int(floor(ANCHOR_Y - rect.end.y)))
	var y1: int = mini(img.get_height() - 1, int(ceil(ANCHOR_Y - rect.position.y)))
	var n := 0
	for py in range(y0, y1 + 1, step):
		for px in range(x0, x1 + 1, step):
			if img.get_pixel(px, py).a > 0.6:
				n += 1
	return n


func _run() -> void:
	_log("=== A. 动作姿态库（7 套动作 × 4 向 × 6 帧 @8fps） ===")
	var ids: Array = PoseLibrary.action_ids()
	_check(ids.size() == 7, "动作库共 7 套动作", str(ids))
	_check(str(ids) == str(ACTIONS), "动作 id 与顺序符合设计（站立/行走/跛行/捂伤/负重/拄拐/抬手）", str(ids))
	_check(PoseLibrary.FRAME_COUNT == 6 and PoseLibrary.FPS == 8, "帧数 6、帧率 8fps", "%d 帧 @%d" % [PoseLibrary.FRAME_COUNT, PoseLibrary.FPS])
	_check(str(PoseLibrary.DIRS) == str(["down", "up", "left", "right"]), "四向顺序 down/up/left/right", str(PoseLibrary.DIRS))
	var meta_bad: Array = []
	for aid in ACTIONS:
		var m: Dictionary = PoseLibrary.get_action(aid)
		if m.is_empty() or String(m.get("label", "")) == "" or String(m.get("desc", "")) == "" or int(m.get("frames", 0)) != 6 or int(m.get("fps", 0)) != 8 or not bool(m.get("loop", false)):
			meta_bad.append(aid)
	_check(meta_bad.is_empty(), "7 套动作元数据齐全（label/desc/frames=6/fps=8/loop）", str(meta_bad))
	_check(String(PoseLibrary.action_label("cane")).find("拐") >= 0 and String(PoseLibrary.action_label("injured_walk")).find("跛") >= 0, "动作中文标签可读（拄拐/跛行）", PoseLibrary.action_label("cane") + " / " + PoseLibrary.action_label("injured_walk"))
	_check(String(PoseLibrary.get_action("cane").get("prop", "")) == "staff", "拄拐动作自动配 staff 支撑手杖", str(PoseLibrary.get_action("cane").get("prop", "")))
	_check(PoseLibrary.get_action("nope").is_empty() and PoseLibrary.action_label("nope") == "nope", "未知动作 id 安全返回空/原样标签")

	# 每套动作 × 每向 × 每帧：姿态字典字段齐全、数值有限、幅度合理、帧间确有变化
	var pose_bad: Array = []
	var static_bad: Array = []
	for aid in ACTIONS:
		for d in ["down", "up", "left", "right"]:
			var frame_sigs: Dictionary = {}
			for fi in range(6):
				var pose: Dictionary = PoseLibrary.pose(String(aid), fi, String(d))
				if pose.is_empty():
					pose_bad.append("%s_%s_%d 空" % [aid, d, fi])
					continue
				for key in ["action", "frame", "frames", "fps", "loop", "direction", "root_x", "upper_bob", "torso_rot_deg", "head_rot_deg", "arm_L", "arm_R", "leg_L", "leg_R", "hand_L", "hand_R", "prop"]:
					if not pose.has(key):
						pose_bad.append("%s_%s_%d 缺 %s" % [aid, d, fi, key])
				var nums := [float(pose.get("root_x", 0.0)), float(pose.get("upper_bob", 0.0)), float(pose.get("torso_rot_deg", 0.0)), float(pose.get("head_rot_deg", 0.0))]
				for v in nums:
					if not is_finite(float(v)):
						pose_bad.append("%s_%s_%d 非有限数" % [aid, d, fi])
				if absf(float(pose.get("root_x", 0.0))) > 16.0 or absf(float(pose.get("upper_bob", 0.0))) > 8.0 or absf(float(pose.get("torso_rot_deg", 0.0))) > 30.0 or absf(float(pose.get("head_rot_deg", 0.0))) > 25.0:
					pose_bad.append("%s_%s_%d 幅度异常 root=%s bob=%s torso=%s head=%s" % [aid, d, fi, pose.get("root_x"), pose.get("upper_bob"), pose.get("torso_rot_deg"), pose.get("head_rot_deg")])
				for side_k in ["arm_L", "arm_R"]:
					var a: Dictionary = pose.get(side_k, {})
					if not (a.has("shoulder") and a.has("elbow")):
						pose_bad.append("%s_%s_%d 缺 %s" % [aid, d, fi, side_k])
					else:
						if absf(float(a["shoulder"])) > 175.0 or absf(float(a["elbow"])) > 175.0:
							pose_bad.append("%s_%s_%d %s 角度超界" % [aid, d, fi, side_k])
				for side_k in ["leg_L", "leg_R"]:
					var l: Dictionary = pose.get(side_k, {})
					if not (l.has("hip") and l.has("knee") and l.has("lift")):
						pose_bad.append("%s_%s_%d 缺 %s" % [aid, d, fi, side_k])
					else:
						if absf(float(l["hip"])) > 70.0 or absf(float(l["knee"])) > 85.0 or absf(float(l["lift"])) > 16.0:
							pose_bad.append("%s_%s_%d %s 幅度超界 hip=%s knee=%s lift=%s" % [aid, d, fi, side_k, l["hip"], l["knee"], l["lift"]])
				if int(pose.get("frame", -1)) != fi or int(pose.get("frames", -1)) != 6 or int(pose.get("fps", -1)) != 8:
					pose_bad.append("%s_%s_%d 元字段不一致" % [aid, d, fi])
				if String(pose.get("action", "")) != String(aid) or String(pose.get("direction", "")) != String(d):
					pose_bad.append("%s_%s_%d 动作/方向标记错" % [aid, d, fi])
				var sig := JSON.stringify({"root_x": float(pose.get("root_x", 0.0)), "upper_bob": float(pose.get("upper_bob", 0.0)), "torso": float(pose.get("torso_rot_deg", 0.0)), "arm_L": pose.get("arm_L"), "arm_R": pose.get("arm_R"), "leg_L": pose.get("leg_L"), "leg_R": pose.get("leg_R")})
				frame_sigs[sig] = true
			if frame_sigs.size() < 3:
				static_bad.append("%s_%s 只有%d种姿态" % [aid, d, frame_sigs.size()])
	_check(pose_bad.is_empty(), "7 动作 × 4 向 × 6 帧 = 168 个姿态字段齐全、数值有限且幅度合理", str(pose_bad.slice(0, 4)))
	_check(static_bad.is_empty(), "每套动作每个方向 6 帧里至少 3 种不同姿态（呼吸/摆臂/迈步在动）", str(static_bad.slice(0, 4)))

	# 动作特征：行走左右腿交替、侧视迈步最大；跛行/捂伤单手捂腹；负重双手抓带；拄拐持杖；抬手抬臂
	var walk_side_hips: Array = []
	var walk_side_knees: Array = []
	var walk_down_lifts: Array = []
	for fi in range(6):
		var pw: Dictionary = PoseLibrary.pose("walk", fi, "left")
		walk_side_hips.append(snappedf(float(pw["leg_L"]["hip"]), 0.1))
		walk_side_knees.append(snappedf(float(pw["leg_L"]["knee"]), 0.1))
		var pd: Dictionary = PoseLibrary.pose("walk", fi, "down")
		walk_down_lifts.append([snappedf(float(pd["leg_L"]["lift"]), 0.01), snappedf(float(pd["leg_R"]["lift"]), 0.01), snappedf(float(pd["arm_L"]["shoulder"]), 0.1), snappedf(float(pd["arm_R"]["shoulder"]), 0.1)])
	var hip_min: float = walk_side_hips.min()
	var hip_max: float = walk_side_hips.max()
	_check(hip_max - hip_min >= 20.0, "侧视行走：左腿髋关节前后摆动幅度 ≥ 20°（真迈步不是原地抖）", "min=%.1f max=%.1f" % [hip_min, hip_max])
	_check(walk_side_knees.max() >= 25.0, "侧视行走：摆动腿有屈膝（knee 最大 ≥ 25°）", str(walk_side_knees))
	var leg_alt := false
	var arm_diff_max := -999.0
	var arm_diff_min := 999.0
	for row in walk_down_lifts:
		if absf(float(row[0]) - float(row[1])) > 0.8:
			leg_alt = true
		var ad := float(row[2]) - float(row[3])
		arm_diff_max = maxf(arm_diff_max, ad)
		arm_diff_min = minf(arm_diff_min, ad)
	_check(leg_alt and arm_diff_max >= 2.5 and arm_diff_min <= -2.5, "正面行走：左右脚提脚高度交替 + 双臂反相摆动（差值由负转正）", "%s max=%.1f min=%.1f" % [str(walk_down_lifts.slice(0, 3)), arm_diff_max, arm_diff_min])
	# 捂腹：受伤两动作右手在腹前（正背视 elbow 负值内收、侧视大折角）
	var inj_d: Dictionary = PoseLibrary.pose("injured_hold", 2, "down")
	var inj_s: Dictionary = PoseLibrary.pose("injured_hold", 2, "left")
	_check(float(inj_d["arm_R"]["elbow"]) < -60.0 and String(inj_d["hand_R"]) == "hold", "正面捂伤站立：右臂内收按腹 + 手型 hold", "elbow=%.1f hand=%s" % [float(inj_d["arm_R"]["elbow"]), String(inj_d["hand_R"])])
	_check(float(inj_s["arm_R"]["elbow"]) > 90.0, "侧视捂伤站立：右前臂折回腹前（elbow > 90°）", "elbow=%.1f" % float(inj_s["arm_R"]["elbow"]))
	var inj_w: Dictionary = PoseLibrary.pose("injured_walk", 3, "down")
	_check(String(inj_w["hand_R"]) == "hold" and absf(float(inj_w["torso_rot_deg"])) >= 2.0, "受伤跛行：捂腹 + 躯干侧倾前倾", "torso=%.1f" % float(inj_w["torso_rot_deg"]))
	var leg_asym := 0.0
	for fi in range(6):
		var iw: Dictionary = PoseLibrary.pose("injured_walk", fi, "left")
		leg_asym = maxf(leg_asym, absf(float(iw["leg_L"]["hip"]) - float(iw["leg_R"]["hip"])) + absf(float(iw["leg_L"]["knee"]) - float(iw["leg_R"]["knee"])))
	_check(leg_asym >= 8.0, "侧视受伤跛行：左右腿步态不对称（伤腿小步拖行）", "asym=%.1f" % leg_asym)
	var carry_pose: Dictionary = PoseLibrary.pose("carry", 0, "down")
	_check(String(carry_pose["hand_L"]) == "grip" and String(carry_pose["hand_R"]) == "grip" and float(carry_pose["arm_L"]["elbow"]) < -40.0 and float(carry_pose["arm_R"]["elbow"]) < -40.0, "负重：双手抓肩带（grip + 双前臂内收）", str([carry_pose["hand_L"], carry_pose["hand_R"]]))
	var carry_s: Dictionary = PoseLibrary.pose("carry", 1, "left")
	_check(float(carry_s["arm_L"]["elbow"]) > 80.0 and float(carry_s["arm_R"]["elbow"]) > 80.0, "侧视负重：双臂折回胸前抓带（不再僵直前伸）", "L=%.1f R=%.1f" % [float(carry_s["arm_L"]["elbow"]), float(carry_s["arm_R"]["elbow"])])
	var cane_pose: Dictionary = PoseLibrary.pose("cane", 0, "down")
	_check(String(cane_pose["prop"]) == "staff" and String(cane_pose["hand_R"]) == "grip" and float(cane_pose["arm_R"]["shoulder"]) > 10.0, "拄拐：右手握杖前伸 + prop=staff", "sh=%.1f" % float(cane_pose["arm_R"]["shoulder"]))
	var raise_max := 0.0
	for fi in range(6):
		raise_max = maxf(raise_max, float(PoseLibrary.pose("raise", fi, "down")["arm_R"]["shoulder"]))
	_check(raise_max >= 100.0, "抬手/持物：右臂抬起肩角峰值 ≥ 100°", "max=%.1f" % raise_max)
	var stand_pose: Dictionary = PoseLibrary.pose("stand", 2, "down")
	_check(String(stand_pose["prop"]) == "none" and absf(float(stand_pose["arm_R"]["shoulder"])) < 10.0, "自然站立：无道具、双臂自然下垂")
	# 不同动作之间姿态确实不同（frame 0 正面两两比较）
	var diff_actions := 0
	for i in range(ACTIONS.size()):
		var pi: Dictionary = PoseLibrary.pose(String(ACTIONS[i]), 0, "down")
		var sig_i := JSON.stringify([pi["arm_L"], pi["arm_R"], pi["leg_L"], pi["leg_R"], pi["upper_bob"], pi["torso_rot_deg"], pi["prop"], pi["hand_L"], pi["hand_R"]])
		var dup := false
		for j in range(i):
			var pj: Dictionary = PoseLibrary.pose(String(ACTIONS[j]), 0, "down")
			var sig_j := JSON.stringify([pj["arm_L"], pj["arm_R"], pj["leg_L"], pj["leg_R"], pj["upper_bob"], pj["torso_rot_deg"], pj["prop"], pj["hand_L"], pj["hand_R"]])
			if sig_i == sig_j:
				dup = true
		if not dup:
			diff_actions += 1
	_check(diff_actions == 7, "7 套动作姿态两两不同（不是同一套姿态换标签）", "distinct=%d" % diff_actions)

	_log("=== B. 姿态联动骨架与落地 ===")
	var sp := _spec_preset("clean_youth")
	var p0: Dictionary = (sp["params"] as Dictionary).duplicate(true)
	p0["archetype"] = "clean_youth"
	var sk_bad: Array = []
	var ground_bad: Array = []
	for aid in ACTIONS:
		for d in ["down", "up", "left", "right"]:
			for fi in range(6):
				var info: Dictionary = BodyFormula.compute(p0, PoseLibrary.pose(String(aid), fi, String(d)))
				var sk: Dictionary = BodyFormula.build_skeleton(info, String(d))
				var joints: Dictionary = sk.get("joints", {})
				if joints.size() < 50:
					sk_bad.append("%s_%s_%d 点数=%d" % [aid, d, fi, joints.size()])
				for jn in joints.keys():
					var jv: Vector2 = joints[jn]
					if not is_finite(jv.x) or not is_finite(jv.y):
						sk_bad.append("%s_%s_%d.%s 非有限" % [aid, d, fi, jn])
				var g := BodyFormula.ground_dy_for(info, String(d))
				if not is_finite(g) or absf(g) > 30.0:
					ground_bad.append("%s_%s_%d dy=%s" % [aid, d, fi, g])
	_check(sk_bad.is_empty(), "7 动作 × 4 向 × 6 帧：骨架 ≥ 50 点全部为有限坐标", str(sk_bad.slice(0, 3)))
	_check(ground_bad.is_empty(), "全部动作帧 ground_dy_for 有限且 |dy| ≤ 30（脚底落地补偿合理）", str(ground_bad.slice(0, 3)))
	# 迈步时脚踝确实前后移动；不同动作骨架不同
	var info_w0: Dictionary = BodyFormula.compute(p0, PoseLibrary.pose("walk", 0, "left"))
	var info_w3: Dictionary = BodyFormula.compute(p0, PoseLibrary.pose("walk", 3, "left"))
	var jw0: Dictionary = BodyFormula.build_skeleton(info_w0, "left")["joints"]
	var jw3: Dictionary = BodyFormula.build_skeleton(info_w3, "left")["joints"]
	var ankle_swing := (jw0["ankle_L"] as Vector2).distance_to(jw3["ankle_L"] as Vector2)
	_check(ankle_swing > 3.0, "侧视行走半周期内左踝位移 > 3px（骨架跟着步态动）", "%.2f" % ankle_swing)
	var info_r0: Dictionary = BodyFormula.compute(p0, PoseLibrary.pose("raise", 0, "down"))
	var jr: Dictionary = BodyFormula.build_skeleton(info_r0, "down")["joints"]
	var j_rest: Dictionary = BodyFormula.build_skeleton(BodyFormula.compute(p0), "down")["joints"]
	_check((jr["palm_R"] as Vector2).y > (j_rest["palm_R"] as Vector2).y + 10.0, "抬手动作：右手掌骨架点明显高于站立", "rest_y=%.1f raise_y=%.1f" % [(j_rest["palm_R"] as Vector2).y, (jr["palm_R"] as Vector2).y])
	# 道具手杖：cane 与 stand 渲染不同，且手杖像素延伸到脚边
	var im_cane: Image = CharacterRenderer.render(sp, "down", {"scale": 1, "supersample": 1, "action": "cane", "frame": 0})
	var im_stand: Image = CharacterRenderer.render(sp, "down", {"scale": 1, "supersample": 1, "action": "stand", "frame": 0})
	_check(im_cane.get_data() != im_stand.get_data(), "拄拐动作自动绘出支撑手杖（画面与站立不同）")
	# 挑 5 个种子、7 动作第 0 帧都能渲染
	var act_render_bad: Array = []
	for i in range(5):
		var ss: Dictionary = CharacterFactory.make_random_spec(5100 + i * 71, "random", 0, {}, false)
		for aid in ACTIONS:
			var ia: Image = CharacterRenderer.render(ss, "down", {"scale": 1, "supersample": 1, "action": String(aid), "frame": 2})
			if ia == null or ia.get_width() != 192 or ia.get_height() != 288:
				act_render_bad.append("%d.%s" % [i, aid])
	_check(act_render_bad.is_empty(), "5 个随机人物 × 7 动作均可渲染 192×288 不报错", str(act_render_bad.slice(0, 3)))

	_log("=== C. 遮挡修复：衣服/头饰不穿透脸，头发不长在脸上 ===")
	# C1 胡须部件限制：圆脸妇人/清瘦少年/孩童不再抽到络腮胡/山羊胡/八字胡/胡茬
	var beard_bad: Array = []
	for arch in ["round_aunt", "clean_youth", "child"]:
		for cand in PartLibrary.candidates_for_slot("beard", String(arch)):
			if String(cand) != "beard_none":
				beard_bad.append("%s:%s" % [arch, cand])
	_check(beard_bad.is_empty(), "圆脸妇人 / 清瘦少年 / 孩童 的胡须候选只剩 beard_none（不再长出络腮胡）", str(beard_bad))
	var beard_allowed := 0
	for arch in ["elder", "strong_man", "sturdy_farmer", "rich_shopkeeper", "tall_scholar"]:
		var cands: Array = PartLibrary.candidates_for_slot("beard", String(arch))
		if cands.size() > 1:
			beard_allowed += 1
	_check(beard_allowed >= 3, "老者/壮汉/农人/掌柜/书生 仍可保留胡须候选（不是一刀切禁掉胡须）", "allowed=%d" % beard_allowed)
	# 30 个随机种子：上述三类母版不会随机出胡须
	var rand_beard_bad: Array = []
	for i in range(30):
		var rs: Dictionary = CharacterFactory.make_random_spec(8100 + i * 29, "random", 0, {}, false)
		var arch := String(rs.get("archetype", ""))
		if arch in ["round_aunt", "clean_youth", "child"]:
			var bv := String((rs.get("slots", {}) as Dictionary).get("beard", ""))
			if bv != "beard_none" and bv != "":
				rand_beard_bad.append("%d:%s:%s" % [i, arch, bv])
	_check(rand_beard_bad.is_empty(), "30 个随机种子：圆脸妇人/清瘦少年/孩童 均无胡须", str(rand_beard_bad.slice(0, 3)))

	# C2 脸部保护区像素：衣料色不得出现在脸中央；无胡须人物下半脸/脸颊不得出现头发色块；
	#    发际线控制点必须是单条平顺拱形（不再在 ±0.5R 处下垂成“两条粗眉毛”）
	var presets: Array = LibraryData.get_preset_ids()
	var cloth_leak: Array = []
	var beard_leak: Array = []
	var hair_on_face: Array = []
	var hairline_bad: Array = []
	for pid in presets:
		for seed_v in [20261220, 11, 77]:
			var spec := _spec_preset(String(pid), seed_v)
			var fg := _face_geom(spec)
			var face: Dictionary = fg["face"]
			var info: Dictionary = fg["info"]
			var R: float = float(face["R"])
			var H: float = float(face["H"])
			var y_top: float = float(face["y_top"])
			var core_face := Rect2(-0.62 * R, y_top - 0.84 * H, 1.24 * R, 0.60 * H)
			var cols := _colors(spec)
			var slots_n: Dictionary = PartLibrary.expand_slots(spec.get("slots", {}), String(spec.get("archetype", "")))
			var beard_slot := String(slots_n.get("beard", "beard_none"))
			# 发际线控制点几何检查（不依赖像素/抗锯齿，直接验证 R2 修复的平顺拱形）
			var hl_pts: PackedVector2Array = CharacterRenderer._hairline_cap_points({"p": info, "f": face}, 0.205)
			# 返回值后 7 点为发际线：[-R*.90, -R*.62, -R*.30, 0, +R*.30, +R*.62, +R*.90]（倒序排列）
			if hl_pts.size() < 7:
				hairline_bad.append("%s/%d 发际线点数=%d" % [pid, seed_v, hl_pts.size()])
			else:
				var n0: int = hl_pts.size()
				var p_side_l: Vector2 = hl_pts[n0 - 7]
				var p_62_l: Vector2 = hl_pts[n0 - 6]
				var p_30_l: Vector2 = hl_pts[n0 - 5]
				var p_c: Vector2 = hl_pts[n0 - 4]
				var p_30_r: Vector2 = hl_pts[n0 - 3]
				var p_62_r: Vector2 = hl_pts[n0 - 2]
				var p_side_r: Vector2 = hl_pts[n0 - 1]
				var arch_ok := p_c.y > p_30_l.y and p_c.y > p_30_r.y and p_30_l.y > p_62_l.y and p_30_r.y > p_62_r.y and p_62_l.y > p_side_l.y and p_62_r.y > p_side_r.y
				var nom_v := (y_top - p_c.y) / H
				var edge_v := (y_top - p_side_l.y) / H
				var edge_vr := (y_top - p_side_r.y) / H
				if not arch_ok or absf(edge_v - nom_v) > 0.13 or absf(edge_vr - nom_v) > 0.13 or absf((y_top - p_c.y) - H * 0.205) > 0.08 * H:
					hairline_bad.append("%s/%d arch=%s v=%.3f/%.3f/%.3f" % [pid, seed_v, str(arch_ok), nom_v, edge_v, edge_vr])
			for d in ["down", "left"]:
				var img: Image = CharacterRenderer.render(spec, String(d), {"scale": 1, "supersample": 1})
				var total := _count_color_total_in_local_rect(img, core_face)
				if total < 20:
					cloth_leak.append("%s/%d/%s 脸部有效像素过少(%d)" % [pid, seed_v, d, total])
					continue
				var leaks := 0
				for ck in ["cloth_main", "trousers", "accent"]:
					if cols.has(ck):
						leaks += _count_color_in_local_rect(img, core_face, cols[ck], 0.012)
				if leaks > 2:
					cloth_leak.append("%s/%d/%s 衣料入脸 %dpx/%d" % [pid, seed_v, d, leaks, total])
				if cols.has("hair"):
					# 无胡须：下半脸（嘴下到下巴中央）不得有头发色块
					if beard_slot == "beard_none":
						var lower_face := Rect2(-0.42 * R, y_top - 0.93 * H, 0.84 * R, 0.12 * H)
						var hpx := _count_color_in_local_rect(img, lower_face, cols["hair"], 0.02)
						if hpx > 3:
							beard_leak.append("%s/%d/%s 无胡须下半脸黑块 %dpx" % [pid, seed_v, d, hpx])
						# 脸颊/眼周（眉弓以下、嘴以上，x ±0.50R）不得有头发色块（鬓发/刘海不横穿脸）
						var cheek_zone := Rect2(-0.50 * R, y_top - 0.80 * H, 1.0 * R, 0.40 * H)
						var stray := _count_color_in_local_rect(img, cheek_zone, cols["hair"], 0.02)
						if stray > 4:
							hair_on_face.append("%s/%d/%s 脸颊眼周头发色 %dpx" % [pid, seed_v, d, stray])
	_check(cloth_leak.is_empty(), "24 个人物 × 正/侧视：脸部中央无衣料色穿透（≤2px 边缘抗锯齿）", str(cloth_leak.slice(0, 4)))
	_check(beard_leak.is_empty(), "无胡须人物下半脸无头发色块（原“侧脸黑胡子”问题不复发）", str(beard_leak.slice(0, 4)))
	_check(hair_on_face.is_empty(), "无胡须人物脸颊/眼周无横穿脸部的头发色块（原“正面像两条粗眉毛”问题不复发）", str(hair_on_face.slice(0, 4)))
	_check(hairline_bad.is_empty(), "发际线控制点为单条平顺拱形：中心最高、向两侧单调下降，无 ±0.5R 下垂双峰", str(hairline_bad.slice(0, 4)))

	# 30 个随机种子同套脸部检查（正面）
	var rand_leak: Array = []
	for i in range(30):
		var rs: Dictionary = CharacterFactory.make_random_spec(9000 + i * 37, "random", 0, {}, false)
		var fg2 := _face_geom(rs)
		var face2: Dictionary = fg2["face"]
		var R2: float = float(face2["R"])
		var H2: float = float(face2["H"])
		var y2: float = float(face2["y_top"])
		var cf2 := Rect2(-0.62 * R2, y2 - 0.84 * H2, 1.24 * R2, 0.60 * H2)
		var cols2 := _colors(rs)
		var img2: Image = CharacterRenderer.render(rs, "down", {"scale": 1, "supersample": 1})
		var leaks2 := 0
		for ck in ["cloth_main", "trousers", "accent"]:
			if cols2.has(ck):
				leaks2 += _count_color_in_local_rect(img2, cf2, cols2[ck], 0.012)
		if leaks2 > 2:
			rand_leak.append("%d:%s 衣料入脸 %dpx" % [i, String(rs.get("archetype", "")), leaks2])
		var sl2: Dictionary = PartLibrary.expand_slots(rs.get("slots", {}), String(rs.get("archetype", "")))
		if String(sl2.get("beard", "beard_none")) == "beard_none" and cols2.has("hair"):
			var lower2 := Rect2(-0.42 * R2, y2 - 0.93 * H2, 0.84 * R2, 0.12 * H2)
			if _count_color_in_local_rect(img2, lower2, cols2["hair"], 0.02) > 3:
				rand_leak.append("%d:%s 下半脸头发色块" % [i, String(rs.get("archetype", ""))])
			var cheek2 := Rect2(-0.50 * R2, y2 - 0.80 * H2, 1.0 * R2, 0.40 * H2)
			if _count_color_in_local_rect(img2, cheek2, cols2["hair"], 0.02) > 4:
				rand_leak.append("%d:%s 脸颊头发色块" % [i, String(rs.get("archetype", ""))])
	_check(rand_leak.is_empty(), "30 个随机种子正面：无衣料穿脸、无脸部横穿头发色块", str(rand_leak.slice(0, 4)))
	# C3 动作姿态下衣服不甩到脸上（7 动作 × 第 0/2 帧 正面 & 侧面）
	var pose_leak: Array = []
	for aid in ACTIONS:
		for fi in [0, 2]:
			for d in ["down", "left"]:
				var img3: Image = CharacterRenderer.render(sp, String(d), {"scale": 1, "supersample": 1, "action": String(aid), "frame": fi})
				var fg3 := _face_geom(sp)
				var f3: Dictionary = fg3["face"]
				var R3: float = float(f3["R"])
				var H3: float = float(f3["H"])
				var y3: float = float(f3["y_top"])
				var cf3 := Rect2(-0.55 * R3, y3 - 0.82 * H3, 1.10 * R3, 0.54 * H3)
				var cols3 := _colors(sp)
				var total3 := _count_color_total_in_local_rect(img3, cf3)
				var leaks3 := 0
				for ck in ["cloth_main", "trousers", "accent"]:
					if cols3.has(ck):
						leaks3 += _count_color_in_local_rect(img3, cf3, cols3[ck], 0.012)
				if total3 < 20 or leaks3 > 2:
					pose_leak.append("%s#%d/%s total=%d leaks=%d" % [aid, fi, d, total3, leaks3])
	_check(pose_leak.is_empty(), "7 动作 × 2 帧 × 正/侧视：动作中脸部仍无衣料穿透", str(pose_leak.slice(0, 4)))

	# C4 遮挡层次：先画身体再画头——把头饰/背挂打开时，脸仍是完整皮肤区（用头部上方的头盔/围巾部件验证）
	var sp_hat := _spec_preset("clean_youth", 20261220).duplicate(true)
	var slots_hat: Dictionary = (sp_hat.get("slots", {}) as Dictionary).duplicate(true)
	slots_hat["hat"] = "hat_headwrap"
	slots_hat["hair"] = "hair_long"
	slots_hat["beard"] = "beard_full"
	sp_hat["slots"] = slots_hat
	var img_hat: Image = CharacterRenderer.render(sp_hat, "down", {"scale": 1, "supersample": 1})
	var fg_hat := _face_geom(sp_hat)
	var fh: Dictionary = fg_hat["face"]
	var R4: float = float(fh["R"])
	var H4: float = float(fh["H"])
	var y4: float = float(fh["y_top"])
	var core4 := Rect2(-0.55 * R4, y4 - 0.80 * H4, 1.10 * R4, 0.56 * H4)
	var cols4 := _colors(sp_hat)
	var hat_leak4 := 0
	for ck in ["cloth_main", "trousers", "accent"]:
		if cols4.has(ck):
			hat_leak4 += _count_color_in_local_rect(img_hat, core4, cols4[ck], 0.012)
	_check(hat_leak4 <= 2, "强制戴头巾 + 披长发 + 络腮胡：脸部中央仍不被头饰/衣料覆盖（头部最后绘制在衣饰之上）", "leak=%d" % hat_leak4)
	# 头部确实在衣领取之上：换 outfit 部件后脸部保护区内像素不变
	var sp_a := _spec_preset("clean_youth", 20261220).duplicate(true)
	var sp_b := sp_a.duplicate(true)
	var sl_b: Dictionary = (sp_b.get("slots", {}) as Dictionary).duplicate(true)
	sl_b["outfit"] = "outfit_shopkeeper"
	sp_b["slots"] = sl_b
	var img_a: Image = CharacterRenderer.render(sp_a, "down", {"scale": 1, "supersample": 1})
	var img_b: Image = CharacterRenderer.render(sp_b, "down", {"scale": 1, "supersample": 1})
	var face_changed := 0
	var fx0: int = int(floor(ANCHOR_X + (-0.55 * float(fg_hat["face"]["R"]))))
	var fx1: int = int(ceil(ANCHOR_X + (0.55 * float(fg_hat["face"]["R"]))))
	var fy0: int = int(floor(ANCHOR_Y - float(fg_hat["face"]["y_top"] - 0.80 * float(fg_hat["face"]["H"]))))
	var fy1: int = int(ceil(ANCHOR_Y - float(fg_hat["face"]["y_top"] - 0.24 * float(fg_hat["face"]["H"]))))
	for py in range(fy0, fy1 + 1):
		for px in range(fx0, fx1 + 1):
			if img_a.get_pixel(px, py) != img_b.get_pixel(px, py):
				face_changed += 1
	_check(face_changed <= 4, "换整套衣服（outfit_farmer → outfit_shopkeeper）：脸部中央像素几乎不变（衣服不压脸）", "changed=%d" % face_changed)

	# C5 头不再被背挂/耳饰遮穿：背挂开启时正面脸部中央不变
	var sp_back := _spec_preset("clean_youth", 20261220).duplicate(true)
	var sl_back: Dictionary = (sp_back.get("slots", {}) as Dictionary).duplicate(true)
	sl_back["back_item"] = "back_basket"
	sp_back["slots"] = sl_back
	var img_back: Image = CharacterRenderer.render(sp_back, "down", {"scale": 1, "supersample": 1})
	var back_changed := 0
	for py in range(fy0, fy1 + 1):
		for px in range(fx0, fx1 + 1):
			if img_a.get_pixel(px, py) != img_back.get_pixel(px, py):
				back_changed += 1
	_check(back_changed <= 4, "加背篓背挂：正面脸部中央像素几乎不变（背挂不会从脸上冒出来）", "changed=%d" % back_changed)

	# C6 拄拐/扶墙动作的自动手杖接管右手：已有手持物（如锄头）时不再叠画原道具，避免两根长杆重叠
	var sp_hoe := _spec_preset("sturdy_farmer", 20261220).duplicate(true)
	var sl_hoe: Dictionary = (sp_hoe.get("slots", {}) as Dictionary).duplicate(true)
	sl_hoe["hand_prop"] = "prop_hoe"
	sp_hoe["slots"] = sl_hoe
	var sp_empty := sp_hoe.duplicate(true)
	var sl_empty: Dictionary = (sp_empty.get("slots", {}) as Dictionary).duplicate(true)
	sl_empty["hand_prop"] = "prop_none"
	sp_empty["slots"] = sl_empty
	var cane_diff_dirs: Array = []
	var walk_same_dirs: Array = []
	for d6 in ["down", "up", "left", "right"]:
		var im_hoe: Image = CharacterRenderer.render(sp_hoe, String(d6), {"scale": 1, "supersample": 1, "action": "cane", "frame": 0})
		var im_none: Image = CharacterRenderer.render(sp_empty, String(d6), {"scale": 1, "supersample": 1, "action": "cane", "frame": 0})
		if im_hoe == null or im_none == null or im_hoe.get_data() != im_none.get_data():
			cane_diff_dirs.append(d6)
		var w_hoe: Image = CharacterRenderer.render(sp_hoe, String(d6), {"scale": 1, "supersample": 1, "action": "walk", "frame": 0})
		var w_none: Image = CharacterRenderer.render(sp_empty, String(d6), {"scale": 1, "supersample": 1, "action": "walk", "frame": 0})
		if w_hoe == null or w_none == null or w_hoe.get_data() == w_none.get_data():
			walk_same_dirs.append(d6)
	_check(cane_diff_dirs.is_empty(), "拄拐/扶墙动作：拿锄头的角色与空手角色画面一致（自动手杖接管右手，不再叠画原道具）", str(cane_diff_dirs))
	_check(walk_same_dirs.is_empty(), "对照：普通行走时锄头仍正常画在手里（手持物未被全局禁用）", str(walk_same_dirs))

	_finish()


func _finish() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REPORT.get_base_dir()))
	var tail := "=== SUMMARY paperdoll_r2_motion_test: PASS=%d FAIL=%d ===" % [_pass, _fail]
	_lines.append(tail)
	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)



