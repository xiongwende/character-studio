extends SceneTree
## 随机人物工坊 R2 · 四向动作帧导出器测试（单帧/精灵表/SpriteFrames .tres/预览 .tscn/frames_meta.json/拒绝坏输入/R1 旧档兼容）
## 用法：godot --headless --path <工程根> --script res://addons/character_studio/tests/paperdoll_r2_export_test.gd

const CharacterFactory := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const ParamSchema := preload("res://addons/character_studio/paperdoll/spec/param_schema.gd")
const Guard := preload("res://addons/character_studio/paperdoll/formula/guard.gd")
const AnimationExporter := preload("res://addons/character_studio/paperdoll/motion/animation_exporter.gd")
const PoseLibrary := preload("res://addons/character_studio/paperdoll/motion/pose_library.gd")
const CharacterRenderer := preload("res://addons/character_studio/paperdoll/render/character_renderer.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")

const OUT := "res://build/stage_studio/paperdoll_test/r2/export_sample"
const OUT_S2 := "res://build/stage_studio/paperdoll_test/r2/export_sample_scale2"
const OUT_OLD := "res://build/stage_studio/paperdoll_test/r2/export_old_sample"
const REPORT := "res://build/stage_studio/paperdoll_test/r2/paperdoll_r2_export_report.txt"
const DIRS := ["down", "up", "left", "right"]

var _lines: Array[String] = []
var _pass := 0
var _fail := 0


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	_lines.append(s)
	print("[r2_export] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _rmtree(abs_path: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_path):
		return
	var d := DirAccess.open(abs_path)
	if d == null:
		return
	d.list_dir_begin()
	var name := d.get_next()
	while name != "":
		var p := abs_path.path_join(name)
		if d.current_is_dir():
			_rmtree(p)
		else:
			DirAccess.remove_absolute(p)
		name = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs_path)


func _abs(res_path: String) -> String:
	return ProjectSettings.globalize_path(res_path)


func _num_arr_eq(a: Variant, b: Array) -> bool:
	if not (a is Array) or (a as Array).size() != b.size():
		return false
	for i in range(b.size()):
		if absf(float((a as Array)[i]) - float(b[i])) > 0.0001:
			return false
	return true


func _img_stats(img: Image) -> Dictionary:
	var opaque := 0
	var min_x := 99999
	var max_x := -1
	var min_y := 99999
	var max_y := -1
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a > 0.5:
				opaque += 1
				min_x = mini(min_x, x)
				max_x = maxi(max_x, x)
				min_y = mini(min_y, y)
				max_y = maxi(max_y, y)
	return {"opaque": opaque, "bbox": [min_x, min_y, max_x, max_y]}


func _run() -> void:
	var spec: Dictionary = CharacterFactory.make_from_preset("clean_youth", 20261220)
	var spec2: Dictionary = CharacterFactory.make_random_spec(424242, "random", 0, {}, false)
	_log("=== A. 导出目录命名 ===")
	var base_dir: String = AnimationExporter.character_export_dir(spec)
	var h: String = CharacterSpec.state_hash(spec)
	_check(base_dir.begins_with(CsPaths.PAPERDOLL_EXPORTS_DIR.path_join("pd_clean_youth_")) and base_dir.ends_with(h.substr(0, 8)), "角色导出目录 = 静态/动画共用 pd_<archetype>_<hash8>", base_dir)
	var adir: String = AnimationExporter.action_export_dir(spec, "walk")
	_check(adir == base_dir.path_join("animation").path_join("walk"), "动作导出目录 = <角色目录>/animation/<动作>", adir)
	var override_dir: String = AnimationExporter.action_export_dir(spec, "walk", {"base_dir": OUT})
	_check(override_dir == OUT.path_join("animation").path_join("walk"), "options.base_dir 可改导出根（测试隔离用）", override_dir)
	_check(AnimationExporter.character_export_dir(spec) == AnimationExporter.character_export_dir(spec.duplicate(true)), "同一角色导出目录稳定可复现")

	_log("=== B. 拒绝坏输入 ===")
	var bad_action: Dictionary = AnimationExporter.export_action(spec, "fly", {"base_dir": OUT})
	_check(not bool(bad_action.get("ok", true)) and String(bad_action.get("error", "")).find("未知动作") >= 0 and String(bad_action.get("error", "")).find("walk") >= 0, "未知动作 fly 被拒收，错误信息列出可用动作", String(bad_action.get("error", "")))
	_check(not DirAccess.dir_exists_absolute(_abs(OUT.path_join("animation").path_join("fly"))), "未知动作不创建目录、不落盘")
	var empty_spec: Dictionary = AnimationExporter.export_action({}, "walk", {"base_dir": OUT})
	_check(not bool(empty_spec.get("ok", true)) and String(empty_spec.get("error", "")).find("角色数据为空") >= 0, "空角色数据被拒收", String(empty_spec.get("error", "")))
	var broken: Dictionary = CharacterSpec.from_json("{not_a_json")
	_check(broken.is_empty(), "坏 JSON 经 from_json 返回空字典（R1 兼容）")
	var bad_spec: Dictionary = AnimationExporter.export_action(broken, "walk", {"base_dir": OUT})
	_check(not bool(bad_spec.get("ok", true)) and String(bad_spec.get("error", "")) != "", "损坏角色数据被拒收且带错误信息", String(bad_spec.get("error", "")))
	# 篡改参数到硬区间外 -> Guard 严格校验失败 -> 拒导
	var tampered: Dictionary = spec.duplicate(true)
	(tampered["params"] as Dictionary)["height"] = 9.9
	var bad_guard: Dictionary = AnimationExporter.export_action(tampered, "walk", {"base_dir": OUT})
	_check(not bool(bad_guard.get("ok", true)) and String(bad_guard.get("error", "")).find("严格校验") >= 0, "参数越硬区间（height=9.9）被严格校验拒导", String(bad_guard.get("error", "")))

	_log("=== C. 导出 walk（默认 scale=1，192×288 单格） ===")
	_rmtree(_abs(OUT))
	var t0 := Time.get_ticks_msec()
	var r: Dictionary = AnimationExporter.export_action(spec, "walk", {"base_dir": OUT})
	var dt := Time.get_ticks_msec() - t0
	_check(bool(r.get("ok", false)), "walk 导出成功", "耗时 %d ms，文件 %d 个" % [dt, (r.get("files", []) as Array).size()])
	if not bool(r.get("ok", false)):
		_finish()
		return
	var wdir: String = String(r["dir"])
	_check(wdir == override_dir, "返回目录为 <base_dir>/animation/walk", wdir)
	var wdir_abs := _abs(wdir)
	_check(DirAccess.dir_exists_absolute(wdir_abs), "导出目录落盘存在")
	var files: Array = r["files"]
	_check(files.size() == 34, "导出清单 files 共 34 项（24 帧 + 4 横条 + 总表 + preview + tres + tscn + spec + meta）", "n=%d" % files.size())
	var missing: Array = []
	for fp in files:
		if not FileAccess.file_exists(_abs(String(fp))):
			missing.append(String(fp))
	_check(missing.is_empty(), "files 清单里 34 个文件全部真实存在", str(missing.slice(0, 3)))
	# 单帧 PNG
	var frame_bad: Array = []
	var frame_hash_all: Dictionary = {}
	var frame_diff_ok := true
	for d in DIRS:
		var dir_hashes: Dictionary = {}
		for i in range(6):
			var fp := wdir.path_join("frames").path_join(d).path_join("%03d.png" % i)
			if not FileAccess.file_exists(_abs(fp)):
				frame_bad.append("缺失 " + fp)
				continue
			var im := Image.load_from_file(_abs(fp))
			if im == null or im.get_width() != 192 or im.get_height() != 288:
				frame_bad.append("%s/%d 尺寸异常" % [d, i])
				continue
			if im.get_pixel(0, 0).a > 0.01 or im.get_pixel(191, 287).a > 0.01:
				frame_bad.append("%s/%d 背景不透明" % [d, i])
			var st := _img_stats(im)
			if int(st["opaque"]) < 1500:
				frame_bad.append("%s/%d 有效像素过少(%d)" % [d, i, int(st["opaque"])])
			# 脚底锚点附近应有像素，且人物不出画（bbox 在画内）
			var bb: Array = st["bbox"]
			if int(bb[0]) < 0 or int(bb[1]) < 0 or int(bb[2]) >= 192 or int(bb[3]) >= 288:
				frame_bad.append("%s/%d bbox 越界" % [d, i])
			var hh := hash(im.get_data())
			dir_hashes[hh] = true
			frame_hash_all[hh] = true
		if dir_hashes.size() < 4:
			frame_diff_ok = false
	_check(frame_bad.is_empty(), "4 向 × 6 帧 = 24 张单帧 PNG：192×288、透明底、有效像素 ≥1500、包围盒不越界", str(frame_bad.slice(0, 4)))
	_check(frame_diff_ok, "每个方向 6 帧至少有 4 种不同画面（真动画序列）")
	_check(frame_hash_all.size() >= 16, "24 帧整体至少 16 种不同画面（方向与帧都有差异）", "unique=%d" % frame_hash_all.size())
	# 精灵表
	var sheet_bad: Array = []
	for d in DIRS:
		var sp := wdir.path_join("sheets").path_join(d + ".png")
		var sim := Image.load_from_file(_abs(sp))
		if sim == null or sim.get_width() != 1152 or sim.get_height() != 288:
			sheet_bad.append("%s 尺寸异常" % d)
			continue
		# 逐帧与单帧 PNG 像素一致
		for i in range(6):
			var one := Image.load_from_file(_abs(wdir.path_join("frames").path_join(d).path_join("%03d.png" % i)))
			var cell := sim.get_region(Rect2i(i * 192, 0, 192, 288))
			if cell.get_data() != one.get_data():
				sheet_bad.append("%s 第 %d 格与单帧不一致" % [d, i])
				break
	_check(sheet_bad.is_empty(), "4 张横条精灵表 1152×288，每格像素与对应单帧 PNG 完全一致", str(sheet_bad.slice(0, 3)))
	var all_sheet := Image.load_from_file(_abs(wdir.path_join("sheets").path_join("all_directions.png")))
	_check(all_sheet != null and all_sheet.get_width() == 1152 and all_sheet.get_height() == 1152, "四向总表 sheets/all_directions.png 为 1152×1152（4 行 × 6 列）")
	# 抽查总表第 3 行（left）第 2 列 = frames/left/001.png
	if all_sheet != null and all_sheet.get_width() == 1152:
		var one_left := Image.load_from_file(_abs(wdir.path_join("frames").path_join("left").path_join("001.png")))
		var reg := all_sheet.get_region(Rect2i(192, 2 * 288, 192, 288))
		_check(reg.get_data() == one_left.get_data(), "四向总表行序 down/up/left/right：left 行第 2 列与 frames/left/001.png 一致")
	# preview.png 宣纸底
	var prev := Image.load_from_file(_abs(wdir.path_join("preview.png")))
	_check(prev != null and prev.get_width() == 1152 and prev.get_height() == 1152, "preview.png 联系表 1152×1152")
	if prev != null and prev.get_width() == 1152:
		var corner := prev.get_pixel(0, 0)
		_check(corner.a > 0.99 and absf(corner.r - 0.937) < 0.02 and absf(corner.g - 0.902) < 0.02 and absf(corner.b - 0.824) < 0.02, "preview.png 底色为宣纸色 #efe6d2 且不透明", corner.to_html(true))
		var sep := prev.get_pixel(10, 288)
		_check(sep.a > 0.99 and sep.get_luminance() < corner.get_luminance() - 0.03, "preview.png 方向行之间有分隔细线", "line=%s paper=%s" % [sep.to_html(false), corner.to_html(false)])
		var opaque_prev := _img_stats(prev)
		_check(int(opaque_prev["opaque"]) == 1152 * 1152, "preview.png 全图不透明（宣纸底）")

	# SpriteFrames .tres
	var tres_res: String = String(r["tres_res"])
	_check(tres_res.ends_with("/walk.tres") and FileAccess.file_exists(_abs(tres_res)), "写出 walk.tres", tres_res)
	var sf: Resource = ResourceLoader.load(tres_res, "", ResourceLoader.CACHE_MODE_IGNORE)
	_check(sf != null and sf is SpriteFrames, "SpriteFrames .tres 可被 Godot ResourceLoader 加载", sf.get_class() if sf != null else "null")
	if sf != null and sf is SpriteFrames:
		var sfr: SpriteFrames = sf
		var names: Array = (sfr.get_animation_names() as Array).duplicate()
		names.sort()
		_check(names == ["walk_down", "walk_left", "walk_right", "walk_up"], "动画名 4 个：walk_down / walk_up / walk_left / walk_right", str(names))
		var anim_bad: Array = []
		for d in DIRS:
			var an: String = "walk_" + String(d)
			if not sfr.has_animation(an):
				anim_bad.append(an + " 缺失")
				continue
			if sfr.get_frame_count(an) != 6:
				anim_bad.append("%s 帧数=%d" % [an, sfr.get_frame_count(an)])
			if absf(sfr.get_animation_speed(an) - 8.0) > 0.001:
				anim_bad.append("%s speed=%.2f" % [an, sfr.get_animation_speed(an)])
			if not sfr.get_animation_loop(an):
				anim_bad.append(an + " 不循环")
			for fi in range(6):
				var tex: Texture2D = sfr.get_frame_texture(an, fi)
				if tex == null or not (tex is AtlasTexture):
					anim_bad.append("%s#%d 不是 AtlasTexture" % [an, fi])
					continue
				var at: AtlasTexture = tex
				var want := Rect2(fi * 192, 0, 192, 288)
				if at.region != want:
					anim_bad.append("%s#%d region=%s" % [an, fi, str(at.region)])
				if at.atlas == null:
					anim_bad.append("%s#%d atlas 为空" % [an, fi])
				if absf(sfr.get_frame_duration(an, fi) - 1.0) > 0.001:
					anim_bad.append("%s#%d duration=%.2f" % [an, fi, sfr.get_frame_duration(an, fi)])
		_check(anim_bad.is_empty(), "4 动画各 6 帧、speed=8.0、loop=true、AtlasTexture region 依次 (0/192/384/576/768/960,0,192,288)、duration=1.0", str(anim_bad.slice(0, 4)))
		var tex0: Texture2D = sfr.get_frame_texture("walk_down", 0)
		if tex0 != null and tex0 is AtlasTexture and (tex0 as AtlasTexture).atlas != null:
			var at0: AtlasTexture = tex0
			_check(at0.atlas is ImageTexture or at0.atlas.resource_path != "", "AtlasTexture.atlas 指向同目录 sheets/down.png 且已加载为纹理", str(at0.atlas.resource_path))
			_check(at0.atlas.get_width() == 1152 and at0.atlas.get_height() == 288, "AtlasTexture 底图尺寸 1152×288", "%dx%d" % [at0.atlas.get_width(), at0.atlas.get_height()])

	# 预览场景 .tscn
	var tscn_res: String = String(r["tscn_res"])
	_check(tscn_res.ends_with("/walk_preview.tscn") and FileAccess.file_exists(_abs(tscn_res)), "写出 walk_preview.tscn", tscn_res)
	var packed: Resource = ResourceLoader.load(tscn_res, "", ResourceLoader.CACHE_MODE_IGNORE)
	_check(packed != null and packed is PackedScene, "walk_preview.tscn 可作为 PackedScene 加载")
	if packed != null and packed is PackedScene:
		var inst: Node = (packed as PackedScene).instantiate()
		_check(inst != null and inst.name == "PaperdollActionPreview" and inst is Node2D, "预览场景根节点 PaperdollActionPreview（Node2D）")
		var spr: AnimatedSprite2D = inst.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
		_check(spr != null, "含 AnimatedSprite2D 子节点")
		if spr != null:
			_check(spr.animation == "walk_down" and spr.autoplay == "walk_down", "默认动画 walk_down 且 autoplay", "anim=%s autoplay=%s" % [spr.animation, spr.autoplay])
			_check(not spr.centered and spr.position == Vector2(-96.0, -270.0), "centered=false 且 position=(-96,-270)：脚底锚点对齐根节点原点", "pos=%s centered=%s" % [str(spr.position), str(spr.centered)])
			_check(spr.sprite_frames != null and spr.sprite_frames.has_animation("walk_left") and spr.sprite_frames.get_frame_count("walk_left") == 6, "AnimatedSprite2D 已绑定可用的 SpriteFrames（4 动画 × 6 帧）")
		inst.free()

	# frames_meta.json
	var meta_path := wdir.path_join("frames_meta.json")
	_check(FileAccess.file_exists(_abs(meta_path)), "写出 frames_meta.json")
	var meta_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_abs(meta_path)))
	var meta_ok := meta_parsed is Dictionary
	_check(meta_ok, "frames_meta.json 是合法 JSON 对象")
	if meta_ok:
		var meta: Dictionary = meta_parsed
		_check(String(meta.get("format", "")) == "character_studio_paperdoll_frames_v2" and String(meta.get("r_version", "")) == "R2", "meta.format = character_studio_paperdoll_frames_v2 / r_version = R2", "%s / %s" % [meta.get("format", ""), meta.get("r_version", "")])
		_check(String(meta.get("action", "")) == "walk" and String(meta.get("action_label", "")) == "普通行走" and String(meta.get("archetype", "")) == "clean_youth", "meta 记录动作/中文标签/母版", "%s / %s / %s" % [meta.get("action", ""), meta.get("action_label", ""), meta.get("archetype", "")])
		_check(str(meta.get("directions", [])) == str(["down", "up", "left", "right"]) and int(meta.get("frames", 0)) == 6 and int(meta.get("fps", 0)) == 8 and bool(meta.get("loop", false)), "meta: 4 向 / 6 帧 / 8fps / loop=true")
		_check(_num_arr_eq(meta.get("cell", []), [192, 288]) and _num_arr_eq(meta.get("base_cell", []), [192, 288]) and _num_arr_eq(meta.get("anchor", []), [96, 270]) and absf(float(meta.get("scale", 0)) - 1.0) < 0.001 and absf(float(meta.get("supersample", 0)) - 2.0) < 0.001, "meta: cell 192×288、anchor (96,270)、scale 1、supersample 2", "cell=%s anchor=%s scale=%s ss=%s" % [str(meta.get("cell", [])), str(meta.get("anchor", [])), meta.get("scale", ""), meta.get("supersample", "")])
		_check(String(meta.get("state_hash", "")) == h, "meta.state_hash 与 CharacterSpec.state_hash 一致", String(meta.get("state_hash", "")))
		var durs: Array = meta.get("frame_durations", [])
		var dur_ok := durs.size() == 6
		for v in durs:
			if absf(float(v) - 0.125) > 0.0001:
				dur_ok = false
		_check(dur_ok, "meta.frame_durations = 6 × 0.125s（8fps）", str(durs))
		var sheets_m: Dictionary = meta.get("sheets", {})
		var sm_ok := sheets_m.size() == 4
		for d in DIRS:
			var sm: Dictionary = sheets_m.get(d, {})
			if sm.is_empty() or String(sm.get("animation", "")) != "walk_" + d or (sm.get("regions", []) as Array).size() != 6 or (sm.get("frame_durations", []) as Array).size() != 6:
				sm_ok = false
			elif not FileAccess.file_exists(_abs(String(sm.get("sheet", "")))):
				sm_ok = false
			else:
				var r5: Array = sm["regions"][5]
				if not _num_arr_eq(r5, [960, 0, 192, 288]):
					sm_ok = false
		_check(sm_ok, "meta.sheets：4 向 sheet 路径存在、各 6 个 region（末帧 x=960）、动画名 walk_<dir>、6 个时长", str(sheets_m.keys()))
		var ff: Dictionary = meta.get("frames_files", {})
		_check(ff.size() == 4 and (ff.get("down", []) as Array) == ["000.png", "001.png", "002.png", "003.png", "004.png", "005.png"], "meta.frames_files 4 向各 6 个文件名 000..005.png")
		_check(str(meta.get("anim_names", [])) == str(["walk_down", "walk_up", "walk_left", "walk_right"]), "meta.anim_names 顺序与 DIRS 一致", str(meta.get("anim_names", [])))
		_check(String(meta.get("sprite_frames", "")) == tres_res and String(meta.get("preview_scene", "")) == tscn_res and String(meta.get("preview_png", "")) == wdir.path_join("preview.png"), "meta 记录 sprite_frames / preview_scene / preview_png 路径")
	# character_spec.json
	var spec_json := wdir.path_join("character_spec.json")
	_check(FileAccess.file_exists(_abs(spec_json)), "写出 character_spec.json")
	var roundtrip: Dictionary = CharacterSpec.from_json(FileAccess.get_file_as_string(_abs(spec_json)))
	_check(not roundtrip.is_empty() and CharacterSpec.state_hash(roundtrip) == h, "character_spec.json 回读指纹一致（可复现同一角色）")

	_log("=== D. 其它动作与 scale=2 ===")
	var cane_dir_base := OUT_S2
	_rmtree(_abs(OUT_S2))
	var r2: Dictionary = AnimationExporter.export_action(spec, "cane", {"base_dir": OUT_S2, "scale": 2, "supersample": 2})
	_check(bool(r2.get("ok", false)), "cane 动作 scale=2 导出成功", String(r2.get("error", "")))
	if bool(r2.get("ok", false)):
		var cdir: String = String(r2["dir"])
		var cf0 := Image.load_from_file(_abs(cdir.path_join("frames").path_join("down").path_join("000.png")))
		_check(cf0 != null and cf0.get_width() == 384 and cf0.get_height() == 576, "scale=2：单帧 384×576", "%dx%d" % [cf0.get_width(), cf0.get_height()] if cf0 != null else "null")
		var cs := Image.load_from_file(_abs(cdir.path_join("sheets").path_join("down.png")))
		_check(cs != null and cs.get_width() == 2304 and cs.get_height() == 576, "scale=2：横条精灵表 2304×576", "%dx%d" % [cs.get_width(), cs.get_height()] if cs != null else "null")
		var cmeta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_abs(cdir.path_join("frames_meta.json"))))
		_check(_num_arr_eq(cmeta.get("cell", []), [384, 576]) and _num_arr_eq(cmeta.get("anchor", []), [192, 540]) and absf(float(cmeta.get("scale", 0)) - 2.0) < 0.001, "scale=2：meta cell 384×576 / anchor (192,540) / scale 2", "cell=%s anchor=%s" % [str(cmeta.get("cell", [])), str(cmeta.get("anchor", []))])
		var csf: SpriteFrames = ResourceLoader.load(String(r2["tres_res"]), "", ResourceLoader.CACHE_MODE_IGNORE) as SpriteFrames
		var c_ok := csf != null and csf.has_animation("cane_down") and csf.get_frame_count("cane_down") == 6
		if c_ok:
			var cat: AtlasTexture = csf.get_frame_texture("cane_down", 1) as AtlasTexture
			c_ok = cat != null and cat.region == Rect2(384, 0, 384, 576)
		_check(c_ok, "scale=2：cane.tres 动画名 cane_down、第 2 帧 AtlasTexture region=(384,0,384,576)")
		var cpacked: PackedScene = ResourceLoader.load(String(r2["tscn_res"]), "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		var c_tscn_ok := false
		if cpacked != null:
			var ci: Node = cpacked.instantiate()
			var cspr: AnimatedSprite2D = ci.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
			c_tscn_ok = cspr != null and cspr.animation == "cane_down" and cspr.position == Vector2(-192.0, -540.0)
			ci.free()
		_check(c_tscn_ok, "scale=2：cane_preview.tscn 默认动画 cane_down、position=(-192,-540) 锚点对齐")
		# 手杖像素：cane 的画布上应在手侧下方多出手杖（与 walk 同角色同位置不同）
		var cim := Image.load_from_file(_abs(cdir.path_join("frames").path_join("down").path_join("000.png")))
		var wim := Image.load_from_file(_abs(wdir.path_join("frames").path_join("down").path_join("000.png")))
		_check(cim != null and wim != null and cim.get_data() != wim.get_data(), "cane 与 walk 的正面第 0 帧画面不同（拄拐动作有手杖）")

	_log("=== E. 批量导出 7 动作（scale=1, supersample=1） ===")
	var out_all := "res://build/stage_studio/paperdoll_test/r2/export_all_sample"
	_rmtree(_abs(out_all))
	var t1 := Time.get_ticks_msec()
	var all_r: Dictionary = AnimationExporter.export_all_actions(spec2, {"base_dir": out_all, "scale": 1, "supersample": 1})
	var dt_all := Time.get_ticks_msec() - t1
	_check(bool(all_r.get("ok", false)) and (all_r.get("failed", []) as Array).is_empty(), "export_all_actions 7 动作全部成功", "耗时 %d ms" % dt_all)
	_check(String(all_r.get("base_dir", "")) == out_all, "export_all_actions 返回实际使用的 base_dir（尊重 options.base_dir）", String(all_r.get("base_dir", "")))
	var done_acts: Array = []
	for it in all_r.get("done", []):
		done_acts.append(String((it as Dictionary).get("action", "")))
	_check(str(done_acts) == str(PoseLibrary.action_ids()), "批量导出覆盖 7 动作且顺序一致", str(done_acts))
	var all_tres_bad: Array = []
	for aid in PoseLibrary.action_ids():
		var tp := out_all.path_join("animation").path_join(String(aid)).path_join("%s.tres" % String(aid))
		var ps := ResourceLoader.load(tp, "", ResourceLoader.CACHE_MODE_IGNORE) as SpriteFrames
		if ps == null or not ps.has_animation("%s_down" % String(aid)) or ps.get_frame_count("%s_down" % String(aid)) != 6:
			all_tres_bad.append(String(aid))
	_check(all_tres_bad.is_empty(), "批量导出的 7 个 .tres 都能加载且各有 4 动画 × 6 帧", str(all_tres_bad))
	# 7 动作的正面第 0 帧画面彼此不同（动作确实是不同姿态）
	var act_hash: Dictionary = {}
	for aid in PoseLibrary.action_ids():
		var fp2 := out_all.path_join("animation").path_join(String(aid)).path_join("frames").path_join("down").path_join("000.png")
		var im2 := Image.load_from_file(_abs(fp2))
		if im2 != null:
			act_hash[hash(im2.get_data())] = true
	_check(act_hash.size() == 7, "批量导出的 7 动作正面第 0 帧画面 7 张互不相同", "unique=%d" % act_hash.size())

	_log("=== F. R1 旧存档只读兼容 ===")
	var new_out: Dictionary = CharacterSpec.export_dict(spec)
	_check(int(new_out.get("formula_gen", 0)) == CharacterSpec.FORMULA_GEN and CharacterSpec.FORMULA_GEN == 2, "R2 新导出档案带 formula_gen=2 标记", "formula_gen=%s" % str(new_out.get("formula_gen", "")))
	# 模拟 R1 旧存档：R1 导出的 JSON 没有 formula_gen 字段
	var old_dict: Dictionary = CharacterSpec.export_dict(spec)
	old_dict.erase("formula_gen")
	old_dict["ruleset_version"] = "pd-r1-1.0.0"
	var old_json := JSON.stringify(old_dict)
	var old_loaded: Dictionary = CharacterSpec.from_json(old_json)
	_check(not old_loaded.is_empty(), "R1 旧档 JSON（无 formula_gen，ruleset_version=pd-r1-1.0.0）可被 from_json 读入")
	_check(not old_loaded.has("formula_gen") and String(old_loaded.get("ruleset_version", "")) == "pd-r1-1.0.0", "读入后保留旧档标记（不偷偷补 formula_gen / 不改 ruleset_version）", "formula_gen=%s ruleset=%s" % [str(old_loaded.get("formula_gen", "<无>")), String(old_loaded.get("ruleset_version", ""))])
	_check(old_loaded.get("params", {}) == spec.get("params", {}) and old_loaded.get("slots", {}) == spec.get("slots", {}), "R1 旧档 67 个参数与 77 个槽位和原档完全一致（不丢不改）", "params=%d/%d slots=%d/%d" % [(old_loaded.get("params", {}) as Dictionary).size(), (spec.get("params", {}) as Dictionary).size(), (old_loaded.get("slots", {}) as Dictionary).size(), (spec.get("slots", {}) as Dictionary).size()])
	var old_guard: Dictionary = Guard.validate(old_loaded)
	_check(bool(old_guard.get("strict_ok", false)), "R1 旧档通过当前严格校验", Guard.first_error(old_guard))
	var old_img: Image = CharacterRenderer.render(old_loaded, "down", {"scale": 1, "supersample": 1})
	_check(old_img != null and old_img.get_width() == 192 and old_img.get_height() == 288, "R1 旧档可按 R2 新公式渲染 192×288（外观变化但不报错）")
	_check(not old_img.get_data().is_empty(), "R1 旧档渲染不是空图")
	var old_exp: Dictionary = AnimationExporter.export_action(old_loaded, "walk", {"base_dir": OUT_OLD})
	_check(bool(old_exp.get("ok", false)), "R1 旧档可直接导出动作帧（只读兼容）", String(old_exp.get("error", "")))
	# 迁移：补 formula_gen=2（参数/槽位/锁定一字不动）
	var migrated: Dictionary = old_loaded.duplicate(true)
	migrated["formula_gen"] = CharacterSpec.FORMULA_GEN
	var mig_loaded: Dictionary = CharacterSpec.from_json(JSON.stringify(CharacterSpec.export_dict(migrated)))
	_check(not mig_loaded.is_empty() and int(mig_loaded.get("formula_gen", 0)) == CharacterSpec.FORMULA_GEN, "迁移后 formula_gen = 2（面板按钮做同一件事）", "formula_gen=%s" % str(mig_loaded.get("formula_gen", "")))
	_check(mig_loaded.get("params", {}) == old_loaded.get("params", {}) and mig_loaded.get("slots", {}) == old_loaded.get("slots", {}), "迁移保留全部 67 参数与 77 槽位（只补版本标记）")
	_check(bool(Guard.validate(mig_loaded).get("strict_ok", false)), "迁移后仍通过严格校验")
	_check(CharacterSpec.state_hash(mig_loaded) == CharacterSpec.state_hash(old_loaded), "迁移不改变指纹（formula_gen 不进哈希；保存时覆盖同指纹旧条目并提示）")

	_finish()


func _finish() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REPORT.get_base_dir()))
	var tail := "=== SUMMARY paperdoll_r2_export_test: PASS=%d FAIL=%d ===" % [_pass, _fail]
	_lines.append(tail)
	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)


