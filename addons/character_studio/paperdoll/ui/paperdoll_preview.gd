@tool
extends Control
## 随机人物工坊 R2 · 四向静态 + 动作帧预览控件
## 上方大图显示当前方向（静态单张，或当前动作的当前帧）；下方四个缩略图可点击切换方向；
## 可叠加安全框 / 骨架点 / 脚底锚点 / 粗略包围盒。只负责画，不生成图片；图片由 paperdoll_panel 生成后传入。

signal direction_selected(dir: String)
signal frame_advance_requested(dir: String)

const BodyFormula := preload("res://addons/character_studio/paperdoll/formula/body_formula.gd")
const UiKit := preload("res://addons/character_studio/ui/cs_ui_kit.gd")

const DIRS: Array[String] = ["down", "up", "left", "right"]
const DIR_LABELS := {"down": "正面", "up": "背面", "left": "左侧", "right": "右侧"}
const BASE_SIZE := Vector2(192.0, 288.0)
const ANCHOR := Vector2(96.0, 270.0)
const SAFE_LOCAL := Rect2(-82.0, -4.0, 164.0, 260.0)  # 局部 x∈[-82,82], y∈[-4,256]
const LEG_JOINT_NAMES: Array[String] = [
	"hip_L", "thigh_mid_L", "knee_L", "shin_mid_L", "ankle_L", "heel_L", "toe_L", "ball_L", "toe_tip_L",
	"hip_R", "thigh_mid_R", "knee_R", "shin_mid_R", "ankle_R", "heel_R", "toe_R", "ball_R", "toe_tip_R",
]
const HEAD_JOINT_NAMES: Array[String] = [
	"head", "head_top", "chin", "eye_L", "eye_R", "nose_tip", "mouth", "ear_L", "ear_R", "head_side_L", "head_side_R",
]

var current_dir := "down"
var show_safe := false
var show_skeleton := false
var show_anchors := false
var show_bbox := false
var bg_mode := "paper"  # paper / dark
var textures: Dictionary = {}
var spec_info: Dictionary = {}
var _thumb_dirs: Array[String] = ["down", "up", "left", "right"]
# R2 动作预览：anim_textures[dir] = Array[ImageTexture]（6 帧）；为空时退回静态纹理
var anim_textures: Dictionary = {}
var action_id := ""
var action_label := ""
var frame_index := 0
var frame_count := 0
var frame_fps := 8


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	clip_contents = true
	set_process(false)


func set_images(texs: Dictionary) -> void:
	textures = texs.duplicate()
	queue_redraw()


func set_character(spec: Dictionary, pose: Dictionary = {}) -> void:
	var params_raw: Variant = spec.get("params", {})
	if not (params_raw is Dictionary) or (params_raw as Dictionary).is_empty():
		spec_info = {}
	else:
		var params: Dictionary = (params_raw as Dictionary).duplicate(true)
		params["archetype"] = String(spec.get("archetype", ""))
		spec_info = BodyFormula.compute(params, pose)
		spec_info["archetype"] = String(spec.get("archetype", ""))
	queue_redraw()


func set_animation_frames(texs: Dictionary, aid: String, label: String, fps: int = 8, fi: int = 0, total_frames: int = 0) -> void:
	## texs: {dir: Array[Texture2D]}；传空字典 = 回到静态模式
	anim_textures = texs
	action_id = aid
	action_label = label
	frame_fps = fps
	frame_count = total_frames
	if frame_count <= 0 and anim_textures.has("down") and anim_textures["down"] is Array:
		frame_count = (anim_textures["down"] as Array).size()
	frame_index = clampi(fi, 0, maxi(0, frame_count - 1))
	queue_redraw()


func clear_animation_frames() -> void:
	anim_textures = {}
	action_id = ""
	action_label = ""
	frame_count = 0
	frame_index = 0
	queue_redraw()


func set_frame(fi: int) -> void:
	frame_index = clampi(fi, 0, maxi(0, frame_count - 1))
	queue_redraw()


func is_animation_mode() -> bool:
	return not anim_textures.is_empty()


func _display_tex_for(dir: String, use_frame: int = -1) -> Texture2D:
	## 动作模式下取该方向对应帧（默认当前帧）；没有动作帧或切回静态时取静态四向图
	if not anim_textures.is_empty() and anim_textures.has(dir):
		var arr: Variant = anim_textures[dir]
		if arr is Array and not (arr as Array).is_empty():
			var idx: int = frame_index if use_frame < 0 else use_frame
			idx = clampi(idx, 0, (arr as Array).size() - 1)
			var t: Variant = (arr as Array)[idx]
			if t is Texture2D:
				return t as Texture2D
	if use_frame > 0:
		return null
	return textures.get(dir, null) as Texture2D


func set_direction(dir: String) -> void:
	if dir in DIRS:
		current_dir = dir
		queue_redraw()


func set_overlay(which: String, on: bool) -> void:
	match which:
		"safe":
			show_safe = on
		"skeleton":
			show_skeleton = on
		"anchors":
			show_anchors = on
		"bbox":
			show_bbox = on
		"bg":
			bg_mode = "dark" if on else "paper"
	queue_redraw()


func _main_area() -> Rect2:
	var bottom_h := 142.0 if size.y >= 430.0 else 112.0
	return Rect2(10.0, 8.0, maxf(80.0, size.x - 20.0), maxf(80.0, size.y - bottom_h - 14.0))


func _main_rect() -> Rect2:
	var area := _main_area()
	var s := minf(area.size.x / BASE_SIZE.x, area.size.y / BASE_SIZE.y)
	var w := BASE_SIZE.x * s
	var h := BASE_SIZE.y * s
	return Rect2(area.position.x + (area.size.x - w) * 0.5, area.position.y + (area.size.y - h) * 0.5, w, h)


func _thumb_cell_rects() -> Array:
	var bottom_h := 142.0 if size.y >= 430.0 else 112.0
	var y0 := size.y - bottom_h
	var pad := 10.0
	var gap := 8.0
	var cw := (size.x - pad * 2.0 - gap * 3.0) / 4.0
	var out: Array = []
	for i in range(4):
		out.append(Rect2(pad + i * (cw + gap), y0, cw, bottom_h - 10.0))
	return out


func _thumb_image_rect(cell: Rect2) -> Rect2:
	var label_h := 18.0
	var area := Rect2(cell.position.x + 4.0, cell.position.y + 4.0, cell.size.x - 8.0, cell.size.y - label_h - 8.0)
	var s := minf(area.size.x / BASE_SIZE.x, area.size.y / BASE_SIZE.y)
	var w := BASE_SIZE.x * s
	var h := BASE_SIZE.y * s
	return Rect2(area.position.x + (area.size.x - w) * 0.5, area.position.y + (area.size.y - h) * 0.5, w, h)


func _draw() -> void:
	if size.x < 40.0 or size.y < 40.0:
		return
	var dark := bg_mode == "dark"
	var bg_col := Color("#121619") if dark else Color("#e9dfcb")
	var card_col := Color("#192024") if dark else Color("#f4eddc")
	var border_col := Color("#3a464c") if dark else Color("#c9bda4")
	var text_col := Color("#d9d2c2") if dark else Color("#4a4238")
	var muted_col := Color("#8e9a96") if dark else Color("#8c8170")
	draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)
	# 中央预览底板
	var mr := _main_rect()
	var frame := mr.grow(6.0)
	draw_rect(frame, card_col, true)
	draw_rect(frame, border_col, false, 1.5)
	var tex: Texture2D = _display_tex_for(current_dir)
	if tex != null:
		draw_texture_rect(tex, mr, false)
	else:
		var f := ThemeDB.fallback_font
		draw_string(f, mr.position + Vector2(0.0, mr.size.y * 0.5), "点击【随机一个人】生成四向预览", HORIZONTAL_ALIGNMENT_CENTER, mr.size.x, 13, muted_col)
		if _has_any_texture():
			draw_string(f, mr.position + Vector2(0.0, mr.size.y * 0.5 + 18.0), "当前方向帧还在渲染…", HORIZONTAL_ALIGNMENT_CENTER, mr.size.x, 11, muted_col)
	# 顶部角标：当前方向（静态 / 当前动作 + 帧号 + fps）
	var f2 := ThemeDB.fallback_font
	var tag := ""
	if is_animation_mode() and action_id != "":
		tag = "%s · %s · 第 %d/%d 帧 · %dfps" % [String(DIR_LABELS.get(current_dir, current_dir)), action_label, frame_index + 1, maxi(1, frame_count), frame_fps]
		if show_anchors or show_bbox:
			tag += " · 锚点/包围盒为静态基准"
	else:
		tag = "%s · 静态四向（未选动作；R2 不含影子）" % String(DIR_LABELS.get(current_dir, current_dir))
	var tag_w := f2.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 14.0
	draw_rect(Rect2(14.0, 12.0, tag_w, 20.0), Color(0.08, 0.10, 0.11, 0.72), true)
	draw_string(f2, Vector2(21.0, 26.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#f0cf88"))

	if tex != null and not spec_info.is_empty():
		_draw_overlays(mr)

	# 四向缩略图
	var cells := _thumb_cell_rects()
	for i in range(_thumb_dirs.size()):
		var d := _thumb_dirs[i]
		var cell: Rect2 = cells[i]
		var active := d == current_dir
		draw_rect(cell, card_col if not active else (Color("#2c2a21") if dark else Color("#fff7e4")), true)
		draw_rect(cell, UiKit.C_GOLD if active else border_col, false, 2.0 if active else 1.0)
		var ir := _thumb_image_rect(cell)
		# 缩略图：动作模式下用该方向第 0 帧；静态模式用静态四向图
		var t: Texture2D = _display_tex_for(d, 0) if is_animation_mode() else (textures.get(d, null) as Texture2D)
		if t != null:
			draw_texture_rect(t, ir, false)
		var lab := String(DIR_LABELS.get(d, d))
		draw_string(f2, Vector2(cell.position.x, cell.end.y - 5.0), lab, HORIZONTAL_ALIGNMENT_CENTER, cell.size.x, 11, UiKit.C_GOLD_HI if active else text_col)


func _has_any_texture() -> bool:
	return not textures.is_empty() or not anim_textures.is_empty()


func _to_px(rect: Rect2, local: Vector2) -> Vector2:
	var s := rect.size.x / BASE_SIZE.x
	return Vector2(rect.position.x + (ANCHOR.x + local.x) * s, rect.position.y + (ANCHOR.y - local.y) * s)


func _draw_safe_box(mr: Rect2) -> void:
	var p0 := _to_px(mr, Vector2(SAFE_LOCAL.position.x, SAFE_LOCAL.position.y + SAFE_LOCAL.size.y))
	var p1 := _to_px(mr, Vector2(SAFE_LOCAL.end.x, SAFE_LOCAL.position.y))
	var r := Rect2(p0, p1 - p0)
	draw_rect(r, Color(0.95, 0.77, 0.35, 0.75), false, 1.4)


func _draw_metric_bbox(mr: Rect2) -> void:
	var bb := BodyFormula.rough_bbox(spec_info)
	var p0 := _to_px(mr, Vector2(bb.position.x, bb.position.y + bb.size.y))
	var p1 := _to_px(mr, Vector2(bb.position.x + bb.size.x, bb.position.y))
	var r := Rect2(p0, p1 - p0)
	draw_rect(r, Color(0.46, 0.76, 0.88, 0.9), false, 1.4)


func get_posed_skeleton_joints() -> Dictionary:
	## 叠加层用的骨架点：与 CharacterRenderer 同序变换（root 位移 → 头绕颈 → 上身绕髋 + upper_bob），
	## 动作模式下跟着当前帧姿态走；背面不镜像（渲染器只有 left 才 flip_x），左侧由 right 镜像得到。
	if spec_info.is_empty():
		return {}
	var view := "right" if (current_dir == "left" or current_dir == "right") else current_dir
	var sk: Dictionary = BodyFormula.build_skeleton(spec_info, view)
	var js: Dictionary = (sk.get("joints", {}) as Dictionary).duplicate(true)
	var pose_raw: Variant = spec_info.get("pose", {})
	var pose: Dictionary = pose_raw if pose_raw is Dictionary else {}
	var root_off := Vector2(float(pose.get("root_x", 0.0)), BodyFormula.ground_dy_for(spec_info, view))
	# build_skeleton 的躯干/手臂点已含 root_off，腿脚点没有；渲染器在根变换统一加，所以这里给腿脚补上
	for k in LEG_JOINT_NAMES:
		if js.has(k):
			js[k] = (js[k] as Vector2) + root_off
	var head_rad := deg_to_rad(float(pose.get("head_rot_deg", 0.0)))
	if absf(head_rad) > 0.000001:
		var hp := Vector2(0.0, float(spec_info["y_shoulder_base"])) + root_off
		for k in HEAD_JOINT_NAMES:
			if js.has(k):
				js[k] = hp + ((js[k] as Vector2) - hp).rotated(head_rad)
	var torso_rad := deg_to_rad(float(pose.get("torso_rot_deg", 0.0)))
	var bob := Vector2(0.0, float(pose.get("upper_bob", 0.0)))
	if absf(torso_rad) > 0.000001 or absf(bob.y) > 0.000001:
		var pivot := Vector2(0.0, float(spec_info["y_hip"])) + root_off
		for k in js.keys():
			if k == "root" or k in LEG_JOINT_NAMES:
				continue
			var v: Vector2 = js[k]
			if absf(torso_rad) > 0.000001:
				v = pivot + (v - pivot).rotated(torso_rad)
			js[k] = v + bob
	if current_dir == "left":
		for k in js.keys():
			var v2: Vector2 = js[k]
			js[k] = Vector2(-v2.x, v2.y)
	return js


func _draw_skeleton(mr: Rect2) -> void:
	var joints: Dictionary = get_posed_skeleton_joints()
	if joints.is_empty():
		return
	var col := Color(0.36, 0.86, 0.88, 0.95)
	var pairs: Array = [
		["root", "pelvis"], ["pelvis", "spine"], ["spine", "chest"], ["chest", "neck"], ["neck", "head"], ["head", "head_top"],
		["neck", "shoulder_L"], ["neck", "shoulder_R"],
		["shoulder_L", "elbow_L"], ["elbow_L", "wrist_L"], ["shoulder_R", "elbow_R"], ["elbow_R", "wrist_R"],
		["pelvis", "hip_L"], ["pelvis", "hip_R"],
		["hip_L", "knee_L"], ["knee_L", "ankle_L"], ["hip_R", "knee_R"], ["knee_R", "ankle_R"],
	]
	for pair in pairs:
		if joints.has(pair[0]) and joints.has(pair[1]):
			var a := _to_px(mr, joints[pair[0]])
			var b := _to_px(mr, joints[pair[1]])
			draw_line(a, b, col, 1.8, true)
	for jn in ["pelvis", "chest", "neck", "head", "wrist_L", "wrist_R", "knee_L", "knee_R", "ankle_L", "ankle_R"]:
		if joints.has(jn):
			draw_circle(_to_px(mr, joints[jn]), 2.6, col)


func _draw_anchors(mr: Rect2) -> void:
	var view := "right" if (current_dir == "left" or current_dir == "right") else "down"
	var a: Dictionary = BodyFormula.shadow_anchors(spec_info, view)
	var flip := current_dir == "left"
	var l: Vector2 = a["left"]
	var r: Vector2 = a["right"]
	var m: Vector2 = a["mid"]
	if flip:
		l = Vector2(-l.x, l.y)
		r = Vector2(-r.x, r.y)
		m = Vector2(-m.x, m.y)
	var col := Color(0.95, 0.45, 0.78, 0.95)
	var pl := _to_px(mr, l)
	var pr := _to_px(mr, r)
	var pm := _to_px(mr, m)
	draw_line(pl, pr, col, 1.6, true)
	draw_circle(pl, 3.0, col)
	draw_circle(pr, 3.0, col)
	draw_circle(pm, 3.2, Color(0.95, 0.77, 0.35, 0.95))


func _draw_overlays(mr: Rect2) -> void:
	if show_safe:
		_draw_safe_box(mr)
	if show_bbox:
		_draw_metric_bbox(mr)
	if show_skeleton:
		_draw_skeleton(mr)
	if show_anchors:
		_draw_anchors(mr)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			# 动作模式下：点中央大图 = 单步切到下一帧（暂停时方便逐帧看动作）
			if is_animation_mode() and _main_rect().has_point(mb.position):
				frame_advance_requested.emit(current_dir)
				accept_event()
				return
			var cells := _thumb_cell_rects()
			for i in range(cells.size()):
				if (cells[i] as Rect2).has_point(mb.position):
					var d := _thumb_dirs[i]
					if d != current_dir:
						current_dir = d
						queue_redraw()
						direction_selected.emit(d)
					accept_event()
					return
	elif event is InputEventKey:
		var k: InputEventKey = event
		if k.pressed and not k.echo:
			var idx := DIRS.find(current_dir)
			if k.keycode == KEY_LEFT or k.keycode == KEY_A:
				_set_dir_i((idx + 3) % 4)
				accept_event()
			elif k.keycode == KEY_RIGHT or k.keycode == KEY_D:
				_set_dir_i((idx + 1) % 4)
				accept_event()


func _set_dir_i(i: int) -> void:
	var d := DIRS[i]
	if d != current_dir:
		current_dir = d
		queue_redraw()
		direction_selected.emit(d)