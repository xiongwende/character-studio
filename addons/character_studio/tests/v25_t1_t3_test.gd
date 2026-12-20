extends SceneTree
## CharacterStudio v2.5 · T1–T3 实窗验收（左侧导航 / 舞台分级 / 建模·烘焙分级+预览修复）
## 用法（窗口模式，不要 --headless）：
##   godot --path <工程根> --resolution 1280x720 --script res://addons/character_studio/tests/v25_t1_t3_test.gd
##   godot --path <工程根> --resolution 1920x1080 --script res://addons/character_studio/tests/v25_t1_t3_test.gd

const RootScript := preload("res://addons/character_studio/workshop_root.gd")
const BakerScript := preload("res://addons/character_studio/bake3d/sprite_baker.gd")

var OUT := "res://build/stage_studio/v250_t1t3_test_1280"
var REPORT := "res://build/stage_studio/v250_t1t3_test_1280/v250_t1t3_report.txt"
var _lines: Array[String] = []
var _fail := 0
var _pass := 0
var _t0 := 0
var wr: Control


func _init() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _log(s: String) -> void:
	_lines.append(s)
	print("[v250_t1t3] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_log("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _abs(res_path: String) -> String:
	return ProjectSettings.globalize_path(res_path)


func _save_shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img != null:
		var p := OUT.path_join(name)
		img.save_png(_abs(p))
		_log("  SHOT %s %dx%d" % [p, img.get_width(), img.get_height()])


func _run() -> void:
	_t0 = Time.get_ticks_msec()
	if int(root.size.x) <= 1400:
		OUT = "res://build/stage_studio/v250_t1t3_test_1280"
	else:
		OUT = "res://build/stage_studio/v250_t1t3_test_1920"
	REPORT = OUT.path_join("v250_t1t3_report.txt")
	DirAccess.make_dir_recursive_absolute(_abs(OUT))
	_log("window=%dx%d logical=%dx%d out=%s" % [int(root.size.x), int(root.size.y), int(root.get_visible_rect().size.x), int(root.get_visible_rect().size.y), OUT])

	wr = RootScript.new()
	wr.set("plugin_dir", "res://addons/character_studio")
	root.add_child(wr)
	wr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wr.size = root.get_visible_rect().size
	await _frames(10)

	await _test_t1_shell()
	await _test_t2_stage()
	await _test_t3_sculta_bake()
	_finish()


func _test_t1_shell() -> void:
	_log("=== T1 主壳：左侧导航 / 顶部栏 / 底部任务条 / 指南 / 完整检查器开关 ===")
	_check(wr.has_method("open_guide") and wr.has_method("set_full_inspector"), "主壳提供使用指南与完整检查器公共入口")
	var navs: Array = wr.get("_nav_buttons") as Array
	_check(navs.size() == 4, "左侧导航 4 个工坊按钮", "count=%d" % navs.size())
	var titles: Array[String] = []
	for b in navs:
		titles.append((b as Button).text.replace("\n", " / "))
	_check(titles.size() == 4 and titles[0].find("角色工坊") >= 0 and titles[1].find("舞台工坊") >= 0 and titles[2].find("资源包·提示词") >= 0 and titles[3].find("建模·烘焙") >= 0, "导航标题与副标题齐全", str(titles))
	_check((wr.get("_tab_buttons") as Array).size() == 4 and (wr.get("_pages") as Array).size() == 4, "旧四页签接口兼容（_tab_buttons/_pages 各 4 项）")
	_check(int(wr.get("_active_tab")) == 0, "默认进入角色工坊")
	var pt: Label = wr.get("_page_title") as Label
	var pd: Label = wr.get("_page_desc") as Label
	_check(pt != null and pt.text == "角色工坊" and pd != null and pd.text.find("成品") >= 0, "顶部栏显示当前工坊与一句用途", pt.text if pt != null else "null")
	var ft: Button = wr.get("_full_toggle") as Button
	_check(ft != null and ft.disabled, "角色工坊（本期未改）完整检查器按钮置灰并保留兼容")
	_check(wr.call("is_guide_open") == false, "使用指南默认关闭")
	wr.call("open_guide")
	await _frames(4)
	_check(wr.call("is_guide_open") == true, "点使用指南后弹窗打开")
	await _save_shot("01_guide.png")
	wr.call("close_guide")
	await _frames(3)
	_check(wr.call("is_guide_open") == false, "使用指南可关闭")
	await _save_shot("02_role_shell.png")

	wr.call("show_tab", 1)
	await _frames(6)
	_check(pt.text == "舞台工坊" and pd.text.find("云溪主街") >= 0, "切到舞台工坊后顶部栏同步更新用途", pd.text)
	_check(not ft.disabled and ft.text.find("完整检查器") >= 0, "舞台工坊完整检查器开关可用")
	wr.call("show_tab", 2)
	await _frames(3)
	_check(ft.disabled, "资源包·提示词（T4 未改）完整检查器按钮置灰")


func _test_t2_stage() -> void:
	_log("=== T2 舞台工坊：三步新手区 + 完整检查器保留旧控件 ===")
	wr.call("show_tab", 1)
	await _frames(8)
	var sp = wr.get("stage_panel")
	_check(sp != null, "舞台面板已挂载")
	if sp == null:
		return
	var cards: Dictionary = sp.get("_preset_cards") as Dictionary
	_check(cards.size() == 3 and cards.has("morning") and cards.has("dusk") and cards.has("rain_night"), "左侧有 3 张气氛卡片")
	var morning_btn: Button = cards.get("morning") as Button
	_check(morning_btn != null and morning_btn.text.find("清晨薄雾") >= 0 and morning_btn.text.find("适合白天") >= 0, "气氛卡用大白话描述用途", morning_btn.text.replace("\n", " / ") if morning_btn != null else "null")
	var rs: ScrollContainer = sp.get("_right_scroll") as ScrollContainer
	var fb: Button = sp.get("_full_btn") as Button
	_check(rs != null and not rs.visible and fb != null and fb.text.find("完整检查器") >= 0, "默认简洁模式：右侧完整检查器收起")
	var sw: Node3D = sp.get("world") as Node3D
	_check(sw != null and int(sw.call("get_stats").get("modules", 0)) == 4, "舞台世界仍加载 4 个模块")
	await _save_shot("03_stage_beginner.png")

	# 切气氛：卡片可用且不破坏预设选择
	(dusk_card(cards)).pressed.emit()
	await _frames(6)
	_check(str(sw.get("current_preset")) == "dusk", "点黄昏卡片后世界切到 dusk", str(sw.get("current_preset")))
	await _save_shot("04_stage_dusk.png")
	(cards.get("morning") as Button).pressed.emit()
	await _frames(5)

	# 展开完整检查器：旧控件都在
	fb.button_pressed = true
	await _frames(6)
	_check(rs.visible and bool(sp.call("is_full_mode")), "点完整检查器后右栏展开")
	var old_keys := ["_seed_spin", "_sun_yaw_row", "_sun_pitch_row", "_sun_energy_row", "_fog_row", "_glow_row", "_exposure_row", "_ortho_row", "_yaw_row", "_pitch_row", "_dof_check", "_stats_label"]
	var miss: Array[String] = []
	for k in old_keys:
		if sp.get(k) == null:
			miss.append(k)
	_check(miss.is_empty(), "舞台旧灯光/镜头/种子/读数控件全部保留", "missing=" + str(miss))
	_check((sp.get("_show_checks") as Dictionary).size() == 9 and sp.get("_modules_box") != null, "9 个显示开关与模块库仍在完整检查器内")
	_check(ft_sync_stage(), "主壳顶部开关与舞台完整检查器状态同步")
	await _save_shot("05_stage_full.png")

	# 用顶部开关收起
	wr.call("set_full_inspector", false)
	await _frames(4)
	_check(not rs.visible and not bool(sp.call("is_full_mode")), "顶部开关可收起舞台完整检查器")


func dusk_card(cards: Dictionary) -> Button:
	return cards.get("dusk") as Button


func ft_sync_stage() -> bool:
	var ft: Button = wr.get("_full_toggle") as Button
	return ft != null and ft.button_pressed and ft.text.find("收起") >= 0


func _test_t3_sculta_bake() -> void:
	_log("=== T3 建模·烘焙：进入有预览 / 可播放 / 模板卡片 / 完整检查器 ===")
	wr.call("show_tab", 3)
	await _frames(8)
	var cp = wr.get("sculta_panel")
	_check(cp != null, "建模·烘焙面板已挂载")
	if cp == null:
		return

	# 3D→2D 烘焙页
	cp.call("show_subtab", 1)
	cp.call("select_bake_role", "ahe")
	await _frames(8)
	var bp: TextureRect = cp.get("_bake_preview") as TextureRect
	var hint: Label = cp.get("_bake_empty_hint") as Label
	var view_opt: OptionButton = cp.get("_bake_view_opt") as OptionButton
	var dir_opt: OptionButton = cp.get("_bake_view_dir_opt") as OptionButton
	_check(bp != null and bp.texture != null, "进入烘焙页自动显示已有成品预览（不再空白）", "tex=%s" % ("有" if bp != null and bp.texture != null else "无"))
	_check(hint != null and not hint.visible, "已有成品时隐藏空状态提示")
	_check(view_opt != null and view_opt.item_count == 4 and dir_opt != null and dir_opt.item_count == 4, "预览台有 总览/待机/行走/小跑 × 4 方向选项")
	_check(str((cp.call("_collect_bake_options") as Dictionary).get("cell", "")) == "standard", "烘焙默认参数仍为 standard（旧断言不变）")
	await _save_shot("06_bake_overview.png")

	# 播放行走·朝左
	view_opt.select(2)
	cp.call("_on_bake_view_selected", 2)
	dir_opt.select(1)
	cp.call("_on_bake_view_dir_selected", 1)
	await _frames(4)
	_check(str(cp.get("_preview_action")) == "walk" and str(cp.get("_preview_dir")) == "left", "切到 行走·朝左 预览模式")
	var atlas: AtlasTexture = cp.get("_preview_atlas") as AtlasTexture
	_check(atlas != null and atlas.region.size == Vector2(192, 288), "行走预览使用 192×288 单格图集", str(atlas.region) if atlas != null else "null")
	var r0 := atlas.region.position if atlas != null else Vector2.ZERO
	await create_timer(0.42).timeout
	var r1 := atlas.region.position if atlas != null else Vector2.ZERO
	_check(r1 != r0, "播放中图集区域随帧推进（不是静态图）", "before=%s after=%s" % [str(r0), str(r1)])
	var info: Label = cp.get("_bake_play_info") as Label
	_check(info != null and info.text.find("行走") >= 0 and info.text.find("朝左") >= 0 and info.text.find("播放中") >= 0, "预览状态写明动作/方向/帧号/fps", info.text if info != null else "null")
	(cp.get("_bake_play_btn") as Button).pressed.emit()
	await _frames(3)
	_check(str(cp.get("_preview_playing")) == "False" or not bool(cp.get("_preview_playing")), "暂停按钮可暂停逐帧播放")
	_check((cp.get("_bake_play_btn") as Button).text == "播放", "暂停后按钮变为播放")
	await _save_shot("07_bake_play_walk_left.png")
	(cp.get("_bake_play_btn") as Button).pressed.emit()
	await _frames(2)

	# 切角色自动刷新预览
	cp.call("select_bake_role", "res_gu")
	await _frames(6)
	var has_gu := bool(cp.call("_has_bake_output", "res_gu"))
	_check(bp.texture != null, "切到顾婶后预览仍自动加载（有成品看成品，无成品显示空状态）", "has_out=%s" % str(has_gu))
	cp.call("select_bake_role", "ahe")
	await _frames(4)

	# 烘焙页完整检查器
	var bfull: Button = cp.get("_bake_full_btn") as Button
	var binsp: ScrollContainer = cp.get("_bake_inspector") as ScrollContainer
	var adv_box: VBoxContainer = cp.get("_bake_advanced_box") as VBoxContainer
	var more_box: VBoxContainer = cp.get("_bake_more_box") as VBoxContainer
	_check(bfull != null and binsp != null and not binsp.visible, "烘焙页默认简洁：完整检查器收起")
	_check(adv_box != null and more_box != null and not adv_box.visible and not more_box.visible, "高级参数/批量历史默认仍收起")
	bfull.button_pressed = true
	await _frames(5)
	_check(binsp.visible and bool(cp.call("is_full_mode")), "点完整检查器展开烘焙右栏")
	var kept := ["_bake_use_rig_chk", "_bake_autofit_chk", "_bake_history_label", "_btn_queue_start", "_btn_rig", "_btn_bake", "_btn_open_dir", "_btn_bonedry", "_btn_bake_revert"]
	var miss: Array[String] = []
	for k in kept:
		if cp.get(k) == null:
			miss.append(k)
	_check(miss.is_empty(), "烘焙页旧控件/折叠内功能全部保留", "missing=" + str(miss))
	(cp.get("_bake_advanced_btn") as Button).button_pressed = true
	cp.call("_on_bake_advanced_toggled", true)
	await _frames(4)
	_check(adv_box.visible, "高级参数可在完整检查器内展开")
	await _save_shot("08_bake_full.png")
	(cp.get("_bake_full_btn") as Button).button_pressed = false
	await _frames(4)
	_check(not binsp.visible, "烘焙完整检查器可收起")

	# Sculta 建模页：模板卡片 + 默认预览 + 脚本进检查器
	cp.call("show_subtab", 0)
	cp.call("select_template", "jiangnan_shop")
	await _frames(8)
	var tcards: Dictionary = cp.get("_template_cards") as Dictionary
	_check(tcards.size() == 4, "建模页有 4 张模板卡片", "count=%d" % tcards.size())
	var mp: TextureRect = cp.get("_model_preview") as TextureRect
	_check(mp != null and mp.texture != null, "选中江南铺面后自动显示上次产出预览", "tex=%s" % ("有" if mp != null and mp.texture != null else "无"))
	var script_edit: TextEdit = cp.get("_script_edit") as TextEdit
	_check(script_edit != null and script_edit.text.length() > 50, "模板脚本仍加载到编辑器（默认收在完整检查器内）")
	var minsp: ScrollContainer = cp.get("_model_inspector") as ScrollContainer
	_check(minsp != null and not minsp.visible, "建模页脚本编辑器默认收起")
	var pick_btn: Button = (tcards.get("festival_lantern") as Dictionary).get("btn") as Button
	_check(pick_btn != null and pick_btn.text.find("选这个模板") >= 0, "模板卡片带明确选择按钮")
	await _save_shot("09_model_cards.png")
	(cp.get("_model_full_btn") as Button).button_pressed = true
	await _frames(5)
	_check(minsp.visible and bool(cp.call("is_full_mode")), "展开建模完整检查器")
	_check(cp.get("_btn_views") != null and cp.get("_hull_btn") != null and cp.get("_install_btn") != null and cp.get("_model_log") != null, "建模旧操作（四视图/Hullyeah/写入槽/日志）全部保留")
	await _save_shot("10_model_full.png")

	# 顶部开关联动（当前在建模页）
	wr.call("set_full_inspector", false)
	await _frames(4)
	_check(not minsp.visible and not binsp.visible, "主壳顶部开关可统一收起建模/烘焙检查器")


func _finish() -> void:
	var dt := (Time.get_ticks_msec() - _t0) / 1000.0
	var tail := "\n=== SUMMARY v2.5 T1–T3 test: PASS=%d FAIL=%d elapsed=%.1fs ===\n" % [_pass, _fail, dt]
	_lines.append(tail.strip_edges())
	var f := FileAccess.open(_abs(REPORT), FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	print(tail)
	quit(1 if _fail > 0 else 0)