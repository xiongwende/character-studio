extends SceneTree
## 随机人物工坊 R2.8.2 · 头部/头发/帽子/发饰/胡须 四向渲染专项回归
## 用法：godot --headless --path <工程根> --script res://addons/character_studio/tests/paperdoll_r2_head_render_test.gd
## 覆盖：6 发型/4 帽/2 发饰/4 胡须 × 四向可见性；披发侧视不压脸；书生巾正面无飘带；合法发型×帽组合；7 动作×6 帧×4 向无报错；证据联系表。

const CharacterFactory := preload("res://addons/character_studio/paperdoll/spec/character_factory.gd")
const CharacterRenderer := preload("res://addons/character_studio/paperdoll/render/character_renderer.gd")
const PartLibrary := preload("res://addons/character_studio/paperdoll/parts/part_library.gd")
const CompatRules := preload("res://addons/character_studio/paperdoll/parts/compat_rules.gd")
const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")
const BodyFormula := preload("res://addons/character_studio/paperdoll/formula/body_formula.gd")
const FaceFormula := preload("res://addons/character_studio/paperdoll/formula/face_formula.gd")
const PaletteFormula := preload("res://addons/character_studio/paperdoll/formula/palette_formula.gd")
const PoseLibrary := preload("res://addons/character_studio/paperdoll/motion/pose_library.gd")

const SEED := 20261220
const OUT := "res://build/stage_studio/paperdoll_test/r2/head_audit"
const REPORT := OUT + "/paperdoll_r2_head_render_report.txt"
const DIRS := ["down", "up", "left", "right"]
const HAIRS := ["hair_low_bun", "hair_high_bun", "hair_long", "hair_short_tied", "hair_scholar_bun", "hair_bald"]
const HATS := ["hat_douli", "hat_headwrap", "hat_scholar_scarf", "hat_straw"]
const ORNAMENTS := ["hair_ornament_pin", "hair_ornament_ribbon"]
const BEARDS := ["beard_goatee", "beard_mustache", "beard_stubble", "beard_full"]

var _lines: Array[String] = []
var _pass := 0
var _fail := 0
var _avatar_cache: Dictionary = {}


func _init() -> void:
	call_deferred("_run")


func _log(s: String) -> void:
	_lines.append(s)
	print("[head_render] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _spec(pid: String, patch: Dictionary = {}) -> Dictionary:
	var sp: Dictionary = CharacterFactory.make_random_spec(SEED, pid).duplicate(true)
	var sl: Dictionary = (sp.get("slots", {}) as Dictionary).duplicate(true)
	var full := {
		"hair": "hair_low_bun", "hat": "hat_none", "hair_ornament": "hair_ornament_none", "beard": "beard_none",
	}
	for k in patch.keys():
		full[String(k)] = patch[k]
	for k2 in full.keys():
		sl[String(k2)] = full[k2]
	sp["slots"] = PartLibrary.expand_slots(sl, pid)
	return sp


func _render(spec: Dictionary, dir: String, scale: int = 1, ss: int = 1, action: String = "", frame: int = 0) -> Image:
	var opts := {"scale": scale, "supersample": ss}
	if action != "":
		opts["action"] = action
		opts["frame"] = frame
	return CharacterRenderer.render(spec, dir, opts)


func _img_cache_key(spec: Dictionary, dir: String, action: String = "", frame: int = 0) -> String:
	return "%d|%s|%s|%d|%s" % [hash(spec.get("slots", {})), hash(spec.get("params", {})), dir, frame, action]


func _diff_count(a: Image, b: Image, region: Rect2i = Rect2i()) -> int:
	if a == null or b == null:
		return -1
	if a.get_size() != b.get_size():
		return -1
	var w := a.get_width()
	var h := a.get_height()
	var r := region if region.size.x > 0 and region.size.y > 0 else Rect2i(0, 0, w, h)
	r = r.intersection(Rect2i(0, 0, w, h))
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			var d := absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) + absf(ca.a - cb.a)
			if d > 0.10:
				n += 1
	return n


func _alpha_nonempty(img: Image) -> bool:
	if img == null or img.is_empty():
		return false
	for y in range(0, img.get_height(), 6):
		for x in range(0, img.get_width(), 6):
			if img.get_pixel(x, y).a > 0.05:
				return true
	return false


func _color_near(c: Color, target: Color, tol: float = 0.045) -> bool:
	return absf(c.r - target.r) <= tol and absf(c.g - target.g) <= tol and absf(c.b - target.b) <= tol


func _region_ratio(img: Image, rect: Rect2i, target: Color, tol: float = 0.045) -> float:
	var n := 0
	var hit := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var c := img.get_pixel(x, y)
			n += 1
			if c.a > 0.5 and _color_near(c, target, tol):
				hit += 1
	return float(hit) / float(maxi(1, n))


func _resolved_colors(spec: Dictionary) -> Dictionary:
	var params: Dictionary = spec.get("params", {})
	var palette_id := String(spec.get("palette", "qinghe"))
	var variation := float(params.get("palette_variation", 0.0))
	var seed_i := int(spec.get("seed", 1))
	var c := PaletteFormula.resolve(palette_id, variation, "%d|%s" % [seed_i, palette_id])
	if c.is_empty():
		c = PaletteFormula.resolve("qinghe", 0.0, "fallback")
	return c


func _make_sheet(path: String, rows: Array, scale: int = 2) -> void:
	var cw := 192 * scale
	var ch := 288 * scale
	var cols := 4
	var img := Image.create(cw * cols, ch * rows.size(), false, Image.FORMAT_RGBA8)
	img.fill(Color("#f3ead8"))
	for r in range(rows.size()):
		var row_specs: Array = rows[r]
		for ci in range(cols):
			var cell: Image = _render(row_specs[ci], String(DIRS[ci]), scale, 2)
			if cell != null:
				img.blend_rect(cell, Rect2i(0, 0, cw, ch), Vector2i(ci * cw, r * ch))
			for yy in range(ch * r, ch * (r + 1)):
				if ci > 0:
					img.set_pixel(ci * cw, yy, Color("#b9a98a"))
			for xx in range(cw * cols):
				img.set_pixel(xx, ch * r, Color("#b9a98a"))
				img.set_pixel(xx, ch * (r + 1) - 1, Color("#b9a98a"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	img.save_png(ProjectSettings.globalize_path(path))
	_log("SHEET " + path + " rows=" + str(rows.size()))


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))

	# ---------- 1) 6 种发型 × 4 向：两两必须不同，且左右侧面必须出现该发型特征 ----------
	var base := _spec("round_aunt")
	var hair_cache: Dictionary = {}
	for h in HAIRS:
		var hsp := _spec("round_aunt", {"hair": h})
		for d in DIRS:
			hair_cache["%s|%s" % [h, d]] = _render(hsp, String(d), 1, 1)
	var min_pair := 999999
	var bad_pairs: Array = []
	for i in range(HAIRS.size()):
		for j in range(i + 1, HAIRS.size()):
			for d in DIRS:
				var dc := _diff_count(hair_cache["%s|%s" % [HAIRS[i], d]], hair_cache["%s|%s" % [HAIRS[j], d]])
				min_pair = mini(min_pair, dc)
				if dc < 40:
					bad_pairs.append("%s vs %s @%s diff=%d" % [HAIRS[i], HAIRS[j], d, dc])
	_check(bad_pairs.is_empty(), "6 种发型在 4 个方向两两可区分（发髻/披发/短束/书生髻/光头均真实绘制）", "最小像素差=%d %s" % [min_pair, str(bad_pairs.slice(0, 4))])

	# 6 发型四向图
	var rows_hair: Array = []
	for h2 in HAIRS:
		rows_hair.append([_spec("round_aunt", {"hair": h2}), _spec("round_aunt", {"hair": h2}), _spec("round_aunt", {"hair": h2}), _spec("round_aunt", {"hair": h2})])
	_make_sheet(OUT + "/01_hair_6x4.png", rows_hair, 2)

	# ---------- 2) 披发左右侧面：耳前/颈前无黑色发条，后脑/背后仍有长发 ----------
	var colors := _resolved_colors(base)
	var hair_col: Color = colors["hair"]
	var hl_left: Image = _render(_spec("round_aunt", {"hair": "hair_long"}), "left", 2, 2)
	var hl_right: Image = _render(_spec("round_aunt", {"hair": "hair_long"}), "right", 2, 2)
	var front_l := _region_ratio(hl_left, Rect2i(96 * 2, 96 * 2, 7 * 2, 14 * 2), hair_col, 0.05)
	var front_r := _region_ratio(hl_right, Rect2i(90 * 2, 96 * 2, 7 * 2, 14 * 2), hair_col, 0.05)
	var back_l := _region_ratio(hl_left, Rect2i(106 * 2, 96 * 2, 9 * 2, 14 * 2), hair_col, 0.05)
	var back_r := _region_ratio(hl_right, Rect2i(76 * 2, 96 * 2, 11 * 2, 14 * 2), hair_col, 0.05)
	_check(front_l < 0.08 and front_r < 0.08, "披发（hair_long）左右侧视耳前/颈前不再压一条“辫子”状发条", "左前=%.3f 右前=%.3f" % [front_l, front_r])
	_check(back_l > 0.50 and back_r > 0.50, "披发（hair_long）左右侧视脑后/背后长发仍完整显示", "左后=%.3f 右后=%.3f" % [back_l, back_r])

	# ---------- 3) 4 种帽 × 4 向 × 每种合法发型：每顶帽在四个方向都必须可见 ----------
	var hat_bad: Array = []
	var hat_min := 999999
	var hat_checks := 0
	for h3 in HAIRS:
		var no_hat := _spec("round_aunt", {"hair": h3, "hat": "hat_none"})
		for ht in HATS:
			var trial_slots: Dictionary = (no_hat.get("slots", {}) as Dictionary).duplicate(true)
			var conflict := CompatRules.explain_slot_conflict(trial_slots, "round_aunt", "hat", ht)
			if conflict != "":
				continue
			var with_hat := _spec("round_aunt", {"hair": h3, "hat": ht})
			for d2 in DIRS:
				var a := _render(no_hat, String(d2), 1, 1)
				var b := _render(with_hat, String(d2), 1, 1)
				var dc2 := _diff_count(a, b)
				hat_min = mini(hat_min, dc2)
				hat_checks += 1
				if dc2 < 30:
					hat_bad.append("%s+%s@%s=%d" % [h3, ht, d2, dc2])
	_check(hat_bad.is_empty() and hat_checks >= 60, "4 种帽子在所有合法发型 × 4 方向均真实显示（斗笠/布包头/书生巾/草帽）", "检查=%d 最小差=%d %s" % [hat_checks, hat_min, str(hat_bad.slice(0, 4))])

	var rows_hat: Array = []
	for ht2 in HATS:
		var hrow: Array = []
		for d3 in DIRS:
			hrow.append(_spec("round_aunt", {"hair": "hair_low_bun", "hat": ht2}))
		rows_hat.append(hrow)
	_make_sheet(OUT + "/02_hats_4x4.png", rows_hat, 2)

	# ---------- 4) 发饰（簪/布带）× 非光头发型 × 4 向：每项可见；光头不画 ----------
	var orn_bad: Array = []
	var orn_min := 999999
	var orn_checks := 0
	for h4 in HAIRS:
		for orn in ORNAMENTS:
			var no_orn := _spec("round_aunt", {"hair": h4, "hair_ornament": "hair_ornament_none"})
			var with_orn := _spec("round_aunt", {"hair": h4, "hair_ornament": orn})
			for d4 in DIRS:
				var dc4 := _diff_count(_render(no_orn, String(d4), 1, 1), _render(with_orn, String(d4), 1, 1))
				if h4 == "hair_bald":
					if dc4 != 0:
						orn_bad.append("光头不应有发饰 %s@%s=%d" % [orn, d4, dc4])
					continue
				orn_checks += 1
				orn_min = mini(orn_min, dc4)
				if dc4 < 8:
					orn_bad.append("%s+%s@%s=%d" % [h4, orn, d4, dc4])
	_check(orn_bad.is_empty() and orn_checks >= 40, "木簪/布带在所有非光头发型 × 4 方向均可见，光头不误画且无 col[wood] 空引用", "检查=%d 最小差=%d %s" % [orn_checks, orn_min, str(orn_bad.slice(0, 4))])

	for orn2 in ORNAMENTS:
		var rows_orn: Array = []
		for h5 in HAIRS:
			var orow: Array = []
			for d5 in DIRS:
				orow.append(_spec("round_aunt", {"hair": h5, "hair_ornament": orn2}))
			rows_orn.append(orow)
		_make_sheet(OUT + "/03_%s_6x4.png" % orn2.replace("hair_ornament_", "ornament_"), rows_orn, 2)

	# ---------- 5) 书生巾：正面无垂到胸前的飘带；背面/侧面飘带仍在 ----------
	var sc_base := _spec("round_aunt", {"hair": "hair_low_bun", "hat": "hat_none"})
	var sc_hat := _spec("round_aunt", {"hair": "hair_low_bun", "hat": "hat_scholar_scarf"})
	var down_diff_below := _diff_count(_render(sc_base, "down", 1, 1), _render(sc_hat, "down", 1, 1), Rect2i(30, 92, 132, 60))
	var down_diff_head := _diff_count(_render(sc_base, "down", 1, 1), _render(sc_hat, "down", 1, 1), Rect2i(40, 0, 112, 88))
	var up_diff := _diff_count(_render(sc_base, "up", 1, 1), _render(sc_hat, "up", 1, 1))
	var left_diff := _diff_count(_render(sc_base, "left", 1, 1), _render(sc_hat, "left", 1, 1))
	var right_diff := _diff_count(_render(sc_base, "right", 1, 1), _render(sc_hat, "right", 1, 1))
	_check(down_diff_below == 0 and down_diff_head > 60, "书生巾正面只在头部显示，不在胸前/脸侧垂两条“辫子”状飘带", "正面头区差=%d 肩下区差=%d" % [down_diff_head, down_diff_below])
	_check(up_diff > 80 and left_diff > 60 and right_diff > 60, "书生巾背面与左右侧面仍完整显示帽体/飘带", "背=%d 左=%d 右=%d" % [up_diff, left_diff, right_diff])
	_make_sheet(OUT + "/04_scholar_scarf_4dir.png", [[sc_hat, sc_hat, sc_hat, sc_hat]], 2)

	# ---------- 6) 5 种胡须（含无）× 四向：正面/左右可区分，背面不画 ----------
	var beard_bad: Array = []
	var beard_min := 999999
	var b_base := _spec("strong_man", {"hair": "hair_short_tied", "hat": "hat_none", "hair_ornament": "hair_ornament_none", "beard": "beard_none"})
	for bd in BEARDS:
		var b_spec := _spec("strong_man", {"hair": "hair_short_tied", "hat": "hat_none", "hair_ornament": "hair_ornament_none", "beard": bd})
		for db in DIRS:
			var dcb := _diff_count(_render(b_base, String(db), 1, 1), _render(b_spec, String(db), 1, 1))
			if db == "up":
				if dcb != 0:
					beard_bad.append("%s 背面不应出现胡须 diff=%d" % [bd, dcb])
				continue
			beard_min = mini(beard_min, dcb)
			if dcb < 4:
				beard_bad.append("%s@%s=%d" % [bd, db, dcb])
	_check(beard_bad.is_empty(), "4 种胡须在正面与左右侧面均可见、背面不穿到后脑", "最小差=%d %s" % [beard_min, str(beard_bad.slice(0, 4))])
	var rows_beard: Array = []
	for bd2 in (["beard_none"] + BEARDS):
		var brow: Array = []
		for d6 in DIRS:
			brow.append(_spec("strong_man", {"hair": "hair_short_tied", "hat": "hat_none", "hair_ornament": "hair_ornament_none", "beard": bd2}))
		rows_beard.append(brow)
	_make_sheet(OUT + "/05_beards_5x4.png", rows_beard, 2)

	# ---------- 7) 8 母版四向 + child 双丸子/帽子四向 ----------
	var rows_presets: Array = []
	for pid in LibraryData.get_preset_ids():
		var psp := _spec(String(pid))
		rows_presets.append([psp, psp, psp, psp])
	_make_sheet(OUT + "/06_presets_8x4.png", rows_presets, 2)
	var child_patches := [
		{"hair": "hair_short_tied", "hat": "hat_none", "hair_ornament": "hair_ornament_ribbon"},
		{"hair": "hair_short_tied", "hat": "hat_headwrap", "hair_ornament": "hair_ornament_none"},
		{"hair": "hair_short_tied", "hat": "hat_douli", "hair_ornament": "hair_ornament_none"},
		{"hair": "hair_short_tied", "hat": "hat_scholar_scarf", "hair_ornament": "hair_ornament_none"},
	]
	var rows_child: Array = []
	for cp in child_patches:
		var csp := _spec("child", cp)
		rows_child.append([csp, csp, csp, csp])
	_make_sheet(OUT + "/07_child_4x4.png", rows_child, 2)

	# ---------- 8) 7 套动作 × 6 帧 × 4 向 × 4 头部配置：全部可渲染、非空 ----------
	var act_specs: Array = [
		_spec("round_aunt", {"hair": "hair_long", "hat": "hat_none", "hair_ornament": "hair_ornament_none"}),
		_spec("round_aunt", {"hair": "hair_low_bun", "hat": "hat_straw", "hair_ornament": "hair_ornament_none"}),
		_spec("round_aunt", {"hair": "hair_low_bun", "hat": "hat_douli", "hair_ornament": "hair_ornament_ribbon"}),
		_spec("clean_youth", {"hair": "hair_scholar_bun", "hat": "hat_scholar_scarf", "hair_ornament": "hair_ornament_none"}),
	]
	var null_imgs: Array = []
	var rendered := 0
	for asp in act_specs:
		for aid in PoseLibrary.action_ids():
			for fr in range(6):
				for da in DIRS:
					var im: Image = _render(asp, String(da), 1, 1, String(aid), fr)
					rendered += 1
					if not _alpha_nonempty(im):
						null_imgs.append("%s#%d@%s" % [aid, fr, da])
	_check(null_imgs.is_empty() and rendered == 672, "7 套动作 × 6 帧 × 4 方向 × 4 种头部配置全部可渲染且非空", "渲染=%d 空图=%d %s" % [rendered, null_imgs.size(), str(null_imgs.slice(0, 4))])

	# 动作对照条：披发行走左侧 6 帧（确认行走时也不在脸前挂发条）
	var rows_walk: Array = []
	for fr2 in range(6):
		var wsp := _spec("round_aunt", {"hair": "hair_long", "hat": "hat_none", "hair_ornament": "hair_ornament_none"})
		rows_walk.append(_render(wsp, "left", 2, 2, "walk", fr2))
	var strip := Image.create(384 * 6, 576, false, Image.FORMAT_RGBA8)
	strip.fill(Color("#f3ead8"))
	for i in range(rows_walk.size()):
		var wi: Image = rows_walk[i]
		if wi != null:
			strip.blend_rect(wi, Rect2i(0, 0, 384, 576), Vector2i(i * 384, 0))
	strip.save_png(ProjectSettings.globalize_path(OUT + "/08_walk_left_long_hair_6frames.png"))
	_log("SHEET " + OUT + "/08_walk_left_long_hair_6frames.png cols=6")

	_finish()


func _finish() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REPORT.get_base_dir()))
	var tail := "=== SUMMARY paperdoll_r2_head_render_test: PASS=%d FAIL=%d ===" % [_pass, _fail]
	_lines.append(tail)
	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)