extends SceneTree
## CharacterStudio v2.9 统一底座专项测试
## 覆盖：CharacterSpec v2 扩展/迁移/稳定哈希、影子模块、2D 风格预设、表情、
## 帧率预设与多页图集导出、短发侧视/腰带修正、3D 外部角色库契约、三渲二材质替换、运行时组件。

const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const CharacterFactory := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
const ParamSchema := preload("res://addons/character_studio/paperdoll/spec/param_schema.gd")
const CharacterRenderer := preload("res://addons/character_studio/paperdoll/render/character_renderer.gd")
const AnimationExporter := preload("res://addons/character_studio/paperdoll/motion/animation_exporter.gd")
const PoseLibrary := preload("res://addons/character_studio/paperdoll/motion/pose_library.gd")
const ShadowSpec := preload("res://addons/character_studio/paperdoll/shadow/shadow_spec.gd")
const ShadowRenderer := preload("res://addons/character_studio/paperdoll/shadow/shadow_renderer.gd")
const StylePreset := preload("res://addons/character_studio/paperdoll/style/style_preset.gd")
const ExpressionLibrary := preload("res://addons/character_studio/paperdoll/expression/expression_library.gd")
const RoleLibrary := preload("res://addons/character_studio/bake3d/role_library.gd")
const ToonPreset := preload("res://addons/character_studio/bake3d/toon_preset.gd")
const CharacterSprite := preload("res://addons/character_studio/character_runtime/character_sprite.gd")
const CharacterShadow := preload("res://addons/character_studio/character_runtime/character_shadow.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")

const OUT := "res://build/stage_studio/character_studio_v3/v29_test"
const PAPER := Color("#efe6d2")

var _pass := 0
var _fail := 0
var _fails: Array = []


func _initialize() -> void:
	_run()


func _log(s: String) -> void:
	print("[v29] " + s)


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


func _write_text(res_path: String, text: String) -> void:
	var abs_p := _abs(res_path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var f := FileAccess.open(abs_p, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _stats(img: Image) -> Dictionary:
	var x0 := 99999; var y0 := 99999; var x1 := -1; var y1 := -1; var opaque := 0
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a > 0.05:
				opaque += 1
				x0 = mini(x0, x); y0 = mini(y0, y); x1 = maxi(x1, x); y1 = maxi(y1, y)
	return {"opaque": opaque, "bbox": [x0, y0, x1, y1]}


func _hash_img(img: Image) -> int:
	return hash(img.get_data())


func _save_contact(path_res: String, cells: Array, cols: int, cell_w: int, cell_h: int, labels: Array = [], paper: Color = PAPER) -> void:
	var rows := int(ceil(float(cells.size()) / float(maxi(cols, 1))))
	var top_pad := 22 if not labels.is_empty() else 0
	var out := Image.create(cols * cell_w, rows * (cell_h + top_pad), false, Image.FORMAT_RGBA8)
	out.fill(paper)
	for i in range(cells.size()):
		var img: Image = cells[i]
		if img == null or img.is_empty():
			continue
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		if img.get_size() != Vector2i(cell_w, cell_h):
			img.resize(cell_w, cell_h, Image.INTERPOLATE_LANCZOS)
		var cx := (i % cols) * cell_w
		var cy := (i / cols) * (cell_h + top_pad) + top_pad
		out.blend_rect(img, Rect2i(0, 0, cell_w, cell_h), Vector2i(cx, cy))
		if i % cols != 0:
			for yy in range(cy, cy + cell_h):
				out.set_pixel(cx, yy, paper.darkened(0.12))
	out.save_png(_abs(path_res))


func _run() -> void:
	_rmtree(_abs(OUT))
	DirAccess.make_dir_recursive_absolute(_abs(OUT))
	var spec_base: Dictionary = CharacterFactory.make_from_preset("round_aunt", 20261221)
	var base_hash := CharacterSpec.state_hash(spec_base)

	_log("=== A. CharacterSpec v2 扩展 / 迁移 / 稳定哈希 ===")
	var blank: Dictionary = CharacterSpec.blank("clean_youth", 777)
	_check(int(blank.get("schema", 0)) == 2 and int(blank.get("spec_version", 0)) == 2, "blank 生成 schema=2 / spec_version=2", "schema=%s spec=%s" % [blank.get("schema", ""), blank.get("spec_version", "")])
	var ext_ok := blank.get("render", {}) is Dictionary and blank.get("shadow", {}) is Dictionary and blank.get("export", {}) is Dictionary and blank.get("meta", {}) is Dictionary and blank.get("portrait", {}) is Dictionary and blank.get("license", {}) is Dictionary
	_check(ext_ok and String(blank.get("character_id", "")) != "", "扩展段 render/shadow/export/meta/portrait/license 与 character_id 自动补齐", String(blank.get("character_id", "")))
	_check(String(blank["render"]["backend"]) == "vector2d" and String(blank["render"]["style_preset"]) == "xuanzhi" and String(blank["shadow"]["mode"]) == "vector_ellipse" and bool(blank["shadow"]["enabled"]), "默认后端 vector2d / 风格 xuanzhi / 影子软椭圆开启")
	_check(String(blank["export"]["fps_preset"]) == "classic_8" and int(blank["export"]["fps"]) == 8 and int(blank["export"]["frames"]) == 6 and int(blank["export"]["max_atlas_edge"]) == 8192, "默认导出设定 classic_8 / 8fps / 6 帧 / 8192 图集上限")
	var ext_spec: Dictionary = CharacterFactory.make_from_preset("clean_youth", 20261221)
	var h_before := CharacterSpec.state_hash(ext_spec)
	var full_before := CharacterSpec.spec_hash(ext_spec)
	CharacterSpec.set_shadow(ext_spec, {"opacity": 0.5, "radius_x": 30, "mode": "vector_ellipse"})
	CharacterSpec.set_render(ext_spec, {"style_preset": "ink_light", "backend": "bake3d"})
	CharacterSpec.set_export(ext_spec, {"fps_preset": "standard_24", "fps": 24, "frames": 18})
	ext_spec["meta"]["name"] = "测试角色"
	ext_spec["meta"]["tags"] = ["测试", "v29"]
	ext_spec["future_unknown_field"] = {"keep": true}
	var h_after := CharacterSpec.state_hash(ext_spec)
	var full_after := CharacterSpec.spec_hash(ext_spec)
	_check(h_after == h_before, "改扩展段不改变核心 state_hash（旧指纹兼容）", "%s == %s" % [h_after.substr(0, 8), h_before.substr(0, 8)])
	_check(full_after != full_before, "改扩展段会改变完整 spec_hash（v3 身份区分）", "%s != %s" % [full_after.substr(0, 8), full_before.substr(0, 8)])
	var rt: Dictionary = CharacterSpec.from_json(CharacterSpec.to_json(ext_spec))
	_check(not rt.is_empty() and CharacterSpec.spec_hash(rt) == full_after and String(rt["render"]["style_preset"]) == "ink_light" and absf(float(rt["shadow"]["opacity"]) - 0.5) < 0.001 and (rt["meta"]["tags"] as Array).size() == 2, "v2 设定单 to_json/from_json 往返保真（含扩展段/标签/未知字段）")
	_check(rt.has("future_unknown_field") and bool((rt["future_unknown_field"] as Dictionary).get("keep", false)), "未知字段保留（向前兼容）")
	# 旧 R1/R2 档迁移
	var old_dict: Dictionary = CharacterSpec.export_dict(spec_base)
	old_dict["schema"] = 1
	old_dict["ruleset_version"] = "pd-r1-1.0.0"
	old_dict.erase("formula_gen")
	for k in ["spec_version", "character_id", "meta", "render", "shadow", "export", "portrait", "license"]:
		old_dict.erase(k)
	var old_text := JSON.stringify(old_dict)
	var old_hash := CharacterSpec.state_hash(old_dict)
	var migrated: Dictionary = CharacterSpec.from_json(old_text)
	_check(not migrated.is_empty() and int(migrated.get("schema", 0)) == 1 and String(migrated.get("ruleset_version", "")) == "pd-r1-1.0.0" and not migrated.has("formula_gen"), "旧档 schema=1 读入保持旧标记（不偷改 ruleset/formula_gen）")
	_check(String(migrated.get("render", {}).get("style_preset", "")) == "xuanzhi" and String(migrated.get("shadow", {}).get("mode", "")) == "vector_ellipse" and int(migrated.get("spec_version", 0)) == 2, "旧档自动补齐 v2 扩展默认段（迁移不丢旧状态）")
	_check(CharacterSpec.state_hash(migrated) == old_hash, "旧档迁移保持 state_hash 一致")
	# 坏结构拒收
	var bad_cases := [
		{"archetype": "clean_youth", "params": [], "slots": {}},
		{"archetype": "clean_youth", "params": {}, "shadow": "ellipse"},
		{"archetype": "clean_youth", "params": {}, "render": []},
		{"archetype": "clean_youth", "params": {}, "export": "fast"},
	]
	var rejected := 0
	for bc in bad_cases:
		if CharacterSpec.from_json(JSON.stringify(bc)).is_empty():
			rejected += 1
	_check(rejected == bad_cases.size(), "坏扩展段（params/shadow/render/export 类型错误）全部拒收", "%d/%d" % [rejected, bad_cases.size()])
	# 50 种子确定性与默认区间
	var seeds_ok := true
	for i in range(50):
		var s1: Dictionary = CharacterFactory.make_random_spec(CharacterFactory.make_seed_int("v29_seed_%d" % i))
		var s2: Dictionary = CharacterFactory.make_random_spec(CharacterFactory.make_seed_int("v29_seed_%d" % i))
		if CharacterSpec.spec_hash(s1) != CharacterSpec.spec_hash(s2) or CharacterSpec.state_hash(s1) == "":
			seeds_ok = false
		# 默认区间：随机结果必须落在软区间
		for pid in ParamSchema.all_ids():
			var ps: Dictionary = ParamSchema.get_spec(String(pid))
			var v: float = float(s1["params"].get(String(pid), 0.0))
			if v < float(ps["soft_min"]) - 0.0001 or v > float(ps["soft_max"]) + 0.0001:
				seeds_ok = false
	_check(seeds_ok, "50 个种子随机人物：完整 spec_hash 确定可复现，参数都在默认区间内")

	_log("=== B. 短发侧视后颈 / 腰带正背修正 ===")
	var hair_styles := ["low_bun", "high_bun", "short_tied", "scholar_bun"]
	var hair_cells: Array = []
	var hair_ok := true
	var hair_details: Array = []
	for hs in hair_styles:
		var sp: Dictionary = CharacterFactory.make_from_preset("round_aunt", 20261221)
		CharacterSpec.set_slot(sp, "hair", hs)
		# 放大 3× 方便检查后颈
		var img: Image = CharacterRenderer.render(sp, "left", {"scale": 3, "supersample": 2})
		# 头部后下区域：left 朝左时，后脑在画面右侧；头部中心约 anchor_x=288（192*3/2），头部 y 约 50..220
		var dark := 0
		var opaque := 0
		for y in range(112, 205):
			for x in range(312, 360):
				var c := img.get_pixel(x, y)
				if c.a > 0.5:
					opaque += 1
					if c.get_luminance() < 0.45:
						dark += 1
		var ratio := float(dark) / float(maxi(opaque, 1))
		hair_details.append("%s dark=%.0f%%" % [hs, ratio * 100.0])
		if opaque < 150 or ratio < 0.72:
			hair_ok = false
		hair_cells.append(img)
	# 6 发型全量对照（含 long / bald）拼一张联系表
	var all_hair_names := ["low_bun", "high_bun", "short_tied", "scholar_bun", "long", "bald"]
	var allhair_cells: Array = []
	for hn in all_hair_names:
		var sp2: Dictionary = CharacterFactory.make_from_preset("round_aunt", 20261221)
		CharacterSpec.set_slot(sp2, "hair", hn)
		allhair_cells.append(CharacterRenderer.render(sp2, "left", {"scale": 2, "supersample": 2}))
		allhair_cells.append(CharacterRenderer.render(sp2, "right", {"scale": 2, "supersample": 2}))
	_save_contact(OUT.path_join("v29_hair_side_6styles.png"), allhair_cells, 4, 384, 576)
	_check(hair_ok, "4 种短发/盘发侧视后脑与后颈由发色覆盖（暗发色像素占比 ≥72%），不再露大片肤色", ", ".join(hair_details))
	# 非秃顶且非长发才盖；秃顶仍露皮肤，长发维持原样
	var bald_spec: Dictionary = CharacterFactory.make_from_preset("round_aunt", 20261221)
	CharacterSpec.set_slot(bald_spec, "hair", "bald")
	var baldim: Image = CharacterRenderer.render(bald_spec, "left", {"scale": 2, "supersample": 2})
	var bald_skin := 0
	for y in range(160, 221):
		for x in range(205, 246):
			var bc := baldim.get_pixel(x, y)
			if bc.a > 0.5 and bc.r > 0.72 and bc.g > 0.62 and bc.b > 0.50 and bc.r > bc.g and bc.g > bc.b:
				bald_skin += 1
	_check(bald_skin > 80, "bald 秃顶侧视仍正常露出后脑/后颈肤色（修正不误伤秃顶）", "skin_px=%d" % bald_skin)
	# 腰带：正背对比图 + 背面腰结镜像到另一侧
	var belt_front: Image = CharacterRenderer.render(spec_base, "down", {"scale": 3, "supersample": 2})
	var belt_back: Image = CharacterRenderer.render(spec_base, "up", {"scale": 3, "supersample": 2})
	var belt_cells: Array = [belt_front.get_region(Rect2i(140, 360, 296, 240)), belt_back.get_region(Rect2i(140, 360, 296, 240))]
	_save_contact(OUT.path_join("v29_belt_front_back_zoom.png"), belt_cells, 2, 296, 240)
	var belt_diff := 0
	for y in range(380, 600):
		for x in range(160, 416):
			if belt_front.get_pixel(x, y) != belt_back.get_pixel(x, y):
				belt_diff += 1
	_check(belt_diff > 1200, "腰带正面/背面腰结位置+垂带+后腰压线不同（不再正背共用同款腰结）", "diff_px=%d" % belt_diff)

	_log("=== C. 影子模块 ShadowSpec / 渲染 / 独立导出 ===")
	var ss_base := ShadowSpec.resolve(spec_base, "", 0, 6)
	_check(String(ss_base.get("mode", "")) == "vector_ellipse" and bool(ss_base.get("enabled", false)) and bool(ss_base.get("export_separate", false)), "默认影子规格：vector_ellipse / enabled / export_separate")
	var sw0 := ShadowSpec.resolve(spec_base, "walk", 0, 6)
	var sw1 := ShadowSpec.resolve(spec_base, "walk", 1, 6)
	var sc := ShadowSpec.resolve(spec_base, "carry", 0, 6)
	_check(absf(float(sw0["radius_x"]) - float(sw1["radius_x"])) > 0.05, "行走影子随帧轻微呼吸（第 0/1 帧半径不同）", "%.2f / %.2f" % [float(sw0["radius_x"]), float(sw1["radius_x"])])
	_check(float(sc["radius_x"]) > float(ss_base["radius_x"]), "背负重物动作影子自动加宽", "%.2f > %.2f" % [float(sc["radius_x"]), float(ss_base["radius_x"])])
	var sp_off: Dictionary = CharacterSpec.blank("clean_youth", 1)
	CharacterSpec.set_shadow(sp_off, {"mode": "none"})
	_check(not bool(ShadowSpec.resolve(sp_off, "walk", 0, 6).get("enabled", true)), "shadow.mode=none 时关闭影子")
	var sh_img: Image = ShadowRenderer.render_shadow(spec_base, "down", {"scale": 1})
	var sh_st := _stats(sh_img)
	var c_alpha := sh_img.get_pixel(96, 270).a
	_check(sh_img.get_width() == 192 and sh_img.get_height() == 288 and sh_img.get_pixel(0, 0).a == 0.0 and sh_img.get_pixel(191, 287).a == 0.0, "影子单格 192×288 透明底（四角无泄漏）")
	_check(c_alpha > 0.15 and c_alpha < 0.4 and int(sh_st["opaque"]) > 350, "软椭圆在锚点(96,270)有可读不透明度，边缘柔和", "center_a=%.2f opaque=%d" % [c_alpha, int(sh_st["opaque"])])
	var sh_img_l := ShadowRenderer.render_shadow(spec_base, "left", {"scale": 1})
	var sh_img_u := ShadowRenderer.render_shadow(spec_base, "up", {"scale": 1})
	var sh_anchor_ok := true
	for dsh in ["down", "up", "left", "right"]:
		var si: Image = ShadowRenderer.render_shadow(spec_base, dsh, {"scale": 2})
		# 最大不透明度像素应落在锚点下方附近（y≈540, x≈192±偏移）
		var best_a := 0.0; var bx := 0.0; var by := 0.0; var sum_a := 0.0
		for yy in range(500, mini(580, si.get_height())):
			for xx in range(120, mini(270, si.get_width())):
				var a := si.get_pixel(xx, yy).a
				sum_a += a
				bx += a * float(xx)
				by += a * float(yy)
				if a > best_a:
					best_a = a
		var cx := bx / maxf(sum_a, 0.0001)
		var cy := by / maxf(sum_a, 0.0001)
		if si.get_size() != Vector2i(384, 576) or absf(cx - 192.0) > 6.0 or absf(cy - 540.0) > 4.0:
			sh_anchor_ok = false
	_check(sh_anchor_ok, "4 个方向 2× 影子 384×576，最暗落点都在锚点(192,540)附近（方向间锚点一致）")
	var char_img: Image = CharacterRenderer.render(spec_base, "down", {"scale": 1, "supersample": 2})
	var comp := ShadowRenderer.composite(char_img, sh_img)
	_check(comp.get_size() == char_img.get_size() and comp.get_pixel(0, 0).a == 0.0, "影子合成到底层：尺寸不变、四角保持透明")
	# 角色身体前景不被影子压暗（锚点上方身体像素与原角色一致或更亮）
	var body_same := true
	for yy in range(230, 260):
		for xx in range(80, 112):
			if char_img.get_pixel(xx, yy).a > 0.9:
				var d := absf(comp.get_pixel(xx, yy).r - char_img.get_pixel(xx, yy).r)
				if d > 0.02:
					body_same = false
					break
	_check(body_same, "影子在角色下方：脚踝上方身体像素不被影子盖暗")
	var shad_cells: Array = [sh_img, sh_img_l, sh_img_u, comp]
	_save_contact(OUT.path_join("v29_shadow_contact.png"), shad_cells, 4, 192, 288)

	_log("=== D. 2D 风格预设与表情 ===")
	var r_default: Image = CharacterRenderer.render(spec_base, "down", {"scale": 1, "supersample": 2})
	var r_xuan: Image = CharacterRenderer.render(spec_base, "down", {"scale": 1, "supersample": 2, "style_preset": "xuanzhi"})
	_check(_hash_img(r_default) == _hash_img(r_xuan), "默认风格 xuanzhi 与不传风格逐像素一致（旧画面零回归）")
	var style_cells: Array = [r_xuan]
	var style_ids := StylePreset.preset_ids()
	var style_diff_ok := true
	for sid in style_ids:
		if String(sid) == "xuanzhi":
			continue
		var si2: Image = CharacterRenderer.render(spec_base, "down", {"scale": 1, "supersample": 2, "style_preset": String(sid)})
		style_cells.append(si2)
		if _hash_img(si2) == _hash_img(r_xuan):
			style_diff_ok = false
		var st2 := _stats(si2)
		if int(st2["opaque"]) < 1500 or si2.get_pixel(0, 0).a != 0.0:
			style_diff_ok = false
	_check(style_ids.size() == 4 and style_diff_ok, "4 套风格预设：xuanzhi 不动，其余 3 套画面变化且人物完整/四角透明", str(style_ids))
	_save_contact(OUT.path_join("v29_style_compare.png"), style_cells, 4, 192, 288)
	var expr_ids := ExpressionLibrary.expression_ids()
	_check(expr_ids.size() == 7 and ExpressionLibrary.label("pain") == "疼痛" and ExpressionLibrary.label("shy") == "害羞", "7 种表情预设齐全（neutral/smile/sad/angry/surprised/pain/shy）")
	var r_neutral: Image = CharacterRenderer.render(spec_base, "down", {"scale": 1, "supersample": 2, "expression": "neutral"})
	var r_expr_neutral: Image = CharacterRenderer.render(spec_base, "down", {"scale": 1, "supersample": 2, "expression": "neutral"})
	_check(_hash_img(r_default) == _hash_img(r_expr_neutral), "neutral 表情不改原画面")
	var expr_cells: Array = []
	var expr_hashes: Dictionary = {}
	for eid in expr_ids:
		var ei: Image = CharacterRenderer.render(spec_base, "down", {"scale": 1, "supersample": 2, "expression": String(eid)})
		expr_cells.append(ei)
		expr_hashes[_hash_img(ei)] = true
	_check(expr_hashes.size() >= 5, "表情渲染至少产生 5 种不同脸部画面（真表情变化）", "unique=%d" % expr_hashes.size())
	var sketch_copy: Dictionary = CharacterSpec.blank("clean_youth", 1)
	var h0_expr := CharacterSpec.state_hash(sketch_copy)
	var expr_spec: Dictionary = ExpressionLibrary.apply_to_spec_copy(sketch_copy, "pain")
	_check(CharacterSpec.state_hash(sketch_copy) == h0_expr and String(expr_spec["slots"]["expression_fx"]) == "fx_sweat", "表情套用到副本，不改原设定单；疼痛映射 fx_sweat")
	_check(not ExpressionLibrary.get_expression("angry").is_empty() and String(ExpressionLibrary.get_expression("angry").get("slot", "")) == "fx_anger", "生气映射 fx_anger 槽")
	var ex_guard: Dictionary = ExpressionLibrary.apply_to_spec_copy(spec_base, "surprised")
	_check(float(ex_guard["params"]["eye_open"]) <= float(ParamSchema.get_spec("eye_open")["hard_max"]) + 0.0001 and float(ex_guard["params"]["eye_open"]) > float(ParamSchema.get_spec("eye_open")["soft_max"]), "表情预设可用到硬区间（惊讶睁眼 1.06 真生效）但不越硬区间", str(ex_guard["params"]["eye_open"]))
	_save_contact(OUT.path_join("v29_expression_compare.png"), expr_cells, 7, 192, 288)

	_log("=== E. 帧率预设 / 任意帧插值 / 多页图集 / 独立影子导出 ===")
	_check(PoseLibrary.preset_ids().size() == 5, "5 档帧率预设：classic_8 / smooth_12 / standard_24 / high_30 / ultra_60")
	var tm_default := PoseLibrary.resolve_timing("walk", {})
	var tm_12 := PoseLibrary.resolve_timing("walk", {"preset": "smooth_12"})
	var tm_24 := PoseLibrary.resolve_timing("walk", {"preset": "standard_24"})
	var tm_30 := PoseLibrary.resolve_timing("walk", {"preset": "high_30"})
	var tm_60 := PoseLibrary.resolve_timing("walk", {"preset": "ultra_60"})
	_check(int(tm_default["fps"]) == 8 and int(tm_default["frames"]) == 6 and int(tm_12["fps"]) == 12 and int(tm_12["frames"]) == 9 and int(tm_24["frames"]) == 18 and int(tm_30["frames"]) == 22 and int(tm_60["frames"]) == 45, "预设数值：8×6 / 12×9 / 24×18 / 30×22 / 60×45")
	var tm_bad := PoseLibrary.resolve_timing("walk", {"preset": "warp", "fps": 999, "frames": 0})
	_check(int(tm_bad["fps"]) == 60 and int(tm_bad["frames"]) == 1 and (tm_bad["warnings"] as Array).size() >= 3, "非法 fps/帧数/未知预设被夹紧并给出警告")
	var p6a := PoseLibrary.pose_at("walk", 2, "down", 6)
	var p6b := PoseLibrary.pose("walk", 2, "down")
	_check(JSON.stringify(p6a) == JSON.stringify(p6b), "pose_at 在 6 帧下与旧 pose 完全一致")
	var p12 := PoseLibrary.pose_at("walk", 1, "down", 12)
	var p12b := PoseLibrary.pose_at("walk", 2, "down", 12)
	_check(p12.has("frame") and int(p12["frame"]) == 1 and absf(float(p12["upper_bob"]) - float(p12b["upper_bob"])) > 0.1, "pose_at 12 帧相邻帧姿态不同（平滑插值真帧序列）", "bob=%.2f/%.2f" % [float(p12["upper_bob"]), float(p12b["upper_bob"])])
	var pose_keys_ok := true
	for i in range(45):
		var pp := PoseLibrary.pose_at("walk", i, "down", 45)
		for kk in ["root_x", "upper_bob", "torso_rot_deg", "arm_L", "arm_R", "leg_L", "leg_R"]:
			if not pp.has(kk):
				pose_keys_ok = false
	_check(pose_keys_ok, "45 帧序列每帧姿态字段完整")
	# 默认导出保持 34 文件 / 无影子文件
	var pre_def := AnimationExporter.preflight(spec_base, "walk", {})
	_check(bool(pre_def["ok"]) and (pre_def["blocks"] as Array).is_empty() and int(pre_def["pages_per_dir"]) == 1, "默认 classic_8 预检通过、单页 1 页")
	var dir_def := OUT.path_join("exp_default")
	var r_def: Dictionary = AnimationExporter.export_action(spec_base, "walk", {"base_dir": dir_def})
	_check(bool(r_def.get("ok", false)) and (r_def["files"] as Array).size() == 34, "默认导出仍是 34 文件（与 v2.8.2 一致）", "files=%d err=%s" % [(r_def.get("files", []) as Array).size(), r_def.get("error", "")])
	var m_def: Dictionary = r_def.get("meta", {}) if r_def.get("meta", {}) is Dictionary else {}
	_check(not bool((m_def.get("shadow", {}) as Dictionary).get("enabled", true)) and not DirAccess.dir_exists_absolute(_abs(String(r_def.get("dir", "")).path_join("shadow"))), "默认导出不写影子文件、meta.shadow.enabled=false（旧输出零变化）")
	# smooth_12
	var dir_12 := OUT.path_join("exp_smooth12")
	var r_12: Dictionary = AnimationExporter.export_action(spec_base, "walk", {"base_dir": dir_12, "preset": "smooth_12", "scale": 1})
	_check(bool(r_12.get("ok", false)), "smooth_12 导出成功", String(r_12.get("error", "")))
	if bool(r_12.get("ok", false)):
		var d12 := String(r_12["dir"])
		var m12: Dictionary = r_12["meta"]
		var sh12 := Image.load_from_file(_abs(d12.path_join("sheets/down.png")))
		var sf12: SpriteFrames = ResourceLoader.load(String(r_12["tres_res"]), "", ResourceLoader.CACHE_MODE_IGNORE) as SpriteFrames
		_check(int(m12["frames"]) == 9 and int(m12["fps"]) == 12 and sh12 != null and sh12.get_width() == 1728 and sh12.get_height() == 288, "smooth_12：9 帧@12fps，横表 1728×288")
		_check(sf12 != null and sf12.has_animation("walk_down") and sf12.get_frame_count("walk_down") == 9 and absf(sf12.get_animation_speed("walk_down") - 12.0) < 0.01, "smooth_12：walk.tres 9 帧 speed=12")
		_check(absf(float((m12["frame_durations"] as Array)[0]) - 1.0 / 12.0) < 0.0001 and float(m12.get("duration", 0.0)) > 0.74 and float(m12.get("duration", 0.0)) < 0.76, "smooth_12：frame_durations=1/12s，总时长≈0.75s", "duration=%.3f" % float(m12.get("duration", 0.0)))
	# 带独立影子导出
	var dir_sh := OUT.path_join("exp_shadow")
	var r_sh: Dictionary = AnimationExporter.export_action(spec_base, "walk", {"base_dir": dir_sh, "preset": "smooth_12", "shadow": true})
	_check(bool(r_sh.get("ok", false)), "带独立影子层导出成功", String(r_sh.get("error", "")))
	if bool(r_sh.get("ok", false)):
		var dsh2 := String(r_sh["dir"])
		var msh: Dictionary = r_sh["meta"]
		var sh_down := Image.load_from_file(_abs(dsh2.path_join("shadow/down.png")))
		var sh_meta: Dictionary = msh.get("shadow", {})
		_check(sh_down != null and sh_down.get_width() == 1728 and sh_down.get_height() == 288 and bool(sh_meta.get("enabled", false)) and (sh_meta.get("pages", {}) as Dictionary).size() == 4, "独立影子层 shadow/<dir>.png 四向齐全、1728×288、meta.shadow.pages=4 向")
		var body0 := Image.load_from_file(_abs(dsh2.path_join("frames/down/000.png")))
		var body_corner := body0.get_pixel(191, 287).a
		_check(body_corner == 0.0 and sh_down.get_pixel(0, 0).a == 0.0, "角色身体帧与影子帧各自透明底（未混进身体图）")
	# ultra_60 scale=2 多页
	var pre_u := AnimationExporter.preflight(spec_base, "walk", {"preset": "ultra_60", "scale": 2})
	_check(bool(pre_u["ok"]) and int(pre_u["pages_per_dir"]) == 3 and int(pre_u["max_frames_per_page"]) == 21 and (pre_u["warnings"] as Array).size() >= 1, "ultra_60 @2× 预检：单页最多 21 帧、45 帧拆 3 页并警告", str(pre_u.get("pages_per_dir", "")))
	var dir_u := OUT.path_join("exp_ultra60_s2")
	var r_u: Dictionary = AnimationExporter.export_action(spec_base, "walk", {"base_dir": dir_u, "preset": "ultra_60", "scale": 2, "supersample": 1})
	_check(bool(r_u.get("ok", false)), "ultra_60 @2× 导出成功", String(r_u.get("error", "")))
	if bool(r_u.get("ok", false)):
		var du := String(r_u["dir"])
		var mu: Dictionary = r_u["meta"]
		var p1 := Image.load_from_file(_abs(du.path_join("sheets/down_p01.png")))
		var p2 := Image.load_from_file(_abs(du.path_join("sheets/down_p02.png")))
		var p3 := Image.load_from_file(_abs(du.path_join("sheets/down_p03.png")))
		_check(p1 != null and p2 != null and p3 != null and p1.get_width() == 21 * 384 and p1.get_height() == 576 and p3.get_width() == 3 * 384 and p3.get_height() == 576, "多页图集：down_p01=21帧(8064×576) / p02=21帧 / p03=3帧(1152×576)，均不超 8192")
		var pages_m: Dictionary = (mu.get("sheets", {}) as Dictionary).get("down", {})
		var pgs_arr: Array = pages_m.get("pages", []) if pages_m.get("pages", []) is Array else []
		var range_ok := pgs_arr.size() == 3
		var g0 := 0
		if range_ok:
			for pg_i in range(pgs_arr.size()):
				var pd2: Dictionary = pgs_arr[pg_i]
				if int(pd2["frame_start"]) != g0 or (pd2["regions"] as Array).size() != int(pd2["frame_end"]) - int(pd2["frame_start"]) + 1:
					range_ok = false
				g0 = int(pd2["frame_end"]) + 1
		_check(range_ok and g0 == 45 and (mu.get("atlas_pages", []) as Array).size() == 12, "多页元数据：4 向 × 3 页 = 12 条 atlas_pages，帧区间连续覆盖 0..44", "pages=%d" % (mu.get("atlas_pages", []) as Array).size())
		var sf_u: SpriteFrames = ResourceLoader.load(String(r_u["tres_res"]), "", ResourceLoader.CACHE_MODE_IGNORE) as SpriteFrames
		var sf_ok := sf_u != null and sf_u.has_animation("walk_down") and sf_u.get_frame_count("walk_down") == 45 and absf(sf_u.get_animation_speed("walk_down") - 60.0) < 0.01
		if sf_ok:
			for fi2 in range(45):
				var tx: Texture2D = sf_u.get_frame_texture("walk_down", fi2)
				if tx == null or not (tx is AtlasTexture) or (tx as AtlasTexture).atlas == null:
					sf_ok = false
					break
			# 第 22 帧（索引 21）应跨到 p02
			if sf_ok:
				var at21: AtlasTexture = sf_u.get_frame_texture("walk_down", 21) as AtlasTexture
				sf_ok = at21.region == Rect2(0, 0, 384, 576)
		_check(sf_ok, "多页 SpriteFrames：45 帧全部非空可加载，第 22 帧正确引用第 2 页 (0,0,384,576)")
		_check(FileAccess.file_exists(_abs(du.path_join("preview_p01.png"))) and FileAccess.file_exists(_abs(du.path_join("preview_p03.png"))) and FileAccess.file_exists(_abs(du.path_join("sheets/all_directions_p03.png"))), "多页预览联系表 preview_p01..p03 与四向总表 all_directions_p01..p03 落盘")
		var ff_ok := true
		for dd in ["down", "up", "left", "right"]:
			for fi3 in range(45):
				if not FileAccess.file_exists(_abs(du.path_join("frames").path_join(dd).path_join("%03d.png" % fi3))):
					ff_ok = false
					break
		_check(ff_ok, "ultra_60 四向 45 帧逐帧 PNG 共 180 张全部落盘")
		# 证据：第一页预览缩略复制
		if p1 != null:
			p1.save_png(_abs(OUT.path_join("v29_ultra60_down_p01.png")))
	# 预检 block：非法动作与坏角色
	var pre_bad_act := AnimationExporter.preflight(spec_base, "fly_away", {})
	_check(not bool(pre_bad_act["ok"]) and (pre_bad_act["blocks"] as Array).size() >= 1, "预检拒绝未知动作 fly_away")
	var bad_spec: Dictionary = CharacterSpec.blank("clean_youth", 1)
	bad_spec["params"]["height"] = 9.9
	var r_bad: Dictionary = AnimationExporter.export_action(bad_spec, "walk", {"base_dir": OUT.path_join("exp_bad")})
	_check(not bool(r_bad.get("ok", true)) and String(r_bad.get("error", "")).find("严格校验") >= 0, "坏角色（height=9.9 越硬区间）导出前被拒，不落半套帧")

	_log("=== F. 3D 外部角色库契约与三渲二材质 ===")
	var role_root := OUT.path_join("role_lib")
	var role_dir := role_root.path_join("hero_ext")
	DirAccess.make_dir_recursive_absolute(_abs(role_dir))
	# 复制一份真实带骨骼 GLB 作为外部角色模型
	var src_glb := "F:/elin/elin-cn/build/stage_studio/rig/ahe/ahe_rigged.glb"
	var dst_glb := _abs(role_dir.path_join("hero_ext.glb"))
	var copy_err := DirAccess.copy_absolute(src_glb, dst_glb)
	_check(copy_err == OK and FileAccess.file_exists(dst_glb), "测试外部角色 GLB 准备成功", "err=%d" % copy_err)
	var role_json := {
		"id": "hero_ext", "name": "外部测试角色", "source_file": "hero_ext.glb",
		"scale": 1.0, "up_axis": "y", "forward_axis": "-z", "pivot": "feet", "rig_type": "humanoid",
		"actions": {"idle": "idle_breathe", "walk": {"clip": "walk_cycle", "loop": true, "root_motion": "in_place"}},
		"default_camera": {"pitch_deg": 3.0, "margin_pct": 0.1},
		"materials": {"skin": "SkinMat", "hair": "HairMat"},
		"license": {"license": "CC-BY-4.0", "author": "测试作者", "source_url": "https://example.invalid/hero", "commercial_ok": true, "attribution_required": true, "version": "1.0"},
		"version": "1.0",
	}
	_write_text(role_dir.path_join("character.json"), JSON.stringify(role_json, "  "))
	var ins := RoleLibrary.inspect_dir(_abs(role_dir), role_dir)
	_check(bool(ins.get("ok", false)) and String(ins["role"]["id"]) == "hero_ext" and int(ins["role"]["glb_bytes"]) > 1000, "合法外部角色目录校验通过，读到 GLB 字节数与许可", "err=%s" % str(ins.get("blocks", [])))
	var scan_r := RoleLibrary.scan([role_root])
	_check(bool(scan_r.get("ok", false)) and (scan_r.get("roles", {}) as Dictionary).has("hero_ext"), "scan 外部角色根目录自动发现 hero_ext")
	var found_r := RoleLibrary.find_role("hero_ext", _abs(role_dir))
	_check(not found_r.is_empty() and String(found_r.get("name", "")) == "外部测试角色", "find_role 按 id 命中外部角色")
	var credits := RoleLibrary.build_license_credits(found_r)
	_check(credits.find("CC-BY-4.0") >= 0 and credits.find("测试作者") >= 0 and credits.find("需要署名：是") >= 0, "许可清单 credits 文本含许可/作者/署名要求")
	# 异常样例
	var bad_role_dir := role_root.path_join("bad_role")
	DirAccess.make_dir_recursive_absolute(_abs(bad_role_dir))
	var bad_meta := role_json.duplicate(true)
	bad_meta["id"] = "bad_role"
	bad_meta["up_axis"] = "z"
	bad_meta["scale"] = 99.0
	bad_meta["forward_axis"] = "x"
	bad_meta["script"] = "res://evil.gd"
	bad_meta["source_file"] = "missing.glb"
	bad_meta.erase("license")
	_write_text(bad_role_dir.path_join("character.json"), JSON.stringify(bad_meta, "  "))
	var ins_bad := RoleLibrary.inspect_dir(_abs(bad_role_dir), bad_role_dir, true)
	var bad_text := str(ins_bad.get("blocks", []))
	_check(not bool(ins_bad.get("ok", true)) and bad_text.find("up_axis") >= 0 and bad_text.find("scale") >= 0 and bad_text.find("script") >= 0 and bad_text.find("模型文件不存在") >= 0 and bad_text.find("缺少许可") >= 0, "异常角色拦截：错朝向/错比例/嵌脚本/缺模型/严格模式缺许可", bad_text)
	var ins_loose := RoleLibrary.inspect_dir(_abs(bad_role_dir), bad_role_dir, false)
	_check(str(ins_loose.get("warnings", [])).find("forward_axis") >= 0 and str(ins_loose.get("warnings", [])).find("未声明许可") >= 0, "非严格模式：非 -Z 朝向与缺许可给警告（不静默通过）")
	var ins_nofile := RoleLibrary.inspect_dir(_abs(role_root.path_join("nope")), "")
	_check(not bool(ins_nofile.get("found", true)), "没有 character.json 的目录返回 found=false")
	# 三渲二材质替换
	var node3d := Node3D.new()
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mi.mesh = mesh
	var std := StandardMaterial3D.new()
	std.albedo_color = Color("#c05030")
	mi.material_override = std
	node3d.add_child(mi)
	root.add_child(node3d)
	var tp_pbr := ToonPreset.apply(node3d, "pbr")
	_check(bool(tp_pbr.get("ok", false)) and int(tp_pbr.get("applied", -1)) == 0 and mi.get_surface_override_material(0) == null, "三渲二 pbr 预设不改任何材质（旧烘焙默认不变）")
	var tp_flat := ToonPreset.apply(node3d, "guofeng_flat")
	var ov := mi.get_surface_override_material(0) as ShaderMaterial
	_check(bool(tp_flat.get("ok", false)) and int(tp_flat.get("applied", 0)) == 1 and int(tp_flat.get("surfaces", 0)) >= 1 and ov != null and ov.shader != null and ov.next_pass is ShaderMaterial, "国风平涂预设：表面替换为分阶 ShaderMaterial 且带反壳描边 next_pass", str(tp_flat))
	_check(ov != null and ov.shader.code.find("color_steps") >= 0 and ov.shader.code.find("DIFFUSE_LIGHT") >= 0 and (ov.next_pass as ShaderMaterial).shader.code.find("cull_front") >= 0, "三渲二 Shader 含分阶光照与反壳描边代码")
	var tp_bad := ToonPreset.apply(node3d, "does_not_exist")
	_check(not bool(tp_bad.get("ok", true)), "非法三渲二预设名被拒绝")
	_check(ToonPreset.preset_ids().size() == 4 and ToonPreset.is_valid("soft_paper") and ToonPreset.is_valid("clean_outline"), "三渲二 4 预设齐全")
	node3d.queue_free()

	_log("=== G. 运行时组件 CharacterSprite / CharacterShadow ===")
	var rt_base := OUT.path_join("runtime_export")
	var r_walk: Dictionary = AnimationExporter.export_action(spec_base, "walk", {"base_dir": rt_base, "shadow": true})
	var r_stand: Dictionary = AnimationExporter.export_action(spec_base, "stand", {"base_dir": rt_base, "shadow": true})
	_check(bool(r_walk.get("ok", false)) and bool(r_stand.get("ok", false)), "运行时测试导出 walk / stand 成功")
	if bool(r_walk.get("ok", false)) and bool(r_stand.get("ok", false)):
		var wdir := String(r_walk["dir"])
		var sdir := String(r_stand["dir"])
		var caster := CharacterSprite.new()
		root.add_child(caster)
		var ok_load := caster.load_action_exports([wdir, sdir])
		_check(ok_load and caster.available_actions().size() == 2 and caster.has_action("walk") and caster.has_action("stand"), "CharacterSprite 加载多动作导出目录，识别 walk/stand 与 4 向", str(caster.available_actions()))
		var sh_node := CharacterShadow.new()
		root.add_child(sh_node)
		var sh_meta_from_export: Dictionary = r_walk["meta"]
		var ok_sh := sh_node.load_from_export(sh_meta_from_export, wdir)
		_check(ok_sh, "CharacterShadow 读取导出影子页与 ShadowSpec")
		caster.attach_shadow(sh_node)
		var missing_hits: Array = []
		caster.action_missing.connect(func(a: String, d: String): missing_hits.append(a + ":" + d))
		var frame_hits: Array = []
		caster.character_frame_changed.connect(func(fi: int, a: String, d: String): frame_hits.append("%s_%s_%d" % [a, d, fi]))
		var ok_play := caster.play("walk", "left", true)
		_check(ok_play and caster.current_action == "walk" and caster.current_direction == "left" and caster.is_playing(), "play('walk','left',true) 成功并开始播放")
		await process_frame
		await process_frame
		_check(caster.set_direction("up") and caster.current_direction == "up" and caster.has_action("walk", "up"), "set_direction('up') 切到 walk_up 且保持可播")
		caster.set_speed_scale(2.5)
		_check(absf(caster.speed_scale_factor - 2.5) < 0.001 and absf(caster.get_sprite().speed_scale - 2.5) < 0.001, "set_speed_scale(2.5) 同步到 AnimatedSprite2D.speed_scale")
		var ok_missing := caster.play("fly_away", "down")
		_check(ok_missing and missing_hits.size() == 1 and String(missing_hits[0]) == "fly_away:down" and caster.current_action == "stand", "缺动作 fly_away：发 action_missing 信号并显式回退 stand（不崩不静默）", "fallback=%s hits=%s" % [caster.current_action, str(missing_hits)])
		caster.set_shadow_enabled(false)
		_check(sh_node.visible == false, "set_shadow_enabled(false) 关闭跟随影子节点可见性")
		caster.set_shadow_enabled(true)
		caster.play("walk", "down", true)
		await process_frame
		_check(sh_node.visible == true and sh_node.runtime_enabled == true and sh_node.current_direction == "down", "影子跟随当前动作/方向，开启后恢复可见")
		# 缺动作且没有 fallback：空组件应返回 false
		var empty_caster := CharacterSprite.new()
		root.add_child(empty_caster)
		_check(not empty_caster.play("walk", "down", true) and empty_caster.last_error != "", "未加载导出的空 CharacterSprite 播放返回 false 并说明原因")
		empty_caster.queue_free()
		caster.queue_free()
		sh_node.queue_free()

	_log("=== 汇总 ===")
	_log("SUMMARY character_studio_v29_test: PASS=%d FAIL=%d" % [_pass, _fail])
	if _fail > 0:
		_log("FAILED: " + ", ".join(_fails))
	quit(0 if _fail == 0 else 1)