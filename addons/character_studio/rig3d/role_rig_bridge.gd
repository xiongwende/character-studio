@tool
extends RefCounted
class_name RoleRigBridge
const CsProcessRunner := preload("res://addons/character_studio/core/process_runner.gd")
## CharacterStudio v2.2 · 角色真骨骼绑定桥（BoneDry 0.2.0，MIT，独立 CLI 进程调用）
## 流程：中模 JSON（绕 Y +90° 对齐模板朝向）→ 临时 GLB → BoneDry 脚本：
##       load() 载入角色网格 → biped_rig("hero", res, mode="cor") 建 20 骨骼人形骨架 →
##       bind_skin(mesh="p", res, mode="cor") 用 CoR 测地权重把角色网格蒙到骨架上 → refine_skin(gate=true) 平滑权重 →
##       idle_breathe / walk_cycle / run_cycle 三段程序化骨骼动画 → pack_clips → 导出 `.godot.glb`。
## 输出：build/stage_studio/rig/<role>/<role>_rigged.godot.glb（Godot 4 直接加载，含 Skeleton3D + AnimationPlayer + 蒙皮网格）
## 朝向：源网格朝 +Z，BoneDry 模板朝 +X；绑定前源网格 +90°Y 对齐，烘焙器挂载时 -90°Y 转回朝相机。
## 如实边界：骨架是 BoneDry 标准 20 骨骼 biped 模板（不是按角色逐关节手工量骨）；对阿禾/顾婶（std 体型）已实测可用；
##           导出的 GLB 同时带一个隐藏用的模板人台网格（*_biped_body），烘焙器渲染时会隐藏它、只留角色网格。
## 许可：BoneDry 为 MIT；本文件只调用其独立 exe，不把其源码并入插件。

const Bridge := preload("res://addons/character_studio/role3d/role_mesh_bridge.gd")
const BONEDRY_CURRENT_EXE := "res://tools/ecosystem/bonedry/current/bonedry.exe"
const BONEDRY_EXE := BONEDRY_CURRENT_EXE
const RIG_ROOT := "res://build/stage_studio/rig"
const SOURCE_ROOT := "res://build/stage_studio/import/rig_source"
const DEFAULT_RES := 32
const DEFAULT_MODE := "cor"
## 角色中模朝 +Z（面向相机），而 BoneDry 标准 biped 模板朝 +X（左右髋在 ±Z）。
## 绑定前把源网格绕 Y 轴 +90° 对齐到模板朝向，否则左右腿骨会落在角色的前后而不是左右，步态会扭成蛇形。
const SOURCE_ALIGN_DEG := 90.0
const RIG_AXIS_FIX := "y90_v1"

const RIG_SCRIPT_TEMPLATE := """# CharacterStudio v2.2 · 由插件生成的 BoneDry 绑定脚本（自动生成，可复现）
p = load()
rig = biped_rig("hero", res=__RES__, mode="__MODE__") | bind_skin(mesh="p", res=__RES__, mode="__MODE__") | refine_skin(gate=true)
idle = rig | animate(name="idle", duration=1.0, fps=24, loop=true) | idle_breathe()
walk = rig | animate(name="walk", duration=0.75, fps=24, loop=true) | walk_cycle()
run = rig | animate(name="run", duration=0.5, fps=24, loop=true) | run_cycle()
pack_clips([idle, walk, run])
"""


static func _abs(res_path: String) -> String:
	if res_path.begins_with("res://") or res_path.begins_with("user://"):
		return ProjectSettings.globalize_path(res_path)
	return res_path


static func bonedry_exe_abs() -> String:
	var env := OS.get_environment("BONEDRY_BIN")
	if env != "" and FileAccess.file_exists(_abs(env)):
		return _abs(env)
	if FileAccess.file_exists(_abs(BONEDRY_CURRENT_EXE)):
		return _abs(BONEDRY_CURRENT_EXE)
	return _abs(BONEDRY_EXE)


static func is_available() -> bool:
	return FileAccess.file_exists(bonedry_exe_abs())


static func role_rig_dir(role_id: String) -> String:
	return RIG_ROOT.path_join(role_id)


static func rigged_glb_res(role_id: String) -> String:
	return role_rig_dir(role_id).path_join("%s_rigged.godot.glb" % role_id)


static func rigged_glb_abs(role_id: String) -> String:
	return _abs(rigged_glb_res(role_id))


static func find_source_mesh_json(role_id: String) -> String:
	return Bridge.find_mesh_json(role_id)


static func _sha256_file(abs_f: String) -> String:
	if not FileAccess.file_exists(abs_f):
		return ""
	var bytes := FileAccess.get_file_as_bytes(abs_f)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()


static func _rotate_mesh_y(mesh: ArrayMesh, deg: float) -> ArrayMesh:
	var basis := Basis(Vector3.UP, deg_to_rad(deg))
	var out := ArrayMesh.new()
	out.resource_name = mesh.resource_name
	for si in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(si)
		var src_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var rv := PackedVector3Array()
		rv.resize(src_v.size())
		for i in range(src_v.size()):
			rv[i] = basis * src_v[i]
		arrays[Mesh.ARRAY_VERTEX] = rv
		if arrays[Mesh.ARRAY_NORMAL] != null:
			var src_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var rn := PackedVector3Array()
			rn.resize(src_n.size())
			for i in range(src_n.size()):
				rn[i] = (basis * src_n[i]).normalized()
			arrays[Mesh.ARRAY_NORMAL] = rn
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := mesh.surface_get_material(si)
		if mat != null:
			out.surface_set_material(si, mat)
	return out


## 把中模 JSON（ArrayMesh buckets）导出成 glTF 2.0 二进制 GLB，供 BoneDry 绑定。
## 关键：绕 Y +90° 对齐 BoneDry biped 模板的 +X 朝向（角色本来朝 +Z）。
## 返回 {ok, error, path(res), abs, bytes, sha256, tris, height}
static func export_role_glb(role_id: String, json_path: String = "", out_res: String = "") -> Dictionary:
	if json_path == "":
		json_path = find_source_mesh_json(role_id)
	if json_path == "":
		return {"ok": false, "error": "找不到角色中模 JSON：%s（先跑 tools/rig_gen.py export-mesh %s）" % [role_id, role_id]}
	var built: Dictionary = Bridge.build_from_file(json_path)
	if not bool(built.get("ok", false)):
		return {"ok": false, "error": str(built.get("error", "构建中模网格失败"))}
	var mesh: ArrayMesh = _rotate_mesh_y(built["mesh"] as ArrayMesh, SOURCE_ALIGN_DEG)
	if out_res == "":
		out_res = SOURCE_ROOT.path_join("%s.glb" % role_id)
	var abs_out := _abs(out_res)
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var mi := MeshInstance3D.new()
	mi.name = role_id + "_mesh"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var root := Node3D.new()
	root.name = role_id
	root.add_child(mi)
	mi.owner = root
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_scene(root, st)
	if err != OK:
		root.free()
		return {"ok": false, "error": "GLTFDocument.append_from_scene 失败（错误码 %d）" % err}
	err = doc.write_to_filesystem(st, abs_out)
	var aabb: AABB = mesh.get_aabb()
	var tris: int = int((built.get("info", {}) as Dictionary).get("triCount", 0))
	root.free()
	if err != OK or not FileAccess.file_exists(abs_out):
		return {"ok": false, "error": "写临时 GLB 失败（错误码 %d）：%s" % [err, out_res]}
	return {
		"ok": true, "error": "", "path": out_res, "abs": abs_out,
		"bytes": FileAccess.get_file_as_bytes(abs_out).size(), "sha256": _sha256_file(abs_out),
		"tris": tris, "height": aabb.size.y, "source_json": json_path,
	}


## 生成 BoneDry 绑定脚本文本（单独暴露，便于测试与复现）
static func make_rig_script(res: int = DEFAULT_RES, mode: String = DEFAULT_MODE) -> String:
	return RIG_SCRIPT_TEMPLATE.replace("__RES__", str(clampi(res, 12, 64))).replace("__MODE__", mode)


## 第一步（主线程，快速）：导出角色源 GLB 并写 .bd 脚本，准备好待执行的 BoneDry 参数。
## 返回 {ok, error, role, exe, args, meta}
static func prepare_role_rig(role_id: String, opts: Dictionary = {}) -> Dictionary:
	if not is_available():
		return {"ok": false, "error": "BoneDry 未安装：%s" % bonedry_exe_abs()}
	var res: int = int(opts.get("res", DEFAULT_RES))
	var mode: String = str(opts.get("mode", DEFAULT_MODE))
	if not ["cor", "dqs", "lbs"].has(mode):
		mode = "cor"
	var rdir_res := role_rig_dir(role_id)
	var rdir_abs := _abs(rdir_res)
	DirAccess.make_dir_recursive_absolute(rdir_abs)
	var src: Dictionary = export_role_glb(role_id)
	if not bool(src.get("ok", false)):
		return {"ok": false, "error": str(src.get("error", "角色 GLB 导出失败"))}
	var bd_res := rdir_res.path_join("%s_rig.bd" % role_id)
	var bd_abs := _abs(bd_res)
	var wf := FileAccess.open(bd_abs, FileAccess.WRITE)
	if wf == null:
		return {"ok": false, "error": "无法写入绑定脚本：%s" % bd_res}
	wf.store_string(make_rig_script(res, mode))
	wf.close()
	var glb_out_res := rdir_res.path_join("%s_rigged.glb" % role_id)
	var godot_out_res := rigged_glb_res(role_id)
	var png_out_res := rdir_res.path_join("%s_rig.png" % role_id)
	var args: Array = [
		"eval", "--strict", "--in", str(src["abs"]),
		"--out", _abs(glb_out_res), "--out", _abs(godot_out_res), "--out", _abs(png_out_res),
		bd_abs,
	]
	return {
		"ok": true, "error": "", "role": role_id, "exe": bonedry_exe_abs(), "args": args,
		"meta": {"res": res, "mode": mode, "rdir_res": rdir_res, "src": src, "bd_res": bd_res,
			"glb_out_res": glb_out_res, "godot_out_res": godot_out_res, "png_out_res": png_out_res, "t0": Time.get_ticks_msec()},
	}


## 第二步：BoneDry 进程结束后写日志与 rig_manifest.json，返回与旧版 build_role_rig 相同结构。
static func finish_role_rig(prep: Dictionary, run_res: Dictionary) -> Dictionary:
	if not bool(prep.get("ok", false)):
		return {"ok": false, "error": str(prep.get("error", "BoneDry 准备失败"))}
	var role_id := str(prep["role"])
	var meta: Dictionary = prep["meta"]
	var src: Dictionary = meta["src"]
	var res: int = int(meta["res"])
	var mode: String = str(meta["mode"])
	var rdir_res := str(meta["rdir_res"])
	var glb_out_res := str(meta["glb_out_res"])
	var godot_out_res := str(meta["godot_out_res"])
	var png_out_res := str(meta["png_out_res"])
	var bd_res := str(meta["bd_res"])
	var log_text := str(run_res.get("log", "")) + "\n"
	var code := int(run_res.get("exit_code", -1))
	# 留存日志（复现用）
	var log_res := rdir_res.path_join("rig_build.log")
	var lf := FileAccess.open(_abs(log_res), FileAccess.WRITE)
	if lf != null:
		lf.store_string(log_text)
		lf.close()
	var ver_out: Array = []
	OS.execute(bonedry_exe_abs(), PackedStringArray(["--version"]), ver_out, true)
	var ver_text := ""
	for line in ver_out:
		ver_text += str(line)
	ver_text = ver_text.strip_edges()
	if code != 0 or not FileAccess.file_exists(_abs(godot_out_res)):
		return {"ok": false, "error": "BoneDry 绑定失败（退出码 %d）：%s" % [code, log_text.strip_edges().substr(0, 300)], "log": log_text, "exit_code": code}
	var manifest := {
		"schema": 1,
		"generator": "CharacterStudio 2.2 · RoleRigBridge（BoneDry %s 独立 CLI）" % ver_text,
		"role": role_id,
		"date": Time.get_datetime_string_from_system(),
		"rig_method": "BoneDry biped_rig(20 bones) + bind_skin(mode=%s, res=%d) + refine_skin(gate=true) + idle_breathe/walk_cycle/run_cycle + pack_clips" % [mode, res],
		"source_align": RIG_AXIS_FIX,
		"source_align_deg": SOURCE_ALIGN_DEG,
		"source_align_note": "源网格已绕 Y +90° 对齐 BoneDry 模板 +X 朝向；烘焙器挂载时绕 Y -90° 转回朝相机。旧绑定无此字段，会自动重绑。",
		"skinning_mode": mode,
		"bind_resolution": res,
		"source_mesh_json": str(src["source_json"]),
		"source_glb": str(src["path"]),
		"source_glb_bytes": int(src["bytes"]),
		"source_glb_sha256": str(src["sha256"]),
		"source_tris": int(src["tris"]),
		"godot_glb": godot_out_res,
		"godot_glb_bytes": FileAccess.get_file_as_bytes(_abs(godot_out_res)).size(),
		"godot_glb_sha256": _sha256_file(_abs(godot_out_res)),
		"plain_glb": glb_out_res,
		"plain_glb_bytes": FileAccess.get_file_as_bytes(_abs(glb_out_res)).size() if FileAccess.file_exists(_abs(glb_out_res)) else 0,
		"preview_png": png_out_res,
		"bd_script": bd_res,
		"log": log_res,
		"clips_requested": ["idle", "walk", "run"],
		"note": "骨架为 BoneDry 标准 20 骨骼 biped 模板 + CoR 蒙皮；渲染时隐藏模板人台 *_biped_body，只显示角色网格。",
		"elapsed_ms": Time.get_ticks_msec() - int(meta["t0"]),
	}
	var mf := FileAccess.open(_abs(rdir_res.path_join("rig_manifest.json")), FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(manifest, "  ") + "\n")
		mf.close()
	return {
		"ok": true, "error": "", "role": role_id,
		"rig_glb": godot_out_res, "glb": glb_out_res, "preview_png": png_out_res,
		"bd_script": bd_res, "manifest": rdir_res.path_join("rig_manifest.json"),
		"log": log_text, "exit_code": code, "elapsed_ms": Time.get_ticks_msec() - int(meta["t0"]),
	}


## 执行完整绑定管线（同步，约 0.5–2 秒）。返回 {ok, error, role, rig_glb(res), glb, preview_png, bd_script, log, manifest}
static func build_role_rig(role_id: String, opts: Dictionary = {}) -> Dictionary:
	var prep := prepare_role_rig(role_id, opts)
	if not bool(prep.get("ok", false)):
		return {"ok": false, "error": str(prep.get("error", "BoneDry 准备失败"))}
	var run := CsProcessRunner.run_sync(str(prep["exe"]), prep["args"])
	return finish_role_rig(prep, run)


## BoneDry 导出时会把多材质网格合并成单 primitive + default_alloy 材质（颜色/分桶丢失）。
## 这里利用「BoneDry 保持顶点顺序 = 原中模 JSON 各材质 bucket 顺序拼接」这一实测事实，
## 把带动画 GLB 里的蒙皮网格按原 JSON 的 15 个材质分桶重新拆成多 surface，并套回 v2.1 同款 StandardMaterial3D，
## 保留 18650 顶点 / 35215 三角面 / 骨骼权重数组不变，只恢复角色原本的配色与材质表现。
## 返回 {ok, surfaces, verts, error}
static func rematerialize_from_json(role_id: String, inst: Node) -> Dictionary:
	var json_path := Bridge.find_mesh_json(role_id)
	if json_path == "":
		return {"ok": false, "error": "找不到原中模 JSON，跳过配色还原"}
	if not FileAccess.file_exists(json_path):
		return {"ok": false, "error": "原中模 JSON 不存在：" + json_path}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if typeof(raw) != TYPE_DICTIONARY:
		return {"ok": false, "error": "原中模 JSON 解析失败"}
	var buckets: Array = (raw as Dictionary).get("buckets", [])
	if buckets.is_empty():
		return {"ok": false, "error": "原中模 JSON 没有材质分桶"}
	# 找目标蒙皮网格（优先 <role>_mesh，跳过隐藏模板人台）
	var target: MeshInstance3D = null
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D:
			var m := n as MeshInstance3D
			if m.mesh != null and m.visible and not String(m.name).to_lower().contains("biped"):
				if String(m.name) == role_id + "_mesh" or String(m.name).contains(role_id):
					target = m
					break
				if target == null:
					target = m
	if target == null or target.mesh == null or target.mesh.get_surface_count() != 1:
		return {"ok": false, "error": "未找到可还原材质的单表面蒙皮网格"}
	var src: Array = target.mesh.surface_get_arrays(0)
	var rv: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var rn: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var rb: Variant = src[Mesh.ARRAY_BONES]
	var rw: PackedFloat32Array = src[Mesh.ARRAY_WEIGHTS]
	var total_src := rv.size()
	if rb == null or rw == null or rw.size() != total_src * 4:
		return {"ok": false, "error": "源网格缺少 4 权重蒙皮数据"}
	var bones32: PackedInt32Array
	if rb is PackedInt32Array:
		bones32 = rb
	elif rb is PackedFloat32Array:
		bones32 = PackedInt32Array()
		bones32.resize((rb as PackedFloat32Array).size())
		for i in range(bones32.size()):
			bones32[i] = int(round((rb as PackedFloat32Array)[i]))
	else:
		return {"ok": false, "error": "未知的骨骼索引数组类型"}
	if bones32.size() != total_src * 4:
		return {"ok": false, "error": "骨骼索引数量与顶点数不一致"}
	var total_json := 0
	for b in buckets:
		total_json += int((b as Dictionary).get("positions", []).size()) / 3
	if total_json != total_src:
		return {"ok": false, "error": "顶点数不一致（BoneDry %d vs 中模 JSON %d），跳过还原以防错位" % [total_src, total_json]}
	var new_mesh := ArrayMesh.new()
	new_mesh.resource_name = String(target.mesh.resource_name)
	var off := 0
	var made := 0
	for b2 in buckets:
		var bd: Dictionary = b2
		var pos: Array = bd.get("positions", [])
		var idx: Array = bd.get("indices", [])
		var vc := int(pos.size()) / 3
		if vc <= 0 or idx.is_empty():
			continue
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		verts.resize(vc)
		norms.resize(vc)
		for i in range(vc):
			verts[i] = rv[off + i]
			norms[i] = rn[off + i] if off + i < rn.size() else Vector3.UP
		var inds := PackedInt32Array()
		inds.resize(idx.size())
		for i2 in range(idx.size()):
			inds[i2] = int(idx[i2])
		var bslice := bones32.slice(off * 4, (off + vc) * 4)
		var wslice := rw.slice(off * 4, (off + vc) * 4)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_BONES] = bslice
		arrays[Mesh.ARRAY_WEIGHTS] = wslice
		arrays[Mesh.ARRAY_INDEX] = inds
		var surf_i := new_mesh.get_surface_count()
		new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mname := str(bd.get("material", "cloth"))
		var color := Bridge.parse_hex(str(bd.get("color", "#b4ada2")))
		new_mesh.surface_set_material(surf_i, Bridge.make_material(mname, color))
		made += 1
		off += vc
	if off != total_src or made == 0:
		new_mesh = null
		return {"ok": false, "error": "分桶重建顶点数未对齐（%d/%d）" % [off, total_src]}
	target.mesh = new_mesh
	return {"ok": true, "surfaces": made, "verts": total_src, "error": ""}


static func is_current_rig(role_id: String) -> bool:
	if not FileAccess.file_exists(_abs(rigged_glb_res(role_id))):
		return false
	var m := read_manifest(role_id)
	return str(m.get("source_align", "")) == RIG_AXIS_FIX


## 旧绑定没有朝向修正标记时自动重绑一次（约 0.5–1 秒）；返回 {ok, rebuilt, error}
static func ensure_current_rig(role_id: String, opts: Dictionary = {}) -> Dictionary:
	if is_current_rig(role_id):
		return {"ok": true, "rebuilt": false, "error": ""}
	if not is_available():
		return {"ok": false, "rebuilt": false, "error": "BoneDry 未安装，无法重绑角色 %s；请把角色朝向修正后重新绑定" % role_id}
	var r := build_role_rig(role_id, opts)
	if not bool(r.get("ok", false)):
		return {"ok": false, "rebuilt": true, "error": str(r.get("error", "重绑失败"))}
	return {"ok": true, "rebuilt": true, "error": ""}


static func read_manifest(role_id: String) -> Dictionary:
	var p := _abs(role_rig_dir(role_id).path_join("rig_manifest.json"))
	if not FileAccess.file_exists(p):
		return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(p)) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {}
	return j.data