@tool
extends RefCounted
class_name ScultaBridge
const CsModelHistory := preload("res://addons/character_studio/core/model_history.gd")
## CharacterStudio v2.1 · Sculta 建模驱动桥
## 职责：
##  1) 定位工程内工具：Sculta 0.4.7（npm/WASM，Node 运行）、Hullyeah 0.4.0（Windows 原生）、BoneDry 0.2.0（Windows 原生）；
##  2) 用 OS.execute 调 Sculta：强校验（--strict）+ 多部件场景（--scene）→ GLB + PNG；
##  3) 调 Hullyeah：焊接/修法线/减面/UV 打包/凸包分解 → 整理后 GLB + Godot 碰撞 .tscn + 预览 PNG；
##  4) 调 BoneDry：参数化双足骨架 + walk_cycle 样张 → PNG 连环图 + GLB；
##  5) 解析 GLB 头（面数/材质/包围盒）与 Sculta 日志，供面板与测试展示。
## 工具都在工程 tools/ 目录下独立运行，不把 GPL-3.0 代码并进插件脚本。

const SCULTA_DIR := "res://tools/sculta/npm/node_modules/sculta-3d"
const SCULTA_CLI := "res://tools/sculta/npm/node_modules/sculta-3d/bin/sculta.mjs"
const HULLYEAH_EXE := "res://tools/ecosystem/hullyeah/hullyeah-v0.4.0-windows-x86_64/hullyeah.exe"
const HULLYEAH_CURRENT_EXE := "res://tools/ecosystem/hullyeah/current/hullyeah.exe"
const BONEDRY_EXE := "res://tools/ecosystem/bonedry/target/x86_64-pc-windows-msvc/release/bonedry.exe"
const BONEDRY_CURRENT_EXE := "res://tools/ecosystem/bonedry/current/bonedry.exe"
const TEMPLATE_DIR := "res://addons/character_studio/sculta/templates"
const EXPORT_DIR := "res://build/stage_studio/sculta/exports"
const TMP_DIR := "res://build/stage_studio/sculta/tmp"
const STAGE_MODEL_DIR := "res://assets/art/stage/models"
const STAGE_MANIFEST := "res://assets/art/stage/manifest.json"
const HULLYEAH_PIPELINE := "| weld() | fix_normals() | decimate(tris=3000) | uv_pack() | decompose(max_hulls=8)"

const TEMPLATES: Array[Dictionary] = [
	{"id": "jiangnan_shop", "label": "云溪铺面 A（80+ 构件 · 粉墙黛瓦木格门）", "stage_slot": "model_shop", "stage_file": "model_shop.glb"},
	{"id": "festival_lantern", "label": "檐下红灯笼（revolve 回转体 + 金环流苏）", "stage_slot": "", "stage_file": "festival_lantern.glb"},
	{"id": "stone_archway", "label": "青石牌坊（双柱石础 + 匾额 + 小瓦顶）", "stage_slot": "", "stage_file": "stone_archway.glb"},
	{"id": "tea_stand", "label": "云溪茶摊（棚架 + 桌凳 + 茶壶茶碗）", "stage_slot": "", "stage_file": "tea_stand.glb"},
]


static func _abs(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


static func _exists(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(_abs(path))


static func _read(path: String) -> String:
	var p := path if FileAccess.file_exists(path) else _abs(path)
	if not FileAccess.file_exists(p):
		return ""
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return ""
	var s := f.get_as_text()
	f.close()
	return s


static func _write(path_res: String, text: String) -> bool:
	var abs_path := _abs(path_res)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


# ── 工具定位 ────────────────────────────────────────────────────

static func find_node_executable() -> String:
	var env := OS.get_environment("NODE_BIN")
	if env != "" and FileAccess.file_exists(env):
		return env
	for p in ["C:/Program Files/nodejs/node.exe", "C:/Program Files (x86)/nodejs/node.exe", "C:/nodejs/node.exe"]:
		if FileAccess.file_exists(p):
			return p
	var appdata := OS.get_environment("LOCALAPPDATA")
	if appdata != "":
		var lp := appdata.path_join("Programs/nodejs/node.exe")
		if FileAccess.file_exists(lp):
			return lp
	var out: Array = []
	if OS.execute("where.exe", PackedStringArray(["node"]), out) == 0 and not out.is_empty():
		for line in out:
			var s := str(line).strip_edges()
			if s != "" and FileAccess.file_exists(s):
				return s
	return "node"


static func sculta_cli_path() -> String:
	var env := OS.get_environment("SCULTA_CLI")
	if env != "" and FileAccess.file_exists(env):
		return env
	if FileAccess.file_exists(_abs(SCULTA_CLI)):
		return _abs(SCULTA_CLI)
	return ""


static func hullyeah_path() -> String:
	var env := OS.get_environment("HULLYEAH_BIN")
	if env != "" and FileAccess.file_exists(env):
		return env
	if FileAccess.file_exists(_abs(HULLYEAH_CURRENT_EXE)):
		return _abs(HULLYEAH_CURRENT_EXE)
	if FileAccess.file_exists(_abs(HULLYEAH_EXE)):
		return _abs(HULLYEAH_EXE)
	return ""


static func bonedry_path() -> String:
	var env := OS.get_environment("BONEDRY_BIN")
	if env != "" and FileAccess.file_exists(env):
		return env
	if FileAccess.file_exists(_abs(BONEDRY_CURRENT_EXE)):
		return _abs(BONEDRY_CURRENT_EXE)
	if FileAccess.file_exists(_abs(BONEDRY_EXE)):
		return _abs(BONEDRY_EXE)
	return ""


static func tool_status() -> Dictionary:
	var cli := sculta_cli_path()
	var node := find_node_executable()
	var sculta_ok := cli != "" and node != "" and (node != "node" or OS.execute("node", PackedStringArray(["--version"])) == 0)
	return {
		"sculta": sculta_ok,
		"sculta_cli": cli,
		"node": node,
		"hullyeah": hullyeah_path() != "",
		"hullyeah_exe": hullyeah_path(),
		"bonedry": bonedry_path() != "",
		"bonedry_exe": bonedry_path(),
	}


static func load_template(template_id: String) -> String:
	return _read(TEMPLATE_DIR.path_join(template_id + ".sculta"))


static func template_info(template_id: String) -> Dictionary:
	for t in TEMPLATES:
		if str(t["id"]) == template_id:
			return t
	return {}


# ── GLB 摘要 ────────────────────────────────────────────────────

static func summarize_glb(path_res: String) -> Dictionary:
	var abs_path := _abs(path_res)
	var out := {"ok": false, "path": path_res, "bytes": 0, "tris": 0, "verts": 0, "materials": 0, "material_names": [], "parts": 0, "bounds_min": [], "bounds_max": [], "error": ""}
	if not FileAccess.file_exists(abs_path):
		out["error"] = "文件不存在"
		return out
	var buf := FileAccess.get_file_as_bytes(abs_path)
	out["bytes"] = buf.size()
	if buf.size() < 20:
		out["error"] = "GLB 过短"
		return out
	if buf.decode_u32(0) != 0x46546C67:
		out["error"] = "非 GLB 魔数"
		return out
	var chunk_len := buf.decode_u32(12)
	var chunk_type := buf.decode_u32(16)
	if chunk_type != 0x4E4F534A or 20 + chunk_len > buf.size():
		out["error"] = "GLB JSON 块无效"
		return out
	var json_text := buf.slice(20, 20 + chunk_len).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		out["error"] = "GLB JSON 解析失败"
		return out
	var g: Dictionary = parsed
	var accessors: Array = g.get("accessors", [])
	var meshes: Array = g.get("meshes", [])
	var mats: Array = g.get("materials", [])
	var names: Array = []
	for m in mats:
		if typeof(m) == TYPE_DICTIONARY:
			names.append(str((m as Dictionary).get("name", "")))
	out["materials"] = mats.size()
	out["material_names"] = names
	out["parts"] = (g.get("nodes", []) as Array).size()
	var mesh_tris: Array[int] = []
	var mesh_verts: Array[int] = []
	var bmin := Vector3(INF, INF, INF)
	var bmax := Vector3(-INF, -INF, -INF)
	var has_bounds := false
	for mesh in meshes:
		var mt := 0
		var mv := 0
		if typeof(mesh) == TYPE_DICTIONARY:
			for prim in (mesh as Dictionary).get("primitives", []):
				if typeof(prim) != TYPE_DICTIONARY:
					continue
				var pd: Dictionary = prim
				var attrs: Dictionary = pd.get("attributes", {})
				var idx_acc := -1
				if pd.has("indices"):
					idx_acc = int(pd["indices"])
				if idx_acc >= 0 and idx_acc < accessors.size():
					mt += int((accessors[idx_acc] as Dictionary).get("count", 0)) / 3
				var pos_acc := -1
				if attrs.has("POSITION"):
					pos_acc = int(attrs["POSITION"])
				if pos_acc >= 0 and pos_acc < accessors.size():
					var pa: Dictionary = accessors[pos_acc]
					mv += int(pa.get("count", 0))
					if idx_acc < 0:
						mt += int(pa.get("count", 0)) / 3
					if pa.has("min") and pa.has("max"):
						var amin: Array = pa["min"]
						var amax: Array = pa["max"]
						if amin.size() >= 3 and amax.size() >= 3:
							has_bounds = true
							bmin.x = minf(bmin.x, float(amin[0]))
							bmin.y = minf(bmin.y, float(amin[1]))
							bmin.z = minf(bmin.z, float(amin[2]))
							bmax.x = maxf(bmax.x, float(amax[0]))
							bmax.y = maxf(bmax.y, float(amax[1]))
							bmax.z = maxf(bmax.z, float(amax[2]))
		mesh_tris.append(mt)
		mesh_verts.append(mv)
	# 按节点实例数汇总（同一 mesh 被多个节点引用时按真实场景计数，与 Godot classify_glb 口径一致）
	var tris := 0
	var verts := 0
	for nd in g.get("nodes", []):
		if typeof(nd) == TYPE_DICTIONARY and (nd as Dictionary).has("mesh"):
			var mi := int((nd as Dictionary)["mesh"])
			if mi >= 0 and mi < mesh_tris.size():
				tris += mesh_tris[mi]
				verts += mesh_verts[mi]
	if tris == 0:
		for t in mesh_tris:
			tris += t
		for v in mesh_verts:
			verts += v
	out["tris"] = tris
	out["verts"] = verts
	out["unique_tris"] = 0
	for t2 in mesh_tris:
		out["unique_tris"] = int(out["unique_tris"]) + t2
	if has_bounds:
		out["bounds_min"] = [bmin.x, bmin.y, bmin.z]
		out["bounds_max"] = [bmax.x, bmax.y, bmax.z]
	out["ok"] = tris > 0
	return out


# ── Sculta：校验并生成 GLB + PNG ────────────────────────────────

static func parse_sculta_log(text: String) -> Dictionary:
	var parts := 0
	var re := RegEx.new()
	re.compile("parts=(\\d+)")
	var m := re.search(text)
	if m != null:
		parts = int(m.get_string(1))
	var wt_ok := text.find("WT=ok") >= 0 and text.find("WT=OPEN") < 0 and text.find("WT=FAIL") < 0
	var nm_zero := true
	var re_nm := RegEx.new()
	re_nm.compile("NM=(\\d+)")
	for mm in re_nm.search_all(text):
		if int(mm.get_string(1)) != 0:
			nm_zero = false
			break
	return {"parts": parts, "watertight_all": wt_ok, "non_manifold_zero": nm_zero, "has_ok_line": text.find("OK [") >= 0}


static func run_sculta_script(script_text: String, template_id: String, out_dir_res: String = EXPORT_DIR, view: String = "iso", size: int = 768, render: bool = true) -> Dictionary:
	var res := {"ok": false, "exit_code": -1, "output": "", "error": "", "glb": "", "png": "", "summary": {}, "log": {}}
	var cli := sculta_cli_path()
	var st := tool_status()
	if cli == "":
		res["error"] = "未找到 Sculta CLI（tools/sculta/npm/node_modules/sculta-3d/bin/sculta.mjs）"
		return res
	if not bool(st.get("sculta", false)):
		res["error"] = "未找到 Node.js（需 C:/Program Files/nodejs/node.exe 或 PATH 中 node）"
		return res
	if not _write(TMP_DIR.path_join(template_id + ".sculta"), script_text):
		res["error"] = "无法写入临时 Sculta 脚本"
		return res
	var out_dir_abs := _abs(out_dir_res)
	DirAccess.make_dir_recursive_absolute(out_dir_abs)
	var glb_abs := out_dir_abs.path_join(template_id + ".glb")
	var png_abs := out_dir_abs.path_join(template_id + ".png")
	var script_abs := _abs(TMP_DIR.path_join(template_id + ".sculta"))
	var args: PackedStringArray = PackedStringArray(["eval", "--strict", "--scene", "--out", glb_abs])
	if render:
		args.append_array(PackedStringArray(["--render", png_abs, "--view", view, "--size", str(size)]))
	args.append(script_abs)
	var output: Array = []
	var code := OS.execute(str(st["node"]), PackedStringArray([cli]) + args, output, true)
	var text := ""
	for line in output:
		text += str(line) + "\n"
	res["exit_code"] = code
	res["output"] = text
	res["log"] = parse_sculta_log(text)
	if code != 0:
		res["error"] = "Sculta 退出码 %d（详见日志）" % code
		return res
	var summary := summarize_glb(glb_abs)
	res["glb"] = out_dir_res.path_join(template_id + ".glb")
	res["png"] = out_dir_res.path_join(template_id + ".png") if render else ""
	res["summary"] = summary
	res["ok"] = bool(summary.get("ok", false)) and FileAccess.file_exists(glb_abs)
	if not res["ok"]:
		res["error"] = "Sculta 未产出有效 GLB：%s" % str(summary.get("error", "未知"))
	return res


static func render_four_views(script_text: String, template_id: String, out_dir_res: String = EXPORT_DIR, size: int = 512) -> Dictionary:
	# Sculta 0.4.7 合法视图：quad|front|back|right|left|top|iso（没有 side）
	var views := ["front", "right", "top", "iso"]
	var files: Array = []
	var last: Dictionary = {}
	for v in views:
		last = run_sculta_script(script_text, template_id, out_dir_res, v, size, true)
		if not bool(last.get("ok", false)):
			return {"ok": false, "error": str(last.get("error", "渲染失败")), "files": files, "output": str(last.get("output", ""))}
		files.append(str(last.get("png", "")))
		# 四视图循环会反复写 GLB/PNG；把每张图另存为 <id>_<view>.png，保留 <id>.png 作为 iso 首图
		var src := _abs(str(last.get("png", "")))
		if FileAccess.file_exists(src):
			var img := Image.load_from_file(src)
			if img != null:
				img.save_png(_abs(out_dir_res).path_join("%s_%s.png" % [template_id, v]))
	if FileAccess.file_exists(_abs(out_dir_res).path_join(template_id + "_iso.png")):
		DirAccess.copy_absolute(_abs(out_dir_res).path_join(template_id + "_iso.png"), _abs(out_dir_res).path_join(template_id + ".png"))
	return {"ok": true, "files": files, "last": last}


# ── Hullyeah：网格处理 + 碰撞壳 ────────────────────────────────

static func run_hullyeah(in_glb_res: String, out_base_res: String, pipeline: String = HULLYEAH_PIPELINE) -> Dictionary:
	var res := {"ok": false, "exit_code": -1, "error": "", "output": "", "json": {}, "glb": "", "tscn": "", "png": ""}
	var exe := hullyeah_path()
	if exe == "":
		res["error"] = "未找到 Hullyeah 可执行文件（tools/ecosystem/hullyeah/...）"
		return res
	var in_abs := _abs(in_glb_res)
	if not FileAccess.file_exists(in_abs):
		res["error"] = "输入 GLB 不存在：%s" % in_glb_res
		return res
	var base_abs := _abs(out_base_res)
	DirAccess.make_dir_recursive_absolute(base_abs.get_base_dir())
	var glb_abs := base_abs + "_ready.glb"
	var tscn_abs := base_abs + "_collision.tscn"
	var png_abs := base_abs + "_hull.png"
	var args := PackedStringArray(["eval", "--in", in_abs, "--strict", "-e", pipeline, "--glb", glb_abs, "--tscn", tscn_abs, "--render", png_abs, "--json"])
	var output: Array = []
	var code := OS.execute(exe, args, output, true)
	var text := ""
	for line in output:
		text += str(line) + "\n"
	res["exit_code"] = code
	res["output"] = text
	for line in output:
		var s := str(line).strip_edges()
		if s.begins_with("{"):
			var parsed: Variant = JSON.parse_string(s)
			if typeof(parsed) == TYPE_DICTIONARY:
				res["json"] = parsed
	if code != 0 or (res["json"] as Dictionary).is_empty():
		res["error"] = "Hullyeah 退出码 %d（详见日志）" % code
		return res
	res["glb"] = out_base_res + "_ready.glb"
	res["tscn"] = out_base_res + "_collision.tscn"
	res["png"] = out_base_res + "_hull.png"
	res["ok"] = FileAccess.file_exists(glb_abs) and FileAccess.file_exists(tscn_abs) and bool((res["json"] as Dictionary).get("ok", false))
	if not res["ok"]:
		res["error"] = "Hullyeah 输出不完整"
	return res


# ── BoneDry：参数化双足行走样张 ────────────────────────────────

static func run_bonedry_sample(script_text: String, template_id: String = "biped_walk", out_dir_res: String = "res://build/stage_studio/bone_dry") -> Dictionary:
	var res := {"ok": false, "exit_code": -1, "error": "", "output": "", "png": "", "glb": "", "glb_summary": {}}
	var exe := bonedry_path()
	if exe == "":
		res["error"] = "未找到 BoneDry 可执行文件（tools/ecosystem/bonedry/...）"
		return res
	if not _write(TMP_DIR.path_join(template_id + ".bd"), script_text):
		res["error"] = "无法写入临时 BoneDry 脚本"
		return res
	var out_dir_abs := _abs(out_dir_res)
	DirAccess.make_dir_recursive_absolute(out_dir_abs)
	var png_abs := out_dir_abs.path_join(template_id + ".png")
	var glb_abs := out_dir_abs.path_join(template_id + ".glb")
	var args := PackedStringArray(["eval", "--strict", "--out", png_abs, "--out", glb_abs, _abs(TMP_DIR.path_join(template_id + ".bd"))])
	var output: Array = []
	var code := OS.execute(exe, args, output, true)
	var text := ""
	for line in output:
		text += str(line) + "\n"
	res["exit_code"] = code
	res["output"] = text
	if code != 0:
		res["error"] = "BoneDry 退出码 %d（详见日志）" % code
		return res
	res["png"] = out_dir_res.path_join(template_id + ".png")
	res["glb"] = out_dir_res.path_join(template_id + ".glb")
	res["glb_summary"] = summarize_glb(glb_abs)
	res["ok"] = FileAccess.file_exists(png_abs) and FileAccess.file_exists(glb_abs)
	if not res["ok"]:
		res["error"] = "BoneDry 输出不完整"
	return res


# ── 落到舞台模型槽 / 更新 manifest ────────────────────────────

static func stage_model_path(template_id: String) -> String:
	var info := template_info(template_id)
	var file_name := str(info.get("stage_file", template_id + ".glb"))
	return STAGE_MODEL_DIR.path_join(file_name)


static func install_stage_model(template_id: String, src_glb_res: String) -> Dictionary:
	var out := {"ok": false, "error": "", "dst": "", "sha256": "", "bytes": 0}
	var src_abs := _abs(src_glb_res)
	if not FileAccess.file_exists(src_abs):
		out["error"] = "源 GLB 不存在：%s" % src_glb_res
		return out
	var dst_res := stage_model_path(template_id)
	var dst_abs := _abs(dst_res)
	DirAccess.make_dir_recursive_absolute(dst_abs.get_base_dir())
	# v2.2 WP6：覆盖前快照旧 GLB，供面板回退上一版
	if FileAccess.file_exists(dst_abs):
		out["snapshot"] = CsModelHistory.snapshot_stage_model(dst_res, template_id)
	var err := DirAccess.copy_absolute(src_abs, dst_abs)
	if err != OK:
		out["error"] = "复制失败（错误码 %d）" % err
		return out
	var summary := summarize_glb(dst_res)
	var sha := file_sha256(dst_abs)
	out["dst"] = dst_res
	out["sha256"] = sha
	out["bytes"] = int(summary.get("bytes", 0))
	out["summary"] = summary
	out["ok"] = bool(summary.get("ok", false))
	# 只有铺面槽进入资产包 manifest（其他模板是舞台扩展模型，文件在 models/ 下单独可查）
	var info := template_info(template_id)
	if str(info.get("stage_slot", "")) == "model_shop":
		_upsert_manifest_model(dst_res, summary, sha)
	# v2.2 WP6：记录本次安装读数（tris/materials/sha256）
	CsModelHistory.record_stage_version(dst_res, template_id, summary, sha)
	return out


static func file_sha256(abs_path: String) -> String:
	if not FileAccess.file_exists(abs_path):
		return ""
	var bytes := FileAccess.get_file_as_bytes(abs_path)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()


static func _upsert_manifest_model(dst_res: String, summary: Dictionary, sha: String) -> void:
	var text := _read(STAGE_MANIFEST)
	if text == "":
		return
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var doc: Dictionary = parsed
	var items: Array = doc.get("items", [])
	var entry := {
		"slot": "model_shop",
		"kind": "model_glb",
		"file": "models/model_shop.glb",
		"generator": "Sculta 0.4.7（Sculta-Pipe 模板 jiangnan_shop.sculta，strict 校验通过）",
		"parts": int(summary.get("parts", 0)),
		"tris": int(summary.get("tris", 0)),
		"materials": int(summary.get("materials", 0)),
		"bytes": int(summary.get("bytes", 0)),
		"sha256": sha,
	}
	var replaced := false
	for i in range(items.size()):
		if typeof(items[i]) == TYPE_DICTIONARY and str((items[i] as Dictionary).get("slot", "")) == "model_shop":
			items[i] = entry
			replaced = true
			break
	if not replaced:
		items.append(entry)
	doc["items"] = items
	doc["date"] = "2026-12-20"
	var f := FileAccess.open(_abs(STAGE_MANIFEST), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(doc, "  ") + "\n")
		f.close()