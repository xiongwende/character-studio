extends RefCounted
## 随机人物工坊 R2 · 四向动作帧导出器
## 把某个动作按 4 方向 × 6 帧 @8fps 渲染并落盘：
##   frames/<dir>/000..005.png（单帧透明底）
##   sheets/<dir>.png（横条 6 帧）、sheets/all_directions.png（4 行 × 6 列总表）
##   preview.png（宣纸底联系表）
##   <action>.tres（Godot SpriteFrames，动画名 <action>_<dir>，AtlasTexture 指向 sheets/<dir>.png）
##   <action>_preview.tscn（Node2D + AnimatedSprite2D，脚底锚点对齐原点）
##   frames_meta.json（帧区域/时长/锚点/指纹等机器可读元数据）
## 只写插件导出目录（默认 build/stage_studio/exports/paperdoll/...），不改游戏源码与旧 NPC 素材。

const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const Guard := preload("res://addons/character_studio/paperdoll/formula/guard.gd")
const CharacterRenderer := preload("res://addons/character_studio/paperdoll/render/character_renderer.gd")
const PoseLibrary := preload("res://addons/character_studio/paperdoll/motion/pose_library.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const CtexWriter := preload("res://addons/character_studio/core/ctex_writer.gd")

const DIRS: Array[String] = ["down", "up", "left", "right"]
const CELL_W := 192
const CELL_H := 288
const ANCHOR_X := 96
const ANCHOR_Y := 270
const PAPER_COLOR := Color("#efe6d2")


static func character_export_dir(spec: Dictionary) -> String:
	## 与静态预览共用同一个角色目录：pd_<archetype>_<hash8>
	var h := CharacterSpec.state_hash(spec)
	var arch := String(spec.get("archetype", "character"))
	return CsPaths.PAPERDOLL_EXPORTS_DIR.path_join("pd_%s_%s" % [arch, h.substr(0, 8)])


static func action_export_dir(spec: Dictionary, action_id: String, options: Dictionary = {}) -> String:
	var base := String(options.get("base_dir", ""))
	if base == "":
		base = character_export_dir(spec)
	return base.path_join("animation").path_join(action_id)


static func export_action(spec: Dictionary, action_id: String, options: Dictionary = {}) -> Dictionary:
	## 返回 {ok, error, dir, files, tres_res, tscn_res, meta, anim_names}
	var action: Dictionary = PoseLibrary.get_action(action_id)
	if action.is_empty():
		return {"ok": false, "error": "未知动作：%s（可用：%s）" % [action_id, ", ".join(PoseLibrary.action_ids())], "dir": "", "files": []}
	if spec.is_empty():
		return {"ok": false, "error": "角色数据为空", "dir": "", "files": []}
	var strict := Guard.validate(spec)
	if not bool(strict.get("strict_ok", false)):
		return {"ok": false, "error": "角色未通过严格校验：%s" % Guard.first_error(strict), "dir": "", "files": []}
	var scale := clampi(int(options.get("scale", 1)), 1, 4)
	var ss := clampi(int(options.get("supersample", 2)), 1, 3)
	var frames := int(action["frames"])
	var fps := int(action["fps"])
	var loop := bool(action["loop"])
	var cell_w := CELL_W * scale
	var cell_h := CELL_H * scale
	var dir := action_export_dir(spec, action_id, options)
	var dir_abs := CsPaths.abs_path(dir)
	var dir_preexisted := DirAccess.dir_exists_absolute(dir_abs)
	var err := DirAccess.make_dir_recursive_absolute(dir_abs)
	if err != OK and err != ERR_ALREADY_EXISTS:
		return {"ok": false, "error": "建不了导出目录：%s（错误码 %d）" % [dir, err], "dir": dir, "files": []}
	var files: Array[String] = []
	var frame_meta: Dictionary = {}
	# 1) 逐方向逐帧渲染
	for d in DIRS:
		var frames_dir := dir.path_join("frames").path_join(d)
		var fd_abs := CsPaths.abs_path(frames_dir)
		var e0 := DirAccess.make_dir_recursive_absolute(fd_abs)
		if e0 != OK and e0 != ERR_ALREADY_EXISTS:
			return _export_fail(dir, dir_abs, dir_preexisted, "建不了帧目录：%s" % frames_dir)
		var list: Array = []
		for i in range(frames):
			var img: Image = CharacterRenderer.render(spec, d, {"scale": scale, "supersample": ss, "action": action_id, "frame": i})
			if img == null or img.is_empty() or img.get_width() != cell_w or img.get_height() != cell_h:
				return _export_fail(dir, dir_abs, dir_preexisted, "第 %s 向第 %d 帧渲染尺寸异常" % [d, i])
			var p_abs := fd_abs.path_join("%03d.png" % i)
			if img.save_png(p_abs) != OK:
				return _export_fail(dir, dir_abs, dir_preexisted, "写帧失败：%s" % p_abs)
			list.append("%03d.png" % i)
			files.append(frames_dir.path_join("%03d.png" % i))
		frame_meta[d] = list
	# 2) 精灵表（每方向横条 + 四向总表）+ SpriteFrames 纹理落盘（ctex）
	var sheets_dir := dir.path_join("sheets")
	var sheets_abs := CsPaths.abs_path(sheets_dir)
	var e1 := DirAccess.make_dir_recursive_absolute(sheets_abs)
	if e1 != OK and e1 != ERR_ALREADY_EXISTS:
		return _export_fail(dir, dir_abs, dir_preexisted, "建不了精灵表目录：%s" % sheets_dir)
	var all_sheet := Image.create(cell_w * frames, cell_h * DIRS.size(), false, Image.FORMAT_RGBA8)
	all_sheet.fill(Color(0, 0, 0, 0))
	var all_paper := Image.create(cell_w * frames, cell_h * DIRS.size(), false, Image.FORMAT_RGBA8)
	all_paper.fill(PAPER_COLOR)
	for row in range(DIRS.size()):
		var d2 := DIRS[row]
		var strip := Image.create(cell_w * frames, cell_h, false, Image.FORMAT_RGBA8)
		strip.fill(Color(0, 0, 0, 0))
		var fd2 := CsPaths.abs_path(dir.path_join("frames").path_join(d2))
		for i2 in range(frames):
			var one := Image.load_from_file(fd2.path_join("%03d.png" % i2))
			if one == null or one.is_empty():
				return _export_fail(dir, dir_abs, dir_preexisted, "回读帧失败：%s/%03d.png" % [d2, i2])
			if one.get_format() != Image.FORMAT_RGBA8:
				one.convert(Image.FORMAT_RGBA8)
			strip.blit_rect(one, Rect2i(0, 0, cell_w, cell_h), Vector2i(i2 * cell_w, 0))
			all_sheet.blit_rect(one, Rect2i(0, 0, cell_w, cell_h), Vector2i(i2 * cell_w, row * cell_h))
			all_paper.blend_rect(one, Rect2i(0, 0, cell_w, cell_h), Vector2i(i2 * cell_w, row * cell_h))
		var sheet_res := sheets_dir.path_join("%s.png" % d2)
		var wr := CtexWriter.write_lossless_png(strip, sheet_res)
		if not bool(wr.get("ok", false)):
			return _export_fail(dir, dir_abs, dir_preexisted, "写精灵表/纹理失败：%s" % String(wr.get("error", "")))
		files.append(sheet_res)
	files.append(sheets_dir.path_join("all_directions.png"))
	if all_sheet.save_png(CsPaths.abs_path(sheets_dir.path_join("all_directions.png"))) != OK:
		return _export_fail(dir, dir_abs, dir_preexisted, "写四向总表失败")
	files.append(dir.path_join("preview.png"))
	# 宣纸底联系表加行分隔细线，便于肉眼分辨方向行
	for row2 in range(1, DIRS.size()):
		var ly := row2 * cell_h
		for x in range(all_paper.get_width()):
			all_paper.set_pixel(x, ly, PAPER_COLOR.darkened(0.25))
	if all_paper.save_png(CsPaths.abs_path(dir.path_join("preview.png"))) != OK:
		return _export_fail(dir, dir_abs, dir_preexisted, "写 preview.png 失败")
	# 3) SpriteFrames .tres + 预览 .tscn
	var built := build_sprite_frames_text(dir, action_id, frames, fps, loop, cell_w, cell_h)
	if not bool(built.get("ok", false)):
		return _export_fail(dir, dir_abs, dir_preexisted, String(built.get("error", "生成 SpriteFrames 失败")))
	var tres_res := dir.path_join("%s.tres" % action_id)
	var ft := FileAccess.open(CsPaths.abs_path(tres_res), FileAccess.WRITE)
	if ft == null:
		return _export_fail(dir, dir_abs, dir_preexisted, "写不了 %s" % tres_res)
	ft.store_string(String(built["tres_text"]))
	ft.close()
	files.append(tres_res)
	var tscn_res := dir.path_join("%s_preview.tscn" % action_id)
	var fn := FileAccess.open(CsPaths.abs_path(tscn_res), FileAccess.WRITE)
	if fn == null:
		return _export_fail(dir, dir_abs, dir_preexisted, "写不了 %s" % tscn_res)
	fn.store_string(String(built["tscn_text"]))
	fn.close()
	files.append(tscn_res)
	# 4) character_spec.json + frames_meta.json
	var spec_res := dir.path_join("character_spec.json")
	var fs := FileAccess.open(CsPaths.abs_path(spec_res), FileAccess.WRITE)
	if fs == null:
		return _export_fail(dir, dir_abs, dir_preexisted, "写不了 %s" % spec_res)
	fs.store_string(CharacterSpec.to_json(spec))
	fs.close()
	files.append(spec_res)
	var h := CharacterSpec.state_hash(spec)
	var meta := {
		"format": "character_studio_paperdoll_frames_v2",
		"r_version": "R2",
		"action": action_id,
		"action_label": String(action.get("label", action_id)),
		"action_desc": String(action.get("desc", "")),
		"category": String(action.get("category", "")),
		"archetype": String(spec.get("archetype", "")),
		"seed": int(spec.get("seed", 0)),
		"batch_index": int(spec.get("batch_index", 0)),
		"state_hash": h,
		"directions": DIRS.duplicate(),
		"frames": frames,
		"fps": fps,
		"loop": loop,
		"frame_durations": _frame_durations(frames, fps),
		"cell": [cell_w, cell_h],
		"base_cell": [CELL_W, CELL_H],
		"scale": scale,
		"supersample": ss,
		"anchor": [ANCHOR_X * scale, ANCHOR_Y * scale],
		"anchor_note": "脚底锚点在单格中的像素位置；预览场景已把该点对齐到 Node2D 原点",
		"sheets": {},
		"frames_files": frame_meta,
		"sprite_frames": tres_res,
		"preview_scene": tscn_res,
		"preview_png": dir.path_join("preview.png"),
		"anim_names": built.get("anim_names", []),
	}
	var sheets_meta := {}
	for d3 in DIRS:
		var regions: Array = []
		var durations: Array = []
		for i3 in range(frames):
			regions.append([i3 * cell_w, 0, cell_w, cell_h])
			durations.append(1.0 / float(maxi(fps, 1)))
		sheets_meta[d3] = {
			"sheet": sheets_dir.path_join("%s.png" % d3),
			"animation": "%s_%s" % [action_id, d3],
			"regions": regions,
			"frame_durations": durations,
		}
	meta["sheets"] = sheets_meta
	var meta_res := dir.path_join("frames_meta.json")
	var fm := FileAccess.open(CsPaths.abs_path(meta_res), FileAccess.WRITE)
	if fm == null:
		return _export_fail(dir, dir_abs, dir_preexisted, "写不了 frames_meta.json")
	fm.store_string(JSON.stringify(meta, "  "))
	fm.close()
	files.append(meta_res)
	return {
		"ok": true, "error": "", "dir": dir, "files": files,
		"tres_res": tres_res, "tscn_res": tscn_res, "meta": meta,
		"anim_names": built.get("anim_names", []),
	}


static func export_all_actions(spec: Dictionary, options: Dictionary = {}) -> Dictionary:
	## 逐个导出全部 7 个动作并汇总 done / failed（某个动作失败也会继续导出其余动作）
	var done: Array = []
	var failed: Array = []
	var base_dir := String(options.get("base_dir", ""))
	if base_dir == "":
		base_dir = character_export_dir(spec)
	for aid in PoseLibrary.action_ids():
		var r := export_action(spec, String(aid), options)
		if bool(r.get("ok", false)):
			done.append({"action": aid, "dir": r["dir"], "files": (r["files"] as Array).size()})
		else:
			failed.append({"action": aid, "error": r.get("error", "")})
	return {"ok": failed.is_empty(), "done": done, "failed": failed, "base_dir": base_dir}


static func _export_fail(dir_res: String, dir_abs: String, dir_preexisted: bool, msg: String) -> Dictionary:
	## 本次新建的导出目录在失败时整目录清掉，避免留下“半套帧”；覆盖已有目录时保留原有文件，仅报错
	if not dir_preexisted and DirAccess.dir_exists_absolute(dir_abs):
		_rmtree_abs(dir_abs)
	return {"ok": false, "error": msg, "dir": dir_res, "files": []}


static func _rmtree_abs(abs_path: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_path):
		return
	var d := DirAccess.open(abs_path)
	if d == null:
		return
	d.list_dir_begin()
	var nm := d.get_next()
	while nm != "":
		var p := abs_path.path_join(nm)
		if d.current_is_dir():
			_rmtree_abs(p)
		else:
			DirAccess.remove_absolute(p)
		nm = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs_path)


static func _frame_durations(frames: int, fps: int) -> Array:
	var out: Array = []
	var dur := 1.0 / float(maxi(fps, 1))
	for i in range(frames):
		out.append(dur)
	return out


static func build_sprite_frames_text(dir: String, action_id: String, frames: int, fps: int, loop: bool, cell_w: int, cell_h: int) -> Dictionary:
	## 生成 SpriteFrames(.tres) 与预览场景(.tscn) 文本；AtlasTexture 指向同目录 sheets/<dir>.png
	var ext_lines: Array[String] = []
	var sub_lines: Array[String] = []
	var anim_blocks: Array[String] = []
	var anim_names: Array = []
	for d in DIRS:
		ext_lines.append("[ext_resource type=\"Texture2D\" path=\"%s\" id=\"1_atlas_%s\"]" % [dir.path_join("sheets").path_join("%s.png" % d), d])
	for d2 in DIRS:
		var anim_name := "%s_%s" % [action_id, d2]
		anim_names.append(anim_name)
		var frame_entries: Array[String] = []
		for i in range(frames):
			var sid := "AtlasTexture_%s_%s_%d" % [d2, action_id, i]
			var rx := i * cell_w
			sub_lines.append("[sub_resource type=\"AtlasTexture\" id=\"%s\"]\natlas = ExtResource(\"1_atlas_%s\")\nregion = Rect2(%d, 0, %d, %d)\nfilter_clip = true" % [sid, d2, rx, cell_w, cell_h])
			frame_entries.append("{\"duration\": 1.0, \"texture\": SubResource(\"%s\")}" % sid)
		anim_blocks.append("{\n\"frames\": [%s],\n\"loop\": %s,\n\"name\": &\"%s\",\n\"speed\": %.1f\n}" % [",\n".join(frame_entries), "true" if loop else "false", anim_name, float(fps)])
	if ext_lines.is_empty() or sub_lines.is_empty():
		return {"ok": false, "error": "没有可写的动画帧"}
	var load_steps := ext_lines.size() + sub_lines.size() + 1
	var tres_text := "[gd_resource type=\"SpriteFrames\" load_steps=%d format=3]\n\n%s\n\n%s\n\n[resource]\nanimations = [%s]\n" % [
		load_steps, "\n".join(ext_lines), "\n\n".join(sub_lines), ",\n".join(anim_blocks)
	]
	var first_anim := "%s_down" % action_id
	# 预览场景：脚底锚点（单格 96*scale, 270*scale）对齐到根节点原点
	var tscn_text := "[gd_scene load_steps=2 format=3]\n\n[ext_resource type=\"SpriteFrames\" path=\"%s\" id=\"1_sf\"]\n\n[node name=\"PaperdollActionPreview\" type=\"Node2D\"]\n\n[node name=\"AnimatedSprite2D\" type=\"AnimatedSprite2D\" parent=\".\"]\nposition = Vector2(%d, %d)\ncentered = false\nsprite_frames = ExtResource(\"1_sf\")\nanimation = &\"%s\"\nautoplay = \"%s\"\n" % [
		dir.path_join("%s.tres" % action_id), -ANCHOR_X * cell_w / CELL_W, -ANCHOR_Y * cell_h / CELL_H, first_anim, first_anim
	]
	return {"ok": true, "tres_text": tres_text, "tscn_text": tscn_text, "anim_names": anim_names}