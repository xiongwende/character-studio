@tool
extends RefCounted
class_name ArtPackAssetValidate
## CharacterStudio v2.0 · ArtPack 资产槽目录与素材校验
## 负责：槽位状态查询（程序化兜底 / 已替换贴图 / 已替换 GLB / 中模 JSON 桥）、
## PNG/GLB 规格检测（尺寸、透明底、2 的幂提示、三角面、包围盒、材质槽、许可空警告）与哈希。

const SLOT_DIR := "res://addons/character_studio/stage/materials/slots"
const ROLE_GLB_DIR := "res://addons/character_studio/roles/glb"
const EXT_TEX_DIR := "res://assets/art/stage/textures"
const EXT_CHAR_DIR := "res://assets/art/stage/characters"
const EXT_MODEL_DIR := "res://assets/art/stage/models"
const EXT_REF_DIR := "res://assets/art/stage/reference"
const MEMBER_LIMIT := 200000

## 槽位目录（key / 名称 / 类别 / 类型 / 使用方 / 规格 / 目标路径提示）
static func slots_catalog() -> Array:
	return [
		{"key": "stone_slab", "label": "青石板路面", "cat": "地表", "kind": "texture", "consumer": "舞台地面 / 桥面 / 台阶，青石板主街", "spec": "512–1024 无缝平铺 PNG；albedo sRGB；不烘焙强方向阴影"},
		{"key": "ground_grass", "label": "草坡地表", "cat": "地表", "kind": "texture", "consumer": "舞台底板草坡 / 街外空地", "spec": "512–1024 无缝平铺 PNG；低对比、不抢主街"},
		{"key": "earth", "label": "土路 / 路缘", "cat": "地表", "kind": "texture", "consumer": "南北土路带与摊位地面", "spec": "512–1024 无缝平铺 PNG"},
		{"key": "plaster", "label": "白墙灰泥", "cat": "建筑", "kind": "texture", "consumer": "四组江南铺面墙体、山墙", "spec": "512–1024 无缝平铺 PNG；旧墙水渍"},
		{"key": "roof_tile", "label": "黛瓦屋面", "cat": "建筑", "kind": "texture", "consumer": "铺面坡屋顶 / 牌坊小顶", "spec": "512–1024 无缝平铺 PNG；瓦垄方向沿屋顶坡面"},
		{"key": "wood_dark", "label": "深色木构", "cat": "建筑", "kind": "texture", "consumer": "木柱 / 梁 / 门框 / 栅栏", "spec": "512–1024 平铺 PNG"},
		{"key": "wood_warm", "label": "暖木板", "cat": "建筑", "kind": "texture", "consumer": "门板 / 柜台 / 摊位木架", "spec": "512–1024 平铺 PNG"},
		{"key": "window_lattice", "label": "木格窗", "cat": "建筑", "kind": "texture", "consumer": "铺面窗格（自发光由预设 window.emission 控制）", "spec": "512×512 PNG；格心留暖色"},
		{"key": "paper_lantern", "label": "纸灯笼", "cat": "建筑", "kind": "texture", "consumer": "檐下灯笼 / 摊位灯笼（自发光由预设控制）", "spec": "256–512 PNG；暖橙红纸面"},
		{"key": "sign_tea", "label": "云溪茶肆牌匾", "cat": "建筑", "kind": "texture", "consumer": "茶肆匾额（中文题字）", "spec": "512×176 PNG；木底金漆"},
		{"key": "sign_gate", "label": "云溪古镇牌坊匾", "cat": "建筑", "kind": "texture", "consumer": "跨街牌坊匾额", "spec": "512×176 PNG；木底金漆"},
		{"key": "model_shop", "label": "铺面建筑模型 GLB", "cat": "建筑", "kind": "glb", "consumer": "GLB 校验 / 入包登记；舞台建筑目前仍用程序化模块", "spec": "GLB；1000–8000 三角面 / 栋；1 单位 = 1m；脚底 y=0；>20 万面告警"},
		{"key": "water", "label": "溪水水纹 / 泡沫", "cat": "水", "kind": "texture", "consumer": "登记 / 打包 / 水面参考；当前水面由程序化 water.gdshader 渲染", "spec": "1024×1024 无缝平铺 PNG；albedo / foam mask"},
		{"key": "willow_branch", "label": "垂柳枝叶", "cat": "植被", "kind": "texture", "consumer": "岸边垂柳 / 前景垂枝卡片", "spec": "512×512 RGBA 透明底 PNG"},
		{"key": "bamboo_cluster", "label": "竹丛", "cat": "植被", "kind": "texture", "consumer": "岸边竹丛与角落植栽", "spec": "512×512 RGBA 透明底 PNG"},
		{"key": "ahe", "label": "阿禾 · 纸片人", "cat": "角色", "kind": "character", "consumer": "舞台纸片人阿禾（回退 192×288 图集裁片）", "spec": "RGBA 透明底 PNG；单帧 ≥512×768 推荐；人物脚底居中"},
		{"key": "res_gu", "label": "顾婶 · 纸片人", "cat": "角色", "kind": "character", "consumer": "舞台纸片人顾婶（回退 192×288 图集裁片）", "spec": "RGBA 透明底 PNG；单帧 ≥512×768 推荐；人物脚底居中"},
		{"key": "ahe_glb", "label": "阿禾 · 3D 模型槽", "cat": "角色", "kind": "role_glb", "role": "ahe", "consumer": "角色工坊 3D 预览优先加载（GLB > 中模 JSON > 旧精灵）", "spec": "GLB；任意合理比例，自动归一到 1.74m；>20 万面告警"},
		{"key": "res_gu_glb", "label": "顾婶 · 3D 模型槽", "cat": "角色", "kind": "role_glb", "role": "res_gu", "consumer": "角色工坊 3D 预览优先加载（GLB > 中模 JSON > 旧精灵）", "spec": "GLB；自动归一 1.74m；>20 万面告警"},
		{"key": "mood_ref", "label": "氛围光照参考图", "cat": "后处理", "kind": "reference", "consumer": "登记 / 打包参考图；实际光照由三套预设与调参实时控制", "spec": "PNG / JPG；2048×1152 推荐"},
		{"key": "ui_silk", "label": "绢本描金 UI 参考", "cat": "后处理", "kind": "reference", "consumer": "登记 / 打包参考图；不改主游戏 UI", "spec": "PNG；512×512 九宫格友好"},
	]


static func slot_def(key: String) -> Dictionary:
	for s in slots_catalog():
		if str(s["key"]) == key:
			return s
	return {}


static func _abs(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


static func slot_internal_path(slot: Dictionary) -> String:
	match str(slot.get("kind", "")):
		"texture":
			return SLOT_DIR.path_join(str(slot["key"]) + ".png")
		"character":
			return SLOT_DIR.path_join("characters/" + str(slot["key"]) + "_idle_down.png")
		"role_glb":
			return ROLE_GLB_DIR.path_join(str(slot.get("role", slot["key"])) + ".glb")
		"glb":
			return SLOT_DIR.path_join("models/" + str(slot["key"]) + ".glb")
		"reference":
			return SLOT_DIR.path_join("reference/" + str(slot["key"]) + ".png")
	return ""


static func slot_external_path(slot: Dictionary) -> String:
	match str(slot.get("kind", "")):
		"texture":
			return EXT_TEX_DIR.path_join(str(slot["key"]) + ".png")
		"character":
			return EXT_CHAR_DIR.path_join(str(slot["key"]) + "/idle_down.png")
		"role_glb":
			return "res://assets/art/npc3d/%s/model.glb" % str(slot.get("role", slot["key"]))
		"glb":
			return EXT_MODEL_DIR.path_join(str(slot["key"]) + ".glb")
		"reference":
			return EXT_REF_DIR.path_join(str(slot["key"]) + ".png")
	return ""


static func slot_state(slot: Dictionary) -> Dictionary:
	var key := str(slot.get("key", ""))
	var kind := str(slot.get("kind", ""))
	var ext := slot_external_path(slot)
	var inner := slot_internal_path(slot)
	var hint := ""
	if FileAccess.file_exists(ext):
		match kind:
			"texture":
				return {"state": "已替换贴图（外部槽）", "path": ext, "replaced": true, "fallback": false, "hint": "外部槽优先于资源包槽与随包示例"}
			"character":
				return {"state": "已替换贴图（外部角色槽）", "path": ext, "replaced": true, "fallback": false, "hint": "外部高清角色帧优先于旧图集"}
			"role_glb":
				return {"state": "已替换 GLB（外部角色槽）", "path": ext, "replaced": true, "fallback": false, "hint": "角色工坊 3D 预览将优先加载该 GLB"}
			"glb":
				return {"state": "已替换 GLB（外部模型槽）", "path": ext, "replaced": true, "fallback": false, "hint": "外部 GLB 已就位，供规格校验/登记"}
			"reference":
				return {"state": "已登记参考图（外部槽）", "path": ext, "replaced": true, "fallback": false, "hint": "参考图不入舞台贴图"}
	if FileAccess.file_exists(inner):
		match kind:
			"texture":
				return {"state": "已替换贴图（资源包槽）", "path": inner, "replaced": true, "fallback": false, "hint": "资源包槽优先于随包程序化示例"}
			"character":
				return {"state": "已替换贴图（资源包角色槽）", "path": inner, "replaced": true, "fallback": false, "hint": "舞台纸片人已改用资源包角色帧"}
			"role_glb":
				return {"state": "已替换 GLB（资源包角色槽）", "path": inner, "replaced": true, "fallback": false, "hint": "角色工坊 3D 预览将优先加载该 GLB"}
			"glb":
				return {"state": "已替换 GLB（资源包槽）", "path": inner, "replaced": true, "fallback": false, "hint": "资源包模型槽已占用，供规格校验/登记"}
			"reference":
				return {"state": "已登记参考图（资源包槽）", "path": inner, "replaced": true, "fallback": false, "hint": "参考图不入舞台贴图"}
	# 缺省兜底
	match kind:
		"texture":
			if key == "water":
				return {"state": "程序化兜底（water.gdshader）", "path": "", "replaced": false, "fallback": true, "hint": "当前水面由程序化 shader 生成；可导入水纹贴图用于登记/打包"}
			return {"state": "程序化 / 随包示例兜底", "path": "", "replaced": false, "fallback": true, "hint": "缺省使用插件 stage/textures 下的随包示例，清空槽位仍可出图"}
		"character":
			return {"state": "旧精灵兜底（192×288 图集裁片）", "path": "", "replaced": false, "fallback": true, "hint": "当前使用 assets/art/npc3d 的 192×288 裁片，建议替换 ≥512×768 厚涂帧"}
		"role_glb":
			var role := str(slot.get("role", key))
			var mesh_paths: Array[String] = ["res://build/mesh3d/%s_mesh.json" % role, "res://addons/character_studio/stage/samples/mesh/%s_mesh.json" % role, ROLE_GLB_DIR.path_join(role + "_src.json")]
			for mp in mesh_paths:
				if FileAccess.file_exists(mp):
					return {"state": "中模 JSON 桥（ArrayMesh）", "path": mp, "replaced": false, "fallback": false, "hint": "当前由 rig_gen.py export-mesh 导出的中模 JSON 在角色工坊 3D 预览；放入 GLB 可覆盖"}
			return {"state": "旧精灵兜底", "path": "", "replaced": false, "fallback": true, "hint": "未找到 GLB 或中模 JSON"}
		"glb":
			return {"state": "未占用（GLB 可选槽）", "path": "", "replaced": false, "fallback": true, "hint": "舞台仍用程序化建筑；可导入 GLB 做规格校验与入包"}
		"reference":
			return {"state": "程序化预设兜底（未登记参考图）", "path": "", "replaced": false, "fallback": true, "hint": "三套预设 JSON 已可独立渲染；参考图仅供登记/打包"}
	return {"state": "未知槽位类型", "path": "", "replaced": false, "fallback": true, "hint": ""}


static func state_counts() -> Dictionary:
	var counts := {"total": 0, "replaced": 0, "fallback": 0, "partial": 0, "glb": 0}
	for s in slots_catalog():
		counts["total"] += 1
		var st := slot_state(s)
		if bool(st["replaced"]):
			counts["replaced"] += 1
			if str(s["kind"]).contains("glb"):
				counts["glb"] += 1
		elif bool(st["fallback"]):
			counts["fallback"] += 1
		else:
			counts["partial"] += 1
	return counts


static func sha256_bytes(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()


static func sha256_file(path: String) -> String:
	var abs_path := _abs(path)
	if not FileAccess.file_exists(abs_path):
		return ""
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return ""
	var bytes := f.get_buffer(f.get_length())
	f.close()
	return sha256_bytes(bytes)


static func classify_png(path: String, kind: String = "texture") -> Dictionary:
	var abs_path := _abs(path)
	var out := {"ok": false, "kind": "png", "path": path, "width": 0, "height": 0, "has_alpha": false, "bytes": 0, "sha256": "", "warnings": [], "errors": []}
	if not FileAccess.file_exists(abs_path):
		out["errors"].append("文件不存在：%s" % path)
		return out
	var bytes := FileAccess.get_file_as_bytes(abs_path)
	out["bytes"] = bytes.size()
	out["sha256"] = sha256_bytes(bytes)
	var img := Image.new()
	var err := img.load(abs_path)
	if err != OK or img.is_empty():
		out["errors"].append("PNG 损坏或不是有效图片（Image.load 错误码 %d）" % err)
		return out
	var w := img.get_width()
	var h := img.get_height()
	out["width"] = w
	out["height"] = h
	out["format"] = "png"
	var alpha_mode := img.detect_alpha()
	var has_alpha := alpha_mode != Image.ALPHA_NONE
	out["has_alpha"] = has_alpha
	var warnings: Array = out["warnings"]
	if kind == "character":
		if not has_alpha:
			warnings.append("透明底缺失：角色纸片人槽建议 RGBA 透明底 PNG")
		if w < 512 or h < 768:
			warnings.append("尺寸偏小：%d×%d，低于建议 512×768（旧图集兜底为 192×288）" % [w, h])
		if w > 2048 or h > 2048:
			warnings.append("尺寸偏大：%d×%d，超过单帧角色建议上限（≤2048）" % [w, h])
	elif kind == "reference":
		if w > 4096 or h > 4096:
			warnings.append("参考图尺寸偏大：%d×%d" % [w, h])
	else:
		if w < 256 or h < 256:
			warnings.append("尺寸偏小：%d×%d，低于平铺贴图建议下限 256" % [w, h])
		if w > 2048 or h > 2048:
			warnings.append("尺寸偏大：%d×%d，超过舞台平铺贴图建议上限 2048（可能增加显存）" % [w, h])
		if (w & (w - 1)) != 0 or (h & (h - 1)) != 0:
			warnings.append("非 2 的幂尺寸：%d×%d（仅提示，不阻止导入）" % [w, h])
	out["ok"] = true
	return out


static func classify_glb(path: String) -> Dictionary:
	var abs_path := _abs(path)
	var out := {"ok": false, "kind": "glb", "path": path, "tris": 0, "verts": 0, "bounds": {}, "materials": [], "bytes": 0, "sha256": "", "warnings": [], "errors": []}
	if not FileAccess.file_exists(abs_path):
		out["errors"].append("文件不存在：%s" % path)
		return out
	var bytes := FileAccess.get_file_as_bytes(abs_path)
	out["bytes"] = bytes.size()
	out["sha256"] = sha256_bytes(bytes)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(abs_path, st)
	if err != OK:
		out["errors"].append("GLB 解析失败（GLTFDocument 错误码 %d），已拒绝加载" % err)
		return out
	var scene: Node = doc.generate_scene(st)
	if scene == null:
		out["errors"].append("GLB 无法生成场景（可能不含网格或文件损坏）")
		return out
	var tris := 0
	var verts := 0
	var mats: Array = []
	var aabb := AABB()
	var first := true
	var stack: Array = [scene]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			if mi.mesh == null:
				continue
			var xf: Transform3D = _rel_xf(mi, scene)
			var wab := xf * mi.mesh.get_aabb()
			aabb = wab if first else aabb.merge(wab)
			first = false
			for si in range(mi.mesh.get_surface_count()):
				var arr: Array = mi.mesh.surface_get_arrays(si)
				var idx: Variant = arr[Mesh.ARRAY_INDEX]
				if idx != null and (idx as PackedInt32Array).size() > 0:
					tris += (idx as PackedInt32Array).size() / 3
				else:
					verts += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
				var m: Material = mi.get_active_material(si)
				var mname := ""
				if m != null:
					mname = m.resource_name if m.resource_name != "" else m.get_class()
				if mname == "":
					mname = "surface_%d" % si
				mats.append(mname)
	scene.free()
	if first or tris + verts == 0:
		out["errors"].append("GLB 中未找到可渲染三角面")
		return out
	out["tris"] = tris + verts
	out["materials"] = mats
	out["bounds"] = {"min": [snappedf(aabb.position.x, 0.001), snappedf(aabb.position.y, 0.001), snappedf(aabb.position.z, 0.001)], "max": [snappedf(aabb.end.x, 0.001), snappedf(aabb.end.y, 0.001), snappedf(aabb.end.z, 0.001)], "size": [snappedf(aabb.size.x, 0.001), snappedf(aabb.size.y, 0.001), snappedf(aabb.size.z, 0.001)]}
	var warnings: Array = out["warnings"]
	if out["tris"] > MEMBER_LIMIT:
		warnings.append("单件超过 20 万三角面预算（实测 %d），舞台累计 >100 万面会明显掉帧；仅警告不硬拦" % int(out["tris"]))
	out["ok"] = true
	return out


static func _rel_xf(node: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	if root is Node3D:
		xf = (root as Node3D).transform * xf
	return xf


static func classify_any(path: String, kind: String = "texture") -> Dictionary:
	var low := path.to_lower()
	if low.ends_with(".png") or low.ends_with(".jpg") or low.ends_with(".jpeg"):
		return classify_png(path, kind)
	if low.ends_with(".glb") or low.ends_with(".gltf"):
		return classify_glb(path)
	return {"ok": false, "kind": "unknown", "path": path, "errors": ["不支持的文件类型（仅 PNG/JPG/GLB）：%s" % path.get_file()], "warnings": []}


static func summary_text(info: Dictionary) -> String:
	var errs: Array = info.get("errors", [])
	if not errs.is_empty():
		return "✗ " + "；".join(errs)
	var warns: Array = info.get("warnings", [])
	var lines: Array[String] = []
	if str(info.get("kind", "")) == "png":
		lines.append("PNG %d×%d · %s · %d KB · sha256 %s…" % [int(info.get("width", 0)), int(info.get("height", 0)), "含透明通道" if bool(info.get("has_alpha", false)) else "无透明通道", int(info.get("bytes", 0)) / 1024, str(info.get("sha256", "")).substr(0, 12)])
	elif str(info.get("kind", "")) == "glb":
		var b: Dictionary = info.get("bounds", {})
		var sz: Array = b.get("size", [0, 0, 0])
		lines.append("GLB %d 三角面 · 尺寸 %.2f×%.2f×%.2f m · 材质槽 %d 个" % [int(info.get("tris", 0)), float(sz[0]), float(sz[1]), float(sz[2]), (info.get("materials", []) as Array).size()])
	else:
		lines.append(str(info.get("kind", "未知")))
	if not warns.is_empty():
		lines.append("⚠ 警告 %d 项（不阻止导入）：" % warns.size())
		for w in warns:
			lines.append("  · " + str(w))
	return "\n".join(lines)