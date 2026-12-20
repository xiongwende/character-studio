@tool
extends Node
## CharacterStudio v2.2 · 3D 模型 → 2D 序列帧 / 行走图 / 静帧 烘焙器
## 原理：在独立透明底 SubViewport 里用正交相机实拍 3D 角色，按 方向 × 动作 × 帧数 抓图，
##       拼成单格序列帧、四向/八向图集、静帧、manifest、Godot SpriteFrames(.tres) 与预览场景(.tscn)。
## 模型源优先级：外部 GLB 槽 → BoneDry 绑定产物（rig/<role>/<role>_rigged.godot.glb）→ 中模 JSON 桥。
## 动画路线：
##   - rigged_skeletal_clips：加载带动画 GLB，逐帧 seek AnimationPlayer 实拍骨骼蒙皮姿态（真骨骼动画）；
##     同时隐藏 BoneDry 附带的模板人台网格 *_biped_body，只显示角色本体网格。
##   - static_mesh_procedural_bob_sway：无骨骼静态源仍沿用 v2.1 的整体起伏+轻摆+前倾程序化步态（如实降级，不是骨骼动画）。
## 参数（opts）：cell("small"|"standard"|"high"|"xl"|"xxl" 或 Vector2i，自定义范围 64–512 × 64–768)、directions(4|8)、style("painted"|"pixel")、
##   frames({action:int})、fps({action:int})、supersample、margin_pct、camera_pitch_deg、light_yaw_deg、light_pitch_deg、auto_fit。
## 如实边界：骨架来自 BoneDry 标准 20 骨骼 biped 模板（非逐角色手工量骨）；pixel 风格是低分辨率实时渲染 + 最近邻放大，
##           未做调色板量化；角色衣服/袖口与手脚相交处仍可能有穿模，属自动绑定的已知限制。

signal bake_finished(result: Dictionary)

const Bridge := preload("res://addons/character_studio/role3d/role_mesh_bridge.gd")
const RigBridge := preload("res://addons/character_studio/rig3d/role_rig_bridge.gd")
const Ctex := preload("res://addons/character_studio/core/ctex_writer.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const RoleLibrary := preload("res://addons/character_studio/bake3d/role_library.gd")
const ToonPreset := preload("res://addons/character_studio/bake3d/toon_preset.gd")
const AssemblySpec := preload("res://addons/character_studio/bake3d/assembly_spec.gd")
const AssemblyMount := preload("res://addons/character_studio/bake3d/assembly_mount.gd")
const DEFAULT_OUT_DIR := "res://build/stage_studio/sprite_bake"
## Godot 直接 load 的即用产物目录（不能放 build/：build/.gdignore 会阻止 PNG 导入，SpriteFrames 会加载失败）
const DEFAULT_GODOT_ASSET_ROOT := "res://assets/art/character_studio_bake"
## 版本单一源：运行时从 plugin.cfg 读取，不再手工同步常量
var SPRINT_VERSION: String = CsPaths.plugin_version()
const MAX_SHEET_EDGE := 8192
const PIXEL_DIV := 6.0

const CELL_PRESETS: Dictionary = {
	"small": Vector2i(128, 192),
	"standard": Vector2i(192, 288),
	"high": Vector2i(256, 384),
	"xl": Vector2i(384, 576),
	"xxl": Vector2i(512, 768),
}

const DEFAULTS: Dictionary = {
	"cell": "standard",
	"directions": 4,
	"style": "painted",
	"supersample": 3,
	"margin_pct": 0.10,
	"camera_pitch_deg": 3.0,
	"light_yaw_deg": 28.0,
	"light_pitch_deg": -38.0,
	"auto_fit": true,
	"frames": {},
	"fps": {},
	"toon_preset": "pbr",
	"toon_tint": "",
	"strict_license": false,
}

const DIRECTIONS_4: Array[Dictionary] = [
	{"id": "down", "label": "朝下（正面）", "yaw": 0.0, "index": 0},
	{"id": "left", "label": "朝左", "yaw": -90.0, "index": 1},
	{"id": "right", "label": "朝右", "yaw": 90.0, "index": 2},
	{"id": "up", "label": "朝上（背面）", "yaw": 180.0, "index": 3},
]

const DIRECTIONS_8: Array[Dictionary] = [
	{"id": "down", "label": "朝下（正面）", "yaw": 0.0, "index": 0},
	{"id": "down_left", "label": "朝左下", "yaw": -45.0, "index": 1},
	{"id": "left", "label": "朝左", "yaw": -90.0, "index": 2},
	{"id": "up_left", "label": "朝左上", "yaw": -135.0, "index": 3},
	{"id": "up", "label": "朝上（背面）", "yaw": 180.0, "index": 4},
	{"id": "up_right", "label": "朝右上", "yaw": 135.0, "index": 5},
	{"id": "right", "label": "朝右", "yaw": 90.0, "index": 6},
	{"id": "down_right", "label": "朝右下", "yaw": 45.0, "index": 7},
]

const ACTIONS: Array[Dictionary] = [
	{"id": "idle", "label": "待机", "frames": 4, "fps": 6, "loop": true, "motion": "subtle_breath", "rig_motion": "idle_breathe"},
	{"id": "walk", "label": "行走", "frames": 6, "fps": 8, "loop": true, "motion": "procedural_bob_sway", "rig_motion": "walk_cycle"},
	{"id": "run", "label": "小跑", "frames": 6, "fps": 12, "loop": true, "motion": "procedural_bob_sway_strong", "rig_motion": "run_cycle"},
	# v3.0：与 2D 纸娃娃同名的扩展动作；外部 GLB 有同名/包含关键词的 clip 即用，没有时回退程序化起伏并在 manifest 标注 resolved_motion。
	{"id": "injured_walk", "label": "跛行", "frames": 6, "fps": 8, "loop": true, "motion": "procedural_bob_sway", "rig_motion": ""},
	{"id": "injured_hold", "label": "捂伤", "frames": 4, "fps": 6, "loop": true, "motion": "subtle_breath", "rig_motion": ""},
	{"id": "carry", "label": "负重", "frames": 6, "fps": 8, "loop": true, "motion": "procedural_bob_sway", "rig_motion": ""},
	{"id": "cane", "label": "拄拐", "frames": 6, "fps": 8, "loop": true, "motion": "procedural_bob_sway", "rig_motion": ""},
	{"id": "raise", "label": "抬手", "frames": 4, "fps": 6, "loop": true, "motion": "subtle_breath", "rig_motion": ""},
]

const ROLE_NAMES := {"ahe": "阿禾", "res_gu": "顾婶"}

var _built := false
var _viewport: SubViewport
var _env: Environment
var _camera: Camera3D
var _key_light: DirectionalLight3D
var _pose_root: Node3D
var _model_holder: Node3D
var _busy := false
var _last_result: Dictionary = {}

# 当前加载模型状态
var _model_kind := "none"          # rigged_skeletal_clips / animated_glb / static_glb / static_json / none
var _anim_player: AnimationPlayer = null
var _anim_clips: Dictionary = {}    # action_id -> 实际 clip 名（"" 表示未找到）
var _clip_meta: Dictionary = {}     # action_id -> {clip, length, loop_mode}
var _visible_mesh_names: Array[String] = []
var _hidden_mesh_names: Array[String] = []
var _toon_preset := "pbr"
var _toon_tint := Color(1, 1, 1)
var _role_library_extra_dir := ""
var _external_role: Dictionary = {}
var _toon_stats: Dictionary = {}
var _strict_license := false
var _assembly_path := ""
var _assembly_result: Dictionary = {}


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_viewport = SubViewport.new()
	_viewport.name = "BakerViewport"
	_viewport.size = Vector2i(192 * 3, 288 * 3)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	_env = Environment.new()
	_env.background_mode = Environment.BG_CLEAR_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.86, 0.83, 0.78)
	_env.ambient_light_energy = 0.60
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.02
	var we := WorldEnvironment.new()
	we.environment = _env
	_viewport.add_child(we)

	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 2.0
	_camera.near = 0.05
	_camera.far = 20.0
	_camera.position = Vector3(0.0, 1.20, 6.0)
	_viewport.add_child(_camera)
	_camera.look_at(Vector3(0.0, 0.875, 0.0), Vector3.UP)
	_camera.current = true

	_key_light = DirectionalLight3D.new()
	_key_light.light_color = Color(1.0, 0.95, 0.86)
	_key_light.light_energy = 1.05
	_key_light.rotation_degrees = Vector3(-38.0, 28.0, 0.0)
	_key_light.shadow_enabled = true
	_key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_key_light.directional_shadow_max_distance = 6.0
	_key_light.shadow_blur = 1.5
	_viewport.add_child(_key_light)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.72, 0.82, 1.0)
	fill.light_energy = 0.32
	fill.rotation_degrees = Vector3(-14.0, -52.0, 0.0)
	_viewport.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(1.0, 0.82, 0.60)
	rim.light_energy = 0.50
	rim.rotation_degrees = Vector3(-28.0, 168.0, 0.0)
	_viewport.add_child(rim)

	_pose_root = Node3D.new()
	_pose_root.name = "PoseRoot"
	_viewport.add_child(_pose_root)
	_model_holder = Node3D.new()
	_model_holder.name = "ModelHolder"
	_pose_root.add_child(_model_holder)


func is_busy() -> bool:
	return _busy


func get_last_result() -> Dictionary:
	return _last_result


func _reset_model_state() -> void:
	_anim_player = null
	_anim_clips.clear()
	_clip_meta.clear()
	_visible_mesh_names.clear()
	_hidden_mesh_names.clear()


func _clear_model() -> void:
	for c in _model_holder.get_children():
		_model_holder.remove_child(c)
		c.queue_free()
	_reset_model_state()


func _load_role_model(role_id: String, use_rigged: bool = true) -> Dictionary:
	_clear_model()
	_model_kind = "none"
	_pose_root.position = Vector3.ZERO
	_pose_root.rotation = Vector3.ZERO
	var info := {"role": role_id, "source": "missing", "path": "", "triCount": 0, "height": 1.74, "rig_glb": ""}
	# 注意：这里不要重新声明同名局部变量，否则会遮蔽成员 _external_role / _toon_stats，
# 导致 _mount_glb 写入的三渲二统计与外部队列元数据对 bake() 的 manifest 不可见。
	_external_role = {}
	_toon_stats = {}
	_assembly_result = {}
	# 0) 外部角色库：<角色库根>/<id>/character.json + GLB（不覆盖内置 ahe/res_gu，命中才走）
	if role_id != "":
		var ext: Dictionary = RoleLibrary.find_role(role_id, _role_library_extra_dir, _strict_license)
		if not ext.is_empty():
			_external_role = ext
			var src_abs := String(ext.get("source_abs", ""))
			var r0: Dictionary = _mount_glb(src_abs, role_id)
			if bool(r0.get("ok", false)):
				var ii0: Dictionary = r0["extra_info"]
				ii0["source"] = "external_glb"
				ii0["external_role"] = ext
				ii0["license"] = ext.get("license", {})
				# 高度：_fit_node 已归一为 1.74m；外部角色按 height_m/1.74 叠加，scale 仍作为倍率
				var hm_ext := float(ext.get("height_m", 1.74))
				var height_mult := hm_ext / 1.74
				var sc_ext := float(ext.get("scale", 1.0))
				if (absf(height_mult - 1.0) > 0.0001 or absf(sc_ext - 1.0) > 0.0001) and _model_holder.get_child_count() > 0:
					var last_h := _model_holder.get_child(_model_holder.get_child_count() - 1)
					if last_h is Node3D:
						(last_h as Node3D).scale *= height_mult * sc_ext
				ii0["applied_height"] = hm_ext * sc_ext
				ii0["height"] = hm_ext * sc_ext
				ii0["material_missing"] = bool(ext.get("material_missing", false))
				# 外部角色动作映射：把 character.json 的 actions.clip 映射到已找到的 AnimationPlayer 片段
				if ext.get("actions", {}) is Dictionary and _anim_player != null:
					for aid_ext in (ext["actions"] as Dictionary).keys():
						var ainfo: Variant = (ext["actions"] as Dictionary)[aid_ext]
						var clip_want := String(ainfo.get("clip", "")) if ainfo is Dictionary else String(ainfo)
						if clip_want != "" and _anim_player.has_animation(clip_want):
							_anim_clips[String(aid_ext)] = clip_want
							var an := _anim_player.get_animation(clip_want)
							_clip_meta[String(aid_ext)] = {"clip": clip_want, "length": an.length if an != null else 0.0, "loop_mode": an.loop_mode if an != null else 0}
					if _model_kind == "static_glb":
						for a_ext2 in ACTIONS:
							if str(_anim_clips.get(str(a_ext2["id"]), "")) != "":
								_model_kind = "rigged_skeletal_clips"
							break
				# 可选 3D 组装清单：显式 assembly_path，或外部角色目录下自动发现 assembly.json
				_apply_assembly()
				return ii0
			_external_role = {}
	# 1) 外部 GLB 槽优先（用户可手动放带动画或不带骨骼的 GLB 覆盖）
	var glb_slots: Array[String] = Bridge.find_glb_slots(role_id)
	if not glb_slots.is_empty():
		var r: Dictionary = _mount_glb(glb_slots[0], role_id)
		if bool(r.get("ok", false)):
			r["extra_info"]["source"] = "glb"
			return r["extra_info"]
	# 2) BoneDry 绑定产物（真骨骼动画）
	if use_rigged:
		var rig_abs: String = RigBridge.rigged_glb_abs(role_id)
		if FileAccess.file_exists(rig_abs):
			# 旧绑定（无朝向修正）自动重绑一次；失败则不用错位绑定，退回静态中模
			var ensure: Dictionary = RigBridge.ensure_current_rig(role_id)
			if bool(ensure.get("ok", false)):
				var r2: Dictionary = _mount_glb(RigBridge.rigged_glb_res(role_id), role_id, -90.0)
				if bool(r2.get("ok", false)):
					var ii: Dictionary = r2["extra_info"]
					ii["source"] = "rigged_glb"
					ii["rig_glb"] = RigBridge.rigged_glb_res(role_id)
					ii["rig_rebuilt"] = bool(ensure.get("rebuilt", false))
					return ii
	# 3) 中模 JSON 桥（静态程序化步态）
	var json_path: String = Bridge.find_mesh_json(role_id)
	if json_path != "":
		var res: Dictionary = Bridge.build_from_file(json_path)
		if bool(res.get("ok", false)):
			var mi := MeshInstance3D.new()
			mi.name = "RoleMidMesh"
			mi.mesh = res["mesh"]
			var aabb: AABB = (res["mesh"] as ArrayMesh).get_aabb()
			var scl: float = 1.74 / maxf(aabb.size.y, 0.001)
			mi.scale = Vector3(scl, scl, scl)
			mi.position = Vector3(-aabb.get_center().x * scl, -aabb.position.y * scl, -aabb.get_center().z * scl)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_model_holder.add_child(mi)
			_model_kind = "static_json"
			_visible_mesh_names.append(mi.name)
			var jinfo: Dictionary = res.get("info", {})
			info["source"] = "json"
			info["path"] = json_path
			info["triCount"] = int(jinfo.get("triCount", 0))
			info["height"] = 1.74
			return info
	return info


func _apply_assembly() -> void:
	## 加载并挂载 assembly.json 部件（body 已由外部角色 GLB 挂好）。失败只记录，不回滚底模。
	var path := _assembly_path
	var base_dir := ""
	if path == "" and not _external_role.is_empty():
		var rd := String(_external_role.get("dir", ""))
		if rd != "":
			var cand := rd.path_join("assembly.json")
			if FileAccess.file_exists(ProjectSettings.globalize_path(cand)) or FileAccess.file_exists(cand):
				path = cand
	if path == "":
		return
	base_dir = path.get_base_dir()
	var abs_p := path if not (path.begins_with("res://") or path.begins_with("user://")) else ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(abs_p):
		_assembly_result = {"ok": false, "blocks": ["组装清单不存在：%s" % path], "warnings": [], "mounted": [], "skipped": []}
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(abs_p))
	var v := AssemblySpec.validate(parsed, base_dir, true)
	if not bool(v.get("ok", false)):
		_assembly_result = {"ok": false, "blocks": v.get("blocks", []), "warnings": v.get("warnings", []), "mounted": [], "skipped": []}
		return
	var norm: Dictionary = v.get("normalized", {})
	var mr := AssemblyMount.mount_parts(_model_holder, norm, base_dir, _toon_preset, _toon_tint)
	_assembly_result = {
		"ok": bool(mr.get("ok", false)), "blocks": [], "warnings": (v.get("warnings", []) as Array) + (mr.get("warnings", []) as Array),
		"mounted": mr.get("mounted", []), "skipped": mr.get("skipped", []), "colors_applied": int(mr.get("colors_applied", 0)),
		"path": path,
	}


func _mount_glb(res_path: String, role_id: String, rig_rotation_deg: float = 0.0) -> Dictionary:
	var inst := _load_glb_scene(res_path)
	if inst == null:
		return {"ok": false}
	# BoneDry 绑定空间朝 +X；挂回朝相机的舞台时绕 Y -90° 转回（转第一层节点，让 _fit_node 计入新包围盒）
	if absf(rig_rotation_deg) > 0.001:
		var turned := false
		for ch in inst.get_children():
			if ch is Node3D:
				(ch as Node3D).rotation_degrees.y += rig_rotation_deg
				turned = true
				break
		if not turned and inst is Node3D:
			(inst as Node3D).rotation_degrees.y += rig_rotation_deg
	# 隐藏 BoneDry 模板人台网格（保留其蒙皮骨架驱动，不渲染蓝色人台）
	var meshes: Array[MeshInstance3D] = []
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			meshes.append(n as MeshInstance3D)
	for mi in meshes:
		var nm := String(mi.name)
		if nm.contains("biped_body") or nm.to_lower().contains("mannequin") or nm.to_lower().contains("biped"):
			mi.visible = false
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_hidden_mesh_names.append(nm)
		else:
			mi.visible = true
			_visible_mesh_names.append(nm)
	_model_holder.add_child(inst)
	var fit := _fit_node(inst)
	# 找 AnimationPlayer 与 clip
	_anim_player = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var clip_names: Array[String] = []
	if _anim_player != null:
		for cn in _anim_player.get_animation_list():
			clip_names.append(String(cn))
	for a in ACTIONS:
		var aid := str(a["id"])
		var found := ""
		for cn2 in clip_names:
			if cn2 == aid:
				found = cn2
				break
		if found == "":
			for cn3 in clip_names:
				if cn3.to_lower().contains(aid):
					found = cn3
					break
		_anim_clips[aid] = found
		if found != "" and _anim_player != null:
			var anim := _anim_player.get_animation(found)
			_clip_meta[aid] = {"clip": found, "length": anim.length if anim != null else 0.0, "loop_mode": anim.loop_mode if anim != null else 0}
	var has_clips := false
	for a2 in ACTIONS:
		if str(_anim_clips.get(str(a2["id"]), "")) != "":
			has_clips = true
			break
	_model_kind = "rigged_skeletal_clips" if has_clips else "static_glb"
	var remat := {"ok": false, "error": "not_rigged"}
	if _model_kind == "rigged_skeletal_clips":
		remat = RigBridge.rematerialize_from_json(role_id, inst)
	# v2.9 三渲二：在重材质之后覆盖表面材质；pbr 预设不改任何材质
	_toon_stats = {}
	if _toon_preset != "" and _toon_preset != "pbr":
		_toon_stats = ToonPreset.apply(inst, _toon_preset, _toon_tint)
	var info := {
		"role": role_id, "source": _model_kind, "path": res_path,
		"triCount": int(fit.get("tris", 0)), "height": float(fit.get("height", 1.74)),
		"rig_glb": res_path if has_clips else "",
		"clips_available": clip_names, "visible_meshes": _visible_mesh_names.duplicate(),
		"hidden_meshes": _hidden_mesh_names.duplicate(),
		"skinned": _has_visible_skin(meshes),
		"rematerialized": remat,
		"toon": _toon_stats.duplicate(),
	}
	return {"ok": true, "extra_info": info}


func _has_visible_skin(meshes: Array[MeshInstance3D]) -> bool:
	for mi in meshes:
		if mi.visible and mi.skin != null:
			return true
	return false


func _load_glb_scene(path: String) -> Node:
	var abs_path := ProjectSettings.globalize_path(path) if path.begins_with("res://") else path
	if FileAccess.file_exists(abs_path):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		var err := doc.append_from_file(abs_path, st)
		if err == OK:
			var scene := doc.generate_scene(st)
			if scene != null:
				return scene
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is PackedScene:
			return (res as PackedScene).instantiate()
	return null


func _fit_node(inst: Node) -> Dictionary:
	# 把角色 GLB 归一到 1.74m、脚底 y=0、水平居中（跳过已隐藏的模板人台）
	var bounds := AABB()
	var first := true
	var tris := 0
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi: MeshInstance3D = n
			if not mi.visible:
				continue
			var ab := mi.get_aabb()
			var xf := Transform3D.IDENTITY
			var cur: Node = mi
			while cur != null and cur != inst:
				if cur is Node3D:
					xf = (cur as Node3D).transform * xf
				cur = cur.get_parent()
			var tb := xf * ab
			if first:
				bounds = tb
				first = false
			else:
				bounds = bounds.merge(tb)
			for si in range(mi.mesh.get_surface_count()):
				var arr: Array = mi.mesh.surface_get_arrays(si)
				if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null:
					tris += int((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size()) / 3
				elif arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null:
					tris += int((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	if first or bounds.size.y <= 0.0001:
		return {"tris": tris, "height": 1.74}
	var scl: float = 1.74 / bounds.size.y
	if inst is Node3D:
		var n3: Node3D = inst
		if n3.get_parent() != null:
			n3.scale = n3.scale * scl
			var c := bounds.get_center()
			n3.position = Vector3(n3.position.x - c.x * scl, n3.position.y - bounds.position.y * scl, n3.position.z - c.z * scl)
	return {"tris": tris, "height": bounds.size.y * scl}


# ── 配置解析 ──────────────────────────────────────────────────────

func resolve_config(opts: Dictionary) -> Dictionary:
	var cfg: Dictionary = DEFAULTS.duplicate(true)
	for k in DEFAULTS.keys():
		if opts.has(k):
			cfg[k] = opts[k]
	# 单格尺寸
	var cell := Vector2i(192, 288)
	var cell_key := "standard"
	var cv: Variant = cfg["cell"]
	if cv is Vector2i:
		cell = cv
		cell_key = "custom"
		for pk in CELL_PRESETS.keys():
			if CELL_PRESETS[pk] == cell:
				cell_key = pk
	elif cv is String:
		if CELL_PRESETS.has(cv):
			cell = CELL_PRESETS[cv]
			cell_key = cv
	cell.x = clampi(cell.x, 64, 512)
	cell.y = clampi(cell.y, 64, 768)
	cfg["cell_vec"] = cell
	cfg["cell_preset"] = cell_key
	var dirs := 8 if int(cfg["directions"]) >= 8 else 4
	cfg["directions"] = dirs
	var style := str(cfg["style"]).to_lower()
	cfg["style"] = "pixel" if style == "pixel" else "painted"
	cfg["supersample"] = clampi(int(cfg["supersample"]), 1, 4)
	cfg["margin_pct"] = clampf(float(cfg["margin_pct"]), 0.0, 0.30)
	cfg["camera_pitch_deg"] = clampf(float(cfg["camera_pitch_deg"]), -20.0, 35.0)
	cfg["light_yaw_deg"] = clampf(float(cfg["light_yaw_deg"]), -180.0, 180.0)
	cfg["light_pitch_deg"] = clampf(float(cfg["light_pitch_deg"]), -80.0, 0.0)
	cfg["auto_fit"] = bool(cfg["auto_fit"])
	# 动作参数覆盖
	var frames_ov: Dictionary = cfg["frames"] if cfg["frames"] is Dictionary else {}
	var fps_ov: Dictionary = cfg["fps"] if cfg["fps"] is Dictionary else {}
	var acts: Array[Dictionary] = []
	var action_ids: Array = opts.get("actions", ["idle", "walk", "run"])
	for a in ACTIONS:
		if action_ids.has(str(a["id"])):
			var d: Dictionary = a.duplicate(true)
			var aid := str(d["id"])
			if frames_ov.has(aid):
				d["frames"] = clampi(int(frames_ov[aid]), 1, 24)
			if fps_ov.has(aid):
				d["fps"] = clampi(int(fps_ov[aid]), 1, 60)
			acts.append(d)
	cfg["actions"] = acts
	var dir_list: Array[Dictionary] = DIRECTIONS_8.duplicate(true) if dirs == 8 else DIRECTIONS_4.duplicate(true)
	cfg["direction_list"] = dir_list
	cfg["out_dir"] = str(opts.get("out_dir", DEFAULT_OUT_DIR))
	# v2.9 三渲二 / 外部角色库配置
	var tp := str(cfg.get("toon_preset", "pbr")).to_lower()
	if not ToonPreset.is_valid(tp):
		tp = "pbr"
	cfg["toon_preset"] = tp
	var tt := str(cfg.get("toon_tint", ""))
	if tt != "" and Color.html_is_valid(tt):
		cfg["toon_tint_color"] = Color.html(tt)
	else:
		cfg["toon_tint_color"] = Color(1, 1, 1)
	cfg["strict_license"] = bool(cfg.get("strict_license", false))
	return cfg


func _view_size_for(cfg: Dictionary, fit_scale: float) -> float:
	var margin: float = float(cfg["margin_pct"])
	return 1.74 / maxf(0.5, 1.0 - 2.0 * margin) * fit_scale


func _apply_camera(view_size: float, cfg: Dictionary) -> void:
	var pitch_rad := deg_to_rad(float(cfg["camera_pitch_deg"]))
	var target := Vector3(0.0, 0.875, 0.0)
	var dist := 6.0
	_camera.size = view_size
	_camera.position = target + Vector3(0.0, sin(pitch_rad) * dist, cos(pitch_rad) * dist)
	_camera.look_at(target, Vector3.UP)
	_key_light.rotation_degrees = Vector3(float(cfg["light_pitch_deg"]), float(cfg["light_yaw_deg"]), 0.0)


func _configure_viewport(cell: Vector2i, cfg: Dictionary) -> Dictionary:
	var style: String = str(cfg["style"])
	var ss: int = int(cfg["supersample"])
	if style == "pixel":
		var low := Vector2i(maxi(24, int(round(float(cell.x) / PIXEL_DIV))), maxi(24, int(round(float(cell.y) / PIXEL_DIV))))
		_viewport.msaa_3d = Viewport.MSAA_DISABLED
		_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		_viewport.size = low
		return {"render_size": low, "pixel": true, "supersample": 1}
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	_viewport.size = Vector2i(cell.x * ss, cell.y * ss)
	return {"render_size": Vector2i(cell.x * ss, cell.y * ss), "pixel": false, "supersample": ss}


# ── 姿态：真骨骼 clip 或 静态程序化步态 ─────────────────────────────

func _apply_static_pose(action_id: String, frame: int, frames: int, dir_yaw: float) -> void:
	var phase := TAU * float(frame) / float(maxi(frames, 1))
	var bob := 0.0
	var pitch := 0.0
	var roll := 0.0
	var yaw_off := 0.0
	var side := 0.0
	match action_id:
		"idle":
			bob = 0.006 * sin(phase)
			roll = deg_to_rad(0.7 * sin(phase))
		"walk":
			bob = 0.030 * absf(sin(phase))
			pitch = deg_to_rad(4.0)
			roll = deg_to_rad(3.2 * sin(phase))
			yaw_off = deg_to_rad(4.0 * sin(phase))
			side = 0.012 * sin(phase)
		"run":
			bob = 0.055 * absf(sin(phase))
			pitch = deg_to_rad(8.5)
			roll = deg_to_rad(5.5 * sin(phase))
			yaw_off = deg_to_rad(6.0 * sin(phase))
			side = 0.020 * sin(phase)
	_pose_root.position = Vector3(side, bob, 0.0)
	_pose_root.rotation = Vector3(pitch, deg_to_rad(dir_yaw) + yaw_off, roll)


func _apply_pose(action_id: String, frame: int, frames: int, dir_yaw: float, action_cfg: Dictionary = {}) -> void:
	# 真骨骼路线：在带动画 GLB 的 AnimationPlayer 上按循环相位 seek 到目标时间
	var clip := str(_anim_clips.get(action_id, ""))
	if _model_kind == "rigged_skeletal_clips" and _anim_player != null and clip != "":
		_pose_root.position = Vector3.ZERO
		_pose_root.rotation = Vector3(0.0, deg_to_rad(dir_yaw), 0.0)
		var meta: Dictionary = _clip_meta.get(action_id, {})
		var clen: float = float(meta.get("length", 0.0))
		var t := 0.0
		if clen > 0.0001:
			var loop := bool(action_cfg.get("loop", true))
			if loop:
				t = clen * float(frame) / float(maxi(frames, 1))
			else:
				t = clen * float(frame) / float(maxi(frames - 1, 1))
		_anim_player.play(clip)
		_anim_player.seek(t, true)
		_anim_player.pause()
		return
	_apply_static_pose(action_id, frame, frames, dir_yaw)


func _grab_frame() -> Image:
	await RenderingServer.frame_post_draw
	var img := _viewport.get_texture().get_image()
	if img == null:
		return Image.new()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img


func _save_png(img: Image, res_path: String) -> String:
	if img == null:
		return ""
	var abs_path := ProjectSettings.globalize_path(res_path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	img.save_png(abs_path)
	return abs_path


func _alpha_stats(img: Image) -> Dictionary:
	var opaque := 0
	var transparent := 0
	var step_x: int = maxi(1, img.get_width() / 32)
	var step_y: int = maxi(1, img.get_height() / 48)
	for y in range(0, img.get_height(), step_y):
		for x in range(0, img.get_width(), step_x):
			var a := img.get_pixel(x, y).a
			if a > 0.5:
				opaque += 1
			elif a < 0.05:
				transparent += 1
	return {"opaque_samples": opaque, "transparent_samples": transparent}


func _border_touched(img: Image) -> bool:
	# 检查画面最外 2 像素是否有不透明内容（用于 auto-fit 自动拉远相机）
	var w := img.get_width()
	var h := img.get_height()
	if w < 8 or h < 8:
		return false
	for x in range(0, w, 2):
		for y in [0, 1, h - 2, h - 1]:
			if img.get_pixel(x, clampi(y, 0, h - 1)).a > 0.06:
				return true
	for y in range(0, h, 2):
		for x in [0, 1, w - 2, w - 1]:
			if img.get_pixel(clampi(x, 0, w - 1), y).a > 0.06:
				return true
	return false


## 烘焙入口（异步）。opts 见文件头说明；另外支持 actions(Array[String])、out_dir(String)、use_rigged(bool)
## 返回 {ok, role, dir, manifest, still, walk_preview, sheets, sprite_frames, preview_scene, frames_meta, ...}
func bake(role_id: String, out_dir_res: String = DEFAULT_OUT_DIR, opts: Dictionary = {}) -> Dictionary:
	if _busy:
		return {"ok": false, "error": "烘焙器正忙"}
	_busy = true
	_ensure_built()
	var t0 := Time.get_ticks_msec()
	var cfg := resolve_config(opts)
	var actions: Array = cfg["actions"]
	if actions.is_empty():
		_busy = false
		return {"ok": false, "error": "未选择任何动作"}
	var cell: Vector2i = cfg["cell_vec"]
	var dir_list: Array = cfg["direction_list"]
	var style: String = cfg["style"]
	# 256×384 超采样 3 倍仍是 768×1152，安全；这里统一做 8192 保护
	var max_frames := 0
	for a in actions:
		max_frames = maxi(max_frames, int(a["frames"]))
	var atlas_w := cell.x * max_frames
	var atlas_h := cell.y * actions.size()
	if atlas_w > MAX_SHEET_EDGE or atlas_h > MAX_SHEET_EDGE or cell.x * max_frames > MAX_SHEET_EDGE:
		_busy = false
		return {"ok": false, "error": "序列帧图集将超过 8192px 上限（%d×%d / 单行 %d），请减小单格尺寸或帧数" % [atlas_w, atlas_h, cell.x * max_frames]}

	_toon_preset = String(cfg.get("toon_preset", "pbr"))
	_toon_tint = cfg.get("toon_tint_color", Color(1, 1, 1))
	_role_library_extra_dir = String(opts.get("role_library_dir", ""))
	_assembly_path = String(opts.get("assembly_path", ""))
	_strict_license = bool(cfg.get("strict_license", false))
	_external_role = {}
	var info := _load_role_model(role_id, bool(opts.get("use_rigged", true)))
	if str(info["source"]) == "missing":
		_busy = false
		return {"ok": false, "error": "未找到 %s 的 3D 模型源（外部 GLB 槽 / BoneDry 绑定产物 / 中模 JSON）" % role_id}

	var out_dir := out_dir_res.path_join(role_id)
	var out_abs := ProjectSettings.globalize_path(out_dir)
	DirAccess.make_dir_recursive_absolute(out_abs)
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var vp_info := _configure_viewport(cell, cfg)
	var fit_scale := 1.0
	var max_passes := 2 if bool(cfg["auto_fit"]) else 1
	var pass_index := 0
	var rendered: Dictionary = {}
	while true:
		var view_size := _view_size_for(cfg, fit_scale)
		_apply_camera(view_size, cfg)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		rendered = await _render_pass(cfg, actions, dir_list, cell, out_dir, vp_info, info)
		if bool(rendered.get("edge_touch", false)) and pass_index + 1 < max_passes:
			fit_scale *= 1.12
			pass_index += 1
			continue
		pass_index += 1
		break
	var passes_used := pass_index

	# ── 图集、静帧、预览图保存 ──
	var atlases: Dictionary = rendered["atlases"]
	var sheet_meta: Dictionary = rendered["sheet_meta"]
	var godot_root := str(opts.get("godot_asset_root", DEFAULT_GODOT_ASSET_ROOT))
	var godot_dir := godot_root.path_join(role_id)
	var godot_abs := ProjectSettings.globalize_path(godot_dir)
	DirAccess.make_dir_recursive_absolute(godot_abs)
	var dir_ctex_ok := 0
	for d in dir_list:
		var did2 := str(d["id"])
		_save_png(atlases[did2] as Image, out_dir.path_join("%s.png" % did2))
		# Godot 即用图集：PNG + 无损 ctex(.import remap)，让 SpriteFrames 不依赖编辑器扫描即可 ResourceLoader.load
		var ctex_r: Dictionary = Ctex.write_lossless_png(atlases[did2] as Image, godot_dir.path_join("%s.png" % did2))
		if bool(ctex_r.get("ok", false)):
			dir_ctex_ok += 1
		sheet_meta["%s.png" % did2] = {"w": atlas_w, "h": atlas_h, "rows": actions.size(), "cols": max_frames, "cell": [cell.x, cell.y]}
	if rendered.get("still", null) != null:
		_save_png(rendered["still"] as Image, out_dir.path_join("still.png"))
	var walk_preview: Image = null
	for a in actions:
		if str(a["id"]) == "walk":
			var wf := int(a["frames"])
			walk_preview = Image.create(cell.x * wf, cell.y * dir_list.size(), false, Image.FORMAT_RGBA8)
			walk_preview.fill(Color(0, 0, 0, 0))
			for di in range(dir_list.size()):
				var did3 := str(dir_list[di]["id"])
				var src_img := Image.load_from_file(ProjectSettings.globalize_path(out_dir.path_join("walk_%s.png" % did3)))
				if src_img != null:
					walk_preview.blit_rect(src_img, Rect2i(0, 0, src_img.get_width(), src_img.get_height()), Vector2i(0, di * cell.y))
			_save_png(walk_preview, out_dir.path_join("walk_preview.png"))
			sheet_meta["walk_preview.png"] = {"w": walk_preview.get_width(), "h": walk_preview.get_height()}

	# 收尾：复位姿态
	_apply_pose("idle", 0, 4, 0.0)

	# ── 生成 Godot SpriteFrames(.tres，AtlasTexture 指向图集) / 预览场景(.tscn) / frames_meta.json ──
	# 真正的即用副本写到 assets/art/character_studio_bake/<role>/（可被编辑器导入、ResourceLoader.load 成功）；
	# build/stage_studio/sprite_bake/<role>/ 同时保留同名副本，方便与旧 PNG 产物一起查看。
	var sf_res := godot_dir.path_join("%s.tres" % role_id)
	var preview_res := godot_dir.path_join("%s_preview.tscn" % role_id)
	var fmeta_res := godot_dir.path_join("frames_meta.json")
	var sf_res_copy := out_dir.path_join("%s.tres" % role_id)
	var preview_res_copy := out_dir.path_join("%s_preview.tscn" % role_id)
	var fmeta_res_copy := out_dir.path_join("frames_meta.json")
	var anchor := Vector2i(cell.x / 2, int(round(float(cell.y) * 0.9375)))
	var sf_build := _build_sprite_frames(role_id, actions, dir_list, godot_dir, cfg)
	if bool(sf_build.get("ok", false)):
		var meta_json: Dictionary = {
			"schema": 1, "role": role_id, "role_name": str(ROLE_NAMES.get(role_id, role_id)),
			"cell": [cell.x, cell.y], "anchor": [anchor.x, anchor.y], "directions": _ids(dir_list),
			"style": style, "motion_mode": _model_kind,
			"godot_offset": {"x": 0, "y": anchor.y - cell.y / 2},
			"godot_offset_note": "AnimatedSprite2D 默认居中；把 offset 设为 (0, anchor.y - cell.y/2) 即让节点原点对齐脚底锚点。",
			"animations": sf_build["anim_meta"],
			"preview_scene": preview_res, "sprite_frames": sf_res,
			"source": str(info["source"]), "source_path": str(info["path"]),
		}
		var meta_text := JSON.stringify(meta_json, "  ") + "\n"
		for target_dir in [godot_dir, out_dir]:
			var w1 := FileAccess.open(ProjectSettings.globalize_path(target_dir.path_join("%s.tres" % role_id)), FileAccess.WRITE)
			if w1 != null:
				w1.store_string(str(sf_build["tres_text"]))
				w1.close()
			var w2 := FileAccess.open(ProjectSettings.globalize_path(target_dir.path_join("%s_preview.tscn" % role_id)), FileAccess.WRITE)
			if w2 != null:
				w2.store_string(str(sf_build["tscn_text"]))
				w2.close()
			var w3 := FileAccess.open(ProjectSettings.globalize_path(target_dir.path_join("frames_meta.json")), FileAccess.WRITE)
			if w3 != null:
				w3.store_string(meta_text)
				w3.close()

	# 收集文件并写 manifest
	var all_files: Dictionary = {}
	var stack_dirs: Array[String] = [out_abs]
	while not stack_dirs.is_empty():
		var cur_dir: String = stack_dirs.pop_back()
		var da := DirAccess.open(cur_dir)
		if da == null:
			continue
		da.list_dir_begin()
		var fn := da.get_next()
		while fn != "":
			if not da.current_is_dir():
				if (fn.ends_with(".png") or fn.ends_with(".tres") or fn.ends_with(".tscn") or fn.ends_with(".json")) and fn != "manifest.json":
					var abs_f := cur_dir.path_join(fn)
					var rel := abs_f.trim_prefix(out_abs).trim_prefix("/").trim_prefix("\\").replace("\\", "/")
					all_files[rel] = {"bytes": FileAccess.get_file_as_bytes(abs_f).size(), "sha256": _sha256_file(abs_f)}
			elif fn != "." and fn != "..":
				stack_dirs.append(cur_dir.path_join(fn))
			fn = da.get_next()
		da.list_dir_end()

	var actions_meta: Dictionary = {}
	for a2 in actions:
		var aid2 := str(a2["id"])
		var cm: Dictionary = _clip_meta.get(aid2, {})
		var clip_found := str(_anim_clips.get(aid2, ""))
		actions_meta[aid2] = {
			"label": str(a2["label"]), "frames": int(a2["frames"]), "fps": int(a2["fps"]),
			"loop": bool(a2["loop"]),
			"motion": ("skeletal_clip:" + clip_found) if (_model_kind == "rigged_skeletal_clips" and clip_found != "") else str(a2["motion"]),
			"clip": clip_found, "clip_length": float(cm.get("length", 0.0)),
		}
	var is_rigged := _model_kind == "rigged_skeletal_clips"
	var motion_note := ""
	if is_rigged:
		motion_note = "真骨骼动画：BoneDry 标准 20 骨骼 biped 骨架 + CoR 蒙皮，加载带动画 GLB 后逐帧 seek AnimationPlayer 实拍 idle/walk/run；已隐藏模板人台网格 %s。" % str(_hidden_mesh_names)
	else:
		motion_note = "当前 3D 源无骨骼动画（%s）；idle/walk/run 由整体起伏+轻摆+前倾逐帧实拍（程序化步态，非骨骼动画）。" % str(info["source"])
	var frame_counts_meta: Dictionary = {}
	var fps_meta: Dictionary = {}
	for a3 in actions:
		frame_counts_meta[str(a3["id"])] = int(a3["frames"])
		fps_meta[str(a3["id"])] = int(a3["fps"])
	var manifest := {
		"schema": 2,
		"generator": "CharacterStudio %s · 3D→2D 序列帧烘焙器（Godot SubViewport 实拍）" % SPRINT_VERSION,
		"role": role_id,
		"role_name": String(_external_role.get("name", ROLE_NAMES.get(role_id, role_id))),
		"source": str(info["source"]),
		"source_path": str(info["path"]),
		"source_tris": int(info["triCount"]),
		"date": Time.get_datetime_string_from_system(),
		"cell": [cell.x, cell.y],
		"cell_preset": str(cfg["cell_preset"]),
		"anchor": [anchor.x, anchor.y],
		"style": style,
		"supersample": int(vp_info.get("supersample", 1)),
		"directions": _ids(dir_list),
		"actions": actions_meta,
		"atlas_layout": "图集 <dir>.png：行=动作（%s），列=帧，单格 %d×%d，锚点 (%d,%d)" % [",".join(_ids(actions)), cell.x, cell.y, anchor.x, anchor.y],
		"motion_mode": _model_kind,
		"motion_note": motion_note,
		"rig": {
			"rig_glb": str(info.get("rig_glb", "")),
			"clips_found": _anim_clips.duplicate(),
			"visible_meshes": info.get("visible_meshes", []),
			"hidden_meshes": info.get("hidden_meshes", []),
			"skinned": bool(info.get("skinned", false)),
			"rematerialized": info.get("rematerialized", {}),
		},
		"bake_config": {
			"cell": str(cfg["cell_preset"]), "directions": int(cfg["directions"]), "style": style,
			"supersample": int(vp_info.get("supersample", 1)), "margin_pct": float(cfg["margin_pct"]),
			"camera_pitch_deg": float(cfg["camera_pitch_deg"]), "light_yaw_deg": float(cfg["light_yaw_deg"]),
			"light_pitch_deg": float(cfg["light_pitch_deg"]), "auto_fit": bool(cfg["auto_fit"]),
			"fit_scale": fit_scale, "fit_passes": passes_used,
			"frames": frame_counts_meta,
			"fps": fps_meta,
		},
		"sprite_frames": sf_res if bool(sf_build.get("ok", false)) else "",
		"sprite_frames_copy": sf_res_copy if bool(sf_build.get("ok", false)) else "",
		"toon_preset": _toon_preset,
		"toon": _toon_stats.duplicate(),
		"assembly": _assembly_result.duplicate(true),
		"external_role": {
			"id": String(_external_role.get("id", "")), "source_file": String(_external_role.get("source_file", "")),
			"rig_type": String(_external_role.get("rig_type", "")), "actions": _external_role.get("actions", {}),
			"license": _external_role.get("license", {}), "warnings": _external_role.get("warnings", []),
			"height_m": float(_external_role.get("height_m", 1.74)), "applied_height": float(info.get("applied_height", _external_role.get("applied_height", 1.74))),
			"material_missing": bool(_external_role.get("material_missing", false)),
			"glb_info": _external_role.get("glb_info", {}),
		} if not _external_role.is_empty() else {},
		"license": _external_role.get("license", {}) if not _external_role.is_empty() else {},
		"godot_asset_dir": godot_dir,
		"preview_scene": preview_res if bool(sf_build.get("ok", false)) else "",
		"frames_meta": fmeta_res if bool(sf_build.get("ok", false)) else "",
		"sheet_sizes": sheet_meta,
		"still": "still.png（%d×%d 透明底，朝下待机第 0 帧）" % [cell.x * 3, cell.y * 3] if rendered.has("still") else "",
		"files": all_files,
	}
	var mpath := out_abs.path_join("manifest.json")
	var mf := FileAccess.open(mpath, FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(manifest, "  ") + "\n")
		mf.close()
	if not _external_role.is_empty():
		var cf := FileAccess.open(out_abs.path_join("credits.txt"), FileAccess.WRITE)
		if cf != null:
			cf.store_string(RoleLibrary.build_license_credits(_external_role))
			cf.close()

	var elapsed := Time.get_ticks_msec() - t0
	var result := {
		"ok": true,
		"role": role_id,
		"dir": out_dir,
		"manifest": out_dir.path_join("manifest.json"),
		"still": out_dir.path_join("still.png"),
		"walk_preview": out_dir.path_join("walk_preview.png"),
		"sprite_frames": sf_res if bool(sf_build.get("ok", false)) else "",
		"sprite_frames_copy": sf_res_copy if bool(sf_build.get("ok", false)) else "",
		"godot_asset_dir": godot_dir,
		"preview_scene": preview_res if bool(sf_build.get("ok", false)) else "",
		"frames_meta": fmeta_res if bool(sf_build.get("ok", false)) else "",
		"sheets": sheet_meta,
		"frames": all_files.size(),
		"source": info,
		"motion_mode": _model_kind,
		"clip_map": _anim_clips.duplicate(),
		"toon_preset": _toon_preset,
		"toon": _toon_stats.duplicate(),
		"assembly": _assembly_result.duplicate(true),
		"external_role": _external_role.duplicate(true),
		"license": _external_role.get("license", {}) if not _external_role.is_empty() else {},
		"alpha_probe": rendered.get("alpha_probe", {}),
		"bake_config": manifest["bake_config"],
		"elapsed_ms": elapsed,
		"note": motion_note,
	}
	_last_result = result
	_busy = false
	bake_finished.emit(result)
	return result


## 单轮实拍：按 动作行 → 方向 → 帧 抓帧，返回 {atlases, sheet_meta, still, edge_touch, alpha_probe}
func _render_pass(cfg: Dictionary, actions: Array, dir_list: Array, cell: Vector2i, out_dir: String, vp_info: Dictionary, info: Dictionary) -> Dictionary:
	var max_frames := 0
	for a0 in actions:
		max_frames = maxi(max_frames, int(a0["frames"]))
	var atlas_w := cell.x * max_frames
	var atlas_h := cell.y * actions.size()
	var atlases: Dictionary = {}
	for d0 in dir_list:
		var did0 := str(d0["id"])
		var at_img := Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
		at_img.fill(Color(0, 0, 0, 0))
		atlases[did0] = at_img
	var sheet_meta: Dictionary = {}
	var alpha_probe: Dictionary = {}
	var edge_touch := false
	var still_img: Image = null
	var pixel_mode: bool = bool(vp_info.get("pixel", false))
	for row in range(actions.size()):
		var a: Dictionary = actions[row]
		var aid := str(a["id"])
		var frames := int(a["frames"])
		for d in dir_list:
			var did := str(d["id"])
			var yaw := float(d["yaw"])
			var strip := Image.create(cell.x * frames, cell.y, false, Image.FORMAT_RGBA8)
			strip.fill(Color(0, 0, 0, 0))
			for i in range(frames):
				_apply_pose(aid, i, frames, yaw, a)
				var full: Image = await _grab_frame()
				if full.is_empty():
					continue
				if _border_touched(full):
					edge_touch = true
				if aid == "idle" and did == "down" and i == 0:
					alpha_probe = _alpha_stats(full)
					if pixel_mode:
						var st := full.duplicate() as Image
						st.resize(cell.x * 3, cell.y * 3, Image.INTERPOLATE_NEAREST)
						still_img = st
					else:
						still_img = full.duplicate() as Image
				var cell_img: Image = full.duplicate() as Image
				if pixel_mode:
					cell_img.resize(cell.x, cell.y, Image.INTERPOLATE_NEAREST)
				else:
					cell_img.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
				strip.blit_rect(cell_img, Rect2i(0, 0, cell.x, cell.y), Vector2i(i * cell.x, 0))
				(atlases[did] as Image).blit_rect(cell_img, Rect2i(0, 0, cell.x, cell.y), Vector2i(i * cell.x, row * cell.y))
				_save_png(cell_img, out_dir.path_join("frames/%s/%s_%d.png" % [did, aid, i]))
			_save_png(strip, out_dir.path_join("%s_%s.png" % [aid, did]))
			sheet_meta["%s_%s.png" % [aid, did]] = {"w": strip.get_width(), "h": strip.get_height(), "frames": frames}
	return {"atlases": atlases, "sheet_meta": sheet_meta, "still": still_img, "edge_touch": edge_touch, "alpha_probe": alpha_probe}


## 生成 SpriteFrames 文本资源（AtlasTexture 指向 <godot_dir>/<dir>.png，不依赖 64 张散图导入）+ 预览场景文本。
## 返回 {ok, tres_text, tscn_text, anim_meta, anim_names}
func _build_sprite_frames(role_id: String, actions: Array, dir_list: Array, godot_dir: String, cfg: Dictionary) -> Dictionary:
	var cell: Vector2i = cfg["cell_vec"]
	var ext_lines: Array[String] = []
	var sub_lines: Array[String] = []
	var anim_blocks: Array[String] = []
	var anim_meta: Dictionary = {}
	var anim_names: Array[String] = []
	# 1) 每个方向图集一个 Texture2D 外部资源
	for d in dir_list:
		var did_ext := str(d["id"])
		ext_lines.append("[ext_resource type=\"Texture2D\" path=\"%s\" id=\"1_atlas_%s\"]" % [godot_dir.path_join("%s.png" % did_ext), did_ext])
	# 2) 按 动作行 → 帧列 生成 AtlasTexture 子资源
	for row in range(actions.size()):
		var a: Dictionary = actions[row]
		var aid := str(a["id"])
		var frames := int(a["frames"])
		var fps := int(a["fps"])
		var loop := bool(a["loop"])
		for d in dir_list:
			var did := str(d["id"])
			var anim_name := "%s_%s" % [aid, did]
			anim_names.append(anim_name)
			var frame_entries: Array[String] = []
			var regions: Array = []
			var durations: Array = []
			for i in range(frames):
				var sid := "AtlasTexture_%s_%s_%d" % [did, aid, i]
				var rx := i * cell.x
				var ry := row * cell.y
				sub_lines.append("[sub_resource type=\"AtlasTexture\" id=\"%s\"]\natlas = ExtResource(\"1_atlas_%s\")\nregion = Rect2(%d, %d, %d, %d)\nfilter_clip = true" % [sid, did, rx, ry, cell.x, cell.y])
				frame_entries.append("{\"duration\": 1.0, \"texture\": SubResource(\"%s\")}" % sid)
				regions.append([rx, ry, cell.x, cell.y])
				durations.append(1.0 / float(maxi(fps, 1)))
			anim_blocks.append("{\n\"frames\": [%s],\n\"loop\": %s,\n\"name\": &\"%s\",\n\"speed\": %.1f\n}" % [", ".join(frame_entries), "true" if loop else "false", anim_name, float(fps)])
			anim_meta[anim_name] = {
				"action": aid, "direction": did, "frames": frames, "fps": fps, "loop": loop,
				"atlas": godot_dir.path_join("%s.png" % did), "regions": regions, "frame_durations": durations,
			}
	if anim_names.is_empty():
		return {"ok": false, "tres_text": "", "tscn_text": "", "anim_meta": {}}
	var load_steps := ext_lines.size() + sub_lines.size() + 1
	var header := "[gd_resource type=\"SpriteFrames\" load_steps=%d format=3]\n\n" % load_steps
	var body := "[resource]\nanimations = [%s]\n" % ",\n".join(anim_blocks)
	var tres_text := header + "\n".join(ext_lines) + "\n\n" + "\n\n".join(sub_lines) + "\n\n" + body
	var first_anim := "idle_down" if anim_names.has("idle_down") else anim_names[0]
	var tscn_text := "[gd_scene load_steps=2 format=3]\n\n[ext_resource type=\"SpriteFrames\" path=\"%s\" id=\"1_sf\"]\n\n[node name=\"%sSpritePreview\" type=\"Node2D\"]\n\n[node name=\"AnimatedSprite2D\" type=\"AnimatedSprite2D\" parent=\".\"]\nposition = Vector2(%d, %d)\nsprite_frames = ExtResource(\"1_sf\")\nanimation = &\"%s\"\nautoplay = \"%s\"\n" % [godot_dir.path_join("%s.tres" % role_id), role_id.capitalize(), cell.x, cell.y, first_anim, first_anim]
	return {"ok": true, "tres_text": tres_text, "tscn_text": tscn_text, "anim_meta": anim_meta, "anim_names": anim_names}


func _ids(arr: Array) -> Array:
	var out: Array = []
	for x in arr:
		out.append(str(x["id"]))
	return out


func _sha256_file(abs_f: String) -> String:
	if not FileAccess.file_exists(abs_f):
		return ""
	var bytes := FileAccess.get_file_as_bytes(abs_f)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()