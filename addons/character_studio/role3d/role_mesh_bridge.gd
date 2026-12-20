@tool
extends RefCounted
class_name RoleMeshBridge
## CharacterStudio v2.0 · 中模网格桥
## 读取 `rig_gen.py export-mesh` 产出的 JSON（schema=1），按材质 bucket 组装 ArrayMesh。
## 不依赖编辑器导入：纯 GDScript 解析 + ArrayMesh.add_surface_from_arrays，工具脚本与插件面板都能直接调用。

const MESH_DIR_CANDIDATES: Array[String] = [
	"res://build/mesh3d/%s_mesh.json",
	"res://addons/character_studio/stage/samples/mesh/%s_mesh.json",
	"res://addons/character_studio/stage/materials/slots/mesh/%s_mesh.json",
]

## 每种材质的 PBR 近似参数（roughness / metallic / rim）
const MAT_STYLE: Dictionary = {
	"cloth": {"rough": 0.92, "metal": 0.0, "rim": 0.18, "spec": 0.25},
	"silk": {"rough": 0.58, "metal": 0.0, "rim": 0.38, "spec": 0.45},
	"skin": {"rough": 0.72, "metal": 0.0, "rim": 0.10, "spec": 0.22},
	"hair": {"rough": 0.50, "metal": 0.0, "rim": 0.30, "spec": 0.45},
	"wood": {"rough": 0.78, "metal": 0.0, "rim": 0.08, "spec": 0.20},
	"metal": {"rough": 0.34, "metal": 0.78, "rim": 0.30, "spec": 0.65},
	"jade": {"rough": 0.26, "metal": 0.0, "rim": 0.45, "spec": 0.70},
	"paper": {"rough": 0.86, "metal": 0.0, "rim": 0.10, "spec": 0.15},
	"straw": {"rough": 0.92, "metal": 0.0, "rim": 0.08, "spec": 0.15},
	"ink": {"rough": 0.82, "metal": 0.0, "rim": 0.05, "spec": 0.20},
	"ghost": {"rough": 0.70, "metal": 0.0, "rim": 0.55, "spec": 0.30},
}


static func find_mesh_json(role_id: String) -> String:
	for fmt in MESH_DIR_CANDIDATES:
		var p: String = fmt % role_id
		if FileAccess.file_exists(p):
			return p
	return ""


static func parse_hex(hex: String, fallback: Color = Color(0.7, 0.7, 0.7)) -> Color:
	var s := hex.strip_edges()
	if s.begins_with("#"):
		s = s.substr(1)
	if s.length() != 6:
		return fallback
	var r := s.substr(0, 2).hex_to_int()
	var g := s.substr(2, 2).hex_to_int()
	var b := s.substr(4, 2).hex_to_int()
	return Color(float(r) / 255.0, float(g) / 255.0, float(b) / 255.0)


static func make_material(material_name: String, color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	var st: Dictionary = MAT_STYLE.get(material_name, MAT_STYLE["cloth"])
	m.roughness = float(st["rough"])
	m.metallic = float(st["metal"])
	m.metallic_specular = float(st["spec"])
	m.rim_enabled = true
	m.rim = float(st["rim"])
	m.rim_tint = 0.6
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if material_name == "skin":
		m.backlight_enabled = true
		m.backlight = Color(0.22, 0.09, 0.06)
	if material_name == "ghost":
		m.rim = 0.75
		m.emission_enabled = true
		m.emission = color * 0.25
		m.emission_energy_multiplier = 0.25
	if material_name == "jade":
		m.emission_enabled = true
		m.emission = color * 0.15
		m.emission_energy_multiplier = 0.12
	return m


## 读取 JSON 并构建网格。返回：
## {ok, error, mesh: ArrayMesh, materials: [StandardMaterial3D], info: Dictionary, path}
static func build_from_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "找不到网格 JSON：%s" % path}
	var raw := FileAccess.get_file_as_string(path)
	var started := Time.get_ticks_msec()
	var data: Variant = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		return {"ok": false, "error": "网格 JSON 解析失败：%s" % path}
	var d: Dictionary = data
	if int(d.get("schema", 0)) != 1:
		return {"ok": false, "error": "不支持的网格 schema：%s" % str(d.get("schema", "?"))}
	var buckets: Array = d.get("buckets", [])
	if buckets.is_empty():
		return {"ok": false, "error": "网格没有材质分桶"}
	var mesh := ArrayMesh.new()
	var materials: Array[StandardMaterial3D] = []
	var mat_names: Array[String] = []
	for b in buckets:
		var bd: Dictionary = b
		var pos: Array = bd.get("positions", [])
		var nrm: Array = bd.get("normals", [])
		var idx: Array = bd.get("indices", [])
		if pos.is_empty() or idx.is_empty():
			continue
		var vcount := pos.size() / 3
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		verts.resize(vcount)
		norms.resize(vcount)
		for i in range(vcount):
			verts[i] = Vector3(float(pos[i * 3]), float(pos[i * 3 + 1]), float(pos[i * 3 + 2]))
			norms[i] = Vector3(float(nrm[i * 3]), float(nrm[i * 3 + 1]), float(nrm[i * 3 + 2])).normalized()
		var indices := PackedInt32Array()
		indices.resize(idx.size())
		for i in range(idx.size()):
			indices[i] = int(idx[i])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_INDEX] = indices
		var surf_idx := mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mname := str(bd.get("material", "cloth"))
		var color := parse_hex(str(bd.get("color", "#b4ada2")))
		var mat := make_material(mname, color)
		mesh.surface_set_material(surf_idx, mat)
		materials.append(mat)
		mat_names.append(mname)
	var elapsed := Time.get_ticks_msec() - started
	if mesh.get_surface_count() == 0:
		return {"ok": false, "error": "网格分桶全部为空"}
	var info := {
		"id": str(d.get("id", "")),
		"name": str(d.get("name", "")),
		"title": str(d.get("title", "")),
		"triCount": int(d.get("triCount", 0)),
		"vertexCount": int(d.get("vertexCount", 0)),
		"height": float(d.get("height", 1.75)),
		"materials": mat_names,
		"surfaces": mesh.get_surface_count(),
		"build_ms": elapsed,
		"source": "json",
		"path": path,
	}
	return {"ok": true, "mesh": mesh, "materials": materials, "info": info, "path": path}


## 外部 GLB 槽：`res://assets/art/npc3d/<id>/model.glb` 或插件内 `roles/glb/<id>.glb`。
## 优先于导出网格；返回 GLB 绝对/资源路径清单（供附件日志/面板显示）。
static func find_glb_slots(role_id: String) -> Array[String]:
	var out: Array[String] = []
	for fmt in ["res://assets/art/npc3d/%s/model.glb", "res://addons/character_studio/roles/glb/%s.glb"]:
		var p: String = fmt % role_id
		if FileAccess.file_exists(p):
			out.append(p)
	return out