extends Node
## CharacterStudio v2.3 · 外部工具自动更新（P0/P1）测试 + 1280×720 实窗证据
## 用法（windowed 才有真窗截图）：
##   godot --path <工程目录> --windowed --resolution 1280x720 res://addons/character_studio/tests/tool_update_test.tscn -- --outdir res://build/stage_studio/v230_test
## 覆盖：真实清单 v2 校验；真实 4 工具只读自检；真实三工具冒烟；真实网络检查稳定版；
##       fixture 沙盒：校验拒绝 / 摘要缺失拒绝 / 锁定模式 / 缺摘要 / 地址白名单 / 冒烟失败 /
##       替换后版本不符自动回滚 / zip 与 tgz 升级成功 / 备份与回滚 / 状态持久化 / zip-slip 拒绝。
## 注意：fixture 全部落在 build/stage_studio/v230_test/sandbox，不碰真实 tools/ 下二进制；真实联网只读检查。

const RootScript := preload("res://addons/character_studio/workshop_root.gd")
const CsToolManifest := preload("res://addons/character_studio/core/tool_manifest.gd")
const CsToolUpdateManager := preload("res://addons/character_studio/core/tool_update_manager.gd")
const CsToolUpdateDialog := preload("res://addons/character_studio/core/tool_update_dialog.gd")
const CsToolRuntime := preload("res://addons/character_studio/core/tool_runtime.gd")
const CsToolLocator := preload("res://addons/character_studio/core/tool_locator.gd")
const CsManifestIO := preload("res://addons/character_studio/core/manifest_io.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")

var _outdir := "res://build/stage_studio/v230_test"
var _sandbox_res := "res://build/stage_studio/v230_test/sandbox"
var _sandbox_abs := ""
var _log: Array[String] = []
var _pass := 0
var _fail := 0
var _shots := 0
var root: Control
var wr: Control
var _fixture_mgr: CsToolUpdateManager
var _fixture_manifest: Dictionary
var _cmd_exe := ""
var _fixture_shas: Dictionary = {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--outdir" and i + 1 < args.size():
			_outdir = args[i + 1]
	get_tree().root.gui_embed_subwindows = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_outdir))
	_sandbox_abs = ProjectSettings.globalize_path(_sandbox_res)
	_rm_rf(_sandbox_abs)
	DirAccess.make_dir_recursive_absolute(_sandbox_abs)
	_cmd_exe = OS.get_environment("ComSpec")
	if _cmd_exe == "" or not FileAccess.file_exists(_cmd_exe):
		_cmd_exe = "C:/Windows/System32/cmd.exe"
	for p in ["user://tool_update_test_state.json", "user://tool_update_real_state.json"]:
		var pa := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(pa):
			DirAccess.remove_absolute(pa)

	root = RootScript.new()
	root.set("plugin_dir", "res://addons/character_studio")
	wr = root
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size = get_viewport().get_visible_rect().size
	await _frames(8)

	await _run_all()
	_write_report()
	print("[v230_test] PASS=%d FAIL=%d" % [_pass, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _draw_frames(n: int) -> void:
	for i in range(n):
		await RenderingServer.frame_post_draw


func _line(s: String) -> void:
	_log.append(s)
	print("[v230_test] " + s)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_line("PASS " + label + ((" ; " + detail) if detail != "" else ""))
	else:
		_fail += 1
		_line("FAIL " + label + ((" ; " + detail) if detail != "" else ""))


func _write_report() -> void:
	var text := "CharacterStudio v2.3 工具自动更新测试报告\n时间：%s\n视口：%s\nPASS=%d FAIL=%d\n\n" % [Time.get_datetime_string_from_system(), str(get_viewport().get_visible_rect().size), _pass, _fail]
	text += "\n".join(_log) + "\n"
	var f := FileAccess.open(ProjectSettings.globalize_path(_outdir).path_join("v230_update_report.txt"), FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _save_shot(shot_name: String) -> void:
	await _frames(4)
	await _draw_frames(3)
	var img := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path(_outdir).path_join(shot_name)
	var err := img.save_png(path)
	_shots += 1
	if err == OK:
		_line("SHOT %s %dx%d" % [path, img.get_width(), img.get_height()])
	else:
		_fail += 1
		_line("FAIL shot %s err=%d" % [path, err])


func _abs_res(res_path: String) -> String:
	return ProjectSettings.globalize_path(res_path)


func _rm_rf(target_abs: String) -> bool:
	if target_abs == "":
		return false
	if FileAccess.file_exists(target_abs):
		return DirAccess.remove_absolute(target_abs) == OK
	if not DirAccess.dir_exists_absolute(target_abs):
		return true
	var da := DirAccess.open(target_abs)
	if da == null:
		return false
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			var child := target_abs.path_join(fn)
			if da.current_is_dir():
				_rm_rf(child)
			else:
				DirAccess.remove_absolute(child)
		fn = da.get_next()
	da.list_dir_end()
	return DirAccess.remove_absolute(target_abs) == OK


func _write_text(abs_path: String, text: String) -> bool:
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


func _count_files(dir_abs: String) -> int:
	if not DirAccess.dir_exists_absolute(dir_abs):
		return 0
	var n := 0
	var da := DirAccess.open(dir_abs)
	if da == null:
		return 0
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if fn != "." and fn != "..":
			if da.current_is_dir():
				n += _count_files(dir_abs.path_join(fn))
			else:
				n += 1
		fn = da.get_next()
	da.list_dir_end()
	return n


func _find_row(rows: Array, tid: String) -> Dictionary:
	for r in rows:
		if typeof(r) == TYPE_DICTIONARY and str((r as Dictionary).get("id", "")) == tid:
			return r
	return {}


# ── fixture 构建 ─────────────────────────────────────────────────

func _zip_add(packer: ZIPPacker, name: String, data: PackedByteArray) -> bool:
	if packer.start_file(name) != OK:
		return false
	var ok := packer.write_file(data) == OK
	packer.close_file()
	return ok


func _build_fixture_zip(zip_abs: String, version: String, license_text: String = "MIT fixture", extra: Dictionary = {}) -> String:
	DirAccess.make_dir_recursive_absolute(zip_abs.get_base_dir())
	if FileAccess.file_exists(zip_abs):
		DirAccess.remove_absolute(zip_abs)
	var packer := ZIPPacker.new()
	if packer.open(zip_abs) != OK:
		return ""
	var ok := true
	ok = ok and _zip_add(packer, "package.json", JSON.stringify({"version": version}).to_utf8_buffer())
	var exe_bytes := FileAccess.get_file_as_bytes(_cmd_exe)
	ok = ok and _zip_add(packer, "bin/fixture.exe", exe_bytes)
	ok = ok and _zip_add(packer, "LICENSE", license_text.to_utf8_buffer())
	for k in extra.keys():
		ok = ok and _zip_add(packer, str(k), str(extra[k]).to_utf8_buffer())
	packer.close()
	if not ok:
		return ""
	return CsManifestIO.sha256_file(zip_abs)


func _build_fixture_tgz(tgz_abs: String, src_dir_abs: String) -> String:
	DirAccess.make_dir_recursive_absolute(tgz_abs.get_base_dir())
	if FileAccess.file_exists(tgz_abs):
		DirAccess.remove_absolute(tgz_abs)
	var out: Array = []
	var code := OS.execute("tar", PackedStringArray(["-czf", tgz_abs, "-C", src_dir_abs, "."]), out, true)
	if code != 0:
		return ""
	return CsManifestIO.sha256_file(tgz_abs)


func _make_fixture_install(legacy_res: String, version: String) -> bool:
	# legacy_res 是清单里的 res:// 路径；fixture 必须落在 root_override 沙盒内，绝不写真实 tools/
	var root_abs := _sandbox_abs.path_join(legacy_res.trim_prefix("res://"))
	var ok := CsManifestIO.copy_file(_cmd_exe, root_abs.path_join("bin/fixture.exe"))
	ok = ok and _write_text(root_abs.path_join("package.json"), JSON.stringify({"version": version}))
	ok = ok and _write_text(root_abs.path_join("LICENSE"), "MIT fixture license\n")
	return ok


func _fixture_tool(install_res: String, legacy_res: String, smoke_args: Array, archive_type: String = "zip") -> Dictionary:
	return {
		"required_version": "1.0.0", "license": "MIT (fixture)", "update_kind": "github_release",
		"update": {
			"kind": "github_release", "repo": "fixture/repo",
			"api_url": "https://api.github.com/repos/fixture/repo/releases/latest",
			"asset_pattern": "^fixture-.*\\.(zip|tgz)$",
			"install_dir": install_res, "legacy_dirs": [legacy_res],
			"binary_rel": "bin/fixture.exe", "version_file": "package.json", "version_field": "version",
			"license_rel": "LICENSE", "archive_type": archive_type, "allowed_hosts": ["github.com"],
			"smoke_args": smoke_args,
		},
	}


func _fixture_manifest_build() -> Dictionary:
	return {
		"schema": 2,
		"update": {
			"default_mode": "notify", "channel": "stable",
			"staging_root": "res://tools/_staging", "backup_root": "res://tools/_backups",
			"state_path": "user://tool_update_test_state.json",
		},
		"tools": {
			"fixture": _fixture_tool("res://tools/ecosystem/fixture/current", "res://tools/ecosystem/fixture/legacy", ["/c", "exit 0"]),
			"fixturefail": _fixture_tool("res://tools/ecosystem/fixture_fail/current", "res://tools/ecosystem/fixture_fail/legacy", ["/c", "exit 2"]),
			"fixturever": _fixture_tool("res://tools/ecosystem/fixture_ver/current", "res://tools/ecosystem/fixture_ver/legacy", ["/c", "exit 0"]),
			"fixturetgz": _fixture_tool("res://tools/ecosystem/fixture_tgz/current", "res://tools/ecosystem/fixture_tgz/legacy", ["/c", "exit 0"], "tgz"),
		},
	}


func _gh_payload(version: String, asset_name: String, download_url: String, sha: String, size: int, extra: Dictionary = {}) -> Dictionary:
	var p := {
		"tag_name": "v" + version, "draft": false, "prerelease": false,
		"body": "fixture release %s: update smoke/backup test" % version,
		"html_url": "https://github.com/fixture/repo/releases/tag/v" + version,
		"assets": [{
			"name": asset_name, "browser_download_url": download_url, "size": size,
			"digest": "sha256:" + sha, "state": "uploaded",
		}],
	}
	for k in extra.keys():
		p[k] = extra[k]
	return p


func _install_info(version: String, archive_abs: String, sha: String, archive_type: String = "zip", tool_id: String = "fixture") -> Dictionary:
	var name := "fixture-%s.%s" % [version, archive_type]
	return {
		"ok": true, "tool_id": tool_id, "update_kind": "github_release", "latest_version": version,
		"download_url": "https://github.com/fixture/repo/releases/download/v%s/%s" % [version, name],
		"asset_name": name, "archive_type": archive_type,
		"expected_sha256": sha, "expected_sha1": "", "expected_size": FileAccess.get_file_as_bytes(archive_abs).size(),
		"release_notes": "fixture", "release_url": "", "prerelease": false, "channel": "stable",
	}


# ── 主流程 ───────────────────────────────────────────────────────

func _run_all() -> void:
	await _test_p0_manifest_and_parsers()
	await _test_real_tools_and_smoke()
	await _test_real_dialog_live_check()
	await _test_fixture_install_rollback()
	await _test_fixture_persistence_and_ui()


func _test_p0_manifest_and_parsers() -> void:
	_line("=== 1. 清单 v2 / 版本比较 / 上游解析 ===")
	var manifest := CsToolManifest.load_manifest()
	var v := CsToolManifest.validate(manifest)
	_check(bool(v.get("ok", false)), "真实 tools_manifest.json 通过 schema 2 校验", str(v.get("errors", [])))
	_check(int(manifest.get("schema", 0)) == 2, "清单 schema=2")
	var ids := CsToolManifest.tool_ids(manifest)
	_check(ids == ["node", "sculta", "hullyeah", "bonedry"], "工具顺序 node/sculta/hullyeah/bonedry", str(ids))
	_check(str((manifest.get("tools", {}) as Dictionary)["node"]["update_kind"]) == "notify_only", "Node 仅提示不自动更新")
	for tid in ["sculta", "hullyeah", "bonedry"]:
		var cfg: Dictionary = (manifest.get("tools", {}) as Dictionary)[tid]
		_check(CsToolManifest.is_updateable(cfg), "%s 配置了自动更新源（%s）" % [tid, CsToolManifest.update_kind(cfg)], CsToolManifest.update_url(cfg))
	_check(CsToolManifest.version_compare("0.4.10", "0.4.7") > 0, "版本比较 0.4.10 > 0.4.7")
	_check(CsToolManifest.version_compare("v0.4.0", "0.4") == 0, "版本比较 v0.4.0 == 0.4")
	_check(CsToolManifest.is_newer("0.4.8", "0.4.7"), "is_newer 0.4.8 > 0.4.7")
	_check(not CsToolManifest.is_newer("0.4.7", "0.4.7"), "is_newer 同版为 false")
	var scfg: Dictionary = (manifest.get("tools", {}) as Dictionary)["sculta"]
	var npm_payload := {
		"version": "0.4.8",
		"license": "GPL-3.0-or-later",
		"dist": {"tarball": "https://registry.npmjs.org/sculta-3d/-/sculta-3d-0.4.8.tgz", "shasum": "abcdef0123456789abcdef0123456789abcdef01", "integrity": "sha512-AAAA"},
	}
	var pn := CsToolManifest.parse_update_info("sculta", scfg, npm_payload)
	_check(bool(pn.get("ok", false)) and str(pn.get("latest_version", "")) == "0.4.8" and str(pn.get("expected_sha1", "")) == "abcdef0123456789abcdef0123456789abcdef01", "npm latest 解析出版本/tarball/shasum")
	var pn_pre := CsToolManifest.parse_update_info("sculta", scfg, {"version": "0.5.0-beta.1", "dist": {"tarball": "https://registry.npmjs.org/x.tgz", "shasum": "aa"}})
	_check(not bool(pn_pre.get("ok", false)) and str(pn_pre.get("error", "")).contains("预发布"), "npm 预发布版本被拒绝", str(pn_pre.get("error", "")))
	var hcfg: Dictionary = (manifest.get("tools", {}) as Dictionary)["hullyeah"]
	var gh_payload := {
		"tag_name": "v0.4.1", "draft": false, "prerelease": false, "body": "notes", "html_url": "https://github.com/wrong-nebula/hullyeah/releases/tag/v0.4.1",
		"assets": [
			{"name": "hullyeah-v0.4.1-windows-x86_64.zip", "browser_download_url": "https://github.com/wrong-nebula/hullyeah/releases/download/v0.4.1/hullyeah-v0.4.1-windows-x86_64.zip", "size": 12345, "digest": "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", "state": "uploaded"},
			{"name": "hullyeah-v0.4.1-linux-x86_64.tar.gz", "browser_download_url": "https://github.com/wrong-nebula/hullyeah/releases/download/v0.4.1/linux.tar.gz", "size": 1, "digest": "sha256:ff", "state": "uploaded"},
		],
	}
	var pg := CsToolManifest.parse_update_info("hullyeah", hcfg, gh_payload)
	_check(bool(pg.get("ok", false)) and str(pg.get("latest_version", "")) == "0.4.1" and str(pg.get("asset_name", "")) == "hullyeah-v0.4.1-windows-x86_64.zip", "GitHub Release 按 asset_pattern 选中 Windows 资产")
	_check(str(pg.get("expected_sha256", "")) == "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef" and int(pg.get("expected_size", 0)) == 12345, "GitHub digest/size 解析")
	var pg_draft := gh_payload.duplicate(true)
	pg_draft["draft"] = true
	_check(not bool(CsToolManifest.parse_update_info("hullyeah", hcfg, pg_draft).get("ok", false)), "GitHub draft Release 被拒绝")
	var pg_pre := gh_payload.duplicate(true)
	pg_pre["prerelease"] = true
	_check(not bool(CsToolManifest.parse_update_info("hullyeah", hcfg, pg_pre).get("ok", false)), "GitHub prerelease 被拒绝")
	var gh_nodigest := gh_payload.duplicate(true)
	((gh_nodigest["assets"] as Array)[0] as Dictionary).erase("digest")
	var pg_nd := CsToolManifest.parse_update_info("hullyeah", hcfg, gh_nodigest)
	_check(bool(pg_nd.get("ok", false)) and str(pg_nd.get("expected_sha256", "")) == "", "上游缺 digest 时解析为空摘要（后续拒绝自动安装）")


func _test_real_tools_and_smoke() -> void:
	_line("=== 2. 真实工具自检（只读）与真实三工具冒烟 ===")
	var idx := CsToolLocator.inspect()
	_check(idx.size() == 4 and CsToolLocator.all_ok(), "CsToolLocator 4 项全 OK")
	var diag := CsToolLocator.diagnosis_text()
	_check(diag.find("sha=与基线一致") >= 0 and diag.find("工具自检") >= 0, "旧诊断文本兼容（sha=与基线一致 / 工具自检）")
	var rm := CsToolUpdateManager.new({}, "", "user://tool_update_real_state.json")
	var all := rm.inspect_all()
	_check(all.size() == 4, "更新管理器自检返回 4 项")
	var by_id: Dictionary = {}
	for it in all:
		by_id[str((it as Dictionary)["id"])] = it
	_check(str(by_id["node"]["version"]) != "" and not bool(by_id["node"]["updateable"]), "Node 已装且为仅提示", "v=" + str(by_id["node"]["version"]))
	_check(str(by_id["sculta"]["version"]) == "0.4.7" and bool(by_id["sculta"]["exists"]), "Sculta 0.4.7 存在", str(by_id["sculta"]["path"]))
	_check(str(by_id["hullyeah"]["version"]) == "0.4.0" and bool(by_id["hullyeah"]["exists"]), "Hullyeah 0.4.0 存在", str(by_id["hullyeah"]["path"]))
	_check(str(by_id["bonedry"]["version"]) == "0.2.0" and bool(by_id["bonedry"]["exists"]), "BoneDry 0.2.0 存在", str(by_id["bonedry"]["path"]))
	_check(str(by_id["hullyeah"]["install_source"]) == "current" and str(by_id["bonedry"]["install_source"]) == "current", "现有 Hullyeah/BoneDry 从规范 current/ 路径识别（旧 legacy 目录已清理）")
	_check(bool(by_id["sculta"]["license_exists"]) and bool(by_id["hullyeah"]["license_exists"]) and bool(by_id["bonedry"]["license_exists"]), "三工具许可文本/说明可用")
	var snap_s := rm.snapshot("sculta")
	_check(not (snap_s["latest"] as Dictionary).size() > 0 and str(snap_s["status"]) == "未检查", "未检查时快照状态=未检查", str(snap_s["status"]))
	var smoke_root := _sandbox_abs.path_join("real_smoke")
	for tid in ["sculta", "hullyeah", "bonedry"]:
		var info: Dictionary = by_id[tid]
		var sm := rm.smoke_test(tid, str(info["binary_abs"]), smoke_root.path_join(tid))
		_check(bool(sm.get("ok", false)), "真实冒烟通过：%s" % tid, "exit=%d err=%s" % [int(sm.get("exit_code", -1)), str(sm.get("error", ""))])
	# P2 统一适配器 / 任务配方（整合层，不重写旧桥）
	var contracts := CsToolRuntime.contracts()
	_check(contracts.size() == 4, "CsToolRuntime.contracts 覆盖 4 个工具")
	var c_all_ok := true
	for c in contracts:
		if not bool((c as Dictionary).get("exists", false)) or str((c as Dictionary).get("stage", "")) == "" or str((c as Dictionary).get("license", "")) == "":
			c_all_ok = false
	_check(c_all_ok, "每个工具契约含阶段/许可/可用二进制")
	var recipe_ids: Array[String] = []
	for r in CsToolRuntime.task_recipes():
		recipe_ids.append(str((r as Dictionary).get("id", "")))
	_check(recipe_ids.has("sculta_eval") and recipe_ids.has("hullyeah_process") and recipe_ids.has("bonedry_rig") and recipe_ids.has("smoke_all") and recipe_ids.has("diagnostics"), "任务配方表 5 项齐全", str(recipe_ids))
	var rd := CsToolRuntime.run_recipe("diagnostics")
	_check(bool(rd.get("ok", false)) and str((rd.get("result", {}) as Dictionary).get("text", "")).contains("工具更新摘要"), "run_recipe(diagnostics) 汇总自检与更新摘要")
	var rsm := CsToolRuntime.run_recipe("smoke_all", {"work_dir_abs": smoke_root.path_join("recipe")})
	_check(bool(rsm.get("ok", false)) and int((rsm.get("result", {}) as Dictionary).get("count", 0)) == 3, "run_recipe(smoke_all) 三工具冒烟通过")
	var rbad := CsToolRuntime.run_recipe("hullyeah_process", {})
	_check(not bool(rbad.get("ok", true)) and str(rbad.get("error", "")).contains("in_glb_res"), "任务配方缺少必填参数时明确报错", str(rbad.get("error", "")))


func _test_real_dialog_live_check() -> void:
	_line("=== 3. 真窗工具自检：真实联网检查稳定版（1280×720） ===")
	wr.call("_on_tool_diag_pressed")
	await _frames(6)
	var dlg: CsToolUpdateDialog = wr.get("_diag_dialog")
	_check(dlg != null and dlg.visible, "主壳「工具自检」弹出更新弹窗")
	if dlg == null:
		return
	var mgr: CsToolUpdateManager = dlg.manager
	# 等待自动联网检查结束（最多约 45 秒）
	var waited := 0
	while waited < 90:
		await get_tree().create_timer(0.5).timeout
		waited += 1
		if not bool(dlg.get("_busy")) and str(mgr.state.get("last_check", "")) != "":
			break
	_check(str(mgr.state.get("last_check", "")) != "" and not bool(dlg.get("_busy")), "真实联网检查完成（三个更新源）", "waited=%.1fs" % (waited * 0.5))
	var rows := dlg.get_visible_rows()
	_check(rows.size() == 4, "弹窗工具表 4 行")
	var r_sculta := _find_row(rows, "sculta")
	var r_hully := _find_row(rows, "hullyeah")
	var r_bone := _find_row(rows, "bonedry")
	var r_node := _find_row(rows, "node")
	_line("LIVE rows: " + str(rows))
	_check(str(r_sculta.get("latest", "")) == "0.4.7" and str(r_sculta.get("status", "")) == "已是最新", "Sculta 上游 latest=0.4.7 且已是最新", str(r_sculta.get("status", "")))
	_check(str(r_hully.get("latest", "")) == "0.4.0" and str(r_hully.get("status", "")) == "已是最新", "Hullyeah 上游 latest=0.4.0 且已是最新", str(r_hully.get("status", "")))
	_check(str(r_bone.get("latest", "")) == "0.2.0" and str(r_bone.get("status", "")) == "已是最新", "BoneDry 上游 latest=0.2.0 且已是最新", str(r_bone.get("status", "")))
	_check(str(r_node.get("status", "")) == "未检查" or str(r_node.get("status", "")).contains("仅提示"), "Node 仅提示不参与自动检查", str(r_node.get("status", "")))
	dlg.select_tool("hullyeah")
	await _frames(4)
	var detail: TextEdit = dlg.get("_detail")
	_check(detail != null and detail.text.contains("Hullyeah") and detail.text.contains("许可") and detail.text.contains("0.4.0") and detail.text.contains("GitHub"), "选中行详情含版本/许可/更新源")
	var dtxt := dlg.get_diag_text()
	_check(dtxt.contains("工具更新摘要") and dtxt.contains("更新模式") and dtxt.contains("Node.js"), "复制诊断文本含更新摘要与工具诊断")
	await _save_shot("v230_tool_diag_live.png")
	dlg.hide()
	await _frames(4)


func _test_fixture_install_rollback() -> void:
	_line("=== 4. fixture 沙盒：校验/冒烟/备份/替换/回滚/自动回滚 ===")
	var froot_res := "res://tools/ecosystem/fixture"
	for pair in [["fixture", "fixture"], ["fixture_fail", "fixturefail"], ["fixture_ver", "fixturever"], ["fixture_tgz", "fixturetgz"]]:
		var dirs: Dictionary = _fixture_manifest_build()["tools"]
		var tool_cfg: Dictionary = dirs[str(pair[1])]
		var legacy_res := str((tool_cfg["update"] as Dictionary)["legacy_dirs"][0])
		_check(_make_fixture_install(legacy_res, "1.0.0"), "准备 fixture 旧版：%s" % str(pair[1]))
	_fixture_manifest = _fixture_manifest_build()
	_fixture_mgr = CsToolUpdateManager.new(_fixture_manifest, _sandbox_abs, "user://tool_update_test_state.json")
	var fi := _fixture_mgr.installed_info("fixture")
	_check(bool(fi["exists"]) and str(fi["version"]) == "1.0.0" and str(fi["install_source"]) == "legacy", "fixture 初始识别 legacy 1.0.0", str(fi["version"]))

	# 1.2.0 zip
	var zip12 := _sandbox_abs.path_join("archives/fixture-1.2.0.zip")
	var sha12 := _build_fixture_zip(zip12, "1.2.0")
	_fixture_shas["1.2.0"] = sha12
	_check(sha12 != "" and FileAccess.file_exists(zip12), "构建 fixture 1.2.0 zip 并得 sha256", sha12.substr(0, 16))
	var payload12 := _gh_payload("1.2.0", "fixture-1.2.0.zip", "https://github.com/fixture/repo/releases/download/v1.2.0/fixture-1.2.0.zip", sha12, FileAccess.get_file_as_bytes(zip12).size())
	var checked := _fixture_mgr.check_online("fixture", payload12)
	_check(bool(checked.get("ok", false)) and bool(checked.get("available", true)) and str(checked.get("latest_version", "")) == "1.2.0", "check_online 解析 fixture 1.2.0 可更新")
	var sp := _fixture_mgr.snapshot("fixture")
	_check(bool(sp.get("can_upgrade", false)) and str(sp.get("status", "")).contains("1.2.0"), "notify 模式快照：可更新 → 1.2.0", str(sp.get("status", "")))
	_check(FileAccess.file_exists(_abs_res("user://tool_update_test_state.json")) or FileAccess.file_exists(_sandbox_abs.path_join("user/tool_update_test_state.json")), "检查结果写入状态文件")

	# 锁定模式
	_fixture_mgr.set_mode("locked")
	var ck_locked := _fixture_mgr.check_online("fixture", payload12)
	_check(not bool(ck_locked.get("can_upgrade", true)), "锁定模式 can_upgrade=false")
	var try_locked := _fixture_mgr.install_downloaded("fixture", zip12, _install_info("1.2.0", zip12, sha12))
	_check(not bool(try_locked.get("ok", true)) and str(try_locked.get("stage", "")) == "mode", "锁定模式拒绝升级", str(try_locked.get("error", "")))
	_check(_fixture_mgr.installed_info("fixture")["version"] == "1.0.0", "拒绝后版本仍 1.0.0")
	_fixture_mgr.set_mode("notify")

	# 篡改摘要
	var bad_info := _install_info("1.2.0", zip12, sha12)
	bad_info["expected_sha256"] = "0".repeat(64)
	var r_bad := _fixture_mgr.install_downloaded("fixture", zip12, bad_info)
	_check(not bool(r_bad.get("ok", true)) and str(r_bad.get("stage", "")) == "verify" and str(r_bad.get("error", "")).contains("sha256"), "sha256 不符被拒绝", str(r_bad.get("error", "")))
	_check(_fixture_mgr.installed_info("fixture")["version"] == "1.0.0", "校验失败后版本未变")
	# 缺摘要
	var nd_info := _install_info("1.2.0", zip12, sha12)
	nd_info["expected_sha256"] = ""
	nd_info["expected_sha1"] = ""
	var r_nd := _fixture_mgr.install_downloaded("fixture", zip12, nd_info)
	_check(not bool(r_nd.get("ok", true)) and str(r_nd.get("stage", "")) == "verify" and str(r_nd.get("error", "")).contains("摘要"), "上游缺摘要拒绝自动安装", str(r_nd.get("error", "")))
	# URL 白名单
	var url_info := _install_info("1.2.0", zip12, sha12)
	url_info["download_url"] = "https://evil.example.com/fixture-1.2.0.zip"
	var r_url := _fixture_mgr.install_downloaded("fixture", zip12, url_info)
	_check(not bool(r_url.get("ok", true)) and str(r_url.get("stage", "")) == "url", "白名单外域名被拒绝", str(r_url.get("error", "")))
	# zip-slip 拒绝
	_check(CsToolUpdateManager._unsafe_rel("../evil.txt") and CsToolUpdateManager._unsafe_rel("a/../../b") and CsToolUpdateManager._unsafe_rel("C:/x") and not CsToolUpdateManager._unsafe_rel("bin/fixture.exe"), "不安全相对路径判定")
	var zipslip := _sandbox_abs.path_join("archives/fixture-slip.zip")
	var sha_slip := _build_fixture_zip(zipslip, "1.2.0", "MIT", {"../evil.txt": "pwned"})
	var r_slip := _fixture_mgr.install_downloaded("fixture", zipslip, _install_info("1.2.0", zipslip, sha_slip))
	_check(not bool(r_slip.get("ok", true)) and (str(r_slip.get("stage", "")) == "extract" or str(r_slip.get("stage", "")) == "layout"), "zip-slip 压缩包被拒绝", str(r_slip.get("error", "")))
	_check(not FileAccess.file_exists(_sandbox_abs.path_join("tools/evil.txt")) and not FileAccess.file_exists(_sandbox_abs.path_join("tools/_staging/evil.txt")), "zip-slip 未写出越界文件")

	# 冒烟失败：fixturefail 永远 exit 2
	var fail_legacy := _abs_res("res://tools/ecosystem/fixture_fail/legacy")
	_check(bool(_fixture_mgr.installed_info("fixturefail")["exists"]), "fixturefail 初始存在")
	var r_fail := _fixture_mgr.install_downloaded("fixturefail", zip12, _install_info("1.2.0", zip12, sha12, "zip", "fixturefail"))
	_check(not bool(r_fail.get("ok", true)) and str(r_fail.get("stage", "")) == "smoke", "冒烟失败停在 smoke 阶段", str(r_fail.get("error", "")))
	_check(str(_fixture_mgr.installed_info("fixturefail")["version"]) == "1.0.0", "冒烟失败不改动当前 fixturefail（仍 1.0.0）")
	_check(not bool(_fixture_mgr.snapshot("fixturefail").get("can_rollback", false)), "冒烟失败不产生新备份标记")

	# 替换后版本不符：fixturever 目标 9.9.9，但包内版本 1.0.0 → 自动回滚
	var r_ver := _fixture_mgr.install_downloaded("fixturever", zip12, _install_info("9.9.9", zip12, sha12, "zip", "fixturever"))
	_check(not bool(r_ver.get("ok", true)) and str(r_ver.get("stage", "")) == "post" and str(r_ver.get("error", "")).contains("自动回滚"), "替换后版本不符触发自动回滚", str(r_ver.get("error", "")))
	_check(str(_fixture_mgr.installed_info("fixturever")["version"]) == "1.0.0", "自动回滚后 fixturever 恢复 1.0.0")
	_check(not bool(_fixture_mgr.snapshot("fixturever").get("can_rollback", false)), "自动回滚后清理备份标记")

	# 成功升级 1.2.0
	var r_ok := _fixture_mgr.install_downloaded("fixture", zip12, _install_info("1.2.0", zip12, sha12))
	_check(bool(r_ok.get("ok", false)), "fixture zip 升级 1.0.0 → 1.2.0 成功", str(r_ok.get("error", "")))
	var after := _fixture_mgr.installed_info("fixture")
	_check(str(after["version"]) == "1.2.0" and str(after["install_source"]) == "current", "升级后读到 current/ 1.2.0", str(after["path"]))
	_check(str(after["license_path"]).ends_with("current/LICENSE"), "升级后许可文本从 current/ 读取")
	var sp2 := _fixture_mgr.snapshot("fixture")
	_check(bool(sp2.get("can_rollback", false)) and str((sp2["backup"] as Dictionary).get("version", "")) == "1.0.0", "成功升级后保留 1.0.0 备份", str((sp2["backup"] as Dictionary).get("dir", "")))
	_check(_count_files(_sandbox_abs.path_join("tools/_staging")) == 0, "升级完成后 staging 清理为空")
	# 旧 legacy 目录保持不动（回滚/兼容靠 current 优先）
	_check(FileAccess.file_exists(_sandbox_abs.path_join("tools/ecosystem/fixture/legacy/bin/fixture.exe")), "旧 legacy 目录未被删除")
	# 回滚
	var rb := _fixture_mgr.rollback_last("fixture")
	_check(bool(rb.get("ok", false)) and str(_fixture_mgr.installed_info("fixture")["version"]) == "1.0.0", "回滚到 1.0.0 成功", str(rb.get("error", "")))
	_check(not bool(_fixture_mgr.snapshot("fixture").get("can_rollback", false)), "回滚后备份标记清除")
	# 再次升级 1.2.0，随后检测 1.3.0 可更新（供界面截图与持久化测试）
	var r_ok2 := _fixture_mgr.install_downloaded("fixture", zip12, _install_info("1.2.0", zip12, sha12))
	_check(bool(r_ok2.get("ok", false)) and str(_fixture_mgr.installed_info("fixture")["version"]) == "1.2.0", "再次升级到 1.2.0（保留新备份）")
	var zip13 := _sandbox_abs.path_join("archives/fixture-1.3.0.zip")
	var sha13 := _build_fixture_zip(zip13, "1.3.0")
	var payload13 := _gh_payload("1.3.0", "fixture-1.3.0.zip", "https://github.com/fixture/repo/releases/download/v1.3.0/fixture-1.3.0.zip", sha13, FileAccess.get_file_as_bytes(zip13).size())
	var ck13 := _fixture_mgr.check_online("fixture", payload13)
	_check(bool(ck13.get("available", false)) and bool(ck13.get("can_upgrade", false)), "已装 1.2.0 时检测 1.3.0 可更新")
	_check(_fixture_mgr.snapshot("fixture").get("can_rollback", false), "升级后再次可回滚（备份 1.0.0 仍在）")

	# tgz 路径（npm Sculta 同型）：fixturetgz 1.0.0 → 1.4.0
	var tgz_src := _sandbox_abs.path_join("tgz_src")
	_rm_rf(tgz_src)
	_check(CsManifestIO.copy_file(_cmd_exe, tgz_src.path_join("bin/fixture.exe")), "准备 tgz 源 bin")
	_write_text(tgz_src.path_join("package.json"), JSON.stringify({"version": "1.4.0"}))
	_write_text(tgz_src.path_join("LICENSE"), "MIT fixture tgz\n")
	var tgz_abs := _sandbox_abs.path_join("archives/fixture-1.4.0.tgz")
	var sha_tgz := _build_fixture_tgz(tgz_abs, tgz_src)
	_check(sha_tgz != "", "构建 fixture 1.4.0 tgz", sha_tgz.substr(0, 16))
	var p_tgz := _gh_payload("1.4.0", "fixture-1.4.0.tgz", "https://github.com/fixture/repo/releases/download/v1.4.0/fixture-1.4.0.tgz", sha_tgz, FileAccess.get_file_as_bytes(tgz_abs).size())
	var ck_tgz := _fixture_mgr.check_online("fixturetgz", p_tgz)
	_check(bool(ck_tgz.get("ok", false)) and bool(ck_tgz.get("available", false)) and str(ck_tgz.get("archive_type", "")) == "tgz", "fixturetgz check_online 解析 tgz")
	var r_tgz := _fixture_mgr.install_downloaded("fixturetgz", tgz_abs, _install_info("1.4.0", tgz_abs, sha_tgz, "tgz", "fixturetgz"))
	_check(bool(r_tgz.get("ok", false)) and str(_fixture_mgr.installed_info("fixturetgz")["version"]) == "1.4.0", "tgz 解包/冒烟/升级 1.0.0 → 1.4.0 成功", str(r_tgz.get("error", "")))
	# 缺 node/sculta 的 fixture 清单仍可工作；错误历史累计
	_check((_fixture_mgr.state.get("history", []) as Array).size() >= 6, "更新历史已记录成功与失败事件", "n=%d" % (_fixture_mgr.state.get("history", []) as Array).size())


func _test_fixture_persistence_and_ui() -> void:
	_line("=== 5. 状态持久化 + fixture 真窗界面（可更新 / 可回滚） ===")
	# 重新实例化模拟重启：模式/最新信息/备份/历史/摘要都应从 state 读回
	var mgr2 := CsToolUpdateManager.new(_fixture_manifest, _sandbox_abs, "user://tool_update_test_state.json")
	var sp := mgr2.snapshot("fixture")
	_check(str(mgr2.get_mode()) == "notify" and str(sp.get("status", "")).contains("可更新") and bool(sp.get("can_rollback", false)), "重启后状态持久化：可更新 1.3.0 + 可回滚", str(sp.get("status", "")))
	_check(str(mgr2.installed_info("fixturetgz")["version"]) == "1.4.0", "重启后 fixturetgz 仍为 1.4.0")
	var audit := mgr2.summary_text()
	_check(audit.contains("工具更新摘要") and audit.contains("fixture"), "更新摘要文本包含 fixture 状态与历史")

	# 独立 fixture 弹窗（不联网）
	var fd := CsToolUpdateDialog.new()
	fd.name = "FixtureToolDialog"
	fd.setup(mgr2, false, false)
	root.add_child(fd)
	await _frames(4)
	fd.open_dialog()
	await _frames(2)
	_check(fd.visible, "fixture 更新弹窗打开")
	await _frames(6)
	await _save_shot("v230_tool_diag_update_available.png")
	# 选中 fixture 行：按钮应允许升级与回滚
	fd.select_tool("fixture")
	await _frames(2)
	var up_btn: Button = fd.get("_upgrade_btn")
	var rb_btn: Button = fd.get("_rollback_btn")
	_check(up_btn != null and not up_btn.disabled, "有更新时「升级所选」可点击")
	_check(rb_btn != null and not rb_btn.disabled, "有备份时「回滚上一版」可点击")
	var tree: Tree = fd.get("_tool_tree")
	_check(tree != null and tree.get_root() != null and tree.get_root().get_child_count() >= 4, "fixture 弹窗列出 4 个 fixture 工具")
	var d2: TextEdit = fd.get("_detail")
	_check(d2 != null and d2.text.contains("1.2.0") and d2.text.contains("1.3.0") and d2.text.contains("最近备份"), "详情显示已装/最新/备份")
	fd.hide()
	await _frames(2)
	fd.queue_free()
	await _frames(2)
	# 回到真实主壳，再打开一次验证旧入口可用（不等待联网）
	wr.call("_on_tool_diag_pressed")
	await _frames(4)
	var rdlg: CsToolUpdateDialog = wr.get("_diag_dialog")
	_check(rdlg != null and rdlg.visible, "真实主壳再次打开更新弹窗")
	rdlg.hide()
	await _frames(2)
	# 输出真实主壳状态栏一致
	var st := str(wr.call("get_tool_diag_text"))
	_check(st.contains("sha=与基线一致"), "主壳 get_tool_diag_text 仍兼容旧断言")
	_line("SHOTS=%d" % _shots)