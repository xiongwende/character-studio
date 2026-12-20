extends Node
## CharacterStudio v2.2.1 · ArtPack 统一目录（一级/二级目录 + 三子页联动 + 持久化迁移）实窗测试
## 用法：
##   godot --path <工程目录> --windowed --resolution 1920x1080 res://addons/character_studio/tests/artpack_dir_test.tscn
## 产物：build/stage_studio/v221_test/（截图、报告、日志由命令行重定向）
## 注意：测试会在真实库里临时创建“目录测试项目”目录、一个空资源包和一张 user_card 配方卡，结束前删除；
##       测试外仍建议先备份 assets/art/character_studio_artpack 与 build/stage_studio/artpack。

const RootScript := preload("res://addons/character_studio/workshop_root.gd")
const ArtPackPanelScript := preload("res://addons/character_studio/artpack/artpack_panel.gd")
const Library := preload("res://addons/character_studio/artpack/library_store.gd")
const Prompts := preload("res://addons/character_studio/artpack/prompt_store.gd")

const TEST_L1 := "目录测试项目"
const TEST_L2_A := "场景A"
const TEST_L2_B := "场景B"
const TEST_L2_C := "场景C"
const TEST_PACK_NAME := "目录测试空包"
const TEST_CARD_TITLE := "目录测试配方卡"

var _outdir := "res://build/stage_studio/v221_test"
var _log: Array[String] = []
var _pass := 0
var _fail := 0
var root: Control
var ap
var test_pack_id := ""
var test_card_id := ""
var _shot_count := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--outdir" and i + 1 < args.size():
			_outdir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_outdir))

	root = RootScript.new()
	root.set("plugin_dir", "res://addons/character_studio")
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size = get_viewport().get_visible_rect().size
	await _frames(8)
	root.call("show_tab", 2)
	ap = root.get("artpack_panel")
	await _frames(6)

	await _run_all()

	_write_report()
	print("[v221_test] PASS=%d FAIL=%d" % [_pass, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _draw_frames(n: int) -> void:
	for i in range(n):
		await RenderingServer.frame_post_draw


func _line(s: String) -> void:
	_log.append(s)
	print("[v221_test] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_line("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_line("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _write_report() -> void:
	var text := "CharacterStudio v2.2.1 ArtPack 统一目录实窗测试报告\n时间：%s\n视口：%s\nPASS=%d FAIL=%d\n\n" % [Time.get_datetime_string_from_system(), str(get_viewport().get_visible_rect().size), _pass, _fail]
	text += "\n".join(_log) + "\n"
	var f := FileAccess.open(_outdir.path_join("v221_dir_report.txt"), FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _save_shot(shot_name: String) -> void:
	await _frames(4)
	await _draw_frames(3)
	var img := get_viewport().get_texture().get_image()
	var path := _outdir.path_join(shot_name)
	var err := img.save_png(ProjectSettings.globalize_path(path))
	_shot_count += 1
	if err == OK:
		_line("SHOT %s %dx%d" % [path, img.get_width(), img.get_height()])
	else:
		_fail += 1
		_line("FAIL shot %s err=%d" % [path, err])


func _abs(path: String) -> String:
	return ProjectSettings.globalize_path(path) if path.begins_with("res://") else path


func _status_of(panel) -> String:
	return str(panel.get("_status_text"))


func _find_card(card_id: String) -> Dictionary:
	for c in Prompts.load_cards():
		if str(c.get("id", "")) == card_id:
			return c
	return {}


func _find_item(item: TreeItem, needle: String) -> TreeItem:
	if item == null:
		return null
	if item.get_text(0).contains(needle):
		return item
	var ch := item.get_first_child()
	while ch != null:
		var r := _find_item(ch, needle)
		if r != null:
			return r
		ch = ch.get_next()
	return null


func _tree_texts() -> Array[String]:
	var out: Array[String] = []
	var tree: Tree = ap.get("_library_tree")
	if tree == null or tree.get_root() == null:
		return out
	var stack: Array = [tree.get_root()]
	while not stack.is_empty():
		var it: TreeItem = stack.pop_back()
		out.append(it.get_text(0))
		var ch := it.get_first_child()
		while ch != null:
			stack.append(ch)
			ch = ch.get_next()
	return out


func _cleanup(panel) -> void:
	# 还原活动包到 p_001，删除临时资源包、配方卡和测试目录
	var idx0: Dictionary = Library.read_index()
	if not Library.find_entry(idx0, "p_001").is_empty() and str(idx0.get("active", "")) != "p_001":
		panel.call("programmatic_select_library_pack", "p_001")
	if test_card_id != "":
		Prompts.delete_user_card(test_card_id)
	var idx: Dictionary = Library.read_index()
	if test_pack_id != "" and not Library.find_entry(idx, test_pack_id).is_empty():
		Library.delete_pack(idx, test_pack_id)
	idx = Library.read_index()
	for l2 in [TEST_L2_A, TEST_L2_B, TEST_L2_C, "默认"]:
		if Library.folder_exists(idx, TEST_L1, l2):
			Library.remove_empty_folder(idx, TEST_L1, l2)
	Library.write_index(idx)


func _run_all() -> void:
	# ── 1. 持久化与迁移结果 ─────────────────────────────────────
	_line("== 1. 持久化与旧库迁移 ==")
	var lib_root := "res://assets/art/character_studio_artpack"
	_check(Library.INDEX_PATH == lib_root.path_join("library.json"), "LibraryStore 索引路径指向持久化目录", Library.INDEX_PATH)
	_check(FileAccess.file_exists(_abs(Library.INDEX_PATH)), "新位置 library.json 已生成（旧 build/stage_studio/artpack 自动迁移）")
	_check(DirAccess.dir_exists_absolute(_abs(lib_root.path_join("packs"))), "新位置 packs/ 已生成")
	_check(FileAccess.file_exists(_abs(lib_root.path_join(".gdignore"))), "新位置含 .gdignore，避免 Godot 把数据当资产导入")
	_check(Prompts.USER_LIB == lib_root.path_join("prompts_user.json"), "PromptStore 用户库路径指向持久化目录", Prompts.USER_LIB)
	_check(FileAccess.file_exists(_abs(Prompts.USER_LIB)), "prompts_user.json 已从旧 addons/.../prompts/user/library.json 迁移")
	_check(FileAccess.file_exists(_abs("res://build/stage_studio/artpack/library.json")), "旧 build 库保留未删（迁移不破坏旧数据）")
	_check(FileAccess.file_exists(_abs("res://addons/character_studio/artpack/prompts/user/library.json")), "旧 addons 用户提示词库保留未删")
	var idx_start: Dictionary = Library.read_index()
	var active_start := str(idx_start.get("active", ""))
	var active_entry: Dictionary = Library.find_entry(idx_start, active_start)
	_check(active_entry.size() > 0, "迁移后索引有活动资源包", active_start)
	_check(not (idx_start.get("packs", []) as Array).is_empty(), "迁移后索引 packs 非空", "packs=%d" % (idx_start.get("packs", []) as Array).size())

	# ── 2. 三子页共用一棵树 / 启动默认全部目录 ────────────────────
	_line("== 2. 统一目录树结构 ==")
	var trees: Array = ap.find_children("*", "Tree", true, false)
	_check(trees.size() == 1, "ArtPack 面板只有一棵目录树（三个子页共用，不再各建一套）", "tree count=%d" % trees.size())
	var tree: Tree = ap.get("_library_tree")
	_check(tree != null and tree.is_visible_in_tree(), "启动在资源槽页时左侧统一目录可见")
	_check(ap.get("_slot_dir_label") != null and ap.get("_prompt_dir_label") != null, "资源槽 / 提示词页均有目录上下文标签")
	var st: Dictionary = ap.call("get_directory_state")
	var root_text := tree.get_root().get_text(0) if tree != null and tree.get_root() != null else ""
	_check(root_text.begins_with("全部目录"), "树根节点为「全部目录」并带计数", root_text)
	_check(str(st.get("kind", "")) == "root", "启动默认选中「全部目录」根节点（提示词库不被激活包示例目录筛空）", str(st.get("kind", "")))
	_check(int(st.get("visible_prompt_count", 0)) >= 9, "启动即显示全部内置配方卡", "visible=%d" % int(st.get("visible_prompt_count", 0)))
	var slot_label := str(st.get("slot_dir_label", ""))
	_check(slot_label.contains("当前激活") and slot_label.contains(str(active_entry.get("name", ""))) and slot_label.contains("%s / %s" % [str(active_entry.get("l1", "")), str(active_entry.get("l2", ""))]), "资源槽页顶部显示当前激活包与所属目录", slot_label)

	# 切换三个子页，树都还在
	for sub in [0, 1, 2]:
		ap.call("show_subtab", sub)
		await _frames(3)
		_check(tree != null and tree.is_visible_in_tree(), "子页 %d 仍显示同一棵左侧统一目录树" % sub)
	ap.call("show_subtab", 0)
	await _frames(4)
	await _save_shot("v221_slots_root.png")
	ap.call("show_subtab", 1)
	await _frames(4)
	await _save_shot("v221_pack_root.png")

	# ── 3. 目录新建（一级 / 二级） ──────────────────────────────
	_line("== 3. 一级 / 二级目录新建 ==")
	var r1: Dictionary = ap.call("programmatic_add_l1", TEST_L1)
	_check(bool(r1.get("ok", false)), "新建一级目录", str(r1))
	var l2_default := str(r1.get("l2", ""))
	_check(l2_default != "", "新建一级目录自动带默认二级目录", l2_default)
	var ra: Dictionary = ap.call("programmatic_add_l2", TEST_L1, TEST_L2_A)
	var rb: Dictionary = ap.call("programmatic_add_l2", TEST_L1, TEST_L2_B)
	var rc: Dictionary = ap.call("programmatic_add_l2", TEST_L1, TEST_L2_C)
	_check(bool(ra.get("ok", false)) and bool(rb.get("ok", false)) and bool(rc.get("ok", false)), "在测试一级目录下新建 场景A / 场景B / 场景C")
	var idx_f: Dictionary = Library.read_index()
	_check(Library.folder_exists(idx_f, TEST_L1, TEST_L2_A) and Library.folder_exists(idx_f, TEST_L1, TEST_L2_B) and Library.folder_exists(idx_f, TEST_L1, TEST_L2_C), "三个二级目录写入持久化索引")
	ap.call("show_subtab", 2)
	await _frames(3)
	_check(tree.is_visible_in_tree(), "提示词页仍显示同一棵树")
	st = ap.call("get_directory_state")
	_check(str(st.get("kind", "")) == "l2" and str(st.get("l1", "")) == TEST_L1 and str(st.get("l2", "")) == TEST_L2_C, "新建二级目录后树自动选中 测试项目/场景C", "%s/%s" % [str(st.get("l1", "")), str(st.get("l2", ""))])

	# ── 4. 提示词卡：保存到目录、目录筛选、归入选中目录 ─────────
	_line("== 4. 提示词卡目录筛选与归入 ==")
	var nc: Dictionary = Prompts.new_card()
	test_card_id = str(nc.get("id", ""))
	nc["title"] = TEST_CARD_TITLE
	nc["folder1"] = TEST_L1
	nc["folder2"] = TEST_L2_A
	var sres: Dictionary = Prompts.save_card(nc)
	_check(bool(sres.get("ok", false)) and test_card_id.begins_with("user_card_"), "新建用户配方卡并存入 测试项目/场景A", test_card_id)
	ap.call("_load_prompt_cards")
	ap.call("programmatic_filter_prompt_folder", TEST_L1, TEST_L2_A)
	await _frames(3)
	st = ap.call("get_directory_state")
	_check(str(st.get("kind", "")) == "l2" and (st.get("visible_prompt_ids", []) as Array).has(test_card_id), "二级目录筛选：场景A 下只显示并选中该卡", "visible=%s" % str(st.get("visible_prompt_ids", [])))
	_check((st.get("prompt_dir_label", "") as String).contains("目录测试项目 / 场景A"), "提示词页目录范围标签同步显示 测试项目 / 场景A", str(st.get("prompt_dir_label", "")))
	_check(str(ap.get("_f_folder1").text) == TEST_L1 and str(ap.get("_f_folder2").text) == TEST_L2_A, "卡片编辑区显示所在目录")
	var item_a := _find_item(tree.get_root(), "场景A")
	_check(item_a != null and item_a.get_text(0).contains("1卡"), "树节点 场景A 计入提示词卡（1卡）", item_a.get_text(0) if item_a != null else "missing")

	ap.call("programmatic_filter_prompt_folder", TEST_L1, "")
	await _frames(2)
	st = ap.call("get_directory_state")
	_check(str(st.get("kind", "")) == "l1" and (st.get("visible_prompt_ids", []) as Array).has(test_card_id), "一级目录筛选：测试项目 下全部二级都显示")
	ap.call("programmatic_filter_prompt_folder", "", "")
	await _frames(2)
	st = ap.call("get_directory_state")
	_check(str(st.get("kind", "")) == "root" and (st.get("visible_prompt_ids", []) as Array).has(test_card_id), "根节点「全部目录」显示全部提示词卡")

	# 通过“归入左侧选中目录”按钮逻辑把卡移到 场景B
	ap.call("programmatic_filter_prompt_folder", TEST_L1, TEST_L2_B)
	await _frames(2)
	_check((ap.call("get_directory_state").get("visible_prompt_ids", []) as Array).is_empty(), "切到空目录 场景B 时列表为空（筛选生效）")
	var card_now := _find_card(test_card_id)
	_check(not card_now.is_empty(), "仍能从库读到待移动的卡")
	ap.call("_load_card_into_editor", card_now)
	ap.call("_on_prompt_move_to_selected_dir")
	await _frames(4)
	var card_moved := _find_card(test_card_id)
	_check(str(card_moved.get("folder1", "")) == TEST_L1 and str(card_moved.get("folder2", "")) == TEST_L2_B, "点「归入左侧选中目录」后卡从 场景A 移到 场景B", "%s/%s" % [str(card_moved.get("folder1", "")), str(card_moved.get("folder2", ""))])
	st = ap.call("get_directory_state")
	_check(str(st.get("kind", "")) == "l2" and str(st.get("l2", "")) == TEST_L2_B and (st.get("visible_prompt_ids", []) as Array).has(test_card_id), "移动后仍选中 场景B，列表自动包含该卡", "kind=%s visible=%s" % [str(st.get("kind", "")), str(st.get("visible_prompt_ids", []))])
	var status_now := _status_of(ap)
	_check(status_now.contains("归入目录"), "状态栏提示已归入目录", status_now)
	await _save_shot("v221_prompt_dir.png")

	# 公共 API 再移一次：场景B -> 场景A -> 场景B，验证目录数据一致
	var mv1: Dictionary = ap.call("programmatic_move_card_to_dir", test_card_id, TEST_L1, TEST_L2_A)
	_check(bool(mv1.get("ok", false)) and str(_find_card(test_card_id).get("folder2", "")) == TEST_L2_A, "programmatic_move_card_to_dir：场景B -> 场景A")
	var mv2: Dictionary = ap.call("programmatic_move_card_to_dir", test_card_id, TEST_L1, TEST_L2_B)
	_check(bool(mv2.get("ok", false)) and str(_find_card(test_card_id).get("folder2", "")) == TEST_L2_B, "programmatic_move_card_to_dir：场景A -> 场景B")

	# ── 5. 新建资源包到选中目录、移动当前包到目录 ───────────────
	_line("== 5. 资源包目录归属与移动 ==")
	ap.call("programmatic_filter_prompt_folder", TEST_L1, TEST_L2_A)
	await _frames(2)
	var pne: LineEdit = ap.get("_pack_name_edit")
	pne.text = TEST_PACK_NAME
	ap.call("_on_pack_new")
	await _frames(4)
	var idx_p: Dictionary = Library.read_index()
	var active_p := str(idx_p.get("active", ""))
	var ep: Dictionary = Library.find_entry(idx_p, active_p)
	test_pack_id = active_p
	_check(ep.size() > 0 and str(ep.get("name", "")) == TEST_PACK_NAME, "新建空资源包并登记入可持久化资源包库", "id=%s name=%s" % [active_p, str(ep.get("name", ""))])
	_check(str(ep.get("l1", "")) == TEST_L1 and str(ep.get("l2", "")) == TEST_L2_A, "新建包落在左侧选中的目录 测试项目/场景A", "%s/%s" % [str(ep.get("l1", "")), str(ep.get("l2", ""))])
	_check(FileAccess.file_exists(_abs(Library.pack_dir_for(active_p).path_join("pack.json"))), "新包写入持久化 packs/<id>/pack.json")
	st = ap.call("get_directory_state")
	_check(str(st.get("kind", "")) == "pack" and str(st.get("l1", "")) == TEST_L1 and str(st.get("l2", "")) == TEST_L2_A, "新建后统一目录选中新包节点")
	_check((st.get("slot_dir_label", "") as String).contains(TEST_PACK_NAME) and (st.get("slot_dir_label", "") as String).contains("目录测试项目 / 场景A"), "资源槽页目录标签同步为新包与目录", str(st.get("slot_dir_label", "")))
	_check(ap.get("_pack_dir_label") != null and str(ap.get("_pack_dir_label").text).contains(TEST_PACK_NAME) and str(ap.get("_pack_dir_label").text).contains("目录测试项目 / 场景A"), "资源包页顶部目录标签同步显示当前包所属目录", str(ap.get("_pack_dir_label").text) if ap.get("_pack_dir_label") != null else "")

	var mvres: Dictionary = ap.call("programmatic_move_active_to", TEST_L1, TEST_L2_B)
	await _frames(4)
	_check(bool(mvres.get("ok", false)), "把当前包从 场景A 移动到 场景B", str(mvres.get("entry", {})))
	st = ap.call("get_directory_state")
	_check(str(st.get("kind", "")) == "pack" and str(st.get("l2", "")) == TEST_L2_B, "移动后树仍选中该包节点（场景B）")
	_check((st.get("visible_prompt_ids", []) as Array).has(test_card_id), "包与提示词卡同处 场景B 时，目录范围同时包含二者")
	var item_b := _find_item(tree.get_root(), "场景B")
	_check(item_b != null and item_b.get_text(0).contains("1包·1卡"), "树节点 场景B 合并计数（1包·1卡）", item_b.get_text(0) if item_b != null else "missing")
	var item_cur := _find_item(tree.get_root(), "← 当前")
	_check(item_cur != null and item_cur.get_text(0).contains(TEST_PACK_NAME), "树节点“← 当前”标记指向测试包", item_cur.get_text(0) if item_cur != null else "missing")
	ap.call("show_subtab", 1)
	await _frames(4)
	await _save_shot("v221_pack_dir.png")
	ap.call("show_subtab", 0)
	await _frames(4)
	await _save_shot("v221_slots_dir.png")
	ap.call("show_subtab", 2)
	await _frames(2)

	# ── 6. 非空目录拒删、空目录可删 ──────────────────────────────
	_line("== 6. 目录删除保护 ==")
	ap.call("show_subtab", 2)
	ap.call("programmatic_filter_prompt_folder", TEST_L1, TEST_L2_B)
	await _frames(2)
	ap.call("_on_delete_empty_folder")
	await _frames(3)
	var idx_d: Dictionary = Library.read_index()
	_check(Library.folder_exists(idx_d, TEST_L1, TEST_L2_B), "场景B 里有包和卡，删目录被拒，目录仍存在")
	status_now = _status_of(ap)
	_check(status_now.contains("删除目录失败"), "状态栏给出拒删原因", status_now)
	# 场景C 是空目录
	ap.call("programmatic_filter_prompt_folder", TEST_L1, TEST_L2_C)
	await _frames(2)
	ap.call("_on_delete_empty_folder")
	await _frames(4)
	idx_d = Library.read_index()
	_check(not Library.folder_exists(idx_d, TEST_L1, TEST_L2_C), "空目录 场景C 可删除")
	status_now = _status_of(ap)
	_check(status_now.contains("已删除空目录"), "状态栏提示已删除空目录", status_now)
	# 场景A 已无包无卡，也应是空目录可删
	ap.call("programmatic_filter_prompt_folder", TEST_L1, TEST_L2_A)
	await _frames(2)
	ap.call("_on_delete_empty_folder")
	await _frames(4)
	idx_d = Library.read_index()
	_check(not Library.folder_exists(idx_d, TEST_L1, TEST_L2_A), "包和卡移走后 场景A 变成空目录可删除")

	# ── 7. 提示词全量视图截图 ───────────────────────────────────
	_line("== 7. 提示词页全量视图截图 ==")
	ap.call("programmatic_filter_prompt_folder", "", "")
	await _frames(3)
	ap.call("programmatic_select_card", "char_guofeng_resident")
	await _frames(5)
	await _save_shot("v221_prompt_all.png")

	# ── 8. 重启/重新实例化后面板仍从持久化目录读回 ──────────────
	_line("== 8. 持久化重启验证 ==")
	root.queue_free()
	await _frames(4)
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(host)
	var ap2 = ArtPackPanelScript.new()
	host.add_child(ap2)
	ap2.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _frames(10)
	st = ap2.call("get_directory_state")
	_check(str(st.get("active_library_id", "")) == test_pack_id, "重新打开面板后活动包仍是持久化索引里的测试包", str(st.get("active_library_id", "")))
	_check(str(st.get("kind", "")) == "root", "重新打开面板仍默认选中「全部目录」", str(st.get("kind", "")))
	_check(int(st.get("visible_prompt_count", 0)) >= 9, "重新打开后根目录下仍显示全部配方卡", "visible=%d" % int(st.get("visible_prompt_count", 0)))
	_check((st.get("slot_dir_label", "") as String).contains(TEST_PACK_NAME) and (st.get("slot_dir_label", "") as String).contains("目录测试项目 / 场景B"), "重启后资源槽目录标签仍显示测试包在 测试项目/场景B", str(st.get("slot_dir_label", "")))
	ap2.call("programmatic_filter_prompt_folder", TEST_L1, TEST_L2_B)
	await _frames(3)
	st = ap2.call("get_directory_state")
	_check((st.get("visible_prompt_ids", []) as Array).has(test_card_id), "重启后 场景B 目录筛选仍能读到已归入的配方卡")
	var ap2_tree: Tree = ap2.get("_library_tree")
	var item_b2 := _find_item(ap2_tree.get_root(), "场景B")
	_check(item_b2 != null and item_b2.get_text(0).contains("1包·1卡"), "重启后树节点计数保持（1包·1卡）", item_b2.get_text(0) if item_b2 != null else "missing")

	# ── 9. 清理测试数据并验证还原 ───────────────────────────────
	_line("== 9. 清理临时测试数据 ==")
	_cleanup(ap2)
	host.queue_free()
	await _frames(4)
	var idx_clean: Dictionary = Library.read_index()
	_check(Library.find_entry(idx_clean, test_pack_id).is_empty(), "测试资源包已删除")
	_check(_find_card(test_card_id).is_empty(), "测试配方卡已删除")
	_check(not Library.folder_exists(idx_clean, TEST_L1, TEST_L2_B), "测试目录 测试项目/场景B 已删除")
	_check(str(idx_clean.get("active", "")) == "p_001", "活动包已还原为 p_001", str(idx_clean.get("active", "")))
	_line("SHOTS=%d" % _shot_count)