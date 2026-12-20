extends SceneTree
## CharacterStudio v3.1 · 2D 立绘分层协议试点测试
## 用程序生成的透明 PNG 分层验证：规范校验 / 表情口型眨眼状态解析 / 叠层合成 / 缺层回退 / 分层包导出 / 许可。

const PortraitSpec := preload("res://addons/character_studio/portrait2d/portrait_spec.gd")
const PortraitComposer := preload("res://addons/character_studio/portrait2d/portrait_composer.gd")

const OUT := "res://build/stage_studio/character_studio_v3/v31_portrait_test"
const LAW := int(ResourceUID.INVALID_ID)

var _pass := 0
var _fail := 0
var _fails: Array = []


func _initialize() -> void:
	_run()


func _log(s: String) -> void:
	print("[v31p] " + s)


func _check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + name + (" ; " + detail if detail != "" else ""))
	else:
		_fail += 1
		_fails.append(name)
		_log("FAIL " + name + (" ; " + detail if detail != "" else ""))


func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)


func _rmtree(abs_path: String) -> void:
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
			_rmtree(p)
		else:
			DirAccess.remove_absolute(p)
		nm = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs_path)


func _make_layer_png(path_res: String, w: int, h: int, rect: Rect2i, col: Color) -> void:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(maxi(0, rect.position.y), mini(h, rect.position.y + rect.size.y)):
		for x in range(maxi(0, rect.position.x), mini(w, rect.position.x + rect.size.x)):
			img.set_pixel(x, y, col)
	var abs_p := _abs(path_res)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	img.save_png(abs_p)


func _hash_img(img: Image) -> int:
	return hash(img.get_data())


func _run() -> void:
	_rmtree(_abs(OUT))
	DirAccess.make_dir_recursive_absolute(_abs(OUT))
	var pack := OUT.path_join("pack")
	var layers_dir := pack.path_join("layers")
	# 程序生成的测试分层（透明底 128×128）：
	# body=蓝灰底块，head=肤色块，hair_back=深色后发，hair_front=棕发刘海，eye_open_L/R=黑点，eye_closed_L/R=黑线
	# mouth_closed=短线，mouth_A=圆口，blush_L/R=粉红块
	_make_layer_png(layers_dir.path_join("body.png"), 128, 128, Rect2i(44, 70, 40, 50), Color("#5a7a90"))
	_make_layer_png(layers_dir.path_join("head.png"), 128, 128, Rect2i(40, 24, 48, 50), Color("#f0d2b4"))
	_make_layer_png(layers_dir.path_join("hair_back.png"), 128, 128, Rect2i(34, 20, 60, 62), Color("#3a2a20"))
	_make_layer_png(layers_dir.path_join("hair_front.png"), 128, 128, Rect2i(40, 18, 48, 16), Color("#6b4630"))
	var lay := layers_dir
	_make_layer_png(lay.path_join("eye_open_L.png"), 128, 128, Rect2i(50, 46, 6, 6), Color("#1a1512"))
	_make_layer_png(lay.path_join("eye_open_R.png"), 128, 128, Rect2i(72, 46, 6, 6), Color("#1a1512"))
	_make_layer_png(lay.path_join("eye_closed_L.png"), 128, 128, Rect2i(50, 50, 6, 2), Color("#1a1512"))
	_make_layer_png(lay.path_join("eye_closed_R.png"), 128, 128, Rect2i(72, 50, 6, 2), Color("#1a1512"))
	_make_layer_png(lay.path_join("mouth_closed.png"), 128, 128, Rect2i(60, 60, 8, 2), Color("#8a453b"))
	_make_layer_png(lay.path_join("mouth_A.png"), 128, 128, Rect2i(58, 57, 12, 9), Color("#5a1f1a"))
	_make_layer_png(lay.path_join("blush_L.png"), 128, 128, Rect2i(46, 55, 8, 4), Color("#e58a8a"))
	_make_layer_png(lay.path_join("blush_R.png"), 128, 128, Rect2i(74, 55, 8, 4), Color("#e58a8a"))

	_log("=== A. PortraitSpec 校验与状态解析 ===")
	var spec := {
		"contract_version": 1, "enabled": true, "character_id": "portrait_demo", "canvas": [128, 128], "anchor": [64, 124],
		"layers": [
			PortraitSpec.make_layer("hair_back", "layers/hair_back.png", "hair_back", 1, [0, 0], true),
			PortraitSpec.make_layer("body", "layers/body.png", "body", 2, [0, 0], true),
			PortraitSpec.make_layer("head", "layers/head.png", "head", 3, [0, 0], true),
			PortraitSpec.make_layer("eye_open_L", "layers/eye_open_L.png", "eye_L", 5, [0, 0], true),
			PortraitSpec.make_layer("eye_open_R", "layers/eye_open_R.png", "eye_R", 5, [0, 0], true),
			PortraitSpec.make_layer("eye_closed_L", "layers/eye_closed_L.png", "eye_L", 6, [0, 0], false),
			PortraitSpec.make_layer("eye_closed_R", "layers/eye_closed_R.png", "eye_R", 6, [0, 0], false),
			PortraitSpec.make_layer("mouth_closed", "layers/mouth_closed.png", "mouth", 7, [0, 0], true),
			PortraitSpec.make_layer("mouth_A", "layers/mouth_A.png", "mouth", 7, [0, 0], false),
			PortraitSpec.make_layer("blush_L", "layers/blush_L.png", "blush", 8, [0, 0], false),
			PortraitSpec.make_layer("blush_R", "layers/blush_R.png", "blush", 8, [0, 0], false),
			PortraitSpec.make_layer("hair_front", "layers/hair_front.png", "hair_front", 9, [0, 0], true),
			PortraitSpec.make_layer("sweat_1", "layers/sweat_1.png", "sweat", 10, [0, 0], false),
		],
		"expressions": {
			"neutral": {"show": [], "hide": []},
			"shy": {"show": ["blush_L", "blush_R"], "hide": []},
			"pain": {"show": ["sweat_1"], "hide": []},
		},
		"visemes": {"closed": ["mouth_closed"], "A": ["mouth_A"]},
		"blink": {"closed": ["eye_open_L", "eye_open_R"], "show": ["eye_closed_L", "eye_closed_R"]},
		"license": "CC-BY-4.0", "author": "测试画师", "source": "程序生成测试分层", "engine": "layered_png",
	}
	var v := PortraitSpec.validate(spec, pack)
	_check(bool(v.get("ok", false)), "合法 portrait.json 校验通过", str(v.get("blocks", [])))
	var state_n := PortraitSpec.resolve_state(v["normalized"], "neutral", "closed", false)
	var vis_n: Array = state_n["visible"]
	_check(("eye_open_L" in vis_n) and ("mouth_closed" in vis_n) and not ("eye_closed_L" in vis_n) and not ("blush_L" in vis_n), "neutral/闭口/不眨眼：显示 eye_open + mouth_closed，隐藏 closed/blush", str(vis_n))
	var state_blink := PortraitSpec.resolve_state(v["normalized"], "neutral", "closed", true)
	_check(("eye_closed_L" in (state_blink["visible"] as Array)) and not ("eye_open_L" in (state_blink["visible"] as Array)), "blink=true：eye_open 切到 eye_closed")
	var state_a := PortraitSpec.resolve_state(v["normalized"], "neutral", "A", false)
	_check(("mouth_A" in (state_a["visible"] as Array)) and not ("mouth_closed" in (state_a["visible"] as Array)), "口型 A：mouth_closed 切到 mouth_A")
	var state_shy := PortraitSpec.resolve_state(v["normalized"], "shy", "closed", false)
	_check(("blush_L" in (state_shy["visible"] as Array)) and ("blush_R" in (state_shy["visible"] as Array)), "表情 shy：显示 blush_L / blush_R")
	var state_pain := PortraitSpec.resolve_state(v["normalized"], "pain", "closed", false)
	_check(("sweat_1" in (state_pain["visible"] as Array)) and not ("blush_L" in (state_pain["visible"] as Array)), "表情 pain：引用存在的 sweat_1 图层进入可见集（文件缺失由合成阶段跳过），不误开 blush")
	_check(("blush_L" in state_pain["missing_refs"]) == false, "未引用的图层不误报 missing_refs")
	var ordered := PortraitSpec.ordered_visible_layers(v["normalized"], state_n)
	var z_ok := ordered.size() >= 6
	if z_ok:
		var last_z := -9999
		for ll in ordered:
			var zz := int((ll as Dictionary)["z"])
			if zz < last_z:
				z_ok = false
			last_z = zz
	_check(z_ok, "可见图层按 z 升序排列（后发→身体→头→眼→嘴→前发）", str(ordered.size()) + " 层")

	_log("=== B. 分层合成 / 眨眼口型 / 缺层回退 ===")
	var c_neutral := PortraitComposer.compose(v["normalized"], pack, "neutral", "closed", false)
	_check(bool(c_neutral.get("ok", false)) and (c_neutral["drawn_layers"] as Array).size() == 7 and not bool(c_neutral.get("used_fallback", false)), "neutral 合成 7 层（hair_back/body/head/eye_open×2/mouth_closed/hair_front），无回退", str(c_neutral.get("drawn_layers", [])))
	var img_n: Image = c_neutral["image"]
	_check(img_n.get_width() == 128 and img_n.get_height() == 128 and img_n.get_pixel(0, 0).a == 0.0 and img_n.get_pixel(4, 4).a == 0.0, "立绘 128×128 透明底、角落透明")
	# 前发覆盖额头、眼睛黑点在位、嘴线在下方
	_check(img_n.get_pixel(64, 22).get_luminance() < 0.45 and img_n.get_pixel(52, 48).get_luminance() < 0.35 and img_n.get_pixel(62, 60).get_luminance() < 0.60, "叠层顺序正确：前发盖额、眼点在位、嘴线可见")
	var c_blink := PortraitComposer.compose(v["normalized"], pack, "neutral", "closed", true)
	_check(bool(c_blink.get("ok", false)) and _hash_img(c_blink["image"]) != _hash_img(img_n), "眨眼帧与原帧画面不同（eye_closed 真替换）")
	var c_a := PortraitComposer.compose(v["normalized"], pack, "neutral", "A", false)
	_check(bool(c_a.get("ok", false)) and _hash_img(c_a["image"]) != _hash_img(img_n) and (c_a["image"] as Image).get_pixel(58, 57).get_luminance() < 0.5, "口型 A 帧替换嘴部（大圆口像素在位）")
	var c_shy := PortraitComposer.compose(v["normalized"], pack, "shy", "closed", false)
	_check(bool(c_shy.get("ok", false)) and _hash_img(c_shy["image"]) != _hash_img(img_n) and (c_shy["image"] as Image).get_pixel(48, 56).r > 0.7, "表情 shy 叠加腮红像素")
	var c_pain := PortraitComposer.compose(v["normalized"], pack, "pain", "closed", false)
	_check(bool(c_pain.get("ok", false)) and ("sweat_1" in (c_pain["skipped_layers"] as Array)) and (c_pain["warnings"] as Array).size() >= 1, "missing 图层 sweat_1 被跳过并记警告，其余层正常合成")
	# 缺层且无可用图层 -> 回退 fallback_image
	var miss_spec := spec.duplicate(true)
	for l in (miss_spec["layers"] as Array):
		(l as Dictionary)["file"] = "layers/nope_%s.png" % String((l as Dictionary)["id"])
	miss_spec["fallback_image"] = "fallback.png"
	_make_layer_png(pack.path_join("fallback.png"), 128, 128, Rect2i(0, 0, 128, 128), Color("#bbaa99"))
	var c_fb := PortraitComposer.compose(PortraitSpec.validate(miss_spec, pack)["normalized"], pack, "neutral", "closed", false)
	_check(bool(c_fb.get("ok", false)) and bool(c_fb.get("used_fallback", false)) and (c_fb["image"] as Image).get_pixel(10, 10).a > 0.9, "全部缺层时回退 fallback_image（静态立绘兜底），不输出空白崩溃")
	miss_spec["fallback_image"] = ""
	var c_none := PortraitComposer.compose(PortraitSpec.validate(miss_spec, pack)["normalized"], pack, "neutral", "closed", false)
	_check(not bool(c_none.get("ok", true)) and (c_none.get("skipped_layers", []) as Array).size() >= 5, "缺层且无回退图：返回 ok=false + 缺层清单")
	# 序列帧
	var blinks := PortraitComposer.blink_sequence(v["normalized"], pack, "neutral", "closed")
	_check(blinks.size() == 5 and bool(blinks[3].get("blink", false)) and _hash_img(blinks[3]["image"]) != _hash_img(blinks[0]["image"]), "眨眼序列 5 帧：第 4 帧闭眼，画面与睁眼帧不同")
	var mouths := PortraitComposer.mouth_sequence(v["normalized"], pack, "neutral", ["closed", "A"])
	_check(mouths.size() == 2 and _hash_img(mouths[0]["image"]) != _hash_img(mouths[1]["image"]), "口型序列 closed→A 画面不同")

	_log("=== C. 校验拦截 / 缺层严格模式 / 分层包导出 ===")
	var bad1 := spec.duplicate(true)
	(bad1["layers"] as Array).append(PortraitSpec.make_layer("dup", "layers/a.png", "body", 1))
	(bad1["layers"] as Array).append(PortraitSpec.make_layer("dup", "layers/b.png", "body", 1))
	var vb1 := PortraitSpec.validate(bad1, pack)
	_check(not bool(vb1.get("ok", true)) and str(vb1["blocks"]).find("重复") >= 0, "图层 id 重复被拒")
	var bad2 := spec.duplicate(true)
	bad2["layers"] = "not_array"
	var vb2 := PortraitSpec.validate(bad2, pack)
	_check(not bool(vb2.get("ok", true)), "layers 非数组被拒")
	var bad3 := spec.duplicate(true)
	(bad3["layers"] as Array).append(PortraitSpec.make_layer("badfmt", "layers/x.jpg", "body", 1))
	var vb3 := PortraitSpec.validate(bad3, pack)
	_check(not bool(vb3.get("ok", true)) and str(vb3["blocks"]).find("PNG") >= 0, "非 PNG 图层文件被拒")
	# 缺 file 的 layers：validate 默认 warning，strict load_dir block
	_make_layer_png(OUT.path_join("missing_pack/layers/body.png"), 128, 128, Rect2i(10, 10, 20, 20), Color("#888888"))
	_make_layer_png(OUT.path_join("missing_pack/layers/head.png"), 128, 128, Rect2i(40, 24, 48, 50), Color("#f0d2b4"))
	var miss_pack_spec := {
		"enabled": true, "character_id": "miss_pack", "canvas": [128, 128], "anchor": [64, 124],
		"layers": [
			PortraitSpec.make_layer("body", "layers/body.png", "body", 0, [0, 0], true),
			PortraitSpec.make_layer("head", "layers/head.png", "head", 1, [0, 0], true),
			PortraitSpec.make_layer("ghost", "layers/ghost.png", "accessory", 2, [0, 0], false),
		],
		"license": "local_only",
	}
	PortraitSpec.save_dir(miss_pack_spec, OUT.path_join("missing_pack"))
	var ld_loose := PortraitSpec.load_dir(OUT.path_join("missing_pack"), false)
	var ld_strict := PortraitSpec.load_dir(OUT.path_join("missing_pack"), true)
	_check(bool(ld_loose.get("ok", false)) and str(ld_loose.get("warnings", [])).find("ghost") >= 0, "非严格读取：缺图层给 warning 仍可加载")
	_check(not bool(ld_strict.get("ok", true)) and str(ld_strict.get("blocks", [])).find("ghost") >= 0, "严格读取：缺图层文件直接 block")
	var no_meta := PortraitSpec.load_dir(OUT.path_join("not_exist"), false)
	_check(not bool(no_meta.get("ok", true)) and not bool(no_meta.get("found", true)), "无 portrait.json 返回 found=false")
	# 导出分层包
	var exp_dir := OUT.path_join("exported_pack")
	var ex := PortraitComposer.export_package(v["normalized"], pack, exp_dir, false)
	_check(bool(ex.get("ok", false)) and (ex["copied_layers"] as Array).size() == 12, "导出分层包：复制 12 个图层文件（sweat_1 缺失跳过）", str(ex.get("copied_layers", [])).substr(0, 80))
	_check((ex.get("missing_layers", []) as Array).size() == 1 and String((ex.get("missing_layers", ["", "x"]) as Array)[0]) == "sweat_1", "导出清单准确记录缺层 sweat_1")
	_check(FileAccess.file_exists(_abs(exp_dir.path_join("portrait.json"))) and FileAccess.file_exists(_abs(exp_dir.path_join("manifest.json"))) and FileAccess.file_exists(_abs(exp_dir.path_join("credits.txt"))) and bool(ex.get("preview_ok", false)), "导出包含 portrait.json / manifest.json / credits.txt / preview.png")
	var credits_txt := FileAccess.get_file_as_string(_abs(exp_dir.path_join("credits.txt")))
	_check(credits_txt.find("CC-BY-4.0") >= 0 and credits_txt.find("测试画师") >= 0, "credits.txt 写入许可与作者")
	# 重新读取导出包再合成，应与原包一致
	var reload := PortraitSpec.load_dir(exp_dir, false)
	var c_re := PortraitComposer.compose(reload["spec"], exp_dir, "shy", "A", true)
	_check(bool(reload.get("ok", false)) and bool(c_re.get("ok", false)), "导出的分层包可在新目录重新加载并合成")
	var c_orig := PortraitComposer.compose(v["normalized"], pack, "shy", "A", true)
	_check(bool(c_re.get("ok", false)) and _hash_img(c_re["image"]) == _hash_img(c_orig["image"]), "导出包重读合成与原包逐像素一致（可移植）")
	# 严格导出缺层被拒
	var ex_strict := PortraitComposer.export_package(v["normalized"], pack, OUT.path_join("exported_strict"), true)
	_check(not bool(ex_strict.get("ok", true)) and str(ex_strict.get("error", "")).find("严格模式") >= 0, "严格导出模式缺层（sweat_1）被拒")
	# 模板
	var tmpl := PortraitSpec.write_template(OUT.path_join("template_pack"), "artist_demo", "CC-BY-SA-4.0")
	var tmpl_ld := PortraitSpec.load_dir(OUT.path_join("template_pack"), false)
	_check(bool(tmpl.get("ok", false)) and bool(tmpl_ld.get("ok", false)) and (tmpl_ld["spec"]["layers"] as Array).size() >= 10, "write_template 生成可校验的空分层包模板（给画师填图）")

	# 证据预览拼图：neutral/shy/blink/A/pain
	var comps: Array = [c_neutral, c_blink, c_a, c_shy, c_pain]
	var sheet := Image.create(128 * comps.size(), 128 + 0, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#efe6d2"))
	for i in range(comps.size()):
		var ci: Image = (comps[i] as Dictionary).get("image") as Image
		if ci != null:
			sheet.blend_rect(ci, Rect2i(0, 0, 128, 128), Vector2i(i * 128, 0))
	sheet.save_png(_abs(OUT.path_join("v31_portrait_states.png")))

	_log("SUMMARY character_studio_v31_portrait_test: PASS=%d FAIL=%d" % [_pass, _fail])
	if _fail > 0:
		_log("FAILED: " + ", ".join(_fails))
	quit(0 if _fail == 0 else 1)