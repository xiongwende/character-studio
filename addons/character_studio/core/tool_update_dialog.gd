@tool
extends AcceptDialog
class_name CsToolUpdateDialog
## CharacterStudio v2.3 · 工具自检 / 版本更新弹窗
## 只读检查 + 更新状态显示 + 用户确认后升级/回滚；不静默替换。
## 流程：检查稳定版 → 下载到 staging → 摘要校验 → 冒烟 → 备份旧版 → 原子替换 → 失败自动回滚。

signal status_message(text: String, is_error: bool)

const CsToolUpdateManager := preload("res://addons/character_studio/core/tool_update_manager.gd")
const CsToolUpdateNet := preload("res://addons/character_studio/core/tool_update_net.gd")
const CsToolLocator := preload("res://addons/character_studio/core/tool_locator.gd")
const CsToolManifest := preload("res://addons/character_studio/core/tool_manifest.gd")

const MODE_IDS := ["locked", "notify", "auto"]
const TOOL_SHORT := {"node": "Node.js", "sculta": "Sculta", "hullyeah": "Hullyeah", "bonedry": "BoneDry"}

var manager: CsToolUpdateManager
var net: CsToolUpdateNet = null
var auto_check_on_open := true
var allow_network := true

var _built := false
var _busy := false
var _populating := false
var _selected_tool := ""
var _row_snapshots: Dictionary = {}
var _mode_opt: OptionButton
var _check_btn: Button
var _upgrade_btn: Button
var _rollback_btn: Button
var _tool_tree: Tree
var _detail: TextEdit
var _status_label: Label


func _init() -> void:
	manager = CsToolUpdateManager.new()
	min_size = Vector2i(1000, 620)
	# 固定窗口尺寸：避免 Window.wrap_controls 与自动换行 Label 的高度最小尺寸互相反馈
	wrap_controls = false


func _ready() -> void:
	_build_ui()


## 测试 / 外部注入：可在 add_child 前调用
func setup(p_manager: CsToolUpdateManager, p_auto_check: bool = true, p_allow_network: bool = true) -> void:
	manager = p_manager if p_manager != null else CsToolUpdateManager.new()
	auto_check_on_open = p_auto_check
	allow_network = p_allow_network
	if _built:
		_refresh_view()


func _build_ui() -> void:
	if _built:
		return
	_built = true
	title = "工具自检 · 版本 / 更新 / 许可（只读检查，不静默替换）"
	ok_button_text = "关闭"
	var margin := MarginContainer.new()
	margin.custom_minimum_size = Vector2(1050, 560)
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)
	var mode_lbl := Label.new()
	mode_lbl.text = "更新模式"
	mode_lbl.add_theme_font_size_override("font_size", 12)
	top.add_child(mode_lbl)
	_mode_opt = OptionButton.new()
	_mode_opt.name = "ModeOption"
	for i in range(MODE_IDS.size()):
		_mode_opt.add_item(CsToolUpdateManager.mode_label(MODE_IDS[i]), i)
	_mode_opt.tooltip_text = "默认「提示更新」：必须点「升级所选」并确认才替换；「自动更新稳定版」只在打开弹窗检查时自动逐个升级并通过冒烟，不静默后台替换"
	_mode_opt.item_selected.connect(_on_mode_selected)
	top.add_child(_mode_opt)
	_check_btn = Button.new()
	_check_btn.name = "CheckButton"
	_check_btn.text = "检查更新"
	_check_btn.tooltip_text = "查询 Sculta(npm) / Hullyeah / BoneDry(GitHub Release) 的 stable 最新版；只检查，不安装"
	_check_btn.pressed.connect(_on_check_pressed)
	top.add_child(_check_btn)
	_upgrade_btn = Button.new()
	_upgrade_btn.name = "UpgradeButton"
	_upgrade_btn.text = "升级所选"
	_upgrade_btn.tooltip_text = "对当前选中的有更新工具执行：下载 → 摘要校验 → 冒烟 → 备份 → 替换"
	_upgrade_btn.pressed.connect(_on_upgrade_pressed)
	top.add_child(_upgrade_btn)
	_rollback_btn = Button.new()
	_rollback_btn.name = "RollbackButton"
	_rollback_btn.text = "回滚上一版"
	_rollback_btn.tooltip_text = "把当前选中的工具恢复到最近一次升级前的备份"
	_rollback_btn.pressed.connect(_on_rollback_pressed)
	top.add_child(_rollback_btn)

	var hint := Label.new()
	hint.text = "流程：检查稳定版 → 确认升级 → 下载到 staging → 摘要校验 → 冒烟测试 → 备份旧版 → 原子替换。\n任一步失败不改动当前工具；外部工具仍以独立进程调用，不并入插件。\n许可文本见各行详情与 THIRD_PARTY_NOTICES.md。"
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.clip_text = true
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.add_theme_font_size_override("font_size", 11)
	hint.modulate = Color(0.78, 0.82, 0.88)
	root.add_child(hint)

	_tool_tree = Tree.new()
	_tool_tree.name = "ToolTree"
	_tool_tree.columns = 5
	_tool_tree.column_titles_visible = true
	_tool_tree.hide_root = true
	_tool_tree.select_mode = Tree.SELECT_ROW
	_tool_tree.custom_minimum_size = Vector2(0, 190)
	_tool_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tool_tree.size_flags_stretch_ratio = 1.0
	_tool_tree.set_column_title(0, "工具")
	_tool_tree.set_column_title(1, "已装")
	_tool_tree.set_column_title(2, "最新")
	_tool_tree.set_column_title(3, "状态")
	_tool_tree.set_column_title(4, "更新源")
	for i in range(5):
		_tool_tree.set_column_expand(i, i >= 3)
		_tool_tree.set_column_custom_minimum_width(i, [120, 70, 80, 240, 230][i])
	_tool_tree.item_selected.connect(_on_tree_selected)
	root.add_child(_tool_tree)

	_detail = TextEdit.new()
	_detail.name = "DetailText"
	_detail.editable = false
	_detail.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_detail.custom_minimum_size = Vector2(0, 240)
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.size_flags_stretch_ratio = 1.35
	_detail.add_theme_font_size_override("font_size", 12)
	root.add_child(_detail)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_status_label.clip_text = true
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.text = "就绪：点「检查更新」查询各工具稳定版；升级前会备份旧版，可随时回滚。"
	root.add_child(_status_label)

	add_button("复制诊断信息", true, "copy_diag")
	custom_action.connect(_on_custom_action)
	confirmed.connect(func(): pass)


func _on_custom_action(action: StringName) -> void:
	if str(action) == "copy_diag":
		DisplayServer.clipboard_set(get_diag_text())
		_set_status("已复制完整诊断与更新摘要到剪贴板", false)


func _on_mode_selected(index: int) -> void:
	if _populating or manager == null:
		return
	var mode: String = str(MODE_IDS[index]) if index >= 0 and index < MODE_IDS.size() else "notify"
	var r := manager.set_mode(mode)
	if bool(r.get("ok", false)):
		_set_status("更新模式已切换为：%s" % CsToolUpdateManager.mode_label(mode), false)
	else:
		_set_status("切换模式失败：%s" % str(r.get("error", "")), true)
	_refresh_view()


func _on_tree_selected() -> void:
	if _populating:
		return
	var item := _tool_tree.get_selected()
	if item == null:
		return
	_selected_tool = str(item.get_metadata(0))
	_update_detail()
	_refresh_buttons()


func _on_check_pressed() -> void:
	_check_updates_async(true)


func _on_upgrade_pressed() -> void:
	_upgrade_selected_async()


func _on_rollback_pressed() -> void:
	_rollback_selected_async()


func _set_status(text: String, is_error: bool = false) -> void:
	if _status_label != null:
		_status_label.text = text
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.52, 0.48) if is_error else Color(0.92, 0.94, 0.96))
	status_message.emit(text, is_error)


func _set_busy(busy: bool) -> void:
	_busy = busy
	if _mode_opt != null:
		_mode_opt.disabled = busy
	_refresh_buttons()


func _short_name(tool_id: String) -> String:
	return str(TOOL_SHORT.get(tool_id, tool_id))


func _source_summary(cfg: Dictionary) -> String:
	var kind := CsToolManifest.update_kind(cfg)
	if kind == "npm":
		var u: Dictionary = cfg.get("update", {}) if typeof(cfg.get("update", {})) == TYPE_DICTIONARY else {}
		return "npm · %s" % str(u.get("package", "sculta-3d"))
	if kind == "github_release":
		var u2: Dictionary = cfg.get("update", {}) if typeof(cfg.get("update", {})) == TYPE_DICTIONARY else {}
		return "GitHub · %s" % str(u2.get("repo", ""))
	return "系统安装 / 仅提示"


func _update_source_detail(cfg: Dictionary) -> String:
	var kind := CsToolManifest.update_kind(cfg)
	if kind == "notify_only":
		return "仅提示（不自动安装；由系统 Node.js 安装包管理）"
	var u: Dictionary = cfg.get("update", {}) if typeof(cfg.get("update", {})) == TYPE_DICTIONARY else {}
	var url := CsToolManifest.update_url(cfg)
	var kind_label := "GitHub Release" if kind == "github_release" else ("npm 包" if kind == "npm" else kind)
	var lines := "更新方式：%s（%s）\n元数据地址：%s" % [kind_label, kind, url]
	if kind == "npm":
		lines += "\n包：%s ｜ 安装目录：%s ｜ 归档：tgz（用系统 tar 解包）" % [str(u.get("package", "")), str(u.get("install_dir", ""))]
	elif kind == "github_release":
		lines += "\n仓库：%s ｜ 资产规则：%s ｜ 安装目录：%s" % [str(u.get("repo", "")), str(u.get("asset_pattern", "")), str(u.get("install_dir", ""))]
	return lines


func _latest_text(latest: Dictionary) -> String:
	if latest.is_empty():
		return "尚未检查（点上方「检查更新」）"
	if not bool(latest.get("ok", false)):
		return "检查失败：%s" % str(latest.get("error", "未知错误"))
	var s := "v%s（资产：%s，%d B，检查于 %s）" % [str(latest.get("latest_version", "")), str(latest.get("asset_name", "")), int(latest.get("expected_size", 0)), str(latest.get("checked_at", ""))]
	if str(latest.get("update_kind", "")) == "npm":
		s += " ｜ 校验：shasum(SHA-1)"
	else:
		s += " ｜ 校验：sha256%s" % ("" if str(latest.get("expected_sha256", "")) != "" else "（上游未提供，将拒绝自动安装）")
	if str(latest.get("release_notes", "")) != "":
		var notes := str(latest.get("release_notes", "")).strip_edges()
		if notes.length() > 600:
			notes = notes.substr(0, 600) + "…"
		s += "\n更新说明：\n%s" % notes
	return s


func _refresh_view() -> void:
	if not _built:
		_build_ui()
	if manager == null:
		manager = CsToolUpdateManager.new()
	_populating = true
	var mode := manager.get_mode()
	var mode_idx := 0
	for i in range(MODE_IDS.size()):
		if MODE_IDS[i] == mode:
			mode_idx = i
	if _mode_opt != null:
		_mode_opt.select(mode_idx)
	_tool_tree.clear()
	_row_snapshots.clear()
	var ids := CsToolManifest.tool_ids(manager.manifest, true)
	var wanted := _selected_tool
	var select_item: TreeItem = null
	var first_item: TreeItem = null
	var root := _tool_tree.create_item()
	for tid in ids:
		var snap := manager.snapshot(tid)
		_row_snapshots[tid] = snap
		var cfg := manager.get_tool_config(tid)
		var info: Dictionary = snap["info"]
		var latest: Dictionary = snap["latest"]
		var item := _tool_tree.create_item(root)
		item.set_text(0, _short_name(tid))
		item.set_metadata(0, tid)
		item.set_tooltip_text(0, str(info.get("label", tid)))
		var cur_s := str(info.get("version", ""))
		item.set_text(1, ("v" + cur_s) if bool(info.get("exists", false)) and cur_s != "" else ("缺失" if not bool(info.get("exists", false)) else "?"))
		var latest_s := "—"
		if not latest.is_empty():
			latest_s = ("v" + str(latest.get("latest_version", ""))) if bool(latest.get("ok", false)) else "检查失败"
		item.set_text(2, latest_s)
		var st := str(snap["status"])
		item.set_text(3, st)
		if st.contains("失败") or (st == "缺失" or st.begins_with("缺失")):
			item.set_custom_color(3, Color(1.0, 0.50, 0.46))
		elif st.contains("可更新") or st.contains("可自动") or st.contains("可安装"):
			item.set_custom_color(3, Color(1.0, 0.78, 0.34))
		elif st == "已是最新":
			item.set_custom_color(3, Color(0.62, 0.88, 0.58))
		else:
			item.set_custom_color(3, Color(0.72, 0.76, 0.82))
		item.set_text(4, _source_summary(cfg))
		if first_item == null:
			first_item = item
		if tid == wanted:
			select_item = item
	if select_item == null:
		select_item = first_item
	if select_item != null:
		select_item.select(0)
		_selected_tool = str(select_item.get_metadata(0))
	else:
		_selected_tool = ""
	_populating = false
	_update_detail()
	_refresh_buttons()


func _refresh_buttons() -> void:
	if not _built:
		return
	var snap: Dictionary = _row_snapshots.get(_selected_tool, {}) if _selected_tool != "" else {}
	var can_up := bool(snap.get("can_upgrade", false)) or bool(snap.get("can_install", false))
	if _check_btn != null:
		_check_btn.disabled = _busy
	if _mode_opt != null:
		_mode_opt.disabled = _busy
	if _upgrade_btn != null:
		_upgrade_btn.disabled = _busy or not can_up
	if _rollback_btn != null:
		_rollback_btn.disabled = _busy or not bool(snap.get("can_rollback", false))


func _update_detail() -> void:
	if _detail == null:
		return
	if _selected_tool == "" or manager == null:
		_detail.text = "没有可检查的工具。"
		return
	var tid := _selected_tool
	var snap := manager.snapshot(tid)
	_row_snapshots[tid] = snap
	var info: Dictionary = snap["info"]
	var latest: Dictionary = snap["latest"]
	var backup: Dictionary = snap["backup"]
	var cfg := manager.get_tool_config(tid)
	var lines: Array[String] = []
	lines.append("【%s】%s" % [_short_name(tid), str(info.get("label", tid))])
	lines.append("状态：%s ｜ 更新模式：%s" % [str(snap["status"]), CsToolUpdateManager.mode_label(manager.get_mode())])
	if bool(info.get("exists", false)):
		lines.append("已装版本：v%s ｜ 来源：%s%s" % [str(info.get("version", "")) if str(info.get("version", "")) != "" else "（未知）", str(info.get("install_source", "")), "（旧版目录，升级后落到 current/）" if str(info.get("install_source", "")) == "legacy" else ""])
		lines.append("安装位置：%s" % str(info.get("path", "")))
		lines.append("二进制大小：%d B ｜ SHA-256：%s" % [int(info.get("bytes", 0)), str(info.get("sha256", ""))])
	else:
		lines.append("已装版本：未找到")
	if str(info.get("install_hint", "")) != "":
		lines.append("安装提示：%s" % str(info.get("install_hint", "")))
	if str(info.get("required_version", "")) != "":
		lines.append("清单基线：%s%s" % [str(info.get("required_version", "")), " ｜ 已高于基线（自动更新版本）" if bool(info.get("newer_than_baseline", false)) else ""])
	var lic_txt := "有" if bool(info.get("license_exists", false)) else "无文本"
	lines.append("许可：%s ｜ 文本：%s%s" % [str(info.get("license", "")), lic_txt, (" ｜ " + str(info.get("license_note", ""))) if str(info.get("license_note", "")) != "" else ""])
	if str(info.get("license_path", "")) != "":
		lines.append("许可文件：%s" % str(info.get("license_path", "")))
	lines.append(_update_source_detail(cfg))
	lines.append("最新情况：%s" % _latest_text(latest))
	if bool(backup.get("exists", false)):
		lines.append("最近备份：v%s（%s）%s" % [str(backup.get("version", "")), str(backup.get("created_at", "")), str(backup.get("dir", ""))])
	else:
		lines.append("最近备份：无（升级成功后会自动保留上一版备份，可回滚）")
	var hist: Array = snap.get("history", [])
	if not hist.is_empty():
		lines.append("最近记录：")
		for h in hist:
			if typeof(h) == TYPE_DICTIONARY:
				var hd: Dictionary = h
				lines.append("  %s [%s] %s → %s：%s" % [str(hd.get("time", "")), "成功" if bool(hd.get("ok", false)) else "失败", str(hd.get("from_version", "")), str(hd.get("to_version", "")), str(hd.get("message", ""))])
	_detail.text = "\n".join(lines)


func get_diag_text() -> String:
	if manager == null:
		manager = CsToolUpdateManager.new()
	return CsToolLocator.diagnosis_text() + "\n\n" + manager.summary_text()


func get_visible_rows() -> Array:
	var out: Array = []
	for tid in CsToolManifest.tool_ids(manager.manifest, true):
		if _row_snapshots.has(tid):
			var snap: Dictionary = _row_snapshots[tid]
			var info: Dictionary = snap["info"]
			var latest: Dictionary = snap["latest"]
			out.append({
				"id": tid, "installed": str(info.get("version", "")), "exists": bool(info.get("exists", false)),
				"latest": str(latest.get("latest_version", "")) if bool(latest.get("ok", false)) else "",
				"status": str(snap["status"]), "can_upgrade": bool(snap.get("can_upgrade", false)),
				"can_install": bool(snap.get("can_install", false)), "can_rollback": bool(snap.get("can_rollback", false)),
			})
	return out


func select_tool(tool_id: String) -> void:
	_selected_tool = tool_id
	if _tool_tree == null:
		return
	_populating = true
	var root := _tool_tree.get_root()
	if root != null:
		var item := root.get_first_child()
		while item != null:
			if str(item.get_metadata(0)) == tool_id:
				item.select(0)
				break
			item = item.get_next()
	_populating = false
	_update_detail()
	_refresh_buttons()


## 测试/离线：把已取到的上游 JSON 喂给检查流程，不发起网络请求
func apply_update_payload(tool_id: String, payload: Variant, fetch_ok: bool = true, fetch_error: String = "") -> Dictionary:
	if manager == null:
		manager = CsToolUpdateManager.new()
	var info := manager.check_online(tool_id, payload, fetch_ok, fetch_error)
	_selected_tool = tool_id
	_refresh_view()
	return info.duplicate(true)


func open_dialog() -> void:
	if not _built:
		_build_ui()
	_refresh_view()
	wrap_controls = false
	size = Vector2i(1080, 660)
	popup_centered()
	if auto_check_on_open and allow_network and manager.get_mode() != "locked":
		_check_updates_async(false)


func _ensure_net() -> bool:
	if not allow_network:
		return false
	if not is_inside_tree():
		return false
	if net == null or not is_instance_valid(net):
		net = CsToolUpdateNet.new()
		net.name = "UpdateNet"
		add_child(net)
	return true


func _active_targets() -> Array[String]:
	var out: Array[String] = []
	for tid in CsToolManifest.tool_ids(manager.manifest, true):
		if CsToolManifest.is_updateable(manager.get_tool_config(tid)):
			out.append(tid)
	return out


func _check_updates_async(manual: bool) -> void:
	if _busy or manager == null:
		return
	if not _ensure_net():
		_set_status("当前不允许联网（测试/离线模式），请在插件内正常打开或稍后重试", true)
		return
	var targets := _active_targets()
	if targets.is_empty():
		_set_status("当前没有配置自动更新源的工具", false)
		return
	_set_busy(true)
	_set_status("正在检查更新（stable 通道）× %d 个工具…" % targets.size(), false)
	await get_tree().process_frame
	var ok_count := 0
	var err_count := 0
	var avail: Array[String] = []
	for tid in targets:
		var cfg := manager.get_tool_config(tid)
		var url := CsToolManifest.update_url(cfg)
		var r: Dictionary = await net.fetch_json(url)
		var info := manager.check_online(tid, r.get("data", null), bool(r.get("ok", false)), str(r.get("error", "")))
		if bool(info.get("ok", false)):
			ok_count += 1
			if bool(info.get("available", false)):
				avail.append(tid)
		else:
			err_count += 1
		_refresh_view()
	_set_busy(false)
	var msg := "检查完成：%d 个成功，%d 个失败" % [ok_count, err_count]
	if not avail.is_empty():
		var names: Array[String] = []
		for tid in avail:
			names.append(_short_name(tid))
		msg += "，发现新版本：%s" % "、".join(names)
	else:
		msg += "，均已是最新"
	_set_status(msg, err_count > 0 and ok_count == 0)
	if manager.get_mode() == "auto" and not avail.is_empty() and allow_network:
		for tid in avail:
			if manager.get_mode() != "auto":
				break
			await _upgrade_tool_async(tid, true)


func _upgrade_selected_async() -> void:
	if _busy:
		return
	await _upgrade_tool_async(_selected_tool, false)


func _rollback_selected_async() -> void:
	if _busy or _selected_tool == "":
		return
	var tid := _selected_tool
	var snap := manager.snapshot(tid)
	if not bool(snap.get("can_rollback", false)):
		_set_status("%s 没有可回滚的备份" % _short_name(tid), true)
		return
	_set_busy(true)
	_set_status("正在校验备份并回滚 %s …" % _short_name(tid), false)
	await get_tree().process_frame
	var res := manager.rollback_last(tid)
	_set_busy(false)
	_refresh_view()
	if bool(res.get("ok", false)):
		_set_status("%s 已回滚到 v%s" % [_short_name(tid), str(res.get("to_version", ""))], false)
	else:
		_set_status("%s 回滚失败：%s" % [_short_name(tid), str(res.get("error", ""))], true)


func _upgrade_tool_async(tid: String, automatic: bool) -> void:
	if _busy or manager == null:
		return
	if tid == "":
		return
	var label := _short_name(tid)
	var cfg := manager.get_tool_config(tid)
	if not CsToolManifest.is_updateable(cfg):
		if not automatic:
			_set_status("%s 为仅提示工具，不自动安装，请按官方安装包升级" % label, true)
		return
	if manager.get_mode() == "locked":
		if not automatic:
			_set_status("当前为锁定版本模式，不升级 %s（切换更新模式后再试）" % label, true)
		return
	var snap := manager.snapshot(tid)
	if not bool(snap.get("can_upgrade", false)) and not bool(snap.get("can_install", false)):
		if not automatic:
			_set_status("%s 没有可升级的新版本：%s" % [label, str(snap.get("status", ""))], false)
		return
	var latest: Dictionary = snap["latest"]
	if latest.is_empty() or not bool(latest.get("ok", false)) or not bool(latest.get("available", false)):
		if not automatic:
			_set_status("%s 的更新信息不可用，请先点「检查更新」" % label, true)
		return
	if not manager.is_allowed_download_url(tid, latest):
		var emsg := "下载地址不在白名单：%s" % str(latest.get("download_url", ""))
		manager.note_failure("upgrade", tid, emsg, str(latest.get("latest_version", "")))
		_refresh_view()
		_set_status("%s 升级失败：%s" % [label, emsg], true)
		return
	if not _ensure_net():
		if not automatic:
			_set_status("当前不允许联网（测试/离线模式）", true)
		return
	var target_v := str(latest.get("latest_version", ""))
	_selected_tool = tid
	_set_busy(true)
	_set_status("正在下载 %s v%s …" % [label, target_v], false)
	await get_tree().process_frame
	var dest := manager.download_dest_path(tid, latest)
	var dl: Dictionary = await net.download_file(str(latest.get("download_url", "")), dest)
	if not bool(dl.get("ok", false)):
		var dmsg := "下载失败：%s" % str(dl.get("error", ""))
		manager.cleanup_download(dest)
		manager.note_failure("upgrade", tid, dmsg, target_v)
		_set_busy(false)
		_refresh_view()
		_set_status("%s 升级失败：%s；当前版本未改动" % [label, dmsg], true)
		return
	_set_status("已下载 %d KB，正在校验摘要并冒烟测试 %s v%s（期间请勿关闭插件）…" % [int(int(dl.get("bytes", 0)) / 1024), label, target_v], false)
	await get_tree().process_frame
	var res := manager.install_downloaded(tid, dest, latest)
	manager.cleanup_download(dest)
	_set_busy(false)
	_refresh_view()
	if bool(res.get("ok", false)):
		_set_status("%s 已升级到 v%s（已备份旧版，可随时回滚）" % [label, str(res.get("to_version", ""))], false)
	else:
		_set_status("%s 升级失败：%s%s" % [label, str(res.get("error", "")), "；当前版本未被替换" if str(res.get("stage", "")) != "post" else ""], true)