extends RefCounted
## 随机人物工坊 R2 · 四向动作帧导出器（v2.9：帧率预设 / 多页图集 / 独立影子 / 统一元数据）
## 默认 classic_8（4 向 × 6 帧 @8fps）输出与 v2.8.2 完全一致：
##   frames/<dir>/000..005.png、sheets/<dir>.png、sheets/all_directions.png、preview.png、
##   <action>.tres、<action>_preview.tscn、character_spec.json、frames_meta.json。
## v2.9 新选项：preset/fps/frames、scale 1..6、style_preset、expression、shadow=true、max_atlas_edge。
## 单页超过 8192 时自动按方向/帧段拆页，并写入 atlas_manifest 供 SpriteFrames 与运行时使用。

const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const Guard := preload("res://addons/character_studio/paperdoll/formula/guard.gd")
const CharacterRenderer := preload("res://addons/character_studio/paperdoll/render/character_renderer.gd")
const PoseLibrary := preload("res://addons/character_studio/paperdoll/motion/pose_library.gd")
const ShadowRenderer := preload("res://addons/character_studio/paperdoll/shadow/shadow_renderer.gd")
const ShadowSpec := preload("res://addons/character_studio/paperdoll/shadow/shadow_spec.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const CtexWriter := preload("res://addons/character_studio/core/ctex_writer.gd")

const DIRS: Array[String] = ["down", "up", "left", "right"]
const CELL_W := 192
const CELL_H := 288
const ANCHOR_X := 96
const ANCHOR_Y := 270
const PAPER_COLOR := Color("#efe6d2")
const MAX_ATLAS_EDGE := 8192
const GENERATOR_VERSION := "2.9.0"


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


static func preflight(spec: Dictionary, action_id: String, options: Dictionary = {}) -> Dictionary:
	## 导出前预检：返回 {ok, warnings, blocks, timing, cell, pages_per_dir, max_per_page}
	var warnings: Array = []
	var blocks: Array = []
	var action: Dictionary = PoseLibrary.get_action(action_id)
	if action.is_empty():
		blocks.append("未知动作：%s" % action_id)
	if spec.is_empty():
		blocks.append("角色数据为空")
	var timing := PoseLibrary.resolve_timing(action_id, options)
	for w in timing.get("warnings", []):
		warnings.append(String(w))
	var scale := clampi(int(options.get("scale", 1)), 1, 6)
	var cell_w := CELL_W * scale
	var cell_h := CELL_H * scale
	var max_edge := clampi(int(options.get("max_atlas_edge", MAX_ATLAS_EDGE)), 512, MAX_ATLAS_EDGE)
	if cell_w > max_edge or cell_h > max_edge:
		blocks.append("单格 %d×%d 超过图集边长上限 %d" % [cell_w, cell_h, max_edge])
	var frames := int(timing["frames"])
	var per_page := maxi(1, int(floor(float(max_edge) / float(maxi(cell_w, 1)))))
	var pages := int(ceil(float(frames) / float(maxi(per_page, 1))))
	if pages > 1:
		warnings.append("单页最多 %d 帧，共 %d 帧将自动拆成 %d 页图集" % [per_page, frames, pages])
	var est_w := mini(cell_w * frames, max_edge)
	var est_h := mini(cell_h * DIRS.size(), max_edge)
	return {
		"ok": blocks.is_empty(), "warnings": warnings, "blocks": blocks, "timing": timing,
		"cell": [cell_w, cell_h], "pages_per_dir": pages, "max_frames_per_page": per_page,
		"est_atlas": [est_w, est_h], "cell_count": frames * DIRS.size(),
	}


static func export_action(spec: Dictionary, action_id: String, options: Dictionary = {}) -> Dictionary:
	## 返回 {ok, error, dir, files, tres_res, tscn_res, meta, anim_names, preflight}
	var action: Dictionary = PoseLibrary.get_action(action_id)
	if action.is_empty():
		return _fail_pre("未知动作：%s（可用：%s）" % [action_id, ", ".join(PoseLibrary.action_ids())])
	if spec.is_empty():
		return _fail_pre("角色数据为空")
	var strict := Guard.validate(spec)
	if not bool(strict.get("strict_ok", false)):
		return _fail_pre("角色未通过严格校验：%s" % Guard.first_error(strict))
	var pre := preflight(spec, action_id, options)
	if not bool(pre.get("ok", false)):
		return {"ok": false, "error": "导出预检未通过：%s" % String((pre["blocks"] as Array)[0]), "dir": "", "files": [], "preflight": pre}
	var timing: Dictionary = pre["timing"]
	var frames := int(timing["frames"])
	var fps := int(timing["fps"])
	var preset_name := String(timing["preset"])
	var warnings: Array = (pre["warnings"] as Array).duplicate()
	var loop := bool(action["loop"])
	var scale := clampi(int(options.get("scale", 1)), 1, 6)
	var ss := clampi(int(options.get("supersample", 2)), 1, 3)
	var max_edge := clampi(int(options.get("max_atlas_edge", MAX_ATLAS_EDGE)), 512, MAX_ATLAS_EDGE)
	var max_frames_page := int(pre["max_frames_per_page"])
	var pages_per_dir := int(pre["pages_per_dir"])
	var cell_w := CELL_W * scale
	var cell_h := CELL_H * scale
	# 风格 / 表情：默认 xuanzhi、无表情，确保旧输出不变
	var rend_raw: Variant = spec.get("render", {})
	var style_preset := String(options.get("style_preset", (rend_raw as Dictionary).get("style_preset", "xuanzhi") if rend_raw is Dictionary else "xuanzhi"))
	var expression := String(options.get("expression", ""))
	var want_shadow := bool(options.get("shadow", false))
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
			return _export_fail(dir, dir_abs, dir_preexisted, "建不了帧目录：%s" % frames_dir, pre)
		var list: Array = []
		for i in range(frames):
			var ropts := {"scale": scale, "supersample": ss, "action": action_id, "frame": i, "frames": frames}
			if style_preset != "" and style_preset != "xuanzhi":
				ropts["style_preset"] = style_preset
			if expression != "":
				ropts["expression"] = expression
			var img: Image = CharacterRenderer.render(spec, d, ropts)
			if img == null or img.is_empty() or img.get_width() != cell_w or img.get_height() != cell_h:
				return _export_fail(dir, dir_abs, dir_preexisted, "第 %s 向第 %d 帧渲染尺寸异常" % [d, i], pre)
			var p_abs := fd_abs.path_join("%03d.png" % i)
			if _save_png_safe(img, p_abs) != OK:
				return _export_fail(dir, dir_abs, dir_preexisted, "写帧失败：%s" % p_abs, pre)
			list.append("%03d.png" % i)
			files.append(frames_dir.path_join("%03d.png" % i))
		frame_meta[d] = list
	# 2) 精灵表（单页沿用旧文件名；超限自动拆页）+ 四向总表 / 宣纸联系表
	var sheets_dir := dir.path_join("sheets")
	var sheets_abs := CsPaths.abs_path(sheets_dir)
	var e1 := DirAccess.make_dir_recursive_absolute(sheets_abs)
	if e1 != OK and e1 != ERR_ALREADY_EXISTS:
		return _export_fail(dir, dir_abs, dir_preexisted, "建不了精灵表目录：%s" % sheets_dir, pre)
	var page_map: Dictionary = {}
	var atlas_manifest: Array = []
	for d2 in DIRS:
		var pd := _build_dir_pages(dir, sheets_dir, d2, frames, cell_w, cell_h, max_frames_page, files, dir_abs, dir_preexisted)
		if not bool(pd.get("ok", true)):
			return _export_fail(dir, dir_abs, dir_preexisted, String(pd.get("error", "写精灵表失败")), pre)
		page_map[d2] = pd["pages"]
		for pinfo in (pd["pages"] as Array):
			atlas_manifest.append({
				"direction": d2, "page": int(pinfo["page"]), "file": String(pinfo["file"]),
				"frame_start": int(pinfo["frame_start"]), "frame_end": int(pinfo["frame_end"]),
				"size": pinfo["size"], "regions": pinfo["regions"],
			})
	# 四向总表与预览：能单页装下时保持旧文件名；否则按帧段拆页
	var combined_paths := _build_combined_and_preview(dir, sheets_dir, frames, cell_w, cell_h, max_frames_page, files, dir_abs, dir_preexisted)
	if not bool(combined_paths.get("ok", true)):
		return _export_fail(dir, dir_abs, dir_preexisted, String(combined_paths.get("error", "写四向总表失败")), pre)
	# 2.5) 独立影子（开启时导出，不混进角色身体帧）
	var shadow_pages_meta: Dictionary = {}
	if want_shadow:
		var sh_dir := dir.path_join("shadow")
		var sh_abs := CsPaths.abs_path(sh_dir)
		var es := DirAccess.make_dir_recursive_absolute(sh_abs)
		if es != OK and es != ERR_ALREADY_EXISTS:
			return _export_fail(dir, dir_abs, dir_preexisted, "建不了影子目录：%s" % sh_dir, pre)
		for dsh in DIRS:
			var sh_pages: Array = []
			var pcount := int(ceil(float(frames) / float(maxi(max_frames_page, 1))))
			for pg in range(pcount):
				var fs_idx := pg * max_frames_page
				var fe_idx := mini(frames, fs_idx + max_frames_page)
				var pcnt := fe_idx - fs_idx
				var strip := Image.create(cell_w * pcnt, cell_h, false, Image.FORMAT_RGBA8)
				strip.fill(Color(0, 0, 0, 0))
				var regions: Array = []
				for k in range(pcnt):
					var fi := fs_idx + k
					var simg: Image = ShadowRenderer.render_shadow(spec, dsh, {"scale": scale, "action": action_id, "frame": fi, "frames": frames})
					if simg != null and not simg.is_empty():
						strip.blit_rect(simg, Rect2i(0, 0, cell_w, cell_h), Vector2i(k * cell_w, 0))
					regions.append([k * cell_w, 0, cell_w, cell_h])
				var sfname := ("%s.png" % dsh) if pcount == 1 else ("%s_p%02d.png" % [dsh, pg + 1])
				var sres := sh_dir.path_join(sfname)
				if strip.save_png(CsPaths.abs_path(sres)) != OK:
					return _export_fail(dir, dir_abs, dir_preexisted, "写影子图失败：%s" % sres, pre)
				files.append(sres)
				sh_pages.append({"page": pg + 1, "file": sres, "frame_start": fs_idx, "frame_end": fe_idx - 1, "size": [strip.get_width(), strip.get_height()], "regions": regions})
			shadow_pages_meta[dsh] = sh_pages
	# 3) SpriteFrames .tres + 预览 .tscn
	var built := build_sprite_frames_text(dir, action_id, frames, fps, loop, cell_w, cell_h, page_map)
	if not bool(built.get("ok", false)):
		return _export_fail(dir, dir_abs, dir_preexisted, String(built.get("error", "生成 SpriteFrames 失败")), pre)
	var tres_res := dir.path_join("%s.tres" % action_id)
	var ft := FileAccess.open(CsPaths.abs_path(tres_res), FileAccess.WRITE)
	if ft == null:
		return _export_fail(dir, dir_abs, dir_preexisted, "写不了 %s" % tres_res, pre)
	ft.store_string(String(built["tres_text"]))
	ft.close()
	files.append(tres_res)
	var tscn_res := dir.path_join("%s_preview.tscn" % action_id)
	var fn := FileAccess.open(CsPaths.abs_path(tscn_res), FileAccess.WRITE)
	if fn == null:
		return _export_fail(dir, dir_abs, dir_preexisted, "写不了 %s" % tscn_res, pre)
	fn.store_string(String(built["tscn_text"]))
	fn.close()
	files.append(tscn_res)
	# 4) character_spec.json + frames_meta.json
	var spec_res := dir.path_join("character_spec.json")
	var fs := FileAccess.open(CsPaths.abs_path(spec_res), FileAccess.WRITE)
	if fs == null:
		return _export_fail(dir, dir_abs, dir_preexisted, "写不了 %s" % spec_res, pre)
	fs.store_string(CharacterSpec.to_json(spec))
	fs.close()
	files.append(spec_res)
	var h := CharacterSpec.state_hash(spec)
	var sheets_meta := {}
	var durations := _frame_durations(frames, fps)
	for d3 in DIRS:
		var pgs: Array = page_map[d3]
		var flat_regions: Array = []
		for pinfo2 in pgs:
			for reg in (pinfo2["regions"] as Array):
				flat_regions.append(reg)
		sheets_meta[d3] = {
			"sheet": String((pgs[0] as Dictionary)["file"]),
			"animation": "%s_%s" % [action_id, d3],
			"regions": flat_regions,
			"frame_durations": durations,
			"pages": pgs,
		}
	var shadow_info := {
		"enabled": want_shadow,
		"export_separate": want_shadow,
		"spec": ShadowSpec.resolve(spec, action_id, 0, frames),
		"pages": shadow_pages_meta,
	}
	var world_meta := _world_meta(spec, scale)
	var meta := {
		"format": "character_studio_paperdoll_frames_v2",
		"r_version": "R2",
		"schema_version": 3,
		"generator_version": GENERATOR_VERSION,
		"action": action_id,
		"action_label": String(action.get("label", action_id)),
		"action_desc": String(action.get("desc", "")),
		"category": String(action.get("category", "")),
		"archetype": String(spec.get("archetype", "")),
		"seed": int(spec.get("seed", 0)),
		"batch_index": int(spec.get("batch_index", 0)),
		"state_hash": h,
		"spec_hash": CharacterSpec.spec_hash(spec),
		"character_id": String(CharacterSpec.normalize(spec).get("character_id", "")),
		"directions": DIRS.duplicate(),
		"frames": frames,
		"fps": fps,
		"preset": preset_name,
		"duration": float(frames) / float(maxi(fps, 1)),
		"loop": loop,
		"root_motion": String(options.get("root_motion", "in_place")),
		"frame_durations": durations,
		"cell": [cell_w, cell_h],
		"base_cell": [CELL_W, CELL_H],
		"scale": scale,
		"supersample": ss,
		"style_preset": style_preset if style_preset != "" else "xuanzhi",
		"expression": expression if expression != "" else "neutral",
		"anchor": [ANCHOR_X * scale, ANCHOR_Y * scale],
		"ground_y": ANCHOR_Y * scale,
		"anchor_note": "脚底锚点在单格中的像素位置；预览场景已把该点对齐到 Node2D 原点",
		"atlas_edge_limit": max_edge,
		"atlas_pages": atlas_manifest,
		"sheets": sheets_meta,
		"frames_files": frame_meta,
		"sprite_frames": tres_res,
		"preview_scene": tscn_res,
		"preview_png": String(combined_paths.get("preview_first", dir.path_join("preview.png"))),
		"preview_pages": combined_paths.get("previews", []),
		"all_directions_pages": combined_paths.get("combined", []),
		"anim_names": built.get("anim_names", []),
		"shadow": shadow_info,
		"world_meta": world_meta,
		"warnings": warnings,
	}
	var meta_res := dir.path_join("frames_meta.json")
	var fm := FileAccess.open(CsPaths.abs_path(meta_res), FileAccess.WRITE)
	if fm == null:
		return _export_fail(dir, dir_abs, dir_preexisted, "写不了 frames_meta.json", pre)
	fm.store_string(JSON.stringify(meta, "  "))
	fm.close()
	files.append(meta_res)
	return {
		"ok": true, "error": "", "dir": dir, "files": files,
		"tres_res": tres_res, "tscn_res": tscn_res, "meta": meta,
		"anim_names": built.get("anim_names", []), "preflight": pre,
	}


static func _save_png_safe(img: Image, path: String) -> Error:
	## 优先 Image.save_png；个别真窗场景下资源系统正在扫描目录导致 save_png 返回失败时，
	## 用 save_png_to_buffer + FileAccess 直接落盘兜底（字节流仍是同一份无损 PNG）。
	var err := img.save_png(path)
	if err == OK:
		return OK
	var buf := img.save_png_to_buffer()
	if buf.is_empty():
		return err
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(buf)
	f.close()
	return OK


static func _fail_pre(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "dir": "", "files": [], "preflight": {}}


static func _build_dir_pages(dir: String, sheets_dir: String, d: String, frames: int, cell_w: int, cell_h: int, max_frames_page: int, files: Array[String], dir_abs: String, dir_preexisted: bool) -> Dictionary:
	var pcount := int(ceil(float(frames) / float(maxi(max_frames_page, 1))))
	var fd_abs := CsPaths.abs_path(dir.path_join("frames").path_join(d))
	var out_pages: Array = []
	for pg in range(pcount):
		var fs_idx := pg * max_frames_page
		var fe_idx := mini(frames, fs_idx + max_frames_page)
		var pcnt := fe_idx - fs_idx
		var strip := Image.create(cell_w * pcnt, cell_h, false, Image.FORMAT_RGBA8)
		strip.fill(Color(0, 0, 0, 0))
		var regions: Array = []
		for k in range(pcnt):
			var one := Image.load_from_file(fd_abs.path_join("%03d.png" % (fs_idx + k)))
			if one == null or one.is_empty():
				return {"ok": false, "error": "回读帧失败：%s/%03d.png" % [d, fs_idx + k]}
			if one.get_format() != Image.FORMAT_RGBA8:
				one.convert(Image.FORMAT_RGBA8)
			strip.blit_rect(one, Rect2i(0, 0, cell_w, cell_h), Vector2i(k * cell_w, 0))
			regions.append([k * cell_w, 0, cell_w, cell_h])
		var sheet_res := sheets_dir.path_join(("%s.png" % d) if pcount == 1 else ("%s_p%02d.png" % [d, pg + 1]))
		var wr := CtexWriter.write_lossless_png(strip, sheet_res)
		if not bool(wr.get("ok", false)):
			return {"ok": false, "error": "写精灵表/纹理失败：%s" % String(wr.get("error", ""))}
		files.append(sheet_res)
		out_pages.append({
			"page": pg + 1, "file": sheet_res, "frame_start": fs_idx, "frame_end": fe_idx - 1,
			"size": [strip.get_width(), strip.get_height()], "regions": regions,
		})
	return {"ok": true, "pages": out_pages}


static func _build_combined_and_preview(dir: String, sheets_dir: String, frames: int, cell_w: int, cell_h: int, max_frames_page: int, files: Array[String], dir_abs: String, dir_preexisted: bool) -> Dictionary:
	var pcount := int(ceil(float(frames) / float(maxi(max_frames_page, 1))))
	var combined_list: Array = []
	var preview_list: Array = []
	for pg in range(pcount):
		var fs_idx := pg * max_frames_page
		var fe_idx := mini(frames, fs_idx + max_frames_page)
		var pcnt := fe_idx - fs_idx
		var all_sheet := Image.create(cell_w * pcnt, cell_h * DIRS.size(), false, Image.FORMAT_RGBA8)
		all_sheet.fill(Color(0, 0, 0, 0))
		var all_paper := Image.create(cell_w * pcnt, cell_h * DIRS.size(), false, Image.FORMAT_RGBA8)
		all_paper.fill(PAPER_COLOR)
		for row in range(DIRS.size()):
			var d2 := DIRS[row]
			var fd2 := CsPaths.abs_path(dir.path_join("frames").path_join(d2))
			for k in range(pcnt):
				var one := Image.load_from_file(fd2.path_join("%03d.png" % (fs_idx + k)))
				if one == null or one.is_empty():
					return {"ok": false, "error": "回读帧失败：%s/%03d.png" % [d2, fs_idx + k]}
				if one.get_format() != Image.FORMAT_RGBA8:
					one.convert(Image.FORMAT_RGBA8)
				all_sheet.blit_rect(one, Rect2i(0, 0, cell_w, cell_h), Vector2i(k * cell_w, row * cell_h))
				all_paper.blend_rect(one, Rect2i(0, 0, cell_w, cell_h), Vector2i(k * cell_w, row * cell_h))
		var suffix := "" if pcount == 1 else "_p%02d" % (pg + 1)
		var comb_res := sheets_dir.path_join("all_directions%s.png" % suffix)
		if _save_png_safe(all_sheet, CsPaths.abs_path(comb_res)) != OK:
			return {"ok": false, "error": "写四向总表失败"}
		files.append(comb_res)
		combined_list.append(comb_res)
		for row2 in range(1, DIRS.size()):
			var ly := row2 * cell_h
			for x in range(all_paper.get_width()):
				all_paper.set_pixel(x, ly, PAPER_COLOR.darkened(0.25))
		var prev_res := dir.path_join(("preview.png" if pcount == 1 else "preview_p%02d.png" % (pg + 1)))
		if _save_png_safe(all_paper, CsPaths.abs_path(prev_res)) != OK:
			return {"ok": false, "error": "写 preview.png 失败"}
		files.append(prev_res)
		preview_list.append(prev_res)
	return {"ok": true, "combined": combined_list, "previews": preview_list, "preview_first": preview_list[0] if preview_list.size() > 0 else dir.path_join("preview.png")}


static func _world_meta(spec: Dictionary, scale: int) -> Dictionary:
	var params: Dictionary = spec.get("params", {}) if spec.get("params", {}) is Dictionary else {}
	var hv: float = clampf(float(params.get("height", 1.0)), 0.55, 1.10)
	var sw: float = clampf(float(params.get("shoulder_width", 1.0)), 0.74, 1.28)
	var hw: float = clampf(float(params.get("hip_width", 1.0)), 0.72, 1.28)
	var lw: float = clampf(float(params.get("leg_width", 1.0)), 0.74, 1.30)
	return {
		"world_height_m": snappedf(1.70 * hv, 0.001),
		"world_height_px": 214.0 * hv * float(scale),
		"ground_anchor": [ANCHOR_X * scale, ANCHOR_Y * scale],
		"foot_radius_px": snappedf(11.0 * lw * float(scale), 0.1),
		"suggested_collision_box_px": [int(round(42.0 * sw * float(scale))), int(round(26.0 * hw * float(scale)))],
		"scale_px_per_m": snappedf(214.0 / 1.70, 0.1),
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


static func _export_fail(dir_res: String, dir_abs: String, dir_preexisted: bool, msg: String, pre: Dictionary = {}) -> Dictionary:
	## 本次新建的导出目录在失败时整目录清掉，避免留下“半套帧”；覆盖已有目录时保留原有文件，仅报错
	if not dir_preexisted and DirAccess.dir_exists_absolute(dir_abs):
		_rmtree_abs(dir_abs)
	return {"ok": false, "error": msg, "dir": dir_res, "files": [], "preflight": pre}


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


static func build_sprite_frames_text(dir: String, action_id: String, frames: int, fps: int, loop: bool, cell_w: int, cell_h: int, page_map: Dictionary = {}) -> Dictionary:
	## 生成 SpriteFrames(.tres) 与预览场景(.tscn) 文本；单页 AtlasTexture 指向 sheets/<dir>.png，
	## 多页时按 page_map 指向 sheets/<dir>_pNN.png，可跨页引用。
	var ext_lines: Array[String] = []
	var sub_lines: Array[String] = []
	var anim_blocks: Array[String] = []
	var anim_names: Array = []
	var use_map := not page_map.is_empty()
	if not use_map:
		for d in DIRS:
			ext_lines.append("[ext_resource type=\"Texture2D\" path=\"%s\" id=\"1_atlas_%s\"]" % [dir.path_join("sheets").path_join("%s.png" % d), d])
	else:
		for d0 in DIRS:
			var pgs: Array = page_map.get(d0, [])
			for pg in pgs:
				var pi: Dictionary = pg
				ext_lines.append("[ext_resource type=\"Texture2D\" path=\"%s\" id=\"1_atlas_%s_p%d\"]" % [String(pi["file"]), d0, int(pi["page"])])
	for d2 in DIRS:
		var anim_name := "%s_%s" % [action_id, d2]
		anim_names.append(anim_name)
		var frame_entries: Array[String] = []
		for i in range(frames):
			var sid := "AtlasTexture_%s_%s_%d" % [d2, action_id, i]
			var atlas_id := "1_atlas_%s" % d2
			var rx := i * cell_w
			var ry := 0
			if use_map:
				var pgs2: Array = page_map.get(d2, [])
				for pg2 in pgs2:
					var pd: Dictionary = pg2
					if i >= int(pd["frame_start"]) and i <= int(pd["frame_end"]):
						atlas_id = "1_atlas_%s_p%d" % [d2, int(pd["page"])]
						var reg: Array = (pd["regions"] as Array)[i - int(pd["frame_start"])]
						rx = int(reg[0])
						ry = int(reg[1])
						break
			sub_lines.append("[sub_resource type=\"AtlasTexture\" id=\"%s\"]\natlas = ExtResource(\"%s\")\nregion = Rect2(%d, %d, %d, %d)\nfilter_clip = true" % [sid, atlas_id, rx, ry, cell_w, cell_h])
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