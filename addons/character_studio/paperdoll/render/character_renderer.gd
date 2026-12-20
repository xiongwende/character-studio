extends RefCounted
## 随机人物工坊 R2 · 二维矢量平涂人物渲染器（静态四向 + 7 套动作 × 6 帧）
## 纯公式 + 内置矢量部件模板，所有颜色/位置可由 spec + pose 复现。
## 坐标：1× 单格 192×288，锚点 (96,270)，局部 x 右、y 上；scale 为输出倍率，supersample 为内部超采样。
## R2 新增：变换栈（整身落地/上身俯仰/头部转动）、姿态跟骨、曲线腿/手型/脸型轮廓、头部永远压在衣饰/道具之上。

const BodyFormula := preload("res://addons/character_studio/paperdoll/formula/body_formula.gd")
const FaceFormula := preload("res://addons/character_studio/paperdoll/formula/face_formula.gd")
const LegFormula := preload("res://addons/character_studio/paperdoll/formula/leg_formula.gd")
const GarmentFormula := preload("res://addons/character_studio/paperdoll/formula/garment_formula.gd")
const PaletteFormula := preload("res://addons/character_studio/paperdoll/formula/palette_formula.gd")
const VectorCanvas := preload("res://addons/character_studio/paperdoll/render/vector_canvas.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const PoseLibrary := preload("res://addons/character_studio/paperdoll/motion/pose_library.gd")
const StylePreset := preload("res://addons/character_studio/paperdoll/style/style_preset.gd")
const ExpressionLibrary := preload("res://addons/character_studio/paperdoll/expression/expression_library.gd")

const CELL_W := 192
const CELL_H := 288
const ANCHOR_X := 96.0
const ANCHOR_Y := 270.0
const EDGE_W := 1.28

const DIRECTIONS: Array = ["down", "up", "left", "right"]


static func render(spec: Dictionary, direction: String = "down", options: Dictionary = {}) -> Image:
	var dir := direction if direction in DIRECTIONS else "down"
	# v2.9 表情：可临时套用表情参数与表情符号槽，不改调用方 spec；neutral/未指定保持原图
	var spec_use: Dictionary = spec
	var expr_id := String(options.get("expression", ""))
	if expr_id != "" and expr_id != "neutral":
		spec_use = ExpressionLibrary.apply_to_spec_copy(spec, expr_id)
	# scale：最终输出倍率（1=192×288，2=384×576）；supersample：内部超采样抗锯齿倍数（默认 2）
	var out_scale := clampi(int(options.get("scale", 1)), 1, 6)
	var ss := clampi(int(options.get("supersample", 2)), 1, 3)
	var draw_scale := out_scale * ss
	var params_raw: Variant = spec_use.get("params", {})
	var params: Dictionary = params_raw.duplicate(true) if params_raw is Dictionary else {}
	var slots_raw: Variant = spec_use.get("slots", {})
	var slots: Dictionary = slots_raw.duplicate(true) if slots_raw is Dictionary else {}
	var arch := String(spec_use.get("archetype", ""))
	slots = PartLibrary.expand_slots(slots, arch)
	# 动作姿态：options.pose 可直接给姿态字典；否则按 options.action / options.frame 从动作库取
	var pose: Dictionary = {}
	var pose_raw_opt: Variant = options.get("pose", null)
	if pose_raw_opt is Dictionary:
		pose = (pose_raw_opt as Dictionary).duplicate(true)
	elif options.has("action"):
		pose = PoseLibrary.pose_at(String(options.get("action", "stand")), int(options.get("frame", 0)), dir, int(options.get("frames", PoseLibrary.FRAME_COUNT)))
	params["archetype"] = arch
	var info := BodyFormula.compute(params, pose)
	info["archetype"] = arch
	info["__slots"] = slots
	var face := FaceFormula.compute(params, info, slots)
	var base := "side" if (dir == "left" or dir == "right") else dir
	var formula_view := "right" if base == "side" else dir
	var leg_res := LegFormula.compute(info, slots, formula_view)
	var palette_id := String(spec_use.get("palette", "qinghe"))
	var seed_i := int(spec_use.get("seed", 1))
	var variation := float(params.get("palette_variation", 0.0))
	var colors := PaletteFormula.resolve(palette_id, variation, "%d|%s" % [seed_i, palette_id])
	# 配色兜底（理论上 spec 已校验，避免手工拼出非法 spec 时渲染崩）
	if colors.is_empty():
		colors = PaletteFormula.resolve("qinghe", 0.0, "fallback")

	var canvas := VectorCanvas.new(CELL_W * draw_scale, CELL_H * draw_scale)
	var outline: Color = colors.get("outline", Color("#110F0D"))
	var ctx := {
		"c": canvas, "s": float(draw_scale), "scale_i": draw_scale,
		"spec": spec_use, "params": params, "slots": slots, "arch": arch,
		"p": info, "f": face, "legs": leg_res, "col": colors,
		"base": base, "dir": dir, "formula_view": formula_view,
		"outline": outline,
		"straw": (colors["accent"] as Color).lerp(colors["inner"], 0.55),
		"wood": (colors["accent"] as Color).lerp(outline, 0.35),
		"iron": Color("#8C989E").lerp(outline, 0.25),
		"eye_white": (colors["inner"] as Color).lerp(Color(1, 1, 1, 1), 0.55),
		"lip": outline.lerp(colors["accent"], 0.22),
		"wrap": (colors["cloth_secondary"] as Color).lerp(colors["accent"], 0.25),
		"head_shift": float(info.get("head_forward", 0.0)) + float(info.get("side_lean", 0.0)) * 0.35,
		"edge": EDGE_W,
		"xf": [], "pose": pose,
	}
	if base == "down":
		_draw_scene_down(ctx)
	elif base == "up":
		_draw_scene_up(ctx)
	else:
		_draw_scene_side(ctx)
	var img := canvas.to_image(ss)
	if dir == "left":
		img.flip_x()
	var style_id := String(options.get("style_preset", ""))
	if style_id == "":
		var rend: Variant = spec_use.get("render", {})
		if rend is Dictionary:
			style_id = String((rend as Dictionary).get("style_preset", "xuanzhi"))
	if style_id != "" and style_id != "xuanzhi":
		img = StylePreset.apply(img, style_id, seed_i)
	return img


static func render_shadow(spec: Dictionary, direction: String = "down", options: Dictionary = {}) -> Image:
	## 入口转发到独立影子渲染器（保持调用方只依赖 CharacterRenderer）
	var SR := load("res://addons/character_studio/paperdoll/shadow/shadow_renderer.gd")
	return SR.render_shadow(spec, direction, options)


# ============================================================================
# 基础绘制工具（局部坐标 → 画布像素）
# ============================================================================

static func _to_px(v: Vector2, s: float) -> Vector2:
	return Vector2((ANCHOR_X + v.x) * s, (ANCHOR_Y - v.y) * s)


static func _px_poly(pts: Variant, s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		var v: Vector2 = p
		out.append(Vector2((ANCHOR_X + v.x) * s, (ANCHOR_Y - v.y) * s))
	return out


static func _push_xf(ctx: Dictionary, pivot: Vector2, angle_rad: float, offset: Vector2 = Vector2.ZERO) -> void:
	if absf(angle_rad) < 0.00001 and offset.length() < 0.0001:
		# 仍然入栈占位，保证 pop 次数对称
		(ctx["xf"] as Array).append([pivot, 0.0, Vector2.ZERO])
		return
	(ctx["xf"] as Array).append([pivot, angle_rad, offset])


static func _pop_xf(ctx: Dictionary) -> void:
	var st: Array = ctx["xf"]
	if not st.is_empty():
		st.pop_back()


static func _push_root(ctx: Dictionary) -> void:
	var pose: Dictionary = ctx.get("pose", {})
	var p: Dictionary = ctx["p"]
	var dy: float = BodyFormula.ground_dy_for(p, String(ctx["formula_view"]))
	_push_xf(ctx, Vector2.ZERO, 0.0, Vector2(float(pose.get("root_x", 0.0)), dy))


static func _push_upper(ctx: Dictionary) -> void:
	## 上身（手臂/衣身/头/道具）绕骨盆俯仰 + 轻微上下起伏；双腿不跟着转
	var pose: Dictionary = ctx.get("pose", {})
	var p: Dictionary = ctx["p"]
	var pivot := Vector2(0.0, float(p["y_hip"]))
	var ang := deg_to_rad(float(pose.get("torso_rot_deg", 0.0)))
	var off := Vector2(0.0, float(pose.get("upper_bob", 0.0)))
	_push_xf(ctx, pivot, ang, off)


static func _push_head(ctx: Dictionary) -> void:
	var pose: Dictionary = ctx.get("pose", {})
	var p: Dictionary = ctx["p"]
	var pivot := Vector2(0.0, float(p["y_shoulder_base"]))
	var ang := deg_to_rad(float(pose.get("head_rot_deg", 0.0)))
	_push_xf(ctx, pivot, ang, Vector2.ZERO)


static func _xf_point(ctx: Dictionary, v: Vector2) -> Vector2:
	var stack: Array = ctx.get("xf", [])
	var p := v
	for i in range(stack.size() - 1, -1, -1):
		var xf: Array = stack[i]
		var pivot: Vector2 = xf[0]
		var ang: float = float(xf[1])
		var off: Vector2 = xf[2]
		if absf(ang) > 0.000001:
			p = pivot + (p - pivot).rotated(ang)
		else:
			# 与本地点重合时也要正确：pivot + (p-pivot) = p
			p = pivot + (p - pivot)
		p += off
	return p


static func _fill(ctx: Dictionary, pts: Variant, color: Color) -> void:
	if color.a <= 0.002:
		return
	var s: float = ctx["s"]
	var c = ctx["c"]
	var out := PackedVector2Array()
	for p in pts:
		out.append(_xf_point(ctx, p as Vector2))
	var pa := _px_poly(out, s)
	if pa.size() >= 3:
		c.fill_polygon(pa, color)


static func _stroke(ctx: Dictionary, pts: Variant, color: Color, width_px: float = -1.0, closed: bool = false, round_caps: bool = false) -> void:
	if width_px <= 0.0:
		width_px = float(ctx["edge"])
	var s: float = ctx["s"]
	var c = ctx["c"]
	var out := PackedVector2Array()
	for p in pts:
		out.append(_xf_point(ctx, p as Vector2))
	var pa := _px_poly(out, s)
	if pa.size() >= 2:
		c.stroke_polyline(pa, width_px * s, color, closed, round_caps)


static func _line(ctx: Dictionary, a: Vector2, b: Vector2, color: Color, width_px: float = -1.0, round_caps: bool = true) -> void:
	if width_px <= 0.0:
		width_px = float(ctx["edge"])
	var s: float = ctx["s"]
	var c = ctx["c"]
	c.stroke_line(_to_px(_xf_point(ctx, a), s), _to_px(_xf_point(ctx, b), s), width_px * s, color, round_caps)


static func _disc(ctx: Dictionary, center: Vector2, r: float, color: Color) -> void:
	var s: float = ctx["s"]
	var c = ctx["c"]
	var p := _to_px(_xf_point(ctx, center), s)
	c.fill_circle(p.x, p.y, r * s, r * s, color)


static func _disc_r(ctx: Dictionary, center: Vector2, rx: float, ry: float, color: Color) -> void:
	var s: float = ctx["s"]
	var c = ctx["c"]
	var p := _to_px(_xf_point(ctx, center), s)
	# 简化为旋正后的外接椭圆：把局部 rx/ry 按当前变换角旋转
	var ang := 0.0
	var stack: Array = ctx.get("xf", [])
	for xf in stack:
		ang += float(xf[1])
	c.fill_circle(p.x, p.y, rx * s, ry * s, color)


static func _ellipse_pts(center: Vector2, rx: float, ry: float, angle: float = 0.0, n: int = 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var ca := cos(angle)
	var sa := sin(angle)
	for i in range(n):
		var a := TAU * float(i) / float(n)
		var x := cos(a) * rx
		var y := sin(a) * ry
		pts.append(center + Vector2(x * ca - y * sa, x * sa + y * ca))
	return pts


static func _quad_pts(a: Vector2, ctrl: Vector2, b: Vector2, n: int = 8) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(n + 1):
		var t := float(i) / float(n)
		var u := 1.0 - t
		pts.append(a * (u * u) + ctrl * (2.0 * u * t) + b * (t * t))
	return pts


static func _shade(ctx: Dictionary, color: Color, amount: float) -> Color:
	return color.lerp(ctx["outline"], amount)


static func _mix(a: Color, b: Color, t: float) -> Color:
	return a.lerp(b, t)


static func _slot_style(ctx: Dictionary, slot: String, fallback: String = "") -> String:
	var raw: Variant = ctx["slots"]
	if raw is Dictionary:
		var st := PartLibrary.slot_value_style(raw, slot)
		if st != "":
			return st
	return fallback


static func _slot_attr(ctx: Dictionary, slot: String, key: String, fallback: Variant = null) -> Variant:
	var raw: Variant = ctx["slots"]
	if raw is Dictionary:
		return PartLibrary.slot_part_attr(raw, slot, key, fallback)
	return fallback


static func _belly(info: Dictionary, y: float) -> float:
	return BodyFormula.belly_bump(info, y)


# ============================================================================
# 场景入口：正面 / 背面 / 侧面
# ============================================================================

static func _draw_scene_down(ctx: Dictionary) -> void:
	# R2 遮挡规则：背挂/背发 → 双腿 → 上身衣饰/手臂 → 道具 → 头部/前发/帽饰。
	# 任何衣服、背带、手持物都不得画在脸之后，正面不再出现“衣服/带子穿透脸像眉毛”。
	_push_root(ctx)
	_push_upper(ctx)
	_draw_back_item_back(ctx)
	_draw_hair_back_down(ctx)
	_pop_xf(ctx)
	_draw_legs(ctx)
	_push_upper(ctx)
	_draw_skirt_panel(ctx)
	_draw_arm(ctx, -1, false)
	_draw_arm(ctx, 1, false)
	_draw_torso_garment(ctx, 0)
	_draw_sleeve_under_layers(ctx)
	_draw_neck(ctx)
	_draw_collar_front(ctx)
	_draw_outerwear(ctx)
	_draw_apron(ctx)
	_draw_belt(ctx)
	_draw_decals(ctx)
	_draw_back_item_straps(ctx)
	_draw_props(ctx)
	_draw_pose_prop(ctx)
	_push_head(ctx)
	_draw_head_down(ctx)
	_pop_xf(ctx)
	_pop_xf(ctx)
	_pop_xf(ctx)


static func _draw_scene_up(ctx: Dictionary) -> void:
	_push_root(ctx)
	_draw_legs(ctx)
	_push_upper(ctx)
	_draw_skirt_panel(ctx)
	_draw_arm(ctx, -1, false)
	_draw_arm(ctx, 1, false)
	_draw_torso_garment(ctx, 0)
	_draw_neck(ctx)
	_draw_collar_back(ctx)
	_draw_outerwear(ctx)
	_draw_apron(ctx)
	_draw_belt(ctx)
	_draw_decals(ctx)
	_draw_back_item_up(ctx)
	# 长发/书生巾飘带在背面覆盖背挂
	_draw_hair_back_up(ctx)
	_draw_props(ctx)
	_draw_pose_prop(ctx)
	_push_head(ctx)
	_draw_head_up(ctx)
	_pop_xf(ctx)
	_pop_xf(ctx)
	_pop_xf(ctx)


static func _draw_scene_side(ctx: Dictionary) -> void:
	_push_root(ctx)
	_push_upper(ctx)
	_draw_back_item_side(ctx)
	_draw_arm(ctx, -1, true)   # 远侧手臂在躯干后
	_pop_xf(ctx)
	_draw_legs(ctx)
	_push_upper(ctx)
	_draw_skirt_panel(ctx)
	_draw_torso_garment(ctx, 0)
	_draw_neck(ctx)
	_draw_collar_side(ctx)
	_draw_outerwear(ctx)
	_draw_apron(ctx)
	_draw_belt(ctx)
	_draw_decals(ctx)
	_draw_arm(ctx, 1, false)   # 近侧手臂盖在躯干侧
	if _slot_style(ctx, "outerwear") == "cape":
		_draw_cape(ctx)
	_draw_hair_long_side(ctx)
	_draw_hair_side_back(ctx)
	_draw_props(ctx)
	_draw_pose_prop(ctx)
	_push_head(ctx)
	_draw_head_side(ctx)
	_pop_xf(ctx)
	_pop_xf(ctx)
	_pop_xf(ctx)


# ============================================================================
# 腿部（5 段 × 左右）与下装
# ============================================================================

static func _draw_legs(ctx: Dictionary) -> void:
	var base: String = ctx["base"]
	var leg_res: Dictionary = ctx["legs"]
	var order: Array = leg_res.get("order", ["L", "R"])
	var lower_style := _slot_style(ctx, "lower", "trousers")
	for tag_v in order:
		var tag := String(tag_v)
		var leg: Dictionary = leg_res["legs"][tag]
		var is_far := base == "side" and tag == "L"
		var far_shade := 0.14 if is_far else 0.0
		_draw_one_leg(ctx, leg, tag, base, lower_style, far_shade)


static func _draw_one_leg(ctx: Dictionary, leg: Dictionary, tag: String, base: String, lower_style: String, far_shade: float) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var outline: Color = ctx["outline"]
	var skin: Color = _shade(ctx, col["skin"], far_shade * 0.7)
	if base == "side" and far_shade > 0.0:
		skin = (col["skin"] as Color).lerp(col["skin_shadow"], 0.65)
	var edge := float(ctx["edge"])
	# 1) 腿皮肤：大腿 / 小腿 / 膝盖 / 脚踝
	_fill(ctx, leg["thigh_poly"], skin)
	_stroke(ctx, leg["thigh_poly"], outline, edge, true)
	_fill(ctx, leg["shin_poly"], skin)
	_stroke(ctx, leg["shin_poly"], outline, edge, true)
	_fill(ctx, leg["knee_poly"], skin)
	_stroke(ctx, leg["knee_poly"], outline, edge * 0.9, true)
	_fill(ctx, leg["ankle_poly"], skin)
	_stroke(ctx, leg["ankle_poly"], outline, edge * 0.85, true)

	# 2) 裤装（trousers / tied_trousers）
	var has_pants := lower_style == "trousers" or lower_style == "tied_trousers"
	if has_pants:
		_draw_pants_leg(ctx, leg, tag, base, far_shade, lower_style == "tied_trousers")
	# 3) 腿部覆盖：绑腿 / 护膝（在裤子上再画一层）
	_draw_legwear_leg(ctx, leg, tag, base, far_shade)
	# 4) 脚 / 鞋
	_draw_foot(ctx, leg, tag, base, far_shade)


static func _draw_pants_leg(ctx: Dictionary, leg: Dictionary, tag: String, base: String, far_shade: float, tied: bool) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var pant_col: Color = _shade(ctx, col["trousers"], far_shade)
	var hip: Vector2 = leg["hip"]
	var knee: Vector2 = leg["knee"]
	var ankle: Vector2 = leg["ankle"]
	var bottom_y: float = GarmentFormula.pants_bottom_y(p, params)
	# 裤腿贴合左右各自的腿槽粗细（沿用 R1 槽位规则）
	var slots_raw: Variant = ctx.get("slots", {})
	var slots: Dictionary = slots_raw if slots_raw is Dictionary else {}
	var ws_thigh := float(PartLibrary.slot_part_attr(slots, "thigh_" + tag, "width_scale", 1.0))
	var ws_shin := float(PartLibrary.slot_part_attr(slots, "shin_" + tag, "width_scale", 1.0))
	var ws_ankle := float(PartLibrary.slot_part_attr(slots, "ankle_" + tag, "width_scale", 1.0))
	var r_hip: float = GarmentFormula.trouser_radius_at(p, params, float(p["y_hip"]), ws_thigh)
	var r_knee: float = GarmentFormula.trouser_radius_at(p, params, float(p["y_knee"]), lerpf(ws_shin, ws_thigh, 0.5))
	var r_ank: float = GarmentFormula.trouser_radius_at(p, params, float(p["y_ankle"]), ws_ankle)
	# R2：裤脚位置按“整条腿的比例”折算到当前姿态的骨骼链上（迈步/屈膝/提腿时裤脚跟着腿走）
	var leg_span: float = maxf(1.0, float(p["y_hip"]) - float(p["y_ankle"]))
	var base_frac: float = clampf((float(p["y_hip"]) - bottom_y) / leg_span, 0.22, 1.02)
	var knee_frac: float = clampf((float(p["y_hip"]) - float(p["y_knee"])) / leg_span, 0.05, 0.95)
	# 大腿裤管：按曲线轮廓采样，跟着 leg_width / 槽位 style 变化
	var thigh_peak := 1.0 + (ws_thigh - 1.0) * 0.55 + 0.045
	var thigh_ctrl: Array = [
		[0.00, r_hip * 0.985],
		[0.26, maxf(r_hip, r_knee) * thigh_peak],
		[0.56, lerpf(r_hip, r_knee, 0.56) * 1.025],
		[0.82, r_knee * 1.02],
		[1.00, r_knee * 0.975],
	]
	var thigh_end := knee
	var end_pt := knee
	var end_r := r_knee
	var shin_ctrl: Array = []
	if base_frac < knee_frac:
		# 短裤/七分裤：裤脚停在大腿段
		var t_in: float = clampf(base_frac / maxf(0.01, knee_frac), 0.08, 0.98)
		thigh_end = hip.lerp(knee, t_in)
		end_pt = thigh_end
		end_r = LegFormula.sample_profile(thigh_ctrl, t_in)
		_fill(ctx, LegFormula.profiled_limb_polygon(hip, thigh_end, thigh_ctrl, 10), pant_col)
		_stroke(ctx, LegFormula.profiled_limb_polygon(hip, thigh_end, thigh_ctrl, 10), outline, edge, true)
	else:
		_fill(ctx, LegFormula.profiled_limb_polygon(hip, knee, thigh_ctrl, 10), pant_col)
		_stroke(ctx, LegFormula.profiled_limb_polygon(hip, knee, thigh_ctrl, 10), outline, edge, true)
		var shin_frac_total: float = clampf((base_frac - knee_frac) / maxf(0.01, 1.0 - knee_frac), 0.16, 1.02)
		var t_end: float = clampf(shin_frac_total, 0.0, 1.0)
		end_pt = knee.lerp(ankle, t_end)
		var shin_peak: float = 1.0 + (ws_shin - 1.0) * 0.55 + 0.085
		var r_mid: float = lerpf(r_knee, r_ank, 0.35)
		shin_ctrl = [
			[0.00, r_knee * 0.975],
			[0.15, r_knee * 0.99],
			[0.34, maxf(r_knee, r_ank) * shin_peak],
			[0.58, lerpf(r_knee, r_ank, 0.58) * 1.04],
			[0.82, r_ank * 1.02],
			[1.00, r_ank * 0.965],
		]
		# 如果裤脚只到小腿一部分，截断控制点
		var shin_full := LegFormula.profiled_limb_polygon(knee, end_pt, shin_ctrl, 10)
		_fill(ctx, shin_full, pant_col)
		_stroke(ctx, shin_full, outline, edge, true)
		end_r = LegFormula.sample_profile(shin_ctrl, t_end)
		# 膝部同色圆片盖住大腿/小腿接缝
		_fill(ctx, LegFormula.ellipse_poly(knee, r_knee * 1.005, r_knee * 1.005, 14), pant_col)
	# 束脚裤/短裤：裤脚束带（沿当前腿段方向摆正）
	if tied or base_frac < 0.98:
		var prev_pt := hip if base_frac < knee_frac else knee
		var seg_dir := end_pt - prev_pt
		if seg_dir.length() < 0.001:
			seg_dir = Vector2(0.0, -1.0)
		seg_dir = seg_dir.normalized()
		var perp := Vector2(-seg_dir.y, seg_dir.x)
		var band_c := end_pt - seg_dir * 0.3
		var band_h := 1.75
		var band_half := end_r + 0.8
		var band_pts := PackedVector2Array([
			band_c - perp * band_half - seg_dir * band_h, band_c + perp * band_half - seg_dir * band_h,
			band_c + perp * band_half + seg_dir * band_h, band_c - perp * band_half + seg_dir * band_h,
		])
		var ccol: Color = _shade(ctx, col["accent"], far_shade * 0.7 + 0.05)
		_fill(ctx, band_pts, ccol)
		_stroke(ctx, band_pts, outline, edge * 0.85, true)


static func _draw_legwear_leg(ctx: Dictionary, leg: Dictionary, tag: String, base: String, far_shade: float) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var legwear := _slot_style(ctx, "legwear", "none")
	var knee_style := String(leg["knee_style"])
	var knee: Vector2 = leg["knee"]
	var ankle: Vector2 = leg["ankle"]
	var knee_pad: Color = _shade(ctx, col["accent"], far_shade + 0.05)
	var pad_outline: Color = outline
	if knee_style == "pad":
		var pad_poly := LegFormula.ellipse_poly(knee, float(leg["r_knee"]) * 1.16, float(leg["r_knee"]) * 0.96, 14)
		_fill(ctx, pad_poly, _shade(ctx, col["cloth_secondary"], 0.15))
		_stroke(ctx, pad_poly, pad_outline, edge * 0.95, true)
		_line(ctx, knee + Vector2(-float(leg["r_knee"]) * 0.6, 0.0), knee + Vector2(float(leg["r_knee"]) * 0.6, 0.0), pad_outline, 1.0)
	if legwear == "knee" or legwear == "wrap_knee":
		var pad2 := LegFormula.ellipse_poly(knee, float(leg["r_knee"]) * 1.28, float(leg["r_knee"]) * 1.05, 16)
		_fill(ctx, pad2, knee_pad)
		_stroke(ctx, pad2, outline, edge, true)
		_line(ctx, knee + Vector2(-float(leg["r_knee"]) * 0.7, 1.0), knee + Vector2(float(leg["r_knee"]) * 0.7, 1.0), _shade(ctx, col["accent"], 0.28), 1.0)
	if legwear == "wrap" or legwear == "wrap_knee":
		var wrap_col: Color = _shade(ctx, ctx["wrap"], far_shade * 0.6)
		for i in range(3):
			var frac := 0.46 + 0.15 * float(i)
			var cpt := knee.lerp(ankle, frac)
			var rad := lerpf(float(leg["r_knee"]), float(leg["r_ankle"]), frac)
			var band_h := 1.55
			var wdir := (ankle - knee)
			if wdir.length() < 0.001:
				wdir = Vector2(0.0, -1.0)
			wdir = wdir.normalized()
			var wperp := Vector2(-wdir.y, wdir.x)
			var pts := PackedVector2Array([
				cpt - wperp * (rad * 1.06) - wdir * band_h, cpt + wperp * (rad * 1.06) - wdir * band_h,
				cpt + wperp * (rad * 1.06) + wdir * band_h, cpt - wperp * (rad * 1.06) + wdir * band_h,
			])
			_fill(ctx, pts, wrap_col)
			_stroke(ctx, pts, outline, edge * 0.75, true)
			# 斜向缠绕线
			_line(ctx, cpt - wperp * (rad * 0.8) + wdir * (band_h * 0.3), cpt + wperp * (rad * 0.7) - wdir * (band_h * 0.2), _shade(ctx, col["cloth_secondary"], 0.15), 0.9)


static func _draw_foot(ctx: Dictionary, leg: Dictionary, tag: String, base: String, far_shade: float) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var style := String(leg["foot_style"])
	var foot_poly: PackedVector2Array = leg["foot_poly"]
	var ankle: Vector2 = leg["ankle"]
	var fh: float = float(p["foot_h"])
	var kw: float = float(p["kw"])
	var ckw: float = float(p["kw"])
	var skin: Color = (col["skin"] as Color).lerp(col["skin_shadow"], 0.6) if (base == "side" and far_shade > 0.0) else _shade(ctx, col["skin"], far_shade * 0.7)
	var shoe_col: Color = _shade(ctx, col["shoes"], far_shade)
	var sole_col: Color = _shade(ctx, col["inner"], 0.32 + far_shade * 0.5)
	var straw_col: Color = _shade(ctx, ctx["straw"], far_shade * 0.7 + 0.05)
	# R2：侧视鞋底线/绑带线沿脚跟→脚尖方向摆正，跟着踝关节俯仰旋转（走路时不再有一根水平鞋底线留在原地）
	var sole_a := Vector2.ZERO
	var sole_b := Vector2.ZERO
	var foot_fwd := Vector2(1.0, 0.0)
	var foot_up := Vector2(0.0, -1.0)
	if base == "side":
		var ch: Dictionary = leg.get("chain", {})
		var heel: Vector2 = ch.get("heel", ankle + Vector2(-float(p["L_foot"]) * 0.25, fh))
		var toe: Vector2 = ch.get("toe", ankle + Vector2(float(p["L_foot"]) * 0.72, fh))
		foot_fwd = toe - heel
		if foot_fwd.length() < 0.001:
			foot_fwd = Vector2(1.0, 0.0)
		foot_fwd = foot_fwd.normalized()
		foot_up = Vector2(-foot_fwd.y, foot_fwd.x)
		if foot_up.y > 0.0:
			foot_up = -foot_up
		var lf2: float = float(p["L_foot"])
		var lo_a: Vector2 = heel + foot_fwd * (lf2 * 0.08) - foot_up * (fh * 0.20)
		var lo_b: Vector2 = toe - foot_fwd * (lf2 * 0.14) - foot_up * (fh * 0.16)
		if (lo_b - lo_a).dot(Vector2(1.0, 0.0)) < 0.0:
			lo_a = toe - foot_fwd * (lf2 * 0.14) - foot_up * (fh * 0.16)
			lo_b = heel + foot_fwd * (lf2 * 0.08) - foot_up * (fh * 0.20)
		sole_a = lo_a
		sole_b = lo_b
	if style == "bare" or style == "":
		_fill(ctx, foot_poly, skin)
		_stroke(ctx, foot_poly, outline, edge, true)
		# 脚趾线
		var fc: Vector2 = leg["foot_center"]
		if base == "side":
			_line(ctx, fc + Vector2(0.5 * kw, 1.2 * kw), fc + Vector2(0.5 * kw, -1.2 * kw), _shade(ctx, col["skin_shadow"], 0.15), 1.0)
			_line(ctx, fc + Vector2(-0.8 * kw, 0.8 * kw), fc + Vector2(-0.8 * kw, -1.0 * kw), _shade(ctx, col["skin_shadow"], 0.15), 0.9)
		else:
			_line(ctx, fc + Vector2(-0.8 * ckw, 0.2 * fh), fc + Vector2(0.8 * ckw, 0.2 * fh), _shade(ctx, col["skin_shadow"], 0.15), 0.9)
	elif style == "straw":
		# 草鞋：脚背皮肤 + 绑带 + 草底
		_fill(ctx, foot_poly, skin)
		_stroke(ctx, foot_poly, outline, edge, true)
		if base == "side":
			_line(ctx, ankle + Vector2(1.5 * kw, 1.8 * kw), ankle + Vector2(5.8 * kw, -2.2 * kw), straw_col, 2.2 * kw)
			_line(ctx, ankle + Vector2(4.6 * kw, 1.6 * kw), ankle + Vector2(1.8 * kw, -2.4 * kw), straw_col, 2.0 * kw)
			_line(ctx, sole_a, sole_b, sole_col, 1.5 * kw)
		else:
			var fc2: Vector2 = leg["foot_center"]
			_line(ctx, fc2 + Vector2(-2.8 * ckw, 1.5 * kw), fc2 + Vector2(2.8 * ckw, 1.5 * kw), straw_col, 2.1 * kw)
			_line(ctx, fc2 + Vector2(-1.8 * ckw, -1.2 * kw), fc2 + Vector2(1.8 * ckw, 2.4 * kw), straw_col, 1.8 * kw)
	elif style == "boot":
		# 短靴：先画靴筒再画脚面
		var shaft_top := ankle + Vector2(0.0, 4.6 * kw)
		var shaft := LegFormula.limb_polygon(ankle + Vector2(0.0, 0.6 * kw), shaft_top, float(leg["r_ankle"]) * 1.18 + 1.0, float(leg["r_ankle"]) * 1.22 + 1.2, 3)
		_fill(ctx, shaft, shoe_col)
		_stroke(ctx, shaft, outline, edge, true)
		_fill(ctx, foot_poly, shoe_col)
		_stroke(ctx, foot_poly, outline, edge, true)
		# 靴口与鞋底
		_line(ctx, shaft_top + Vector2(-(float(leg["r_ankle"]) * 1.22 + 1.0), 0.0), shaft_top + Vector2(float(leg["r_ankle"]) * 1.22 + 1.0, 0.0), _shade(ctx, col["accent"], far_shade), 1.6 * kw)
		if base == "side":
			_line(ctx, sole_a, sole_b, sole_col, 1.4 * kw)
		else:
			var fc3: Vector2 = leg["foot_center"]
			_line(ctx, fc3 + Vector2(-float(p["W_foot"]) * 0.48, -fh * 0.32), fc3 + Vector2(float(p["W_foot"]) * 0.48, -fh * 0.32), sole_col, 1.3 * kw)
	else:
		# 布鞋
		_fill(ctx, foot_poly, shoe_col)
		_stroke(ctx, foot_poly, outline, edge, true)
		if base == "side":
			_line(ctx, sole_a, sole_b, sole_col, 1.4 * kw)
			_line(ctx, ankle + foot_fwd * (1.8 * kw) + foot_up * (1.6 * kw), ankle + foot_fwd * (5.2 * kw) + foot_up * (0.6 * kw), _shade(ctx, col["cloth_secondary"], 0.25), 0.95)
		else:
			var fc4: Vector2 = leg["foot_center"]
			var wf: float = float(p["W_foot"])
			_line(ctx, fc4 + Vector2(-wf * 0.48, -fh * 0.30), fc4 + Vector2(wf * 0.48, -fh * 0.30), sole_col, 1.3 * kw)
			_line(ctx, fc4 + Vector2(-wf * 0.26, fh * 0.18), fc4 + Vector2(wf * 0.26, fh * 0.18), _shade(ctx, col["cloth_secondary"], 0.28), 0.9)


static func _draw_skirt_panel(ctx: Dictionary) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var base: String = ctx["base"]
	var lower_style := _slot_style(ctx, "lower", "trousers")
	if lower_style != "skirt" and lower_style != "robe":
		return
	var y_hip: float = float(p["y_hip"])
	var leg_span: float = float(p["leg_span"])
	var top_hem: float = GarmentFormula.hem_y(p, params)
	var target_y: float = float(p["y_ankle"]) + 3.0
	if lower_style == "skirt":
		target_y = maxf(float(p["y_ankle"]) + 4.0, y_hip - maxf(float(params.get("robe_drop", 0.35)), 0.46) * leg_span)
	else:
		target_y = maxf(float(p["y_ankle"]) + 2.5, y_hip - maxf(float(params.get("robe_drop", 0.35)), 0.82) * leg_span)
	if target_y >= top_hem - 3.0:
		return
	var waist_y: float = float(p["y_waist"]) + 1.0
	var top_half: float = GarmentFormula.top_half_at(p, params, waist_y, 0) * 0.95
	var bottom_half: float = float(p["R_hip"]) + float(params.get("torso_ease_px", 4.0)) + maxf(0.0, y_hip - target_y) * float(params.get("hem_flare", 0.08)) * 0.9 + 2.0
	var skirt_col: Color = _shade(ctx, col["cloth_main"], 0.03)
	var fold_col: Color = _shade(ctx, col["cloth_main"], 0.20)
	if base == "side":
		var xs_top_f: float = _side_front_x(ctx, waist_y, 0)
		var xs_top_b: float = _side_back_x(ctx, waist_y, 0)
		var xs_bot_f: float = _side_front_x(ctx, target_y, 0) + 1.5
		var xs_bot_b: float = _side_back_x(ctx, target_y, 0) - 2.0
		var poly_side := PackedVector2Array([
			Vector2(xs_top_b, waist_y), Vector2(xs_bot_b, target_y),
			Vector2(xs_bot_f, target_y), Vector2(xs_top_f, waist_y),
		])
		_fill(ctx, poly_side, skirt_col)
		_stroke(ctx, poly_side, outline, edge, true)
		_line(ctx, Vector2((xs_top_b + xs_top_f) * 0.5, waist_y - 1.0), Vector2((xs_bot_b + xs_bot_f) * 0.5, target_y + 2.0), fold_col, 1.0)
	else:
		var poly := PackedVector2Array([
			Vector2(-top_half, waist_y), Vector2(-bottom_half, target_y),
			Vector2(-bottom_half * 0.5, target_y - 0.8), Vector2(0.0, target_y - 1.2),
			Vector2(bottom_half * 0.5, target_y - 0.8), Vector2(bottom_half, target_y),
			Vector2(top_half, waist_y),
		])
		_fill(ctx, poly, skirt_col)
		_stroke(ctx, poly, outline, edge, true)
		# 竖向衣褶
		for xf in [-0.48, 0.0, 0.48]:
			var x1: float = top_half * xf
			var x2: float = bottom_half * xf * 1.05
			_line(ctx, Vector2(x1, waist_y - 2.0), Vector2(x2, target_y + 2.0), fold_col, 1.0, false)


static func _side_center_x(info: Dictionary, y: float) -> float:
	var y0: float = float(info["y_hip"])
	var y1: float = float(info["y_shoulder_base"])
	var t: float = clampf((y - y0) / maxf(1.0, y1 - y0), 0.0, 1.0)
	var sm: float = t * t * (3.0 - 2.0 * t)
	return float(info.get("side_lean", 0.0)) * sm


static func _side_center_x_l(ctx: Dictionary, y: float, layer: int = 0) -> float:
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var base: float = _side_center_x(p, y)
	if layer <= 0:
		return base
	var t: float = clampf((y - float(p["y_crotch"])) / maxf(1.0, float(p["y_shoulder_base"]) - float(p["y_crotch"])), 0.0, 1.0)
	# 外层衣服略向后鼓一点
	return base - float(params.get("layer_ease_px", 1.5)) * (0.25 + 0.35 * t)


static func _side_front_x(ctx: Dictionary, y: float, layer: int = 0) -> float:
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var half := GarmentFormula.top_half_at(p, params, y, layer)
	var cx := _side_center_x_l(ctx, y, layer)
	var extra := _belly(p, y) * 0.34
	return cx + half * 0.66 + extra + 0.5


static func _side_back_x(ctx: Dictionary, y: float, layer: int = 0) -> float:
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var half := GarmentFormula.top_half_at(p, params, y, layer)
	var cx := _side_center_x_l(ctx, y, layer)
	return cx - half * 0.64 - 0.5


# ============================================================================
# 手臂
# ============================================================================

static func _draw_arm(ctx: Dictionary, side: int, is_far: bool) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var tag := "L" if side < 0 else "R"
	var chain := BodyFormula.arm_chain(p, side, String(ctx["formula_view"]))
	var far_amt := 0.14 if is_far else 0.0
	var skin: Color = _shade(ctx, col["skin"], far_amt * 0.7)
	if is_far:
		skin = (col["skin"] as Color).lerp(col["skin_shadow"], 0.65)
	var shoulder: Vector2 = chain["shoulder"]
	var elbow: Vector2 = chain["elbow"]
	var wrist: Vector2 = chain["wrist"]
	var hand_center: Vector2 = chain["hand_center"]
	var fore_dir: Vector2 = chain["fore_dir"]
	var hand_scale: float = float(_slot_attr(ctx, "hand_" + tag, "size_scale", 1.0))
	var ua_scale: float = float(_slot_attr(ctx, "upper_arm_" + tag, "width_scale", 1.0))
	var r_up: float = float(chain["R_upper"]) * ua_scale
	var r_el: float = float(chain["R_elbow"])
	var r_fo: float = float(chain["R_fore"])
	var r_wr: float = float(chain["R_wrist"])
	var sleeve_col: Color = _shade(ctx, col["cloth_main"], far_amt)
	# 1) 皮肤整条手臂（含手）
	_fill(ctx, LegFormula.limb_polygon(shoulder, elbow, r_up, r_el), skin)
	_stroke(ctx, LegFormula.limb_polygon(shoulder, elbow, r_up, r_el), outline, edge * 0.9, true)
	_fill(ctx, LegFormula.limb_polygon(elbow, wrist, r_el, r_wr), skin)
	_stroke(ctx, LegFormula.limb_polygon(elbow, wrist, r_el, r_wr), outline, edge * 0.9, true)
	# 手部改到袖子画完之后再画（由 _draw_hand_shape 按手型姿态绘制掌/指/拇指）
	# 2) 袖子几何（沿手臂链放样）
	var sm := GarmentFormula.sleeve_metrics(p, params)
	var cov_upper: float = float(sm["cover_upper"])
	var cov_fore: float = float(sm["cover_fore"])
	if cov_upper > 0.02:
		var p_u_end := shoulder.lerp(elbow, cov_upper)
		var r_top: float = float(sm["r_top"]) * ua_scale
		var r_u_end: float = float(sm["r_elbow"]) * ua_scale
		if cov_upper < 0.999:
			r_u_end = lerpf(r_top, r_u_end, cov_upper) * 1.04
		var up_poly := LegFormula.limb_polygon(shoulder, p_u_end, r_top, r_u_end, 4)
		_fill(ctx, up_poly, sleeve_col)
		_stroke(ctx, up_poly, outline, edge, true)
		# 袖山褶线
		var mid_u := shoulder.lerp(elbow, 0.45 * cov_upper)
		_line(ctx, mid_u + Vector2(0.0, r_top * 0.2), mid_u + Vector2(0.0, -r_top * 0.65), _shade(ctx, col["cloth_main"], 0.18 + far_amt), 0.9)
		# 短袖/卷袖口
		if cov_fore <= 0.02:
			var perp_u := (elbow - shoulder).normalized().rotated(PI * 0.5)
			var cuff_a := p_u_end + perp_u * (r_u_end * 1.05) + fore_dir * 0.0
			var cuff_b := p_u_end - perp_u * (r_u_end * 1.05)
			_line(ctx, cuff_a, cuff_b, _shade(ctx, col["cloth_main"], 0.22 + far_amt), 2.1)
	if cov_fore > 0.02:
		var p_f_start := elbow
		if cov_upper < 0.999:
			p_f_start = elbow
		var p_f_end := elbow.lerp(wrist, cov_fore)
		var rf_top: float = float(sm["r_fore_top"]) * ua_scale
		var rf_end: float = lerpf(float(sm["r_fore_top"]), float(sm["r_cuff"]), cov_fore) * ua_scale
		var fore_poly := LegFormula.limb_polygon(p_f_start, p_f_end, float(sm["r_elbow"]) * ua_scale, rf_end, 4)
		_fill(ctx, fore_poly, sleeve_col)
		_stroke(ctx, fore_poly, outline, edge, true)
		if cov_fore >= 0.72:
			# 袖口镶边
			var perp_f := fore_dir.rotated(PI * 0.5)
			var cuff_center := p_f_end - fore_dir * (1.4 * float(p["kw"]))
			var c1 := cuff_center + perp_f * (rf_end * 1.0)
			var c2 := cuff_center - perp_f * (rf_end * 1.0)
			_line(ctx, c1, c2, _shade(ctx, col["cloth_secondary"], far_amt + 0.08), 2.0, false)
			_line(ctx, c1 + fore_dir * 1.5, c2 + fore_dir * 1.5, outline, edge * 0.85, false)
	# 3) 手从袖口伸出：按手型/姿态绘制手掌、手指与拇指
	var pose_raw: Variant = p.get("pose", {})
	var pose_hs := ""
	if pose_raw is Dictionary:
		pose_hs = String((pose_raw as Dictionary).get("hand_" + tag, ""))
	var hand_style := pose_hs if pose_hs != "" else _slot_style(ctx, "hand_" + tag, "relaxed")
	_draw_hand_shape(ctx, side, chain, skin, hand_scale, hand_style, far_amt)


static func _draw_hand_shape(ctx: Dictionary, side: int, chain: Dictionary, skin: Color, hand_scale: float, style: String, far_amt: float) -> void:
	## R2 手型：relaxed/small/broad + open(张开挥手)/grip(握杖握物)/fist(握拳)/hold(按腹护伤)
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var fore_dir: Vector2 = chain["fore_dir"]
	if fore_dir.length() < 0.001:
		fore_dir = Vector2(0.0, -1.0)
	fore_dir = fore_dir.normalized()
	var hand_c: Vector2 = chain["hand_center"]
	var L: float = float(chain["L_hand"]) * hand_scale
	var W: float = float(chain["R_wrist"]) * 1.12 * hand_scale
	var finger_col: Color = skin
	var line_col: Color = _shade(ctx, col["skin_shadow"], 0.25 + far_amt * 0.3)
	# 拇指朝向：侧视朝上（+y 局部），正背视朝身体中线
	var s := -1.0 if side < 0 else 1.0
	var inward: Vector2
	if bool(chain.get("is_side", false)):
		inward = Vector2(0.0, 1.0)
	else:
		inward = Vector2(-s, 0.0)
	inward = inward - fore_dir * inward.dot(fore_dir)
	if inward.length() < 0.01:
		inward = fore_dir.rotated(PI * 0.5)
	inward = inward.normalized()
	var style_n := style
	if style_n == "":
		style_n = "relaxed"
	var broad := 1.12 if style_n == "broad" else (0.88 if style_n == "small" else 1.0)
	var palm_rx: float = L * (0.48 if style_n in ["open", "fist", "grip", "hold"] else 0.44)
	var palm_ry: float = W * (1.02 if style_n in ["fist", "grip", "hold"] else 0.92) * broad
	var palm_c := hand_c + fore_dir * (L * (0.02 if style_n in ["open", "fist", "grip", "hold"] else 0.0))
	var palm_poly := _ellipse_pts(palm_c, palm_rx, palm_ry, fore_dir.angle(), 14)
	_fill(ctx, palm_poly, finger_col)
	_stroke(ctx, palm_poly, outline, edge * 0.88, true)
	var palm_end := palm_c + fore_dir * (palm_rx * 0.78)
	if style_n == "open":
		# 张开：四指扇形分开 + 外展拇指（挥手/持物）
		var spreads := [-0.48, -0.16, 0.16, 0.48]
		var lens := [0.44, 0.56, 0.54, 0.42]
		for i in range(4):
			var base := palm_end + inward * (palm_ry * float(spreads[i]) * 0.80)
			var fdir := (fore_dir + inward * (float(spreads[i]) * 0.65)).normalized()
			var tip := base + fdir * (L * float(lens[i]))
			var fr: float = maxf(0.62, W * 0.17 * (1.0 if i in [1, 2] else 0.9))
			var fpoly := LegFormula.limb_polygon(base, tip, fr, fr * 0.72, 2)
			_fill(ctx, fpoly, finger_col)
			_stroke(ctx, fpoly, outline, edge * 0.62, true)
		var th_base := palm_c + inward * (palm_ry * 0.70) - fore_dir * (palm_rx * 0.16)
		var th_tip := th_base + (inward * 0.78 + fore_dir * 0.62).normalized() * (L * 0.42)
		var th_poly := LegFormula.limb_polygon(th_base, th_tip, W * 0.22, W * 0.16, 2)
		_fill(ctx, th_poly, finger_col)
		_stroke(ctx, th_poly, outline, edge * 0.62, true)
	elif style_n in ["fist", "grip", "hold"]:
		# 握拳/握物/按腹：紧凑拳头 + 指节线 + 压住拇指
		var fist_c := palm_c + fore_dir * (L * 0.06)
		var fist_poly := _ellipse_pts(fist_c, palm_rx * 0.95, palm_ry * 0.98, fore_dir.angle(), 14)
		_fill(ctx, fist_poly, finger_col)
		_stroke(ctx, fist_poly, outline, edge * 0.88, true)
		for k in range(3):
			var off: float = (float(k) - 1.0) * palm_ry * 0.48
			var a := fist_c + fore_dir * (palm_rx * 0.28) + inward * off
			var b := fist_c + fore_dir * (palm_rx * 0.58) + inward * off * 0.92
			_line(ctx, a, b, line_col, 0.9, true)
		var th_a := fist_c - fore_dir * (palm_rx * 0.25) + inward * (palm_ry * 0.82)
		var th_b := fist_c + fore_dir * (palm_rx * 0.42) + inward * (palm_ry * 0.50)
		_line(ctx, th_a, th_b, outline, 1.15, true)
		if style_n == "grip":
			# 握持：内扣手指弧线，视觉上夹住杖/物
			var grip_c := fist_c + fore_dir * (palm_rx * 0.42)
			_line(ctx, grip_c + inward * (palm_ry * 0.42), grip_c - inward * (palm_ry * 0.42), outline, 1.2, true)
	else:
		# 自然/小巧/宽厚：三根短指节 + 拇指
		var n_f := 3
		for i in range(n_f):
			var sp: float = (float(i) - 1.0) * 0.42
			var base2 := palm_end + inward * (palm_ry * sp * 0.82)
			var fdir2 := (fore_dir + inward * sp * 0.35).normalized()
			var flen: float = L * (0.30 if style_n == "small" else 0.34)
			var tip2 := base2 + fdir2 * flen
			var fpoly2 := LegFormula.limb_polygon(base2 - fdir2 * (flen * 0.25), tip2, maxf(0.65, W * 0.18 * broad), maxf(0.5, W * 0.13 * broad), 2)
			_fill(ctx, fpoly2, finger_col)
			_stroke(ctx, fpoly2, outline, edge * 0.58, true)
		var tb := palm_c + inward * (palm_ry * 0.70) - fore_dir * (palm_rx * 0.12)
		var tt := tb + (inward * 0.74 + fore_dir * 0.56).normalized() * (L * 0.33)
		var tpoly := LegFormula.limb_polygon(tb, tt, W * 0.20 * broad, W * 0.14 * broad, 2)
		_fill(ctx, tpoly, finger_col)
		_stroke(ctx, tpoly, outline, edge * 0.58, true)
	# 腕部小褶线
	_line(ctx, palm_c - fore_dir * (palm_rx * 0.60) + inward * (palm_ry * 0.30), palm_c - fore_dir * (palm_rx * 0.38) + inward * (palm_ry * 0.62), line_col, 0.85, true)


static func _draw_sleeve_under_layers(_ctx: Dictionary) -> void:
	pass


# ============================================================================
# 躯干衣身、领口、外搭、围裙、腰带、贴花
# ============================================================================

static func _torso_half(ctx: Dictionary, y: float, layer: int = 0) -> float:
	return maxf(0.9, GarmentFormula.top_half_at(ctx["p"], ctx["params"], y, layer))


static func _torso_poly_down(ctx: Dictionary, layer: int = 0) -> PackedVector2Array:
	var p: Dictionary = ctx["p"]
	var yb: float = float(p["y_shoulder_base"])
	var yj: float = float(p["y_shoulder_joint"]) + 0.4 * float(p["kw"])
	var hy: float = GarmentFormula.hem_y(p, ctx["params"])
	var neck_w: float = float(p["R_neck"]) * 1.10
	var pts := PackedVector2Array([
		Vector2(-neck_w, yb + 0.9 * float(p["kw"])),
		Vector2(-_torso_half(ctx, yj, layer), yj),
		Vector2(-_torso_half(ctx, float(p["y_chest"]), layer), float(p["y_chest"])),
		Vector2(-_torso_half(ctx, float(p["y_waist"]), layer), float(p["y_waist"])),
		Vector2(-_torso_half(ctx, float(p["y_hip"]), layer), float(p["y_hip"])),
		Vector2(-GarmentFormula.top_half_at(p, ctx["params"], hy, layer), hy),
		Vector2(GarmentFormula.top_half_at(p, ctx["params"], hy, layer), hy),
		Vector2(_torso_half(ctx, float(p["y_hip"]), layer), float(p["y_hip"])),
		Vector2(_torso_half(ctx, float(p["y_waist"]), layer), float(p["y_waist"])),
		Vector2(_torso_half(ctx, float(p["y_chest"]), layer), float(p["y_chest"])),
		Vector2(_torso_half(ctx, yj, layer), yj),
		Vector2(neck_w, yb + 0.9 * float(p["kw"])),
	])
	return pts


static func _torso_poly_side(ctx: Dictionary, layer: int = 0) -> PackedVector2Array:
	var p: Dictionary = ctx["p"]
	var yb: float = float(p["y_shoulder_base"])
	var yj: float = float(p["y_shoulder_joint"]) + 0.4 * float(p["kw"])
	var hy: float = GarmentFormula.hem_y(p, ctx["params"])
	var neck_cx: float = float(ctx["p"].get("side_lean", 0.0)) * 0.9 + float(ctx.get("head_shift", 0.0)) * 0.08
	var half_neck: float = float(p["R_neck"]) * 0.92
	# 后颈→后肩→后胸→后腰→后胯→后摆→前摆→前胯→前腰→前胸→前肩→前颈
	var ys: Array = [yj, float(p["y_chest"]), float(p["y_waist"]), float(p["y_hip"]), hy]
	var back_pts: Array = []
	var front_pts: Array = []
	for y_v in ys:
		var y := float(y_v)
		back_pts.append(Vector2(_side_back_x(ctx, y, layer), y))
		front_pts.append(Vector2(_side_front_x(ctx, y, layer), y))
	var pts: Array = []
	pts.append(Vector2(neck_cx - half_neck, yb + 0.4 * float(p["kw"])))
	pts.append_array(back_pts)
	for i in range(front_pts.size() - 1, -1, -1):
		pts.append(front_pts[i])
	pts.append(Vector2(neck_cx + half_neck, yb + 0.4 * float(p["kw"])))
	return PackedVector2Array(pts)


static func _torso_poly(ctx: Dictionary, layer: int = 0) -> PackedVector2Array:
	if String(ctx["base"]) == "side":
		return _torso_poly_side(ctx, layer)
	return _torso_poly_down(ctx, layer)


static func _draw_torso_garment(ctx: Dictionary, layer: int = 0) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var base: String = ctx["base"]
	var outfit := _slot_style(ctx, "outfit", "farmer")
	var poly := _torso_poly(ctx, layer)
	var main_col: Color = col["cloth_main"]
	_fill(ctx, poly, main_col)
	_stroke(ctx, poly, outline, edge, true)
	var shade_col: Color = _shade(ctx, col["cloth_main"], 0.18)

	# 衣身暗部/侧面翻折（平涂第二层）
	if base == "side":
		var y0: float = float(p["y_hip"]) + 0.1 * float(p["torso_span"])
		var y1: float = float(p["y_chest"])
		var bx: float = _side_back_x(ctx, y0, layer)
		var fx: float = _side_front_x(ctx, y1, layer)
		# 沿衣身侧后缘加一条扁平暗色带
		var shade_poly := PackedVector2Array([
			Vector2(bx, y0), Vector2(_side_back_x(ctx, y1, layer), y1),
			Vector2(_side_back_x(ctx, y1, layer) + 3.2 * float(p["kw"]), y1),
			Vector2(_side_back_x(ctx, y0, layer) + 3.8 * float(p["kw"]), y0),
		])
		_fill(ctx, shade_poly, shade_col)
		# 下摆暗线
		var hy2: float = GarmentFormula.hem_y(p, params)
		_line(ctx, Vector2(_side_back_x(ctx, hy2, layer) + 2.0, hy2 + 2.2 * float(p["kw"])), Vector2(_side_front_x(ctx, hy2, layer) - 2.0, hy2 + 2.2 * float(p["kw"])), shade_col, 1.25, false)
		# 前襟斜向交领线
		if outfit in ["farmer", "tea", "scholar", "shopkeeper", "elder"]:
			var f1: Vector2 = Vector2(_side_front_x(ctx, float(p["y_shoulder_joint"]) + 2.0, layer) - 2.5 * float(p["kw"]), float(p["y_shoulder_joint"]) + 2.0)
			var f2: Vector2 = Vector2(_side_front_x(ctx, float(p["y_waist"]), layer) + 1.0, float(p["y_waist"]) - 2.0)
			_line(ctx, f1, f2, shade_col, 1.15, false)
		return

	# 正面/背面衣身细节
	var hy: float = GarmentFormula.hem_y(p, params)
	var yb: float = float(p["y_shoulder_base"])
	var y_chest: float = float(p["y_chest"])
	var y_waist: float = float(p["y_waist"])
	var y_hip: float = float(p["y_hip"])
	var kw: float = float(p["kw"])
	# 衣摆边线
	var hem_half := GarmentFormula.top_half_at(p, params, hy, layer)
	_line(ctx, Vector2(-hem_half + 2.0, hy + 2.0 * kw), Vector2(hem_half - 2.0, hy + 2.0 * kw), shade_col, 1.15, false)
	# 交领斜线：从领口 V 斜向右侧腰际（正面）；背面只画背缝
	if base == "down":
		var v_y: float = yb - 0.18 * float(p["torso_span"])
		var vx := 0.0
		var start_l := Vector2(-float(p["R_neck"]) * 0.95, yb - 0.1 * kw)
		var start_r := Vector2(float(p["R_neck"]) * 0.95, yb - 0.1 * kw)
		var waist_r := Vector2(_torso_half(ctx, y_waist, layer) * 0.72, y_waist + 2.0 * kw)
		_line(ctx, Vector2(vx, v_y), start_l, shade_col, 1.3, false)
		_line(ctx, Vector2(vx, v_y), start_r, shade_col, 1.3, false)
		# 右衽压襟线
		_line(ctx, Vector2(vx, v_y), waist_r, shade_col, 1.35, false)
		# 肩线小转折
		_line(ctx, Vector2(-_torso_half(ctx, y_chest, layer) * 0.72, y_chest + 5.0 * kw), Vector2(float(p["R_neck"]) * 1.02, yb - 1.5 * kw), shade_col, 1.0, false)
		if outfit == "scholar" or outfit == "shopkeeper":
			# 长衫中缝
			_line(ctx, Vector2(0.0, y_waist - 3.0 * kw), Vector2(0.0, hy + 3.0 * kw), shade_col, 1.1, false)
			# 下摆两侧开衩线
			var hh := GarmentFormula.top_half_at(p, params, hy, layer)
			_line(ctx, Vector2(-hh * 0.62, hy + 2.0 * kw), Vector2(-hh * 0.62, hy + 12.0 * kw), shade_col, 1.0, false)
			_line(ctx, Vector2(hh * 0.62, hy + 2.0 * kw), Vector2(hh * 0.62, hy + 12.0 * kw), shade_col, 1.0, false)
		if outfit == "elder":
			# 棉袄的横向绗线
			for frac in [0.58, 0.42]:
				var yy: float = float(p["y_hip"]) + frac * float(p["torso_span"])
				var hw := _torso_half(ctx, yy, layer) * 0.82
				_line(ctx, Vector2(-hw, yy), Vector2(hw, yy), _shade(ctx, col["cloth_main"], 0.13), 0.95, false)
		if outfit == "farmer":
			# 短打下摆两侧小开衩
			var hh2 := GarmentFormula.top_half_at(p, params, hy, layer)
			_line(ctx, Vector2(-hh2 * 0.7, hy + 2.0 * kw), Vector2(-hh2 * 0.7, hy + 8.0 * kw), shade_col, 0.95, false)
			_line(ctx, Vector2(hh2 * 0.7, hy + 2.0 * kw), Vector2(hh2 * 0.7, hy + 8.0 * kw), shade_col, 0.95, false)
	else:
		# 背面中缝
		_line(ctx, Vector2(0.0, yb - 2.0 * kw), Vector2(0.0, hy + 2.5 * kw), _shade(ctx, col["cloth_main"], 0.13), 1.0, false)
		if outfit == "elder":
			for frac in [0.60, 0.42]:
				var yy2: float = float(p["y_hip"]) + frac * float(p["torso_span"])
				var hw2 := _torso_half(ctx, yy2, layer) * 0.84
				_line(ctx, Vector2(-hw2, yy2), Vector2(hw2, yy2), _shade(ctx, col["cloth_main"], 0.13), 0.95, false)


static func _draw_neck(ctx: Dictionary) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var R_neck: float = float(p["R_neck"])
	var yb: float = float(p["y_shoulder_base"])
	var yc: float = float(p["y_chin"])
	var base: String = ctx["base"]
	var skin: Color = col["skin"]
	if base == "side":
		var hs: float = float(ctx["head_shift"])
		var cx: float = float(p.get("side_lean", 0.0)) * 0.9 + hs * 0.35
		var hw: float = R_neck * 1.02
		var poly := PackedVector2Array([
			Vector2(cx - hw, yb - 2.0), Vector2(cx - hw * 0.96, yc + 3.0),
			Vector2(cx + hw * 0.92, yc + 3.0), Vector2(cx + hw * 0.98, yb - 2.0),
		])
		_fill(ctx, poly, col["skin_shadow"])
		_stroke(ctx, poly, outline, edge, true)
		return
	var pts := PackedVector2Array([
		Vector2(-R_neck, yb - 3.0 * float(p["kw"])), Vector2(-R_neck * 0.94, yc + 4.0 * float(p["kw"])),
		Vector2(R_neck * 0.94, yc + 4.0 * float(p["kw"])), Vector2(R_neck, yb - 3.0 * float(p["kw"])),
	])
	_fill(ctx, pts, skin)
	_stroke(ctx, pts, outline, edge, true)
	# 下巴投影
	_disc_r(ctx, Vector2(0.0, yc + 2.5 * float(p["kw"])), R_neck * 0.95, 2.2 * float(p["kw"]), (col["skin_shadow"] as Color))


static func _draw_collar_front(ctx: Dictionary) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var kw: float = float(p["kw"])
	var yb: float = float(p["y_shoulder_base"])
	var R_neck: float = float(p["R_neck"])
	var v_y: float = yb - 0.20 * float(p["torso_span"])
	var inner_col: Color = col["inner"]
	# 内领 V 区
	var vpoly := PackedVector2Array([
		Vector2(-R_neck * 1.16, yb + 1.2 * kw), Vector2(0.0, v_y),
		Vector2(R_neck * 1.16, yb + 1.2 * kw),
	])
	_fill(ctx, vpoly, inner_col)
	_stroke(ctx, vpoly, outline, edge * 0.9, true)
	# 交领边条（两条浅色/次色带）
	var lap_col: Color = _shade(ctx, col["cloth_secondary"], 0.12)
	var edge_band_r := LegFormula.limb_polygon(Vector2(R_neck * 0.86, yb + 0.4 * kw), Vector2(0.0, v_y), 1.65 * kw, 1.5 * kw, 3)
	var edge_band_l := LegFormula.limb_polygon(Vector2(-R_neck * 0.86, yb + 0.4 * kw), Vector2(0.0, v_y), 1.65 * kw, 1.5 * kw, 3)
	_fill(ctx, edge_band_l, _shade(ctx, col["cloth_main"], 0.12))
	_stroke(ctx, edge_band_l, outline, edge * 0.85, true)
	_fill(ctx, edge_band_r, lap_col)
	_stroke(ctx, edge_band_r, outline, edge * 0.85, true)
	# 右衽延长小襟
	var ext := LegFormula.limb_polygon(Vector2(0.0, v_y), Vector2(_torso_half(ctx, float(p["y_waist"]), 0) * 0.72, float(p["y_waist"]) + 2.0 * kw), 1.55 * kw, 1.35 * kw, 3)
	_fill(ctx, ext, lap_col)
	_stroke(ctx, ext, outline, edge * 0.8, true)


static func _draw_collar_back(ctx: Dictionary) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var kw: float = float(p["kw"])
	var yb: float = float(p["y_shoulder_base"])
	var R_neck: float = float(p["R_neck"])
	var pts := PackedVector2Array([
		Vector2(-R_neck * 1.32, yb - 0.5 * kw), Vector2(-R_neck * 0.9, yb + 2.2 * kw),
		Vector2(0.0, yb + 2.7 * kw), Vector2(R_neck * 0.9, yb + 2.2 * kw),
		Vector2(R_neck * 1.32, yb - 0.5 * kw), Vector2(R_neck * 1.05, yb - 2.6 * kw),
		Vector2(0.0, yb - 2.0 * kw), Vector2(-R_neck * 1.05, yb - 2.6 * kw),
	])
	var c: Color = _shade(ctx, col["cloth_secondary"], 0.12)
	_fill(ctx, pts, c)
	_stroke(ctx, pts, outline, edge * 0.9, true)
	_line(ctx, Vector2(-R_neck * 0.65, yb - 0.2 * kw), Vector2(R_neck * 0.65, yb - 0.2 * kw), _shade(ctx, col["cloth_main"], 0.15), 1.0, false)


static func _draw_collar_side(ctx: Dictionary) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var kw: float = float(p["kw"])
	var yb: float = float(p["y_shoulder_base"])
	var R_neck: float = float(p["R_neck"])
	var hs: float = float(ctx["head_shift"])
	var cx: float = float(p.get("side_lean", 0.0)) * 0.9 + hs * 0.35
	var fx: float = _side_front_x(ctx, yb - 0.5 * kw, 0)
	# 内领与前襟边条
	var pts := PackedVector2Array([
		Vector2(cx + R_neck * 0.9, yb + 1.0 * kw),
		Vector2(fx - 0.5 * kw, yb - 1.4 * kw),
		Vector2(_side_front_x(ctx, float(p["y_chest"]) + 2.0 * kw, 0) - 0.8 * kw, float(p["y_chest"]) + 2.0 * kw),
		Vector2(_side_front_x(ctx, float(p["y_chest"]) + 3.0 * kw, 0) - 4.2 * kw, float(p["y_chest"]) + 3.0 * kw),
		Vector2(fx - 4.0 * kw, yb - 1.8 * kw),
		Vector2(cx + R_neck * 0.25, yb + 1.2 * kw),
	])
	_fill(ctx, pts, _shade(ctx, col["cloth_secondary"], 0.12))
	_stroke(ctx, pts, outline, edge * 0.85, true)
	# 内领白色小三角
	var inner_poly := PackedVector2Array([
		Vector2(cx + R_neck * 0.75, yb + 0.8 * kw),
		Vector2(cx + R_neck * 0.12, yb + 1.0 * kw),
		Vector2(_side_front_x(ctx, float(p["y_chest"]) + 8.0 * kw, 0) - 2.2 * kw, float(p["y_chest"]) + 8.0 * kw),
	])
	_fill(ctx, inner_poly, col["inner"])


static func _draw_outerwear(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "outerwear", "none")
	if style == "none" or style == "cape":
		if style == "cape" and String(ctx["base"]) != "side":
			_draw_cape(ctx)
		return
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var base: String = ctx["base"]
	var kw: float = float(p["kw"])
	var vest_col: Color = _shade(ctx, col["cloth_main"], 0.24)
	var trim_col: Color = _shade(ctx, col["accent"], 0.03)
	var is_coat := style == "coat"
	var layer := 1
	var y_top: float = float(p["y_shoulder_base"])
	var y_vest_bottom: float = GarmentFormula.hem_y(p, params) if is_coat else maxf(GarmentFormula.hem_y(p, params), float(p["y_hip"]) - 0.10 * float(p["leg_span"]))
	var y_bot: float = y_vest_bottom
	if base == "side":
		var yj: float = float(p["y_shoulder_joint"]) + 1.5 * kw
		var pts := PackedVector2Array([
			Vector2(_side_back_x(ctx, y_top - 1.0 * kw, layer) + 2.5 * kw, y_top - 1.5 * kw),
			Vector2(_side_back_x(ctx, yj, layer), yj),
			Vector2(_side_back_x(ctx, float(p["y_chest"]), layer), float(p["y_chest"])),
			Vector2(_side_back_x(ctx, float(p["y_waist"]), layer), float(p["y_waist"])),
			Vector2(_side_back_x(ctx, y_bot, layer), y_bot),
			Vector2(_side_front_x(ctx, y_bot, layer) - 2.2 * kw, y_bot),
			Vector2(_side_front_x(ctx, float(p["y_waist"]), layer) - 3.0 * kw, float(p["y_waist"])),
			Vector2(_side_front_x(ctx, float(p["y_chest"]), layer) - 3.6 * kw, float(p["y_chest"])),
			Vector2(_side_front_x(ctx, yj, layer) - 2.2 * kw, yj),
			Vector2(_side_back_x(ctx, y_top + 0.4 * kw, layer) + 6.0 * kw, y_top + 0.2 * kw),
		])
		_fill(ctx, pts, vest_col)
		_stroke(ctx, pts, outline, edge, true)
		# 前襟镶边
		_line(ctx, Vector2(_side_front_x(ctx, yj, layer) - 2.2 * kw, yj - 1.0), Vector2(_side_front_x(ctx, y_bot, layer) - 2.2 * kw, y_bot + 1.0), trim_col, 1.8, false)
		_line(ctx, Vector2(_side_front_x(ctx, float(p["y_waist"]), layer) - 3.0 * kw, float(p["y_waist"])), Vector2(_side_back_x(ctx, float(p["y_waist"]), layer) + 1.5 * kw, float(p["y_waist"])), _shade(ctx, col["cloth_main"], 0.35), 1.0, false)
		# 盘扣（侧视只露半颗）
		for frac in [0.22, 0.48, 0.74]:
			var by: float = lerpf(float(p["y_chest"]) + 2.0 * kw, maxf(float(p["y_waist"]), y_bot + 3.0 * kw), frac)
			var bx: float = _side_front_x(ctx, by, layer) - 4.0 * kw
			_disc(ctx, Vector2(bx, by), 1.0 * kw, trim_col)
		return
	# 正面/背面
	if base == "up":
		# 背面整片坎肩/罩袍
		var pts_back := PackedVector2Array([
			Vector2(-_torso_half(ctx, y_top + 0.4 * kw, layer) * 0.86, y_top + 0.4 * kw),
			Vector2(-_torso_half(ctx, float(p["y_shoulder_joint"]) + 0.4 * kw, layer), float(p["y_shoulder_joint"]) + 0.4 * kw),
			Vector2(-_torso_half(ctx, float(p["y_chest"]), layer), float(p["y_chest"])),
			Vector2(-_torso_half(ctx, float(p["y_waist"]), layer), float(p["y_waist"])),
			Vector2(-GarmentFormula.top_half_at(p, params, y_bot, layer), y_bot),
			Vector2(GarmentFormula.top_half_at(p, params, y_bot, layer), y_bot),
			Vector2(_torso_half(ctx, float(p["y_waist"]), layer), float(p["y_waist"])),
			Vector2(_torso_half(ctx, float(p["y_chest"]), layer), float(p["y_chest"])),
			Vector2(_torso_half(ctx, float(p["y_shoulder_joint"]) + 0.4 * kw, layer), float(p["y_shoulder_joint"]) + 0.4 * kw),
			Vector2(_torso_half(ctx, y_top + 0.4 * kw, layer) * 0.86, y_top + 0.4 * kw),
			Vector2(float(p["R_neck"]) * 1.0, y_top + 1.4 * kw),
			Vector2(0.0, y_top + 1.9 * kw),
			Vector2(-float(p["R_neck"]) * 1.0, y_top + 1.4 * kw),
		])
		_fill(ctx, pts_back, vest_col)
		_stroke(ctx, pts_back, outline, edge, true)
		_line(ctx, Vector2(0.0, y_top - 2.0 * kw), Vector2(0.0, y_bot + 2.0 * kw), _shade(ctx, col["cloth_main"], 0.36), 1.0, false)
		return
	# 正面：左右开襟两片
	var neck_w: float = float(p["R_neck"]) * 0.92
	var y_shoulder_corner: float = float(p["y_shoulder_joint"]) + 0.4 * kw
	for side in [-1, 1]:
		var s: float = float(side)
		var outer_top: float = _torso_half(ctx, y_shoulder_corner, layer)
		var outer_chest: float = _torso_half(ctx, float(p["y_chest"]), layer)
		var outer_waist: float = _torso_half(ctx, float(p["y_waist"]), layer)
		var outer_bot: float = GarmentFormula.top_half_at(p, params, y_bot, layer)
		var inner_top: float = s * neck_w * 0.80
		var inner_chest: float = s * _torso_half(ctx, float(p["y_chest"]), layer) * 0.24
		var inner_waist: float = s * _torso_half(ctx, float(p["y_waist"]), layer) * 0.16
		var inner_bot: float = s * outer_bot * 0.22
		var pts_panel := PackedVector2Array([
			Vector2(inner_top, y_top + 0.9 * kw),
			Vector2(s * outer_top, y_shoulder_corner),
			Vector2(s * outer_chest, float(p["y_chest"])),
			Vector2(s * outer_waist, float(p["y_waist"])),
			Vector2(s * outer_bot, y_bot),
			Vector2(inner_bot, y_bot),
			Vector2(inner_waist, float(p["y_waist"])),
			Vector2(inner_chest, float(p["y_chest"])),
		])
		_fill(ctx, pts_panel, vest_col)
		_stroke(ctx, pts_panel, outline, edge, true)
		# 前襟镶边
		_line(ctx, Vector2(inner_top, y_top - 1.0 * kw), Vector2(inner_bot, y_bot + 1.5 * kw), trim_col, 1.8, false)
		# 盘扣
		for frac in [0.28, 0.54, 0.78]:
			var by2: float = lerpf(float(p["y_chest"]) - 1.0 * kw, maxf(float(p["y_waist"]) - 3.0 * kw, y_bot + 3.0 * kw), frac)
			var bx2: float = s * outer_bot * 0.34
			_disc(ctx, Vector2(bx2, by2), 0.95 * kw, trim_col)
			_line(ctx, Vector2(bx2 - 1.8 * kw, by2), Vector2(bx2 + 1.8 * kw, by2), trim_col, 1.1, true)


static func _draw_cape(ctx: Dictionary) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var kw: float = float(p["kw"])
	var base: String = ctx["base"]
	var cape_col: Color = _shade(ctx, col["cloth_secondary"], 0.20)
	var trim_col: Color = _shade(ctx, col["accent"], 0.04)
	var sm := GarmentFormula.shoulder_cape_metrics(p, params)
	var top_y: float = sm["top_y"]
	var bot_y: float = sm["bottom_y"]
	var half: float = sm["half"]
	if base == "side":
		var yb: float = float(p["y_shoulder_base"])
		var pts_s := PackedVector2Array([
			Vector2(_side_back_x(ctx, top_y + 0.6 * kw, 1) + 5.0 * kw, top_y + 0.8 * kw),
			Vector2(_side_back_x(ctx, float(p["y_shoulder_joint"]) + 1.0 * kw, 1), float(p["y_shoulder_joint"]) + 1.0 * kw),
			Vector2(_side_back_x(ctx, bot_y, 1) - 1.5 * kw, bot_y),
			Vector2(_side_front_x(ctx, bot_y, 1) - 2.0 * kw, bot_y),
			Vector2(_side_front_x(ctx, float(p["y_shoulder_joint"]) + 1.0 * kw, 1), float(p["y_shoulder_joint"]) + 1.0 * kw),
			Vector2(_side_front_x(ctx, top_y + 0.6 * kw, 1) - 4.0 * kw, top_y + 0.8 * kw),
		])
		_fill(ctx, pts_s, cape_col)
		_stroke(ctx, pts_s, outline, edge, true)
		_line(ctx, Vector2(_side_back_x(ctx, bot_y, 1) - 1.0, bot_y + 2.2 * kw), Vector2(_side_front_x(ctx, bot_y, 1) - 2.5, bot_y + 2.2 * kw), trim_col, 1.8, false)
		return
	if base == "up":
		var pts_u := PackedVector2Array([
			Vector2(-float(p["R_neck"]) * 1.04, top_y + 0.6 * kw),
			Vector2(-half * 0.72, top_y - 0.5 * kw),
			Vector2(-half * 0.94, bot_y + 4.0 * kw),
			Vector2(0.0, bot_y + 1.6 * kw),
			Vector2(half * 0.94, bot_y + 4.0 * kw),
			Vector2(half * 0.72, top_y - 0.5 * kw),
			Vector2(float(p["R_neck"]) * 1.04, top_y + 0.6 * kw),
			Vector2(0.0, top_y + 1.2 * kw),
		])
		_fill(ctx, pts_u, cape_col)
		_stroke(ctx, pts_u, outline, edge, true)
		_line(ctx, Vector2(-half * 0.8, bot_y + 4.5 * kw), Vector2(0.0, bot_y + 2.2 * kw), trim_col, 1.8, false)
		_line(ctx, Vector2(half * 0.8, bot_y + 4.5 * kw), Vector2(0.0, bot_y + 2.2 * kw), trim_col, 1.8, false)
		return
	var pts := PackedVector2Array([
		Vector2(-float(p["R_neck"]) * 1.04, top_y + 0.7 * kw),
		Vector2(-half * 0.72, top_y - 0.4 * kw),
		Vector2(-half * 0.98, bot_y + 4.5 * kw),
		Vector2(-half * 0.45, bot_y + 1.2 * kw),
		Vector2(0.0, bot_y + 0.4 * kw),
		Vector2(half * 0.45, bot_y + 1.2 * kw),
		Vector2(half * 0.98, bot_y + 4.5 * kw),
		Vector2(half * 0.72, top_y - 0.4 * kw),
		Vector2(float(p["R_neck"]) * 1.04, top_y + 0.7 * kw),
		Vector2(0.0, top_y + 1.4 * kw),
	])
	_fill(ctx, pts, cape_col)
	_stroke(ctx, pts, outline, edge, true)
	# 披风扣与镶边
	_disc(ctx, Vector2(0.0, top_y + 1.6 * kw), 1.3 * kw, trim_col)
	_disc(ctx, Vector2(0.0, top_y + 1.6 * kw), 0.55 * kw, _shade(ctx, col["accent"], 0.3))
	_line(ctx, Vector2(-half * 0.84, bot_y + 4.8 * kw), Vector2(0.0, bot_y + 1.4 * kw), trim_col, 1.7, false)
	_line(ctx, Vector2(half * 0.84, bot_y + 4.8 * kw), Vector2(0.0, bot_y + 1.4 * kw), trim_col, 1.7, false)


static func _draw_apron(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "apron", "none")
	if style == "none":
		return
	var base: String = ctx["base"]
	if base == "up":
		return
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var kw: float = float(p["kw"])
	var am := GarmentFormula.apron_metrics(p, params)
	var top_y: float = float(am["top_y"]) - 2.0 * kw
	var bot_y: float = float(am["bottom_y"])
	var top_h: float = float(am["top_half"])
	var bot_h: float = float(am["bottom_half"])
	var acol: Color = _shade(ctx, col["cloth_secondary"], 0.04)
	var fold: Color = _shade(ctx, col["cloth_secondary"], 0.22)
	if base == "side":
		var fx1: float = _side_front_x(ctx, top_y, 0) + 1.6 * kw
		var fx2: float = _side_front_x(ctx, bot_y, 0) + 2.4 * kw
		var bx1: float = fx1 - 5.5 * kw
		var bx2: float = fx2 - 7.2 * kw
		var poly_s := PackedVector2Array([
			Vector2(bx1, top_y), Vector2(bx2, bot_y), Vector2(fx2, bot_y), Vector2(fx1, top_y),
		])
		_fill(ctx, poly_s, acol)
		_stroke(ctx, poly_s, outline, edge, true)
		_line(ctx, Vector2((bx1 + fx1) * 0.5, top_y - 2.0), Vector2((bx2 + fx2) * 0.5, bot_y + 3.0), fold, 1.0, false)
		if style == "pocket":
			_line(ctx, Vector2(bx2 + 2.0 * kw, bot_y + 6.0 * kw), Vector2(fx2 - 2.0 * kw, bot_y + 6.0 * kw), fold, 1.0, false)
		return
	var poly := PackedVector2Array([
		Vector2(-top_h, top_y), Vector2(-bot_h, bot_y),
		Vector2(-bot_h * 0.5, bot_y - 1.0), Vector2(0.0, bot_y - 1.4), Vector2(bot_h * 0.5, bot_y - 1.0),
		Vector2(bot_h, bot_y), Vector2(top_h, top_y),
	])
	_fill(ctx, poly, acol)
	_stroke(ctx, poly, outline, edge, true)
	# 竖向布褶与口袋
	_line(ctx, Vector2(-top_h * 0.45, top_y - 2.0 * kw), Vector2(-bot_h * 0.5, bot_y + 3.0 * kw), fold, 0.95, false)
	_line(ctx, Vector2(top_h * 0.45, top_y - 2.0 * kw), Vector2(bot_h * 0.5, bot_y + 3.0 * kw), fold, 0.95, false)
	var pock_h: float = maxf(2.0, (top_y - bot_y) * 0.30)
	var pock_w: float = maxf(3.0, (top_h + bot_h) * 0.30)
	var pocket := PackedVector2Array([
		Vector2(-pock_w, bot_y + 4.0 * kw + pock_h), Vector2(pock_w, bot_y + 4.0 * kw + pock_h),
		Vector2(pock_w * 0.92, bot_y + 4.0 * kw), Vector2(-pock_w * 0.92, bot_y + 4.0 * kw),
	])
	_fill(ctx, pocket, _shade(ctx, col["cloth_secondary"], 0.09))
	_stroke(ctx, pocket, outline, edge * 0.75, true)
	_line(ctx, Vector2(-pock_w * 0.7, bot_y + 4.0 * kw + pock_h * 0.62), Vector2(pock_w * 0.7, bot_y + 4.0 * kw + pock_h * 0.62), fold, 0.85, false)


static func _draw_belt(ctx: Dictionary) -> void:
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var base: String = ctx["base"]
	var kw: float = float(p["kw"])
	var outer_style := _slot_style(ctx, "outerwear", "none")
	var layer := 1 if (outer_style == "vest" or outer_style == "coat") else 0
	var wy: float = GarmentFormula.waist_y(p, params)
	var band_h: float = 2.9 * kw
	var bcol: Color = _shade(ctx, col["accent"], 0.03)
	var bshade: Color = _shade(ctx, col["accent"], 0.24)
	if base == "side":
		var fx: float = _side_front_x(ctx, wy, layer) - 1.0 * kw
		var bx: float = _side_back_x(ctx, wy, layer) + 1.0 * kw
		var pts_s := PackedVector2Array([
			Vector2(bx, wy + band_h), Vector2(fx, wy + band_h),
			Vector2(fx, wy - band_h), Vector2(bx, wy - band_h),
		])
		_fill(ctx, pts_s, bcol)
		_stroke(ctx, pts_s, outline, edge * 0.95, true)
		_line(ctx, Vector2(bx + 1.0, wy + 0.5 * kw), Vector2(fx - 1.0, wy + 0.5 * kw), bshade, 0.95, false)
		# 腰结与垂带（靠前侧）
		var kx: float = fx - 5.5 * kw
		var ky: float = wy - band_h + 0.4 * kw
		var tail1 := LegFormula.limb_polygon(Vector2(kx - 1.2 * kw, ky), Vector2(kx - 2.2 * kw, ky - 11.0 * kw), 1.3 * kw, 1.0 * kw, 3)
		var tail2 := LegFormula.limb_polygon(Vector2(kx + 0.9 * kw, ky), Vector2(kx + 1.6 * kw, ky - 9.0 * kw), 1.25 * kw, 0.9 * kw, 3)
		_fill(ctx, tail1, _shade(ctx, col["accent"], 0.08))
		_stroke(ctx, tail1, outline, edge * 0.8, true)
		_fill(ctx, tail2, bshade)
		_stroke(ctx, tail2, outline, edge * 0.8, true)
		_disc(ctx, Vector2(kx, ky), 2.15 * kw, bcol)
		_stroke(ctx, _ellipse_pts(Vector2(kx, ky), 2.15 * kw, 2.15 * kw, 0.0, 12), outline, edge * 0.85, true)
		return
	var half: float = GarmentFormula.belt_half(p, params, layer)
	var pts := PackedVector2Array([
		Vector2(-half, wy + band_h), Vector2(half, wy + band_h),
		Vector2(half, wy - band_h), Vector2(-half, wy - band_h),
	])
	_fill(ctx, pts, bcol)
	_stroke(ctx, pts, outline, edge, true)
	_line(ctx, Vector2(-half + 1.5, wy + 0.45 * kw), Vector2(half - 1.5, wy + 0.45 * kw), bshade, 0.95, false)
	# 正面与背面不再共用同一套腰结：腰带在身体一侧打结（正面看偏右 / 背面看偏左），
	# 背面另外加一道后腰压线与略短的双垂带，避免玩家把背面当成正面重复图。
	var is_back := base == "up"
	if is_back:
		_line(ctx, Vector2(-half + 2.0, wy + 0.05 * kw), Vector2(half - 2.0, wy + 0.05 * kw), _shade(ctx, col["accent"], 0.16), 1.05, false)
		_line(ctx, Vector2(0.0, wy + band_h - 0.2 * kw), Vector2(0.0, wy - band_h + 0.2 * kw), bshade, 0.8, false)
	var dir_sign: float = -1.0 if is_back else 1.0
	var kx2: float = half * 0.54 * dir_sign
	var ky2: float = wy - band_h + 0.3 * kw
	var tail_len: float = 9.5 if is_back else 12.0
	var tail_a := LegFormula.limb_polygon(Vector2(kx2 - 1.3 * kw * dir_sign, ky2), Vector2(kx2 - 2.4 * kw * dir_sign, ky2 - tail_len * kw), 1.35 * kw, 1.0 * kw, 3)
	var tail_b := LegFormula.limb_polygon(Vector2(kx2 + 1.0 * kw * dir_sign, ky2), Vector2(kx2 + 1.8 * kw * dir_sign, ky2 - (tail_len - 2.5) * kw), 1.25 * kw, 0.9 * kw, 3)
	_fill(ctx, tail_a, _shade(ctx, col["accent"], 0.08))
	_stroke(ctx, tail_a, outline, edge * 0.8, true)
	_fill(ctx, tail_b, bshade)
	_stroke(ctx, tail_b, outline, edge * 0.8, true)
	_disc(ctx, Vector2(kx2, ky2), 2.15 * kw, bcol)
	_stroke(ctx, _ellipse_pts(Vector2(kx2, ky2), 2.15 * kw, 2.15 * kw, 0.0, 12), outline, edge * 0.85, true)
	# 垂带末端小穗
	_disc(ctx, Vector2(kx2 - 2.4 * kw * dir_sign, ky2 - (tail_len + 0.6) * kw), 0.9 * kw, bshade)
	_disc(ctx, Vector2(kx2 + 1.8 * kw * dir_sign, ky2 - (tail_len - 1.9) * kw), 0.85 * kw, bshade)


static func _draw_decals(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "decal", "none")
	if style == "none":
		return
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var params: Dictionary = ctx["params"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var kw: float = float(p["kw"])
	var base: String = ctx["base"]
	var patch_col: Color = _shade(ctx, col["cloth_secondary"], 0.10)
	var stitch: Color = _shade(ctx, col["accent"], 0.20)
	if base == "side":
		var cy: float = float(p["y_hip"]) + 0.16 * float(p["torso_span"]) if style == "patch" else GarmentFormula.hem_y(p, params) + 8.0 * kw
		var cx: float = (_side_front_x(ctx, cy, 0) + _side_back_x(ctx, cy, 0)) * 0.5 - 1.0 * kw
		var s2 := 3.2 * kw
		var pts_s := PackedVector2Array([Vector2(cx - s2, cy - s2 * 0.7), Vector2(cx + s2, cy - s2 * 0.9), Vector2(cx + s2 * 0.9, cy + s2 * 0.8), Vector2(cx - s2 * 0.9, cy + s2)])
		_fill(ctx, pts_s, patch_col)
		_stroke(ctx, pts_s, outline, edge * 0.8, true)
		return
	var half: float = _torso_half(ctx, float(p["y_hip"]) + 0.16 * float(p["torso_span"]), 0)
	var cy2: float = float(p["y_hip"]) + 0.16 * float(p["torso_span"])
	if style == "hempatch":
		var hy: float = GarmentFormula.hem_y(p, params)
		cy2 = hy + 9.0 * kw
		half = GarmentFormula.top_half_at(p, params, hy, 0) * 0.82
	else:
		half *= 0.66
	var cx2: float = -half * 0.35
	var s: float = 3.1 * kw
	var pts := PackedVector2Array([
		Vector2(cx2 - s, cy2 - s * 0.72), Vector2(cx2 + s, cy2 - s * 0.88),
		Vector2(cx2 + s * 0.9, cy2 + s * 0.78), Vector2(cx2 - s * 0.88, cy2 + s),
	])
	_fill(ctx, pts, patch_col)
	_stroke(ctx, pts, outline, edge * 0.8, true)
	# 缝线
	_line(ctx, Vector2(cx2 - s * 0.7, cy2 - s * 0.45), Vector2(cx2 + s * 0.65, cy2 - s * 0.52), stitch, 0.85, true)
	_line(ctx, Vector2(cx2 - s * 0.62, cy2 + s * 0.5), Vector2(cx2 + s * 0.58, cy2 + s * 0.42), stitch, 0.85, true)


# ============================================================================
# 背挂（竹篓 / 包袱）
# ============================================================================

static func _draw_back_item_back(ctx: Dictionary) -> void:
	var base: String = ctx["base"]
	if base == "up":
		return
	var style := _slot_style(ctx, "back_item", "none")
	if style == "none":
		return
	var p: Dictionary = ctx["p"]
	var kw: float = float(p["kw"])
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var straw: Color = _shade(ctx, ctx["straw"], 0.02)
	var rim: Color = _shade(ctx, ctx["col"]["accent"], 0.12)
	var y_top: float = float(p["y_shoulder_base"]) - 2.0 * kw
	var y_bot: float = float(p["y_waist"]) + 2.0 * kw
	if base == "side":
		var bx: float = _side_back_x(ctx, float(p["y_shoulder_joint"]), 0) - 4.0 * kw
		var cx: float = bx - 5.2 * kw
		if style == "basket":
			var poly := PackedVector2Array([
				Vector2(cx - 6.5 * kw, y_top), Vector2(cx + 5.2 * kw, y_top),
				Vector2(cx + 4.0 * kw, y_bot), Vector2(cx - 5.4 * kw, y_bot),
			])
			_fill(ctx, poly, straw)
			_stroke(ctx, poly, outline, edge, true)
			# 篾条
			for yy in [y_top - 7.0 * kw, y_top - 14.0 * kw, y_top - 21.0 * kw]:
				_line(ctx, Vector2(cx - 5.8 * kw, yy), Vector2(cx + 4.6 * kw, yy), _shade(ctx, ctx["straw"], 0.25), 0.95, false)
			for xx in [-3.0, 0.0, 3.0]:
				_line(ctx, Vector2(cx + xx * kw, y_top - 2.0 * kw), Vector2(cx + xx * 0.74 * kw, y_bot + 2.0 * kw), _shade(ctx, ctx["straw"], 0.25), 0.9, false)
			var rim_pts := PackedVector2Array([
				Vector2(cx - 7.0 * kw, y_top + 1.0 * kw), Vector2(cx + 5.6 * kw, y_top + 1.0 * kw),
				Vector2(cx + 5.5 * kw, y_top - 2.2 * kw), Vector2(cx - 6.8 * kw, y_top - 2.2 * kw),
			])
			_fill(ctx, rim_pts, rim)
			_stroke(ctx, rim_pts, outline, edge * 0.9, true)
		else:
			var c := Vector2(cx + 1.0 * kw, (y_top + y_bot) * 0.5)
			var poly2 := _ellipse_pts(c, 7.5 * kw, (y_top - y_bot) * 0.54, 0.12, 18)
			_fill(ctx, poly2, _shade(ctx, ctx["straw"], 0.08))
			_stroke(ctx, poly2, outline, edge, true)
			_disc(ctx, Vector2(cx + 2.0 * kw, y_top - 1.0 * kw), 2.6 * kw, rim)
			_stroke(ctx, _ellipse_pts(Vector2(cx + 2.0 * kw, y_top - 1.0 * kw), 2.6 * kw, 2.6 * kw, 0.0, 12), outline, edge * 0.8, true)
		return
	# 正面：背挂画在躯干后面，只露出两侧和顶部
	var body_half: float = _torso_half(ctx, float(p["y_chest"]), 0)
	if style == "basket":
		var cx2 := 0.0
		var half_top: float = body_half + 3.8 * kw
		var half_bot: float = body_half + 1.0 * kw
		var poly := PackedVector2Array([
			Vector2(cx2 - half_top, y_top), Vector2(cx2 + half_top, y_top),
			Vector2(cx2 + half_bot, y_bot), Vector2(cx2 - half_bot, y_bot),
		])
		_fill(ctx, poly, straw)
		_stroke(ctx, poly, outline, edge, true)
		for yy in [y_top - 7.0 * kw, y_top - 14.0 * kw, y_top - 20.0 * kw]:
			_line(ctx, Vector2(-half_top + 1.5, yy), Vector2(half_top - 1.5, yy), _shade(ctx, ctx["straw"], 0.25), 0.95, false)
		for xx in [-0.62, 0.0, 0.62]:
			_line(ctx, Vector2(half_top * float(xx), y_top - 2.5 * kw), Vector2(half_bot * float(xx), y_bot + 2.0 * kw), _shade(ctx, ctx["straw"], 0.25), 0.9, false)
		var rim2 := PackedVector2Array([
			Vector2(-half_top - 0.8 * kw, y_top + 1.2 * kw), Vector2(half_top + 0.8 * kw, y_top + 1.2 * kw),
			Vector2(half_top + 0.4 * kw, y_top - 2.4 * kw), Vector2(-half_top - 0.4 * kw, y_top - 2.4 * kw),
		])
		_fill(ctx, rim2, rim)
		_stroke(ctx, rim2, outline, edge, true)
	else:
		var c2 := Vector2(0.0, (y_top + y_bot) * 0.5)
		var poly3 := _ellipse_pts(c2, body_half + 4.0 * kw, (y_top - y_bot) * 0.52, 0.0, 18)
		_fill(ctx, poly3, _shade(ctx, ctx["straw"], 0.10))
		_stroke(ctx, poly3, outline, edge, true)
		_disc(ctx, Vector2(0.0, y_top + 0.5 * kw), 2.5 * kw, rim)
		_stroke(ctx, _ellipse_pts(Vector2(0.0, y_top + 0.5 * kw), 2.5 * kw, 2.5 * kw, 0.0, 12), outline, edge * 0.8, true)


static func _draw_back_item_up(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "back_item", "none")
	if style == "none":
		return
	var p: Dictionary = ctx["p"]
	var kw: float = float(p["kw"])
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var straw: Color = _shade(ctx, ctx["straw"], 0.02)
	var rim: Color = _shade(ctx, ctx["col"]["accent"], 0.12)
	var y_top: float = float(p["y_shoulder_base"]) - 3.0 * kw
	var y_bot: float = float(p["y_hip"]) + 13.0 * kw
	var half_top: float = float(p["R_hip"]) * 1.30
	var half_bot: float = float(p["R_hip"]) * 1.12
	if style == "basket":
		# 背带
		_line(ctx, Vector2(-float(p["R_neck"]) * 1.5, float(p["y_shoulder_base"]) + 1.0), Vector2(-half_top * 0.78, y_top + 1.0), rim, 2.2, true)
		_line(ctx, Vector2(float(p["R_neck"]) * 1.5, float(p["y_shoulder_base"]) + 1.0), Vector2(half_top * 0.78, y_top + 1.0), rim, 2.2, true)
		var poly := PackedVector2Array([
			Vector2(-half_top, y_top), Vector2(half_top, y_top),
			Vector2(half_bot, y_bot), Vector2(-half_bot, y_bot),
		])
		_fill(ctx, poly, straw)
		_stroke(ctx, poly, outline, edge, true)
		# 编织纹理：横竖篾条
		for i in range(1, 5):
			var yy: float = lerpf(y_top, y_bot, float(i) / 5.0)
			var hh: float = lerpf(half_top, half_bot, float(i) / 5.0)
			_line(ctx, Vector2(-hh * 0.92, yy), Vector2(hh * 0.92, yy), _shade(ctx, ctx["straw"], 0.24), 1.0, false)
		for xx in [-0.66, -0.33, 0.0, 0.33, 0.66]:
			_line(ctx, Vector2(half_top * float(xx), y_top - 2.0 * kw), Vector2(half_bot * float(xx), y_bot + 2.0 * kw), _shade(ctx, ctx["straw"], 0.24), 0.9, false)
		var rim_pts := PackedVector2Array([
			Vector2(-half_top - 1.4 * kw, y_top + 1.4 * kw), Vector2(half_top + 1.4 * kw, y_top + 1.4 * kw),
			Vector2(half_top + 0.8 * kw, y_top - 2.8 * kw), Vector2(-half_top - 0.8 * kw, y_top - 2.8 * kw),
		])
		_fill(ctx, rim_pts, rim)
		_stroke(ctx, rim_pts, outline, edge, true)
	else:
		var c := Vector2(float(p["R_hip"]) * 0.12, float(p["y_waist"]) + 0.20 * float(p["torso_span"]))
		var poly2 := _ellipse_pts(c, float(p["R_hip"]) * 1.05, float(p["torso_span"]) * 0.40, 0.14, 20)
		_fill(ctx, poly2, _shade(ctx, ctx["straw"], 0.08))
		_stroke(ctx, poly2, outline, edge, true)
		_line(ctx, c + Vector2(-float(p["R_hip"]) * 0.6, float(p["torso_span"]) * 0.14), c + Vector2(float(p["R_hip"]) * 0.55, float(p["torso_span"]) * 0.17), _shade(ctx, ctx["straw"], 0.28), 1.1, false)
		_disc(ctx, c + Vector2(0.0, float(p["torso_span"]) * 0.36), 2.8 * kw, rim)
		_stroke(ctx, _ellipse_pts(c + Vector2(0.0, float(p["torso_span"]) * 0.36), 2.8 * kw, 2.8 * kw, 0.0, 12), outline, edge * 0.8, true)


static func _draw_back_item_side(ctx: Dictionary) -> void:
	_draw_back_item_back(ctx)


static func _draw_back_item_straps(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "back_item", "none")
	if style == "none" or String(ctx["base"]) == "up":
		return
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var kw: float = float(p["kw"])
	var outline: Color = ctx["outline"]
	var strap: Color = _shade(ctx, col["accent"], 0.08)
	var yb: float = float(p["y_shoulder_base"])
	var yc: float = float(p["y_chest"]) - 0.12 * float(p["torso_span"])
	var sx1: float = float(p["R_neck"]) * 1.55
	var sx2: float = float(p["R_hip"]) * 1.25
	for side in [-1, 1]:
		var s: float = float(side)
		var a := Vector2(s * sx1, yb + 0.3 * kw)
		var b := Vector2(s * sx2, yc)
		var pts := LegFormula.limb_polygon(a, b, 1.25 * kw, 1.35 * kw, 3)
		_fill(ctx, pts, strap)
		_stroke(ctx, pts, outline, float(ctx["edge"]) * 0.8, true)


# ============================================================================
# 头部、脸、头发、胡子、帽子
# ============================================================================

static func _draw_ears_front(ctx: Dictionary) -> void:
	var f: Dictionary = ctx["f"]
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	for tag in ["L", "R"]:
		var e: Dictionary = f["ears"][tag]
		var c: Vector2 = e["center"]
		var rx: float = e["rx"]
		var ry: float = e["ry"]
		var poly := _ellipse_pts(c, rx, ry, 0.0, 14)
		_fill(ctx, poly, col["skin"])
		_stroke(ctx, poly, outline, edge, true)
		_stroke(ctx, _ellipse_pts(c + Vector2(0.0, -0.2 * ry), rx * 0.48, ry * 0.55, 0.0, 10), _shade(ctx, col["skin_shadow"], 0.10), 0.95, true)


static func _draw_head_down(ctx: Dictionary) -> void:
	var f: Dictionary = ctx["f"]
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	_draw_ears_front(ctx)
	var contour: PackedVector2Array = f["front_contour"]
	_fill(ctx, contour, col["skin"])
	_stroke(ctx, contour, outline, edge * 1.1, true)
	_draw_face_down(ctx)
	_draw_hair_front_down(ctx)
	_draw_hair_ornament(ctx)
	_draw_hat(ctx)


static func _draw_head_up(ctx: Dictionary) -> void:
	var f: Dictionary = ctx["f"]
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	_draw_ears_front(ctx)
	var contour: PackedVector2Array = f["front_contour"]
	_fill(ctx, contour, col["skin"])
	_stroke(ctx, contour, outline, edge * 1.1, true)
	_draw_up_hair(ctx)
	_draw_hair_ornament(ctx)
	_draw_hat(ctx)


static func _draw_head_side(ctx: Dictionary) -> void:
	var f: Dictionary = ctx["f"]
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var hs: float = float(ctx["head_shift"])
	# 耳朵先画，在头轮廓后面
	var es: Dictionary = f["ears"]["side"]
	var ec: Vector2 = (es["center"] as Vector2) + Vector2(hs, 0.0)
	var erx: float = es["rx"]
	var ery: float = es["ry"]
	var ear_poly := _ellipse_pts(ec, erx, ery, 0.08, 14)
	_fill(ctx, ear_poly, col["skin_shadow"])
	_stroke(ctx, ear_poly, outline, edge, true)
	_stroke(ctx, _ellipse_pts(ec + Vector2(0.5, -0.5), erx * 0.46, ery * 0.55, 0.08, 10), _shade(ctx, col["skin_shadow"], 0.16), 0.9, true)
	# 头轮廓（侧面，朝 +x）
	var contour := PackedVector2Array()
	for p in f["side_contour"]:
		var v: Vector2 = p
		contour.append(Vector2(v.x + hs, v.y))
	_fill(ctx, contour, col["skin"])
	_stroke(ctx, contour, outline, edge * 1.1, true)
	_draw_face_side(ctx)
	_draw_hair_front_side(ctx)
	_draw_hair_ornament(ctx)
	_draw_hat(ctx)


static func _draw_face_down(ctx: Dictionary) -> void:
	var f: Dictionary = ctx["f"]
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var params: Dictionary = ctx["params"]
	var p: Dictionary = ctx["p"]
	var kw: float = float(p["kw"])
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var y_eye: float = float(f["y_eye"])
	# R2 基础面部明暗：颧骨高光 + 两颊/下颌淡淡阴影，让脸型轮廓更立体（仍保持国风平涂）
	var hi_col: Color = (col["skin"] as Color).lerp(col["inner"], 0.30)
	hi_col.a = 0.35
	_disc_r(ctx, Vector2(-R * 0.36, y_eye - 0.205 * H), R * 0.30, R * 0.115, hi_col)
	_disc_r(ctx, Vector2(R * 0.36, y_eye - 0.205 * H), R * 0.30, R * 0.115, hi_col)
	var cheek_sh: Color = col["skin_shadow"] as Color
	cheek_sh.a = 0.16
	_disc_r(ctx, Vector2(-R * 0.76, y_eye - 0.20 * H), R * 0.16, R * 0.22, cheek_sh)
	_disc_r(ctx, Vector2(R * 0.76, y_eye - 0.20 * H), R * 0.16, R * 0.22, cheek_sh)
	# 下巴/下颌底小阴影
	var chin_sh: Color = col["skin_shadow"] as Color
	chin_sh.a = 0.18
	_disc_r(ctx, Vector2(0.0, float(f["y_top"]) - 0.955 * H), R * 0.26, R * 0.07, chin_sh)
	# 腮红
	if _slot_style(ctx, "expression_fx") == "blush":
		var blush_col: Color = (col["accent"] as Color).lerp(col["skin"], 0.45)
		blush_col.a = 0.42
		for side in [-1, 1]:
			_disc_r(ctx, Vector2(float(side) * R * 0.62, y_eye - 0.105 * H), R * 0.24, R * 0.14, blush_col)
	# 面部贴花：雀斑 / 灰印
	var fdec := _slot_style(ctx, "face_decal", "none")
	if fdec == "freckles":
		var freck_col: Color = _shade(ctx, col["skin_shadow"], 0.22)
		for side in [-1, 1]:
			for i in range(3):
				var fx: float = float(side) * R * (0.38 + 0.10 * float(i))
				var fy: float = y_eye - 0.088 * H - 0.012 * H * float(i % 2)
				_disc(ctx, Vector2(fx, fy), 0.52 * kw, freck_col)
	elif fdec == "dirt":
		var dirt_col: Color = _shade(ctx, col["hair_shadow"], 0.1)
		dirt_col.a = 0.32
		_disc_r(ctx, Vector2(-R * 0.52, y_eye - 0.12 * H), R * 0.20, R * 0.12, dirt_col)
	# 胡须底层：络腮胡/胡茬在嘴前画，不遮嘴
	var beard_style := _slot_style(ctx, "beard", "none")
	_draw_beard_down(ctx, beard_style, true)
	# 眼睛
	_draw_eye(ctx, f["eyes"]["L"])
	_draw_eye(ctx, f["eyes"]["R"])
	# 眉毛
	for tag in ["L", "R"]:
		var b: Dictionary = f["brows"][tag]
		var pts: PackedVector2Array = b["points"]
		_stroke(ctx, pts, _shade(ctx, col["hair_shadow"], 0.02), float(b["thickness"]), false, true)
	# 鼻子
	_draw_nose_down(ctx)
	# 嘴巴
	_draw_mouth_down(ctx)
	# 胡须上层：山羊须/八字胡
	_draw_beard_down(ctx, beard_style, false)
	_draw_expression_marks(ctx, false)


static func _draw_expression_marks(ctx: Dictionary, side_view: bool) -> void:
	## 表情符号：汗滴（疼痛/紧张）与青筋（生气）。腮红仍在各自脸绘制分支里处理。
	var style := _slot_style(ctx, "expression_fx", "none")
	if style != "sweat" and style != "anger":
		return
	var f: Dictionary = ctx["f"]
	var p: Dictionary = ctx["p"]
	var kw: float = float(p["kw"])
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var y_eye: float = float(f["y_eye"])
	var hs: float = float(ctx["head_shift"])
	if style == "sweat":
		var sc := Color("#8fc8ec")
		var so := Color("#3d6f8f")
		var c := Vector2(hs + (0.74 if side_view else 0.78) * R, y_eye + (0.06 if side_view else 0.02) * H)
		var drop := PackedVector2Array([
			c + Vector2(0.0, 3.2 * kw), c + Vector2(1.7 * kw, 0.2 * kw),
			c + Vector2(0.0, -2.1 * kw), c + Vector2(-1.7 * kw, 0.2 * kw),
		])
		_fill(ctx, drop, sc)
		_stroke(ctx, drop, so, 0.75, true)
		_disc(ctx, c + Vector2(-0.45 * kw, 0.4 * kw), 0.55 * kw, Color("#eef9ff"))
	elif style == "anger":
		var ac := Color("#d04c3e")
		var c2 := Vector2(hs + (0.62 if side_view else 0.60) * R, float(f["y_top"]) - 0.18 * H)
		for i in range(2):
			var off := Vector2((float(i) * 2.0 - 1.0) * 1.9 * kw, 0.0)
			_stroke(ctx, PackedVector2Array([c2 + off + Vector2(-1.7 * kw, 1.4 * kw), c2 + off + Vector2(0.0, 0.0), c2 + off + Vector2(-1.7 * kw, -1.4 * kw)]), ac, 1.0, false, true)
			_stroke(ctx, PackedVector2Array([c2 + off + Vector2(1.7 * kw, 1.4 * kw), c2 + off + Vector2(0.0, 0.0), c2 + off + Vector2(1.7 * kw, -1.4 * kw)]), ac, 1.0, false, true)


static func _eye_lens_points(center: Vector2, w: float, h: float, tilt: float, style: String, outer_drop: float) -> Dictionary:
	## R2 眼型轮廓：round 更圆、almond 杏仁、narrow 细长、droopy 外眼角下垂；返回 {poly, top, bottom}
	var n := 10
	var top_pts := PackedVector2Array()
	var bot_pts := PackedVector2Array()
	var poly := PackedVector2Array()
	var top_p := 0.56 if style == "round" else (0.82 if style == "almond" else (1.12 if style == "narrow" else 0.90))
	var bot_p := 0.52 if style == "round" else (0.86 if style == "almond" else (1.10 if style == "narrow" else 0.84))
	for i in range(n + 1):
		var t := -1.0 + 2.0 * float(i) / float(n)
		var bulge: float = sqrt(maxf(0.0, 1.0 - t * t))
		var x := t * w * 0.5
		var yt: float = h * 0.5 * pow(bulge, top_p)
		var yb: float = -h * 0.5 * pow(bulge, bot_p)
		if style == "droopy":
			# 外眼角（t>0 一侧）整体向下坠，上眼睑外端压低
			var d: float = maxf(0.0, t)
			yt -= h * (0.16 + 0.26 * outer_drop) * d * d
			yb -= h * (0.24 + 0.30 * outer_drop) * d * d
		elif style == "narrow":
			# 细长眼：外眼角更尖更平
			yt *= 0.92
		var tp := center + Vector2(x, yt).rotated(tilt)
		var bp := center + Vector2(x, yb).rotated(tilt)
		top_pts.append(tp)
		bot_pts.append(bp)
	for i in range(n + 1):
		poly.append(top_pts[i])
	for i2 in range(n - 1, 0, -1):
		poly.append(bot_pts[i2])
	return {"poly": poly, "top": top_pts, "bottom": bot_pts}


static func _draw_eye(ctx: Dictionary, eye: Dictionary, center_override: Variant = null, w_scale: float = 1.0, h_scale: float = 1.0, tilt_override: Variant = null) -> void:
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var kw: float = float(ctx["p"]["kw"])
	var center: Vector2 = eye["center"]
	if center_override != null:
		center = center_override
	var w: float = float(eye["w"]) * w_scale
	var h: float = float(eye["h"]) * h_scale
	var tilt: float = float(eye["tilt_rad"]) if tilt_override == null else float(tilt_override)
	var open_v: float = float(eye["open"])
	var eye_style := String(eye.get("style", "almond"))
	# 闭眼/眯成线
	if open_v < 0.25:
		var closed_pts := _quad_pts(center + Vector2(-w * 0.5, 0.1 * kw), center + Vector2(0.0, -h * 0.45), center + Vector2(w * 0.5, 0.15 * kw), 6)
		_stroke(ctx, closed_pts, outline, 1.35, false, true)
		_line(ctx, center + Vector2(w * 0.48, 0.15 * kw), center + Vector2(w * 0.58, 0.15 * kw - 0.9 * kw), outline, 1.0, true)
		return
	var white_col: Color = ctx["eye_white"]
	var lens := _eye_lens_points(center, w, h, tilt, eye_style, float(eye.get("outer_drop", 0.0)))
	var white_poly: PackedVector2Array = lens["poly"]
	_fill(ctx, white_poly, white_col)
	_stroke(ctx, white_poly, _shade(ctx, col["skin_shadow"], 0.18), 0.9, true)
	# 虹膜/瞳孔/高光
	var ic: Vector2 = center
	if center_override == null:
		ic = eye["iris_center"]
	else:
		ic = center + Vector2(w * 0.10, -h * 0.05).rotated(tilt)
	var iris_r: float = minf(h * 0.46, w * 0.42)
	var iris_rx: float = iris_r * (1.04 if eye_style != "narrow" else 1.10)
	var iris_ry: float = iris_r * (1.04 if eye_style != "narrow" else 0.92)
	var iris_poly := _ellipse_pts(ic, iris_rx, iris_ry, 0.0, 14)
	_fill(ctx, iris_poly, _shade(ctx, col["hair_shadow"], 0.05))
	_stroke(ctx, iris_poly, outline, 0.8, true)
	_disc(ctx, ic + Vector2(0.0, -iris_ry * 0.12), minf(iris_rx, iris_ry) * 0.52, _shade(ctx, outline, 0.0))
	_disc(ctx, ic + Vector2(-iris_r * 0.32, iris_r * 0.34), maxf(0.55, iris_r * 0.26), col["inner"])
	# 上眼睑：贴着眼型上缘（圆眼/细长/垂眼各不相同）
	_stroke(ctx, lens["top"], outline, 1.42, false, true)
	# 外眼角小睫毛
	var outer_sign := 1.0
	if center_override == null:
		var ec: Vector2 = eye["center"]
		outer_sign = 1.0 if ec.x >= 0.0 else -1.0
		var od: Vector2 = Vector2(outer_sign * cos(tilt), sin(tilt))
		var drop_extra := Vector2(0.0, -0.8 * kw) if eye_style == "droopy" else Vector2.ZERO
		_stroke(ctx, PackedVector2Array([center + Vector2(outer_sign * w * 0.47, 0.0).rotated(tilt), center + Vector2(outer_sign * w * 0.48, 0.0).rotated(tilt) + od * 1.55 * kw + Vector2(0.0, 0.4 * kw) + drop_extra]), outline, 1.05, false, true)
		if eye_style == "round":
			# 圆眼：下眼睑加一点弧度阴影
			_stroke(ctx, lens["bottom"], _shade(ctx, col["skin_shadow"], 0.30), 0.8, false, true)
	# 下眼睑淡淡一条
	_stroke(ctx, lens["bottom"], _shade(ctx, col["skin_shadow"], 0.25), 0.85, false, true)


static func _draw_nose_down(ctx: Dictionary) -> void:
	var f: Dictionary = ctx["f"]
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var n: Dictionary = f["nose"]
	var tip: Vector2 = n["tip"]
	var style := String(n["style"])
	var kw: float = float(ctx["p"]["kw"])
	var w: float = float(n["width"])
	if style == "dot":
		_disc_r(ctx, tip + Vector2(0.0, 0.4 * kw), w * 0.34, w * 0.24, _shade(ctx, col["skin_shadow"], 0.14))
	else:
		var top: Vector2 = n["bridge"]
		var pts := _quad_pts(top + Vector2(0.0, -0.5 * kw), Vector2(0.6 * kw, tip.y + 0.35 * w), tip + Vector2(0.0, 0.5 * kw), 5)
		_stroke(ctx, pts, _shade(ctx, outline, 0.0), 1.05, false, true)
		_stroke(ctx, PackedVector2Array([tip + Vector2(-w * 0.35, 0.0), tip + Vector2(-w * 0.05, -0.7 * kw), tip + Vector2(w * 0.32, -0.15 * kw)]), _shade(ctx, outline, 0.0), 0.95, false, true)
		_disc_r(ctx, tip + Vector2(w * 0.08, -0.35 * kw), w * 0.30, w * 0.17, _shade(ctx, col["skin_shadow"], 0.18))


static func _match_mouth_pts(ctx: Dictionary) -> Dictionary:
	var f: Dictionary = ctx["f"]
	var m: Dictionary = f["mouth"]
	var c: Vector2 = m["center"]
	var w: float = float(m["width"])
	var lift: float = float(m["corner_lift"])
	var kw: float = float(ctx["p"]["kw"])
	var l := Vector2(-w * 0.5, c.y + lift)
	var r := Vector2(w * 0.5, c.y + lift)
	var ctrl := Vector2(0.0, c.y - lift * 0.80 - 0.15 * kw)
	return {"c": c, "w": w, "lift": lift, "l": l, "r": r, "ctrl": ctrl}


static func _draw_mouth_down(ctx: Dictionary) -> void:
	var f: Dictionary = ctx["f"]
	var m: Dictionary = f["mouth"]
	var data := _match_mouth_pts(ctx)
	var lip: Color = ctx["lip"]
	var outline: Color = ctx["outline"]
	var kw: float = float(ctx["p"]["kw"])
	var open_h: float = float(m["open_h"])
	if open_h > 0.65:
		var c: Vector2 = data["c"]
		var w: float = data["w"]
		var inner := _ellipse_pts(Vector2(0.0, c.y + 0.2 * kw), w * 0.34, open_h * 0.55, 0.0, 14)
		_fill(ctx, inner, _shade(ctx, outline, 0.12))
		_stroke(ctx, inner, outline, 1.1, true)
		var up_pts := _quad_pts(data["l"], data["ctrl"], data["r"], 8)
		_stroke(ctx, up_pts, lip, float(m["lip_w"]), false, true)
		# 下嘴唇
		if float(m["lip_w"]) > 1.2:
			_line(ctx, c + Vector2(-w * 0.16, -open_h * 0.38), c + Vector2(w * 0.16, -open_h * 0.38), _shade(ctx, ctx["col"]["skin_shadow"], 0.2), 0.85)
	else:
		var pts := _quad_pts(data["l"], data["ctrl"], data["r"], 8)
		_stroke(ctx, pts, lip, float(m["lip_w"]), false, true)
		# 下唇小影（厚唇/微笑时加一点）
		if float(m["lip_w"]) > 1.25 or String(m["style"]) == "smile":
			var c2: Vector2 = data["c"]
			var w2: float = data["w"]
			var l2: float = float(data["lift"])
			_line(ctx, Vector2(-w2 * 0.20, c2.y - 1.05 * kw + l2 * 0.25), Vector2(w2 * 0.20, c2.y - 1.05 * kw + l2 * 0.25), _shade(ctx, ctx["col"]["skin_shadow"], 0.28), 0.85, true)


static func _draw_face_side(ctx: Dictionary) -> void:
	var f: Dictionary = ctx["f"]
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var p: Dictionary = ctx["p"]
	var kw: float = float(p["kw"])
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var hs: float = float(ctx["head_shift"])
	var y_eye: float = float(f["y_eye"])
	# 腮红/雀斑
	if _slot_style(ctx, "expression_fx") == "blush":
		var blush_col: Color = (col["accent"] as Color).lerp(col["skin"], 0.45)
		blush_col.a = 0.40
		_disc_r(ctx, Vector2(hs + 0.46 * R, y_eye - 0.11 * H), R * 0.22, R * 0.13, blush_col)
	if _slot_style(ctx, "face_decal") == "freckles":
		var freck_col: Color = _shade(ctx, col["skin_shadow"], 0.22)
		for i in range(3):
			_disc(ctx, Vector2(hs + R * (0.42 + 0.09 * float(i)), y_eye - 0.09 * H), 0.5 * kw, freck_col)
	# 胡须底层
	var beard_style := _slot_style(ctx, "beard", "none")
	_draw_beard_side(ctx, beard_style, true)
	# 侧脸单眼
	var eye_src: Dictionary = f["eyes"]["R"]
	var eye_center := Vector2(hs + 0.315 * R, y_eye + 0.004 * H)
	var w_eye: float = float(eye_src["w"]) * 0.68
	var h_eye: float = float(eye_src["h"]) * 0.96
	var tilt_s: float = float(eye_src["tilt_rad"]) * 0.3
	# 用正面眼睛的绘制函数，但换中心、宽度、高光
	_draw_eye(ctx, eye_src, eye_center, 0.68, 0.96, tilt_s)
	# 侧眉
	var bpts: PackedVector2Array = f["brows"]["R"]["points"]
	var bc: Vector2 = f["brows"]["R"]["center"]
	var c_side := Vector2(hs + 0.30 * R, bc.y)
	var bp := PackedVector2Array()
	for bpv in bpts:
		var v: Vector2 = bpv
		bp.append(c_side + Vector2((v.x - bc.x) * 0.72, (v.y - bc.y) * 0.92))
	_stroke(ctx, bp, _shade(ctx, col["hair_shadow"], 0.02), float(f["brows"]["R"]["thickness"]), false, true)
	# 鼻翼投影
	var nose: Dictionary = f["nose"]
	var st: Vector2 = nose["side_tip"]
	var nostril_c := Vector2(hs + st.x - 0.28 * R, st.y + 0.35 * kw)
	_stroke(ctx, PackedVector2Array([nostril_c + Vector2(0.7 * kw, 0.3 * kw), nostril_c + Vector2(-0.45 * kw, 0.05 * kw)]), _shade(ctx, outline, 0.0), 1.05, false, true)
	# 侧嘴
	var m: Dictionary = f["mouth"]
	var mw: float = float(m["width"]) * 0.42
	var mc := Vector2(hs + 0.60 * R, float(m["center"].y))
	var lift: float = float(m["corner_lift"])
	var l := Vector2(mc.x - mw * 0.5, mc.y + lift * 0.6)
	var r := Vector2(mc.x + mw * 0.52, mc.y - lift * 0.2)
	var ctrl := Vector2(mc.x, mc.y - lift * 0.8 - 0.12 * kw)
	if float(m["open_h"]) > 0.65:
		var inner := _ellipse_pts(mc + Vector2(-0.3 * kw, 0.1 * kw), mw * 0.38, float(m["open_h"]) * 0.48, 0.0, 12)
		_fill(ctx, inner, _shade(ctx, outline, 0.12))
		_stroke(ctx, inner, outline, 1.0, true)
	_stroke(ctx, _quad_pts(l, ctrl, r, 6), ctx["lip"], float(m["lip_w"]), false, true)
	# 胡须上层
	_draw_beard_side(ctx, beard_style, false)
	_draw_expression_marks(ctx, true)


static func _draw_beard_down(ctx: Dictionary, style: String, base_stage: bool) -> void:
	if style == "none":
		return
	var col: Dictionary = ctx["col"]
	var f: Dictionary = ctx["f"]
	var p: Dictionary = ctx["p"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var kw: float = float(p["kw"])
	var H: float = float(f["H"])
	var R: float = float(f["R"])
	var y_chin: float = float(f["y_top"]) - H
	var hair_col: Color = col["hair"]
	if style == "stubble" and base_stage:
		# 胡茬：比 R1 的亚像素小点略大略实，全身体型下也能看出“青色胡茬”而不是像没长胡子
		# 注意：软件光栅器对不透明底上的半透明填充会直接跳过，所以胡茬用调淡后的实色点
		var sc: Color = (col["skin_shadow"] as Color).lerp(col["hair_shadow"] as Color, 0.62)
		sc.a = 1.0
		var mc_d: Vector2 = f["mouth"]["center"]
		for side in [-1, 1]:
			for i in range(5):
				var px: float = float(side) * R * (0.28 + 0.12 * float(i))
				var py: float = mc_d.y - (1.8 + 1.7 * float(i)) * kw + 0.7 * kw * float(i % 2)
				_disc(ctx, Vector2(px, py), 0.80 * kw, sc)
		for i2 in range(3):
			_disc(ctx, Vector2((float(i2) - 1.0) * R * 0.24, mc_d.y - (3.0 + 0.7 * float(i2 % 2)) * kw), 0.78 * kw, sc)
		return
	if style == "full" and base_stage:
		var mw: float = float(f["mouth"]["width"])
		var poly := PackedVector2Array([
			Vector2(-R * 0.86, float(f["y_eye"]) - 0.22 * H),
			Vector2(-R * 0.66, y_chin + 0.09 * H),
			Vector2(-R * 0.28, y_chin - 5.2 * kw),
			Vector2(0.0, y_chin - 7.2 * kw),
			Vector2(R * 0.28, y_chin - 5.2 * kw),
			Vector2(R * 0.66, y_chin + 0.09 * H),
			Vector2(R * 0.86, float(f["y_eye"]) - 0.22 * H),
			Vector2(R * 0.52, float(f["mouth"]["center"].y) - 0.6 * kw),
			Vector2(mw * 0.48, float(f["mouth"]["center"].y) - 1.7 * kw),
			Vector2(0.0, float(f["mouth"]["center"].y) - 2.3 * kw),
			Vector2(-mw * 0.48, float(f["mouth"]["center"].y) - 1.7 * kw),
			Vector2(-R * 0.52, float(f["mouth"]["center"].y) - 0.6 * kw),
		])
		_fill(ctx, poly, hair_col)
		_stroke(ctx, poly, outline, edge, true)
		return
	if base_stage:
		return
	if style == "goatee":
		var c: Vector2 = f["mouth"]["center"]
		var half := 2.7 * kw
		var poly2 := PackedVector2Array([
			Vector2(-half, y_chin + 5.2 * kw), Vector2(half, y_chin + 5.2 * kw),
			Vector2(half * 0.72, y_chin - 1.4 * kw), Vector2(0.0, y_chin - 6.4 * kw),
			Vector2(-half * 0.72, y_chin - 1.4 * kw),
		])
		_fill(ctx, poly2, hair_col)
		_stroke(ctx, poly2, outline, edge, true)
		_line(ctx, Vector2(0.0, y_chin + 3.0 * kw), Vector2(0.0, y_chin - 3.8 * kw), _shade(ctx, col["hair_shadow"], 0.1), 0.9, false)
	elif style == "mustache":
		var mc: Vector2 = f["mouth"]["center"]
		var mw2: float = float(f["mouth"]["width"])
		for side in [-1, 1]:
			var s: float = float(side)
			var pts := _quad_pts(mc + Vector2(s * 0.3 * kw, 3.5 * kw), mc + Vector2(s * mw2 * 0.25, 4.4 * kw), mc + Vector2(s * mw2 * 0.42, 2.4 * kw), 6)
			_stroke(ctx, pts, _shade(ctx, hair_col, 0.05), 2.3 * kw, false, true)
	elif style == "full":
		# 在络腮胡上补一点胡须纹理
		_line(ctx, Vector2(-R * 0.36, y_chin + 7.0 * kw), Vector2(-R * 0.24, y_chin + 2.0 * kw), _shade(ctx, col["hair_shadow"], 0.15), 0.9, false)
		_line(ctx, Vector2(R * 0.36, y_chin + 7.0 * kw), Vector2(R * 0.24, y_chin + 2.0 * kw), _shade(ctx, col["hair_shadow"], 0.15), 0.9, false)


static func _draw_beard_side(ctx: Dictionary, style: String, base_stage: bool) -> void:
	if style == "none":
		return
	var col: Dictionary = ctx["col"]
	var f: Dictionary = ctx["f"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var kw: float = float(ctx["p"]["kw"])
	var H: float = float(f["H"])
	var R: float = float(f["R"])
	var hs: float = float(ctx["head_shift"])
	var y_chin: float = float(f["y_top"]) - H
	var hair_col: Color = col["hair"]
	if style == "stubble" and base_stage:
		# 侧脸胡茬：沿下颌线与嘴角下方点出可见胡茬（实色点，原因同正面）
		var sc: Color = (col["skin_shadow"] as Color).lerp(col["hair_shadow"] as Color, 0.62)
		sc.a = 1.0
		var mc_s: Vector2 = f["mouth"]["center"]
		for i in range(5):
			var px: float = hs + R * (0.12 + 0.12 * float(i))
			var py: float = y_chin + (0.09 + 0.035 * float(i)) * H + 0.3 * kw * float(i % 2)
			_disc(ctx, Vector2(px, py), 0.80 * kw, sc)
		for i2 in range(3):
			var px2: float = hs + R * (0.46 + 0.10 * float(i2))
			var py2: float = mc_s.y - (1.6 + 0.6 * float(i2 % 2)) * kw
			_disc(ctx, Vector2(px2, py2), 0.78 * kw, sc)
		return
	if style == "full" and base_stage:
		var poly := PackedVector2Array([
			Vector2(hs - 0.30 * R, y_chin + 0.30 * H),
			Vector2(hs - 0.34 * R, y_chin + 0.12 * H),
			Vector2(hs + 0.04 * R, y_chin - 4.8 * kw),
			Vector2(hs + 0.44 * R, y_chin - 5.0 * kw),
			Vector2(hs + 0.72 * R, y_chin + 0.10 * H),
			Vector2(hs + 0.76 * R, float(f["mouth"]["center"].y) - 0.8 * kw),
			Vector2(hs + 0.48 * R, float(f["mouth"]["center"].y) - 1.6 * kw),
			Vector2(hs + 0.14 * R, y_chin + 0.23 * H),
		])
		_fill(ctx, poly, hair_col)
		_stroke(ctx, poly, outline, edge, true)
		return
	if base_stage:
		return
	if style == "goatee":
		var c0 := Vector2(hs + 0.48 * R, y_chin)
		var poly2 := PackedVector2Array([
			c0 + Vector2(-2.4 * kw, 5.2 * kw), c0 + Vector2(2.0 * kw, 4.8 * kw),
			c0 + Vector2(1.4 * kw, -1.2 * kw), c0 + Vector2(-0.4 * kw, -6.0 * kw),
			c0 + Vector2(-1.8 * kw, -1.0 * kw),
		])
		_fill(ctx, poly2, hair_col)
		_stroke(ctx, poly2, outline, edge, true)
	elif style == "mustache":
		var mc := Vector2(hs + 0.62 * R, float(f["mouth"]["center"].y))
		var pts := _quad_pts(mc + Vector2(-0.6 * kw, 3.4 * kw), mc + Vector2(2.6 * kw, 4.4 * kw), mc + Vector2(5.0 * kw, 2.6 * kw), 6)
		_stroke(ctx, pts, _shade(ctx, hair_col, 0.05), 2.2 * kw, false, true)
	elif style == "full":
		_line(ctx, Vector2(hs + 0.28 * R, y_chin + 8.0 * kw), Vector2(hs + 0.42 * R, y_chin + 2.0 * kw), _shade(ctx, col["hair_shadow"], 0.15), 0.9, false)


# ---------------- 头发 ----------------

static func _hairline_cap_points(ctx: Dictionary, hairline_v: float, extra_lift: float = 0.0) -> PackedVector2Array:
	var p: Dictionary = ctx["p"]
	var f: Dictionary = ctx["f"]
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var y_top: float = float(f["y_top"])
	var kw: float = float(p["kw"])
	var cap: float = float(f["hair"]["cap_h"]) + extra_lift
	# R2：发际线改为一条平顺的拱形弧线（去掉 R1 在 ±0.5R 处两处向下垂的“双峰”刘海边缘——深色头发时
# 正面看很像多出两条粗眉毛，也容易被误认为衣服/头饰穿到额头）。发际线整体高于眉位，留出干净额头。
	var hairline_y: float = y_top - hairline_v * H
	var pts := PackedVector2Array([
		Vector2(-R * 1.05, y_top - 0.56 * H),
		Vector2(-R * 1.055 - 0.3 * kw, y_top - 0.35 * H),
		Vector2(-R * 1.025, y_top - 0.12 * H),
		Vector2(-R * 0.93, y_top + cap * 0.40),
		Vector2(-R * 0.74, y_top + cap * 0.80),
		Vector2(-R * 0.44, y_top + cap * 0.98),
		Vector2(0.0, y_top + cap * 1.04),
		Vector2(R * 0.44, y_top + cap * 0.98),
		Vector2(R * 0.74, y_top + cap * 0.80),
		Vector2(R * 0.93, y_top + cap * 0.40),
		Vector2(R * 1.025, y_top - 0.12 * H),
		Vector2(R * 1.055 + 0.3 * kw, y_top - 0.35 * H),
		Vector2(R * 1.05, y_top - 0.56 * H),
		Vector2(R * 0.90, hairline_y - 0.018 * H),
		Vector2(R * 0.62, hairline_y + 0.010 * H),
		Vector2(R * 0.30, hairline_y + 0.030 * H),
		Vector2(0.0, hairline_y + 0.040 * H),
		Vector2(-R * 0.30, hairline_y + 0.030 * H),
		Vector2(-R * 0.62, hairline_y + 0.010 * H),
		Vector2(-R * 0.90, hairline_y - 0.018 * H),
	])
	return pts


static func _draw_hair_cap_with_outline(ctx: Dictionary, hairline_v: float, extra_lift: float = 0.0, fill_col: Variant = null, add_strands: bool = true) -> void:
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var pts := _hairline_cap_points(ctx, hairline_v, extra_lift)
	var dc: Color = col["hair"] if fill_col == null else fill_col
	_fill(ctx, pts, dc)
	_stroke(ctx, pts, outline, edge * 1.1, true)
	if add_strands:
		var p: Dictionary = ctx["p"]
		var f: Dictionary = ctx["f"]
		var R: float = float(f["R"])
		var H: float = float(f["H"])
		var y_top: float = float(f["y_top"])
		var hc: Color = _shade(ctx, col["hair"], 0.22) if fill_col == null else _shade(ctx, dc, 0.24)
		# 发丝走向线（少量）
		_line(ctx, Vector2(-R * 0.22, y_top + float(f["hair"]["cap_h"]) * 0.72), Vector2(-R * 0.42, y_top - 0.10 * H), hc, 0.95, false)
		_line(ctx, Vector2(R * 0.22, y_top + float(f["hair"]["cap_h"]) * 0.72), Vector2(R * 0.42, y_top - 0.10 * H), hc, 0.95, false)
		_line(ctx, Vector2(0.0, y_top + float(f["hair"]["cap_h"]) * 0.95), Vector2(0.0, y_top + 0.01 * H), hc, 0.85, false)


static func _draw_side_lock_down(ctx: Dictionary, side: int, length_px: float, width_px: float) -> void:
	var col: Dictionary = ctx["col"]
	var f: Dictionary = ctx["f"]
	var p: Dictionary = ctx["p"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var y_top: float = float(f["y_top"])
	var s: float = float(side)
	# R2：鬓发贴着脸外缘往下（起点挪到太阳穴外侧 R*1.04，中段外鼓），不再从额角斜穿脸颊/眼睛
	var lock_len: float = minf(length_px, 0.30 * H)
	var top := Vector2(s * R * 1.035, y_top - 0.25 * H)
	var pts := PackedVector2Array([
		top + Vector2(-s * width_px * 0.42, 2.0),
		top + Vector2(s * width_px * 0.34, 2.4),
		top + Vector2(s * (width_px * 0.62), -lock_len * 0.52),
		top + Vector2(s * (width_px * 0.22), -lock_len),
		top + Vector2(-s * (width_px * 0.30), -lock_len * 0.46),
	])
	_fill(ctx, pts, col["hair"])
	_stroke(ctx, pts, outline, edge * 0.95, true)


static func _draw_bun_circle(ctx: Dictionary, center: Vector2, r: float, tie_col: Variant = null) -> void:
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var poly := _ellipse_pts(center, r, r * 0.98, 0.0, 18)
	_fill(ctx, poly, col["hair"])
	_stroke(ctx, poly, outline, edge * 1.05, true)
	# 发髻纹路
	_stroke(ctx, _ellipse_pts(center + Vector2(-r * 0.12, r * 0.08), r * 0.56, r * 0.52, 0.4, 10), _shade(ctx, col["hair"], 0.24), 0.95, true)
	var tc: Color = (col["accent"] if tie_col == null else tie_col) as Color
	# 发带：下半小弧带
	var band := PackedVector2Array([
		center + Vector2(-r * 0.92, -r * 0.34), center + Vector2(-r * 0.58, -r * 0.82),
		center + Vector2(r * 0.58, -r * 0.82), center + Vector2(r * 0.92, -r * 0.34),
		center + Vector2(r * 0.72, -r * 0.66), center + Vector2(r * 0.42, -r * 0.96),
		center + Vector2(-r * 0.42, -r * 0.96), center + Vector2(-r * 0.72, -r * 0.66),
	])
	_fill(ctx, band, tc)
	_stroke(ctx, band, outline, edge * 0.75, true)


static func _draw_hair_back_down(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "hair", "low_bun")
	var f: Dictionary = ctx["f"]
	var p: Dictionary = ctx["p"]
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var y_top: float = float(f["y_top"])
	var kw: float = float(p["kw"])
	var hv: float = float(f["hair"]["volume"])
	if style == "long":
		var col: Dictionary = ctx["col"]
		var outline: Color = ctx["outline"]
		var edge := float(ctx["edge"])
		var bottom_y: float = float(f["hair"]["long_bottom_y"])
		var pts := PackedVector2Array([
			Vector2(-R * 0.96, y_top - 0.18 * H),
			Vector2(-R * 1.04 - 1.0, y_top - 0.62 * H),
			Vector2(-R * 1.18 - 2.0 * kw, bottom_y + 0.18 * (y_top - H - bottom_y)),
			Vector2(-R * 0.92, bottom_y - 2.0 * kw),
			Vector2(-R * 0.45, bottom_y + 1.5 * kw),
			Vector2(0.0, bottom_y - 1.2 * kw),
			Vector2(R * 0.45, bottom_y + 1.5 * kw),
			Vector2(R * 0.92, bottom_y - 2.0 * kw),
			Vector2(R * 1.18 + 2.0 * kw, bottom_y + 0.18 * (y_top - H - bottom_y)),
			Vector2(R * 1.04 + 1.0, y_top - 0.62 * H),
			Vector2(R * 0.96, y_top - 0.18 * H),
		])
		_fill(ctx, pts, col["hair"])
		_stroke(ctx, pts, outline, edge * 1.1, true)
		var hc: Color = _shade(ctx, col["hair"], 0.22)
		_line(ctx, Vector2(-R * 0.62, y_top - 0.52 * H), Vector2(-R * 0.72, bottom_y + 6.0 * kw), hc, 1.0, false)
		_line(ctx, Vector2(R * 0.62, y_top - 0.52 * H), Vector2(R * 0.72, bottom_y + 6.0 * kw), hc, 1.0, false)
	elif style == "low_bun":
		# 正面偏左后方露出低发髻的圆润外沿
		_draw_bun_circle(ctx, Vector2(-R * 1.0, y_top - 0.29 * H), 5.4 * kw * hv)
	else:
		pass


static func _draw_hair_front_down(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "hair", "low_bun")
	var f: Dictionary = ctx["f"]
	var p: Dictionary = ctx["p"]
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var y_top: float = float(f["y_top"])
	var kw: float = float(p["kw"])
	var hv: float = float(f["hair"]["volume"])
	var arch := String(ctx["arch"])
	if style == "bald":
		# 稀疏/光头：只在两侧耳朵上方保留一点头发，画头顶淡高光
		var col: Dictionary = ctx["col"]
		var outline: Color = ctx["outline"]
		var edge := float(ctx["edge"])
		for side in [-1, 1]:
			var s: float = float(side)
			var pts := PackedVector2Array([
				Vector2(s * R * 0.98, y_top - 0.34 * H), Vector2(s * R * 1.05, y_top - 0.45 * H),
				Vector2(s * R * 0.98, y_top - 0.62 * H), Vector2(s * R * 0.88, y_top - 0.54 * H),
				Vector2(s * R * 0.91, y_top - 0.40 * H),
			])
			_fill(ctx, pts, col["hair_shadow"])
			_stroke(ctx, pts, outline, edge * 0.9, true)
		_stroke(ctx, _quad_pts(Vector2(-R * 0.35, y_top - 0.08 * H), Vector2(0.0, y_top + 0.02 * H), Vector2(R * 0.35, y_top - 0.08 * H), 6), _shade(ctx, col["skin_shadow"], 0.18), 1.0, false, true)
		return
	var hairline_v := 0.205
	if style == "high_bun" or style == "scholar_bun":
		hairline_v = 0.175
	elif style == "long":
		hairline_v = 0.185
	elif style == "short_tied":
		hairline_v = 0.198
	_draw_hair_cap_with_outline(ctx, hairline_v)
	# 鬓角/侧发
	var lock_len := 10.0 * kw
	if style == "long":
		# 披发的长发主体已在身体后方（_draw_hair_back_down），正面鬓发只留太阳穴到下颌的短框，避免长发条横穿脸
		lock_len = minf(16.0 * kw, 0.28 * H)
	elif style == "short_tied":
		lock_len = 9.5 * kw if arch != "child" else 6.5 * kw
	elif style == "scholar_bun":
		lock_len = 10.0 * kw
	for side in [-1, 1]:
		_draw_side_lock_down(ctx, side, lock_len, 3.8 * kw)
	# 顶部发髻/发束
	var top_cap: float = float(f["hair"]["cap_h"])
	if style == "high_bun":
		var r: float = 5.2 * kw * hv
		var c := Vector2(0.0, y_top + top_cap + r * 0.52)
		if c.y + r > 254.5:
			c.y = 254.5 - r
		_draw_bun_circle(ctx, c, r)
	elif style == "scholar_bun":
		var r2: float = 4.5 * kw * hv
		var c2 := Vector2(0.0, y_top + top_cap + r2 * 0.48)
		if c2.y + r2 > 254.5:
			c2.y = 254.5 - r2
		_draw_bun_circle(ctx, c2, r2)
		# 发簪横插
		var col2: Dictionary = ctx["col"]
		_line(ctx, c2 + Vector2(-r2 * 1.5, 0.5 * kw), c2 + Vector2(r2 * 1.45, 1.6 * kw), _shade(ctx, col2["accent"], 0.05), 1.55, true)
		_disc(ctx, c2 + Vector2(r2 * 1.42, 1.58 * kw), 1.15 * kw, _shade(ctx, col2["accent"], 0.05))
	elif style == "short_tied":
		if arch == "child":
			for side in [-1, 1]:
				var s2: float = float(side)
				var c3 := Vector2(s2 * R * 0.58, y_top + top_cap * 0.95 + 2.5 * kw)
				_draw_bun_circle(ctx, c3, 4.0 * kw * hv)
		else:
			var r3: float = 3.8 * kw * hv
			var c4 := Vector2(0.0, y_top + top_cap + r3 * 0.28)
			if c4.y + r3 > 254.5:
				c4.y = 254.5 - r3
			_draw_bun_circle(ctx, c4, r3)
	# 刘海小细节（短束发/书生：额前碎发）
	if style == "short_tied" or style == "low_bun":
		var col3: Dictionary = ctx["col"]
		var strand_c: Color = _shade(ctx, col3["hair"], 0.22)
		_line(ctx, Vector2(-R * 0.52, y_top - 0.17 * H), Vector2(-R * 0.34, y_top - 0.25 * H), strand_c, 0.95, false)
		_line(ctx, Vector2(R * 0.48, y_top - 0.17 * H), Vector2(R * 0.30, y_top - 0.245 * H), strand_c, 0.95, false)
	elif style == "long":
		# 中分线
		var col4: Dictionary = ctx["col"]
		_line(ctx, Vector2(0.0, y_top + top_cap * 0.95), Vector2(0.0, y_top - 0.19 * float(f["H"])), _shade(ctx, col4["hair"], 0.26), 1.0, false)


static func _draw_hair_back_up(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "hair", "long")
	var f: Dictionary = ctx["f"]
	var p: Dictionary = ctx["p"]
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var y_top: float = float(f["y_top"])
	var kw: float = float(p["kw"])
	if style == "long":
		var col: Dictionary = ctx["col"]
		var outline: Color = ctx["outline"]
		var edge := float(ctx["edge"])
		var bottom_y: float = float(f["hair"]["long_bottom_y"])
		var top_y: float = y_top + float(f["hair"]["cap_h"]) * 0.6
		var pts := PackedVector2Array([
			Vector2(-R * 1.02, y_top - 0.18 * H), Vector2(-R * 1.12 - 1.5 * kw, y_top - 0.66 * H),
			Vector2(-R * 1.24 - 2.5 * kw, bottom_y + 0.12 * (y_top - H - bottom_y)),
			Vector2(-R * 0.92, bottom_y - 2.0 * kw), Vector2(-R * 0.42, bottom_y + 1.2 * kw),
			Vector2(0.0, bottom_y - 1.2 * kw), Vector2(R * 0.42, bottom_y + 1.2 * kw),
			Vector2(R * 0.92, bottom_y - 2.0 * kw), Vector2(R * 1.24 + 2.5 * kw, bottom_y + 0.12 * (y_top - H - bottom_y)),
			Vector2(R * 1.12 + 1.5 * kw, y_top - 0.66 * H), Vector2(R * 1.02, y_top - 0.18 * H),
			Vector2(0.0, top_y + 1.0 * kw),
		])
		_fill(ctx, pts, col["hair"])
		_stroke(ctx, pts, outline, edge * 1.1, true)
		var hc: Color = _shade(ctx, col["hair"], 0.22)
		_line(ctx, Vector2(-R * 0.55, y_top - 0.5 * H), Vector2(-R * 0.74, bottom_y + 7.0 * kw), hc, 1.0, false)
		_line(ctx, Vector2(R * 0.55, y_top - 0.5 * H), Vector2(R * 0.74, bottom_y + 7.0 * kw), hc, 1.0, false)
		_line(ctx, Vector2(0.0, y_top - 0.45 * H), Vector2(0.0, bottom_y + 5.0 * kw), hc, 0.9, false)


static func _draw_up_hair(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "hair", "low_bun")
	var f: Dictionary = ctx["f"]
	var p: Dictionary = ctx["p"]
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var y_top: float = float(f["y_top"])
	var kw: float = float(p["kw"])
	var hv: float = float(f["hair"]["volume"])
	var cap: float = float(f["hair"]["cap_h"])
	if style == "bald":
		# 背面只留后脑勺下缘一圈头发
		var pts_b := PackedVector2Array([
			Vector2(-R * 0.98, y_top - 0.44 * H), Vector2(-R * 0.82, y_top - 0.78 * H),
			Vector2(0.0, y_top - 0.86 * H), Vector2(R * 0.82, y_top - 0.78 * H),
			Vector2(R * 0.98, y_top - 0.44 * H), Vector2(R * 0.82, y_top - 0.62 * H),
			Vector2(0.0, y_top - 0.72 * H), Vector2(-R * 0.82, y_top - 0.62 * H),
		])
		_fill(ctx, pts_b, col["hair_shadow"])
		_stroke(ctx, pts_b, outline, edge * 0.95, true)
		return
	# 背面头发主体（圆润后脑勺 + 后颈发际）
	var nape_y: float = y_top - 0.86 * H
	var hair_poly := PackedVector2Array([
		Vector2(0.0, y_top + cap * 1.04),
		Vector2(R * 0.44, y_top + cap * 0.98), Vector2(R * 0.74, y_top + cap * 0.80),
		Vector2(R * 0.93, y_top + cap * 0.40), Vector2(R * 1.025, y_top - 0.12 * H),
		Vector2(R * 1.055, y_top - 0.35 * H), Vector2(R * 1.03, y_top - 0.58 * H),
		Vector2(R * 0.84, nape_y + 0.06 * H), Vector2(R * 0.46, nape_y - 0.005 * H),
		Vector2(0.0, nape_y - 0.02 * H), Vector2(-R * 0.46, nape_y - 0.005 * H),
		Vector2(-R * 0.84, nape_y + 0.06 * H), Vector2(-R * 1.03, y_top - 0.58 * H),
		Vector2(-R * 1.055, y_top - 0.35 * H), Vector2(-R * 1.025, y_top - 0.12 * H),
		Vector2(-R * 0.93, y_top + cap * 0.40), Vector2(-R * 0.74, y_top + cap * 0.80),
		Vector2(-R * 0.44, y_top + cap * 0.98),
	])
	_fill(ctx, hair_poly, col["hair"])
	_stroke(ctx, hair_poly, outline, edge * 1.1, true)
	# 发丝线
	var hc: Color = _shade(ctx, col["hair"], 0.22)
	_line(ctx, Vector2(-R * 0.55, y_top + cap * 0.35), Vector2(-R * 0.52, nape_y + 0.1 * H), hc, 0.95, false)
	_line(ctx, Vector2(R * 0.55, y_top + cap * 0.35), Vector2(R * 0.52, nape_y + 0.1 * H), hc, 0.95, false)
	# 发髻/发束
	if style == "low_bun":
		_draw_bun_circle(ctx, Vector2(0.0, y_top - 0.36 * H), 5.4 * kw * hv)
	elif style == "high_bun":
		var r: float = 5.2 * kw * hv
		var c := Vector2(0.0, y_top + cap + r * 0.52)
		if c.y + r > 254.5:
			c.y = 254.5 - r
		_draw_bun_circle(ctx, c, r)
		# 后脑勺发流收向发髻
		_stroke(ctx, _quad_pts(Vector2(-R * 0.48, y_top - 0.18 * H), Vector2(0.0, y_top - 0.02 * H), Vector2(R * 0.48, y_top - 0.18 * H), 6), hc, 1.0, false, true)
	elif style == "scholar_bun":
		var r2: float = 4.5 * kw * hv
		var c2 := Vector2(0.0, y_top + cap + r2 * 0.48)
		if c2.y + r2 > 254.5:
			c2.y = 254.5 - r2
		_draw_bun_circle(ctx, c2, r2)
		_line(ctx, c2 + Vector2(-r2 * 1.5, 0.5 * kw), c2 + Vector2(r2 * 1.45, 1.6 * kw), _shade(ctx, col["accent"], 0.05), 1.55, true)
		_disc(ctx, c2 + Vector2(r2 * 1.42, 1.58 * kw), 1.15 * kw, _shade(ctx, col["accent"], 0.05))
	elif style == "short_tied":
		if String(ctx["arch"]) == "child":
			for side in [-1, 1]:
				var s: float = float(side)
				_draw_bun_circle(ctx, Vector2(s * R * 0.58, y_top + cap * 0.95 + 2.5 * kw), 4.0 * kw * hv)
		else:
			var r3: float = 3.8 * kw * hv
			var c3 := Vector2(0.0, y_top + cap + r3 * 0.28)
			if c3.y + r3 > 254.5:
				c3.y = 254.5 - r3
			_draw_bun_circle(ctx, c3, r3)
	# 近后颈的小碎发
	_line(ctx, Vector2(-R * 0.30, nape_y + 2.0 * kw), Vector2(-R * 0.22, nape_y - 1.8 * kw), hc, 0.9, false)


static func _draw_hair_long_side(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "hair", "long")
	if style != "long":
		return
	var f: Dictionary = ctx["f"]
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var y_top: float = float(f["y_top"])
	var hs: float = float(ctx["head_shift"])
	var bottom_y: float = float(f["hair"]["long_bottom_y"])
	var cap: float = float(f["hair"]["cap_h"])
	var pts := PackedVector2Array([
		Vector2(hs - R * 0.30, y_top + cap * 0.4),
		Vector2(hs - R * 0.98, y_top + 0.02 * H),
		Vector2(hs - R * 1.14 - 2.0, y_top - 0.42 * H),
		Vector2(hs - R * 1.22 - 4.0, bottom_y + 0.16 * (y_top - H - bottom_y)),
		Vector2(hs - R * 0.94, bottom_y - 1.5),
		Vector2(hs - R * 0.64, bottom_y + 3.0),
		Vector2(hs - R * 0.42, bottom_y + 12.0),
		Vector2(hs - R * 0.34, y_top - 0.62 * H),
		Vector2(hs - R * 0.52, y_top - 0.20 * H),
	])
	_fill(ctx, pts, col["hair"])
	_stroke(ctx, pts, outline, edge * 1.1, true)
	var hc: Color = _shade(ctx, col["hair"], 0.22)
	_line(ctx, Vector2(hs - R * 0.78, y_top - 0.32 * H), Vector2(hs - R * 0.98, bottom_y + 8.0), hc, 1.0, false)


static func _draw_hair_side_back(ctx: Dictionary) -> void:
	## 侧视短发/盘发的后脑与后颈底层发片：画在头部皮肤之前，避免短发侧视露出后脑勺肤色。
	## 长发走 _draw_hair_long_side，秃顶不画。
	var style := _slot_style(ctx, "hair", "low_bun")
	if style == "long" or style == "bald":
		return
	var f: Dictionary = ctx["f"]
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var y_top: float = float(f["y_top"])
	var hs: float = float(ctx["head_shift"])
	var hv: float = float(f["hair"]["volume"])
	var bw: float = clampf(hv, 0.85, 1.18)
	# 只占后脑/后颈区域（x ≤ -0.62R）：不侵入 ±0.50R 的脸颊/眼周安全带，
	# 否则会复发“侧脸头发横穿脸颊/像黑胡子”的老问题（R2 专项回归会抓）。
	var pts := PackedVector2Array([
		Vector2(hs - R * 0.64 * bw, y_top - 0.10 * H),
		Vector2(hs - R * 0.94 * bw, y_top - 0.08 * H),
		Vector2(hs - R * 1.04 * bw, y_top - 0.28 * H),
		Vector2(hs - R * 1.02 * bw, y_top - 0.53 * H),
		Vector2(hs - R * 0.93 * bw, y_top - 0.75 * H),
		Vector2(hs - R * 0.80 * bw, y_top - 0.87 * H),
		Vector2(hs - R * 0.68 * bw, y_top - 0.875 * H),
		Vector2(hs - R * 0.64 * bw, y_top - 0.78 * H),
		Vector2(hs - R * 0.62 * bw, y_top - 0.62 * H),
		Vector2(hs - R * 0.62 * bw, y_top - 0.40 * H),
	])
	var poly := FaceFormula.catmull_rom_closed(pts, 3)
	_fill(ctx, poly, col["hair"])
	_stroke(ctx, poly, outline, edge * 1.0, true)
	# 后颈碎发与一条顺后脑的发流线，让短发侧视不是一整块平色
	var hc: Color = _shade(ctx, col["hair"], 0.22)
	_line(ctx, Vector2(hs - R * 0.76 * bw, y_top - 0.34 * H), Vector2(hs - R * 0.76 * bw, y_top - 0.80 * H), hc, 0.95, false)
	_line(ctx, Vector2(hs - R * 0.72 * bw, y_top - 0.845 * H), Vector2(hs - R * 0.66 * bw, y_top - 0.80 * H), hc, 0.9, false)


static func _draw_hair_front_side(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "hair", "low_bun")
	var f: Dictionary = ctx["f"]
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var p: Dictionary = ctx["p"]
	var y_top: float = float(f["y_top"])
	var kw: float = float(p["kw"])
	var hs: float = float(ctx["head_shift"])
	var cap: float = float(f["hair"]["cap_h"])
	var hv: float = float(f["hair"]["volume"])
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	if style == "bald":
		var pts := PackedVector2Array([
			Vector2(hs - R * 0.55, y_top - 0.32 * H), Vector2(hs - R * 0.94, y_top - 0.42 * H),
			Vector2(hs - R * 1.0, y_top - 0.56 * H), Vector2(hs - R * 0.82, y_top - 0.70 * H),
			Vector2(hs - R * 0.66, y_top - 0.58 * H), Vector2(hs - R * 0.70, y_top - 0.44 * H),
		])
		_fill(ctx, pts, col["hair_shadow"])
		_stroke(ctx, pts, outline, edge * 0.9, true)
		return
	var hairline_v := 0.18
	if style == "short_tied":
		hairline_v = 0.20
	var hv_y: float = y_top - hairline_v * H
	# R2：侧面发帽改为一条顺序闭合的轮廓（额前发际→头顶→后脑→耳后→颞部），
	# 不再把两段乱序点塞进 catmull-rom（R1 容易出现自交：侧面看像多出一块黑胡子、头顶还会漏风）
	var cap_pts: Array = [
		Vector2(hs + 0.42 * R, y_top - 0.13 * H),
		Vector2(hs + 0.48 * R, y_top + 0.02 * H),
		Vector2(hs + 0.38 * R, y_top + cap * 0.74),
		Vector2(hs + 0.08 * R, y_top + cap * 1.02),
		Vector2(hs - 0.28 * R, y_top + cap * 0.94),
		Vector2(hs - 0.66 * R, y_top + cap * 0.50),
		Vector2(hs - 0.92 * R, y_top - 0.05 * H),
		Vector2(hs - 0.88 * R, y_top - 0.28 * H),
		Vector2(hs - 0.62 * R, y_top - 0.40 * H),
		Vector2(hs - 0.34 * R, y_top - 0.30 * H),
		Vector2(hs - 0.10 * R, y_top - 0.20 * H),
		Vector2(hs + 0.18 * R, y_top - 0.17 * H),
	]
	var cap_poly := FaceFormula.catmull_rom_closed(cap_pts, 3)
	_fill(ctx, cap_poly, col["hair"])
	_stroke(ctx, cap_poly, outline, edge * 1.1, true)
	# 鬓角后面发丝
	var hc: Color = _shade(ctx, col["hair"], 0.22)
	_line(ctx, Vector2(hs - R * 0.20, y_top + cap * 0.72), Vector2(hs - R * 0.62, y_top - 0.42 * H), hc, 0.95, false)
	# 发髻
	if style == "low_bun":
		_draw_bun_circle(ctx, Vector2(hs - R * 0.94, y_top - 0.29 * H), 5.5 * kw * hv)
	elif style == "high_bun":
		var r: float = 5.2 * kw * hv
		var c := Vector2(hs - 0.04 * R, y_top + cap + r * 0.52)
		if c.y + r > 254.5:
			c.y = 254.5 - r
		_draw_bun_circle(ctx, c, r)
	elif style == "scholar_bun":
		var r2: float = 4.5 * kw * hv
		var c2 := Vector2(hs - 0.04 * R, y_top + cap + r2 * 0.48)
		if c2.y + r2 > 254.5:
			c2.y = 254.5 - r2
		_draw_bun_circle(ctx, c2, r2)
		_line(ctx, c2 + Vector2(-r2 * 1.5, 0.5 * kw), c2 + Vector2(r2 * 1.45, 1.6 * kw), _shade(ctx, col["accent"], 0.05), 1.55, true)
		_disc(ctx, c2 + Vector2(r2 * 1.42, 1.58 * kw), 1.15 * kw, _shade(ctx, col["accent"], 0.05))
	elif style == "short_tied":
		if String(ctx["arch"]) == "child":
			_draw_bun_circle(ctx, Vector2(hs - 0.06 * R, y_top + cap * 0.98 + 2.2 * kw), 4.0 * kw * hv)
		else:
			var r3: float = 3.8 * kw * hv
			var c3 := Vector2(hs - 0.28 * R, y_top + cap * 0.78 + r3 * 0.25)
			if c3.y + r3 > 254.5:
				c3.y = 254.5 - r3
			_draw_bun_circle(ctx, c3, r3)
	# 披发侧面：长发主体在身后（_draw_hair_long_side），脸侧不再叠画一条垂到胸前的“辫子”状发条；
	# 仅保留与其它发型一致的短鬓发，避免侧视/行走时黑色发条横在耳前、压住脸颊。


static func np_append_points(a: PackedVector2Array, extra: Array) -> Array:
	var out: Array = []
	for p in a:
		out.append(p)
	for p in extra:
		out.append(p)
	return out


static func _draw_hair_ornament(ctx: Dictionary) -> void:
	var orn := _slot_style(ctx, "hair_ornament", "none")
	if orn == "none":
		return
	if _slot_style(ctx, "hat", "none") != "none":
		return
	var style := _slot_style(ctx, "hair", "low_bun")
	if style == "bald":
		return
	var col: Dictionary = ctx["col"]
	var f: Dictionary = ctx["f"]
	var p: Dictionary = ctx["p"]
	var outline: Color = ctx["outline"]
	var kw: float = float(p["kw"])
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var y_top: float = float(f["y_top"])
	var cap: float = float(f["hair"]["cap_h"])
	var hv: float = float(f["hair"]["volume"])
	var base: String = ctx["base"]
	var ac: Color = _shade(ctx, col["accent"], 0.02)
	var pos := Vector2(R * 0.55, y_top + cap * 0.5)
	var is_child := String(ctx["arch"]) == "child"
	var knot_r: float = 3.8 * kw * hv
	if base == "side":
		var hs: float = float(ctx["head_shift"])
		if style == "high_bun" or style == "scholar_bun":
			pos = Vector2(hs - 0.04 * R, y_top + cap + 4.6 * kw * hv)
		elif style == "low_bun":
			pos = Vector2(hs - R * 0.94, y_top - 0.29 * H)
		elif style == "short_tied":
			if is_child:
				pos = Vector2(hs - 0.06 * R, y_top + cap * 0.98 + 2.2 * kw)
			else:
				pos = Vector2(hs - 0.28 * R, y_top + cap * 0.78 + knot_r * 0.25)
		else:
			pos = Vector2(hs - 0.05 * R, y_top + cap * 0.82)
	elif base == "up":
		if style == "high_bun" or style == "scholar_bun":
			pos = Vector2(0.0, y_top + cap + 4.6 * kw * hv)
		elif style == "low_bun":
			pos = Vector2(0.0, y_top - 0.36 * H)
		elif style == "short_tied":
			if is_child:
				pos = Vector2(R * 0.58, y_top + cap * 0.95 + 2.5 * kw)
			else:
				pos = Vector2(0.0, y_top + cap + knot_r * 0.28)
		else:
			pos = Vector2(0.0, y_top + cap * 1.04 - 1.3 * kw)
	else:
		if style == "low_bun":
			pos = Vector2(-R * 0.95, y_top - 0.29 * H + 1.5 * kw)
		elif style == "high_bun" or style == "scholar_bun":
			pos = Vector2(0.0, y_top + cap + 4.4 * kw * hv)
		elif style == "short_tied":
			if is_child:
				pos = Vector2(R * 0.56, y_top + cap * 0.92 + 2.2 * kw)
			else:
				pos = Vector2(0.0, y_top + cap + knot_r * 0.28)
		else:
			pos = Vector2(R * 0.58, y_top + cap * 0.72)
	if orn == "pin":
		var a := pos + Vector2(-6.2 * kw, -1.8 * kw)
		var b := pos + Vector2(6.0 * kw, 2.2 * kw)
		_line(ctx, a, b, _shade(ctx, ctx["wood"], 0.1), 1.5, true)
		_disc(ctx, b, 1.25 * kw, ac)
		_stroke(ctx, _ellipse_pts(b, 1.25 * kw, 1.25 * kw, 0.0, 10), outline, 0.8, true)
	else:
		# 布带小蝴蝶结/飘带
		var c := pos
		for side in [-1, 1]:
			var s: float = float(side)
			var wing := _ellipse_pts(c + Vector2(s * 2.7 * kw, 0.7 * kw), 2.6 * kw, 1.5 * kw, s * 0.5, 12)
			_fill(ctx, wing, ac)
			_stroke(ctx, wing, outline, 0.9, true)
			var tail := LegFormula.limb_polygon(c + Vector2(s * 0.8 * kw, -0.4 * kw), c + Vector2(s * 2.3 * kw, -6.0 * kw), 1.15 * kw, 0.9 * kw, 3)
			_fill(ctx, tail, _shade(ctx, ac, 0.12))
			_stroke(ctx, tail, outline, 0.85, true)
		_disc(ctx, c, 1.55 * kw, _shade(ctx, ac, 0.18))
		_stroke(ctx, _ellipse_pts(c, 1.55 * kw, 1.55 * kw, 0.0, 10), outline, 0.85, true)


static func _draw_hat(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "hat", "none")
	if style == "none":
		return
	var f: Dictionary = ctx["f"]
	var p: Dictionary = ctx["p"]
	var col: Dictionary = ctx["col"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var R: float = float(f["R"])
	var H: float = float(f["H"])
	var y_top: float = float(f["y_top"])
	var kw: float = float(p["kw"])
	var cap: float = float(f["hair"]["cap_h"])
	var ha: Dictionary = f["hat"]
	var brim_half: float = float(ha["brim_half"])
	var base: String = ctx["base"]
	var hs: float = float(ctx.get("head_shift", 0.0))
	var straw: Color = _shade(ctx, ctx["straw"], 0.02)
	var straw_dark: Color = _shade(ctx, ctx["straw"], 0.24)
	var rim_col: Color = _shade(ctx, col["accent"], 0.10)

	if style == "douli" or style == "straw":
		var tip_y: float = minf(254.5, maxf(y_top + cap + 4.0, float(ha["top_y"])))
		var brim_y: float = y_top - 0.025 * H
		if style == "douli":
			if base == "side":
				# 侧视斗笠：对称锥形轮廓（尖顶 → 前后帽檐 → 微垂底边），不再只画半边斜三角
				var tip := Vector2(hs + 0.02 * R, tip_y)
				var poly_s := PackedVector2Array([
					tip,
					Vector2(hs + brim_half * 0.98, brim_y - 0.4 * kw),
					Vector2(hs + brim_half * 0.58, brim_y + 0.35 * kw),
					Vector2(hs, brim_y + 0.65 * kw),
					Vector2(hs - brim_half * 0.58, brim_y + 0.35 * kw),
					Vector2(hs - brim_half * 0.98, brim_y - 0.4 * kw),
				])
				_fill(ctx, poly_s, straw)
				_stroke(ctx, poly_s, outline, edge * 1.1, true)
				for fxf in [0.42, 0.0, -0.42]:
					_line(ctx, tip + Vector2(0.0, -2.0 * kw), Vector2(hs + brim_half * float(fxf), brim_y + 0.2 * kw), straw_dark, 0.95, false)
				_line(ctx, Vector2(hs + brim_half * 0.84, brim_y + 0.15 * kw), Vector2(hs - brim_half * 0.84, brim_y + 0.15 * kw), rim_col, 1.7, false)
			else:
				var tip2 := Vector2(0.0, tip_y)
				var poly := PackedVector2Array([
					tip2, Vector2(brim_half * 0.42, brim_y - 1.4 * kw),
					Vector2(brim_half * 0.92, brim_y - 0.1 * kw), Vector2(brim_half * 0.56, brim_y - 2.0 * kw),
					Vector2(0.0, brim_y - 2.4 * kw), Vector2(-brim_half * 0.56, brim_y - 2.0 * kw),
					Vector2(-brim_half * 0.92, brim_y - 0.1 * kw), Vector2(-brim_half * 0.42, brim_y - 1.4 * kw),
				])
				_fill(ctx, poly, straw)
				_stroke(ctx, poly, outline, edge * 1.1, true)
				for fxf in [-0.52, 0.0, 0.52]:
					_line(ctx, tip2 + Vector2(0.0, -2.2 * kw), Vector2(brim_half * float(fxf), brim_y - 2.0 * kw), straw_dark, 0.95, false)
				_line(ctx, Vector2(-brim_half * 0.82, brim_y + 0.9 * kw), Vector2(brim_half * 0.82, brim_y + 0.9 * kw), rim_col, 1.7, false)
		else:
			# 草帽：帽檐椭圆 + 矮圆帽冠
			var crown_h: float = clampf(minf(float(ha["crown_h"]) * 0.78, 255.0 - (brim_y + 5.0 * kw)), 4.0, 18.0)
			var cx_h: float = 0.0 if base != "side" else hs
			var brim := _ellipse_pts(Vector2(cx_h, brim_y), brim_half, maxf(3.2, 0.17 * H), 0.0, 22)
			_fill(ctx, brim, straw)
			_stroke(ctx, brim, outline, edge * 1.05, true)
			var crown := PackedVector2Array([
				Vector2(cx_h - R * 0.86, brim_y + 0.5 * kw), Vector2(cx_h - R * 0.72, brim_y + crown_h),
				Vector2(cx_h + R * 0.72, brim_y + crown_h), Vector2(cx_h + R * 0.86, brim_y + 0.5 * kw),
				Vector2(cx_h + R * 0.52, brim_y - 1.2 * kw), Vector2(cx_h - R * 0.52, brim_y - 1.2 * kw),
			])
			_fill(ctx, crown, _shade(ctx, straw, 0.04))
			_stroke(ctx, crown, outline, edge * 1.05, true)
			var band_y: float = brim_y + crown_h * 0.32
			_line(ctx, Vector2(cx_h - R * 0.80, band_y), Vector2(cx_h + R * 0.80, band_y), rim_col, 2.0, false)
			_line(ctx, Vector2(cx_h - R * 0.62, brim_y + crown_h * 0.82), Vector2(cx_h + R * 0.60, brim_y + crown_h * 0.82), straw_dark, 0.9, false)
		return

	if style == "headwrap":
		var wrap_col: Color = _shade(ctx, col["accent"], 0.05)
		var wrap_hi: Color = _shade(ctx, col["cloth_secondary"], 0.08)
		if base == "side":
			var poly_s2 := PackedVector2Array([
				Vector2(hs + 0.38 * R, y_top - 0.08 * H), Vector2(hs + 0.30 * R, y_top + cap * 0.62),
				Vector2(hs - 0.08 * R, y_top + cap * 0.92), Vector2(hs - 0.50 * R, y_top + cap * 0.72),
				Vector2(hs - 0.92 * R, y_top + 0.06 * H), Vector2(hs - 1.0 * R, y_top - 0.20 * H),
				Vector2(hs - 0.86 * R, y_top - 0.30 * H), Vector2(hs - 0.50 * R, y_top - 0.06 * H),
				Vector2(hs - 0.08 * R, y_top - 0.10 * H),
			])
			_fill(ctx, poly_s2, wrap_col)
			_stroke(ctx, poly_s2, outline, edge * 1.05, true)
			_line(ctx, Vector2(hs + 0.34 * R, y_top + 0.05 * H), Vector2(hs - 0.86 * R, y_top - 0.15 * H), wrap_hi, 2.0, false)
			# 脑后结与飘带
			var kc := Vector2(hs - R * 0.98, y_top - 0.12 * H)
			_disc(ctx, kc, 2.6 * kw, wrap_col)
			_stroke(ctx, _ellipse_pts(kc, 2.6 * kw, 2.6 * kw, 0.0, 12), outline, edge * 0.85, true)
			for i in range(2):
				var a := kc + Vector2(-0.5 * kw * float(i), -1.2 * kw)
				var b := kc + Vector2(-4.2 * kw - 1.2 * kw * float(i), -10.5 * kw - 2.0 * kw * float(i))
				var tail := LegFormula.limb_polygon(a, b, 1.25 * kw, 1.0 * kw, 3)
				_fill(ctx, tail, _shade(ctx, wrap_col, 0.10 + 0.08 * float(i)))
				_stroke(ctx, tail, outline, edge * 0.8, true)
		else:
			var poly_w := PackedVector2Array([
				Vector2(-R * 1.04, y_top - 0.13 * H), Vector2(-R * 0.96, y_top + 0.07 * H),
				Vector2(-R * 0.58, y_top + cap * 0.88), Vector2(0.0, y_top + cap + 0.9 * kw),
				Vector2(R * 0.58, y_top + cap * 0.88), Vector2(R * 0.96, y_top + 0.07 * H),
				Vector2(R * 1.04, y_top - 0.13 * H), Vector2(R * 0.82, y_top - 0.15 * H),
				Vector2(R * 0.46, y_top + 0.01 * H), Vector2(0.0, y_top + 0.05 * H),
				Vector2(-R * 0.46, y_top + 0.01 * H), Vector2(-R * 0.82, y_top - 0.15 * H),
			])
			_fill(ctx, poly_w, wrap_col)
			_stroke(ctx, poly_w, outline, edge * 1.05, true)
			_line(ctx, Vector2(-R * 0.82, y_top + 0.055 * H), Vector2(0.0, y_top + 0.10 * H), wrap_hi, 1.9, true)
			_line(ctx, Vector2(R * 0.82, y_top + 0.055 * H), Vector2(0.0, y_top + 0.10 * H), wrap_hi, 1.9, true)
			# 侧面结（正面靠观众右侧）
			var kc2 := Vector2(R * 0.95, y_top - 0.08 * H)
			_disc(ctx, kc2, 2.6 * kw, wrap_col)
			_stroke(ctx, _ellipse_pts(kc2, 2.6 * kw, 2.6 * kw, 0.0, 12), outline, edge * 0.85, true)
			for i in range(2):
				var a2 := kc2 + Vector2(-0.3 * kw, -1.4 * kw)
				var b2 := kc2 + Vector2(3.2 * kw + 1.6 * kw * float(i), -11.0 * kw - 1.6 * kw * float(i))
				var tail2 := LegFormula.limb_polygon(a2, b2, 1.25 * kw, 0.95 * kw, 3)
				_fill(ctx, tail2, _shade(ctx, wrap_col, 0.10 + 0.09 * float(i)))
				_stroke(ctx, tail2, outline, edge * 0.8, true)
		return

	# 书生巾
	var cap_col: Color = _shade(ctx, col["cloth_main"], 0.14)
	var cap_hi: Color = _shade(ctx, col["cloth_secondary"], 0.12)
	if base == "side":
		var hs2: float = float(ctx["head_shift"])
		# 两条飘带（脑后）
		for i in range(2):
			var a3 := Vector2(hs2 - R * 0.86 - 0.8 * kw * float(i), y_top - 0.26 * H)
			var b3 := Vector2(hs2 - R * 1.02 - 1.8 * kw * float(i), float(p["y_shoulder_base"]) - 8.0 * kw - 2.0 * kw * float(i))
			var tail3 := LegFormula.limb_polygon(a3, b3, 1.9 * kw, 2.15 * kw, 3)
			_fill(ctx, tail3, _shade(ctx, cap_col, 0.06 * float(i)))
			_stroke(ctx, tail3, outline, edge * 0.9, true)
		var cap_poly := PackedVector2Array([
			Vector2(hs2 + 0.38 * R, y_top - 0.165 * H), Vector2(hs2 + 0.45 * R, y_top - 0.005 * H),
			Vector2(hs2 + 0.28 * R, y_top + cap * 0.84), Vector2(hs2 + 0.0 * R, y_top + cap + 1.0 * kw),
			Vector2(hs2 - 0.36 * R, y_top + cap * 0.82), Vector2(hs2 - 0.78 * R, y_top + cap * 0.34),
			Vector2(hs2 - 1.0 * R, y_top - 0.20 * H), Vector2(hs2 - 0.86 * R, y_top - 0.42 * H),
			Vector2(hs2 - 0.52 * R, y_top - 0.34 * H), Vector2(hs2 - 0.16 * R, y_top - 0.30 * H),
			Vector2(hs2 + 0.12 * R, y_top - 0.26 * H),
		])
		_fill(ctx, cap_poly, cap_col)
		_stroke(ctx, cap_poly, outline, edge * 1.05, true)
		_line(ctx, Vector2(hs2 + 0.34 * R, y_top - 0.11 * H), Vector2(hs2 - 0.84 * R, y_top - 0.10 * H), cap_hi, 1.8, false)
		_line(ctx, Vector2(hs2 - 0.08 * R, y_top + cap * 0.86), Vector2(hs2 - 0.46 * R, y_top + cap * 0.45), _shade(ctx, cap_col, 0.24), 1.0, false)
		# 前额巾带
		_line(ctx, Vector2(hs2 + 0.32 * R, y_top - 0.16 * H), Vector2(hs2 + 0.26 * R, y_top + 0.02 * H), cap_hi, 1.7, false)
	else:
		# 书生巾飘带只垂在脑后：背面可见两条，正面（down）不把飘带画到胸前/脸侧，
		# 避免被看成两条挂在脸前的“辫子/带子”；侧面已在上面按脑后位置画。
		if base == "up":
			for side in [-1, 1]:
				var s: float = float(side)
				var a4 := Vector2(s * R * 0.58, y_top - 0.34 * H)
				var b4 := Vector2(s * R * 0.86, float(p["y_shoulder_base"]) - 4.0 * kw)
				var tail4 := LegFormula.limb_polygon(a4, b4, 1.7 * kw, 2.0 * kw, 3)
				_fill(ctx, tail4, _shade(ctx, cap_col, 0.06))
				_stroke(ctx, tail4, outline, edge * 0.85, true)
		var cap_poly2 := _hairline_cap_points(ctx, 0.165, 1.0)
		_fill(ctx, cap_poly2, cap_col)
		_stroke(ctx, cap_poly2, outline, edge * 1.05, true)
		# 前额巾带与顶脊
		var yb0: float = y_top - 0.165 * H
		_line(ctx, Vector2(-R * 0.82, yb0 + 1.6 * kw), Vector2(0.0, yb0 + 3.0 * kw), cap_hi, 1.8, true)
		_line(ctx, Vector2(R * 0.82, yb0 + 1.6 * kw), Vector2(0.0, yb0 + 3.0 * kw), cap_hi, 1.8, true)
		_line(ctx, Vector2(0.0, y_top + cap + 0.8 * kw), Vector2(0.0, yb0 + 4.0 * kw), _shade(ctx, cap_col, 0.25), 1.0, false)
		# 小顶结
		_disc(ctx, Vector2(0.0, y_top + cap + 0.8 * kw), 2.1 * kw, cap_hi)
		_stroke(ctx, _ellipse_pts(Vector2(0.0, y_top + cap + 0.8 * kw), 2.1 * kw, 2.1 * kw, 0.0, 10), outline, edge * 0.8, true)


# ============================================================================
# 手持道具
# ============================================================================

static func _draw_props(ctx: Dictionary) -> void:
	var style := _slot_style(ctx, "hand_prop", "none")
	if style == "none":
		return
	# R2.8.1：「拄拐/扶墙」动作的自动支撑手杖接管右手：原来拿锄头/提篮/书卷等时不再叠画原道具，
	# 避免一根长杆和自动手杖重叠成“带拐钩的怪杆”；原本就配拐杖（style=="cane"）的仍由下面正常画拐杖。
	var pose_raw: Variant = ctx.get("pose", {})
	if pose_raw is Dictionary and String((pose_raw as Dictionary).get("prop", "none")) == "staff" and style != "cane":
		return
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var kw: float = float(p["kw"])
	var base: String = ctx["base"]
	var side := 1
	var chain := BodyFormula.arm_chain(p, side, String(ctx["formula_view"]))
	var hand: Vector2 = chain["hand_center"]
	var fore_dir: Vector2 = chain["fore_dir"]
	var wood: Color = ctx["wood"]
	var ac: Color = _shade(ctx, col["accent"], 0.05)
	var skin: Color = col["skin"]
	# 握持辅助手：之后再盖一个小手
	if style == "basket":
		var top_y: float = hand.y + 0.5 * kw
		var bot_y: float = hand.y - 12.0 * kw
		var half_top: float = 6.0 * kw
		var half_bot: float = 4.6 * kw
		var cx: float = hand.x + 1.2 * kw
		if base == "side":
			cx = hand.x + 2.0 * kw
		# 提手
		var arc := _quad_pts(Vector2(cx - half_top, top_y), Vector2(cx, hand.y + 6.0 * kw), Vector2(cx + half_top, top_y), 8)
		_stroke(ctx, arc, outline, 2.6 * kw, false, true)
		_stroke(ctx, arc, _shade(ctx, ctx["straw"], 0.15), 1.4 * kw, false, true)
		var poly := PackedVector2Array([
			Vector2(cx - half_top, top_y), Vector2(cx + half_top, top_y),
			Vector2(cx + half_bot, bot_y), Vector2(cx - half_bot, bot_y),
		])
		_fill(ctx, poly, ctx["straw"])
		_stroke(ctx, poly, outline, edge, true)
		# 编织线
		for i in range(1, 4):
			var yy: float = lerpf(top_y, bot_y, float(i) / 4.0)
			var hh: float = lerpf(half_top, half_bot, float(i) / 4.0)
			_line(ctx, Vector2(cx - hh + 0.8, yy), Vector2(cx + hh - 0.8, yy), _shade(ctx, ctx["straw"], 0.26), 0.9, false)
		_line(ctx, Vector2(cx, top_y - 1.5 * kw), Vector2(cx, bot_y + 1.5 * kw), _shade(ctx, ctx["straw"], 0.26), 0.85, false)
		_disc(ctx, hand, 2.4 * kw, skin)
		_stroke(ctx, _ellipse_pts(hand, 2.4 * kw, 2.4 * kw, 0.0, 12), outline, edge * 0.8, true)
	elif style == "book":
		var c := hand + Vector2(0.5 * kw, 1.4 * kw)
		var w := 3.6 * kw
		var h := 5.6 * kw
		var ang := -0.16 if base != "side" else 0.12
		var pts := PackedVector2Array([
			_rot(c + Vector2(-w, -h), ang), _rot(c + Vector2(w, -h), ang),
			_rot(c + Vector2(w, h), ang), _rot(c + Vector2(-w, h), ang),
		])
		_fill(ctx, pts, col["inner"])
		_stroke(ctx, pts, outline, edge, true)
		_line(ctx, _rot(c + Vector2(-w * 0.55, -h), ang), _rot(c + Vector2(-w * 0.55, h), ang), ac, 1.5, true)
		for i in range(2):
			var yy2: float = -h * 0.45 + 1.8 * kw * float(i)
			_line(ctx, _rot(c + Vector2(-w * 0.2, yy2), ang), _rot(c + Vector2(w * 0.7, yy2), ang), _shade(ctx, col["cloth_secondary"], 0.2), 0.85, false)
		_disc(ctx, hand, 2.4 * kw, skin)
		_stroke(ctx, _ellipse_pts(hand, 2.4 * kw, 2.4 * kw, 0.0, 12), outline, edge * 0.8, true)
	elif style == "hoe":
		var shaft_x: float = hand.x + 4.6 * kw
		if base == "side":
			shaft_x = hand.x + 3.2 * kw
		var top_y2: float = minf(246.0, maxf(hand.y + 18.0 * kw, float(p["y_shoulder_joint"]) + 13.0 * kw))
		var bot := Vector2(shaft_x, 1.0 * kw)
		var top := Vector2(shaft_x + 1.5 * kw, top_y2)
		_line(ctx, bot, top, outline, 3.8 * kw, true)
		_line(ctx, bot, top, wood, 2.2 * kw, true)
		# 锄柄横把
		var hb_a := Vector2(shaft_x - 3.4 * kw, top_y2 - 4.0 * kw)
		var hb_b := Vector2(shaft_x + 4.2 * kw, top_y2 - 2.2 * kw)
		_line(ctx, hb_a, hb_b, outline, 3.4 * kw, true)
		_line(ctx, hb_a, hb_b, wood, 2.0 * kw, true)
		# 锄头铁片：正面朝外，侧视朝前
		var blade_dir := 1.0 if base != "side" else 1.0
		var blade_a := Vector2(shaft_x + blade_dir * 2.0 * kw, 3.5 * kw)
		var blade_b := Vector2(shaft_x + blade_dir * 11.0 * kw, 1.2 * kw)
		var blade_c := Vector2(shaft_x + blade_dir * 9.2 * kw, -2.0 * kw)
		var blade_d := Vector2(shaft_x + blade_dir * 1.2 * kw, 0.2 * kw)
		var blade := PackedVector2Array([blade_a, blade_b, blade_c, blade_d])
		_fill(ctx, blade, ctx["iron"])
		_stroke(ctx, blade, outline, edge, true)
		_disc(ctx, hand, 2.4 * kw, skin)
		_stroke(ctx, _ellipse_pts(hand, 2.4 * kw, 2.4 * kw, 0.0, 12), outline, edge * 0.8, true)
	elif style == "cane":
		var sx: float = hand.x + 3.0 * kw
		if base == "side":
			sx = hand.x + 2.2 * kw
		var bottom := Vector2(sx, 1.2 * kw)
		var top2 := Vector2(sx + 1.0 * kw, hand.y + 8.0 * kw)
		# 顶端弯钩
		var hook := _quad_pts(top2, top2 + Vector2(1.5 * kw, 6.0 * kw), top2 + Vector2(6.0 * kw, 4.6 * kw), 6)
		var shaft_pts := PackedVector2Array([bottom, top2])
		_stroke(ctx, shaft_pts, outline, 3.6 * kw, false, true)
		_stroke(ctx, shaft_pts, wood, 2.1 * kw, false, true)
		_stroke(ctx, hook, outline, 3.6 * kw, false, true)
		_stroke(ctx, hook, wood, 2.1 * kw, false, true)
		# 弯钩末小圆头
		var he := top2 + Vector2(6.0 * kw, 4.6 * kw)
		_disc(ctx, he, 2.1 * kw, wood)
		_stroke(ctx, _ellipse_pts(he, 2.1 * kw, 2.1 * kw, 0.0, 12), outline, edge * 0.85, true)
		# 竹节
		for frac in [0.25, 0.5, 0.76]:
			var jp := bottom.lerp(top2, frac)
			_line(ctx, jp + Vector2(-1.8 * kw, 0.2 * kw), jp + Vector2(1.8 * kw, 0.2 * kw), _shade(ctx, wood, 0.24), 1.0, true)
		_disc(ctx, hand, 2.4 * kw, skin)
		_stroke(ctx, _ellipse_pts(hand, 2.4 * kw, 2.4 * kw, 0.0, 12), outline, edge * 0.8, true)
	elif style == "abacus":
		var c2 := hand + Vector2(0.5 * kw, 1.6 * kw)
		var w2 := 6.4 * kw
		var h2 := 4.2 * kw
		var ang2 := -0.10 if base != "side" else 0.05
		var frame := PackedVector2Array([
			_rot(c2 + Vector2(-w2, -h2), ang2), _rot(c2 + Vector2(w2, -h2), ang2),
			_rot(c2 + Vector2(w2, h2), ang2), _rot(c2 + Vector2(-w2, h2), ang2),
		])
		_fill(ctx, frame, wood)
		_stroke(ctx, frame, outline, edge, true)
		var inner := PackedVector2Array([
			_rot(c2 + Vector2(-w2 * 0.78, -h2 * 0.62), ang2), _rot(c2 + Vector2(w2 * 0.78, -h2 * 0.62), ang2),
			_rot(c2 + Vector2(w2 * 0.78, h2 * 0.62), ang2), _rot(c2 + Vector2(-w2 * 0.78, h2 * 0.62), ang2),
		])
		_fill(ctx, inner, _shade(ctx, col["inner"], 0.10))
		_stroke(ctx, inner, outline, edge * 0.8, true)
		# 算珠
		for row in [-0.28, 0.28]:
			for i in range(4):
				var bpos := _rot(c2 + Vector2((-0.58 + 0.40 * float(i)) * w2, row * h2 * 2.0 * 0.55), ang2)
				_disc(ctx, bpos, 1.45 * kw, _shade(ctx, ac, 0.10 if row < 0.0 else 0.0))
				_stroke(ctx, _ellipse_pts(bpos, 1.45 * kw, 1.45 * kw, 0.0, 10), outline, 0.75, true)
		# 横梁
		_line(ctx, _rot(c2 + Vector2(-w2 * 0.8, 0.0), ang2), _rot(c2 + Vector2(w2 * 0.8, 0.0), ang2), outline, 0.95, false)
		_disc(ctx, hand, 2.4 * kw, skin)
		_stroke(ctx, _ellipse_pts(hand, 2.4 * kw, 2.4 * kw, 0.0, 12), outline, edge * 0.8, true)
	elif style == "pouch":
		var c3 := hand + Vector2(0.0, -6.0 * kw)
		var top3 := hand + Vector2(0.0, -1.2 * kw)
		_fill(ctx, LegFormula.limb_polygon(top3, c3 + Vector2(0.0, 2.0 * kw), 1.6 * kw, 2.8 * kw, 4), _shade(ctx, ac, 0.05))
		_stroke(ctx, LegFormula.limb_polygon(top3, c3 + Vector2(0.0, 2.0 * kw), 1.6 * kw, 2.8 * kw, 4), outline, edge * 0.85, true)
		var bag := _ellipse_pts(c3, 4.3 * kw, 5.0 * kw, 0.0, 16)
		_fill(ctx, bag, ac)
		_stroke(ctx, bag, outline, edge, true)
		_line(ctx, hand + Vector2(-1.8 * kw, -0.6 * kw), hand + Vector2(1.8 * kw, -0.6 * kw), _shade(ctx, col["cloth_secondary"], 0.12), 1.8, true)
		_disc(ctx, c3 + Vector2(0.0, 1.6 * kw), 1.2 * kw, _shade(ctx, ac, 0.22))
		_disc(ctx, hand, 2.4 * kw, skin)
		_stroke(ctx, _ellipse_pts(hand, 2.4 * kw, 2.4 * kw, 0.0, 12), outline, edge * 0.8, true)


static func _draw_pose_prop(ctx: Dictionary) -> void:
	## 动作“拄拐/扶墙”的自动支撑手杖：右手握杖位置由姿态手臂链算出；若本来已配拐杖则不重复画。
	var pose: Dictionary = ctx.get("pose", {})
	if String(pose.get("prop", "none")) != "staff":
		return
	if _slot_style(ctx, "hand_prop", "none") == "cane":
		return
	var col: Dictionary = ctx["col"]
	var p: Dictionary = ctx["p"]
	var outline: Color = ctx["outline"]
	var edge := float(ctx["edge"])
	var kw: float = float(p["kw"])
	var base: String = ctx["base"]
	var chain := BodyFormula.arm_chain(p, 1, String(ctx["formula_view"]))
	var hand: Vector2 = chain["hand_center"]
	var wood: Color = ctx["wood"]
	var gx: float = hand.x + (2.6 * kw if base == "side" else 4.4 * kw)
	var bottom := Vector2(gx, 1.0 * kw)
	var top := Vector2(hand.x + 1.6 * kw, hand.y + 11.0 * kw)
	# 杖身
	_stroke(ctx, PackedVector2Array([bottom, top]), outline, 3.8 * kw, false, true)
	_stroke(ctx, PackedVector2Array([bottom, top]), wood, 2.25 * kw, false, true)
	# 弯钩杖头（朝手外侧）
	var hook := _quad_pts(top, top + Vector2(1.2 * kw, 6.2 * kw), top + Vector2(6.2 * kw, 4.4 * kw), 6)
	_stroke(ctx, hook, outline, 3.6 * kw, false, true)
	_stroke(ctx, hook, wood, 2.1 * kw, false, true)
	_disc(ctx, top + Vector2(6.2 * kw, 4.4 * kw), 2.05 * kw, wood)
	_stroke(ctx, _ellipse_pts(top + Vector2(6.2 * kw, 4.4 * kw), 2.05 * kw, 2.05 * kw, 0.0, 12), outline, edge * 0.8, true)
	# 竹节
	for frac in [0.25, 0.52, 0.78]:
		var jp := bottom.lerp(top, frac)
		_line(ctx, jp + Vector2(-1.9 * kw, 0.1 * kw), jp + Vector2(1.9 * kw, 0.1 * kw), _shade(ctx, wood, 0.25), 1.0, true)
	# 握点补一圈手指压住杖身
	var grip_c := hand.lerp(top, 0.12)
	_disc_r(ctx, grip_c, 2.5 * kw, 2.4 * kw, col["skin"])
	_stroke(ctx, _ellipse_pts(grip_c, 2.5 * kw, 2.4 * kw, 0.0, 12), outline, edge * 0.8, true)
	_line(ctx, grip_c + Vector2(-1.7 * kw, -0.9 * kw), grip_c + Vector2(1.7 * kw, -0.9 * kw), _shade(ctx, col["skin_shadow"], 0.25), 0.9, true)


static func _rot(v: Vector2, ang: float) -> Vector2:
	return v.rotated(ang)