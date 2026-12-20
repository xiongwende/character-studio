@tool
extends RefCounted
class_name CsAiProviderMock
## CharacterStudio v2.5 · B1 本地模拟适配器（不联网）
## 支持 text2image / image2image / prompt_polish；产出明确标注 simulated=true，结果图带“模拟”条纹底边，不冒充真实 AI 作品。

const ID := "mock"
const DISPLAY_NAME := "本地模拟器（不联网 · 跑通流程用）"
const CAPABILITIES: Array[String] = ["text2image", "image2image", "prompt_polish", "image_to_3d"]
const MODELS: Array[String] = ["mock-painter-v1", "mock-painter-fast", "mock-3d-v1"]


func id() -> String:
	return ID


func display_name() -> String:
	return DISPLAY_NAME


func capabilities() -> Array:
	return CAPABILITIES.duplicate()


func list_models() -> Array:
	return MODELS.duplicate()


func run(request: Dictionary, ctx: Dictionary) -> void:
	_run_async(request, ctx)


func _run_async(request: Dictionary, ctx: Dictionary) -> void:
	var token: Dictionary = ctx.get("token", {})
	var host: Node = ctx.get("host", null)
	var cb: Dictionary = ctx.get("callbacks", {})
	if host == null or not is_instance_valid(host):
		if cb.has("failed"):
			(cb["failed"] as Callable).call("internal", "模拟适配器缺少宿主节点")
		return
	var steps: Array = [[0.12, "读取提示词与变量…"], [0.36, "铺底色与构图草稿…"], [0.64, "细化笔触与明暗…"], [0.86, "整理输出图…"]]
	for st in steps:
		await host.get_tree().create_timer(0.12).timeout
		if bool(token.get("cancelled", false)):
			if cb.has("cancelled"):
				(cb["cancelled"] as Callable).call()
			return
		if not is_instance_valid(host):
			return
		if cb.has("progress"):
			(cb["progress"] as Callable).call(float(st[0]), str(st[1]))
	if bool(token.get("cancelled", false)):
		if cb.has("cancelled"):
			(cb["cancelled"] as Callable).call()
		return
	var ttype := str(request.get("task_type", "text2image"))
	var model := str(request.get("model", MODELS[0]))
	if model == "":
		model = MODELS[0]
	var t0 := Time.get_ticks_msec()
	if ttype == "image_to_3d":
		var glb_path := str(request.get("output_path", "res://build/stage_studio/exports/vector3d/ai_results/mock.glb"))
		if glb_path.get_extension().to_lower() != "glb":
			glb_path = glb_path.get_basename() + ".glb"
		var abs_glb := ProjectSettings.globalize_path(glb_path)
		DirAccess.make_dir_recursive_absolute(abs_glb.get_base_dir())
		var glb_bytes := _build_cube_glb()
		var gf := FileAccess.open(abs_glb, FileAccess.WRITE)
		if gf == null:
			if cb.has("failed"):
				(cb["failed"] as Callable).call("io", "模拟 3D 占位模型写入失败：%s。请检查目录权限或磁盘空间。" % glb_path)
			return
		gf.store_buffer(glb_bytes)
		gf.close()
		if cb.has("progress"):
			(cb["progress"] as Callable).call(1.0, "模拟占位模型已写入：" + glb_path.get_file())
		if cb.has("done"):
			(cb["done"] as Callable).call({
				"ok": true, "model_path": glb_path, "image_path": "", "text": "", "provider": ID, "model": model, "task_type": ttype,
				"simulated": true, "vertices": 24, "faces": 12, "size_bytes": glb_bytes.size(),
				"elapsed_ms": Time.get_ticks_msec() - t0,
				"note": "本地模拟图生 3D 产出（占位方块 GLB，不联网；仅用于验证调用层 → 3D 资产登记流程）",
			})
		return
	if ttype == "prompt_polish":
		var text := _polish_text(str(request.get("prompt", "")), request)
		if cb.has("done"):
			(cb["done"] as Callable).call({
				"ok": true, "text": text, "provider": ID, "model": model, "task_type": ttype,
				"simulated": true, "elapsed_ms": Time.get_ticks_msec() - t0,
				"note": "本地模拟润色结果（未调用真实模型）",
			})
		return
	var out_path := str(request.get("output_path", "res://build/stage_studio/exports/prompts/ai_results/mock.png"))
	var abs_out := ProjectSettings.globalize_path(out_path)
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img := _paint(request, 512)
	if img == null:
		if cb.has("failed"):
			(cb["failed"] as Callable).call("mock_paint", "模拟适配器生成图像失败，请检查输出目录是否可写：" + out_path)
		return
	var err := img.save_png(abs_out)
	if err != OK:
		if cb.has("failed"):
			(cb["failed"] as Callable).call("io", "模拟结果图写入失败（错误码 %d）：%s。请检查目录权限或磁盘空间。" % [err, out_path])
		return
	if cb.has("progress"):
		(cb["progress"] as Callable).call(1.0, "模拟结果已写入：" + out_path.get_file())
	if cb.has("done"):
		(cb["done"] as Callable).call({
			"ok": true, "image_path": out_path, "text": "", "provider": ID, "model": model, "task_type": ttype,
			"simulated": true, "width": img.get_width(), "height": img.get_height(),
			"elapsed_ms": Time.get_ticks_msec() - t0,
			"note": "本地模拟器产出（不联网，仅用于验证 B1 调用层 → B2 回填层闭环）",
		})


func _polish_text(prompt: String, request: Dictionary) -> String:
	var p := prompt.strip_edges()
	var neg := str(request.get("negative_prompt", "")).strip_edges()
	var out := "【本地模拟润色 · 非真实模型】\n" + p
	if out.find("国风") < 0:
		out += "，国风 2.5D 厚涂质感，层次清晰，构图居中，柔和电影光"
	if out.find("transparent") < 0 and out.find("透明") < 0:
		out += "，需要抠图时使用透明背景 PNG"
	if neg != "":
		out += "\n\n负向约束：" + neg
	return out


func _paint(request: Dictionary, size: int) -> Image:
	var prompt := str(request.get("prompt", ""))
	var ttype := str(request.get("task_type", "text2image"))
	var img: Image = null
	# 图生图：有可读参考图时在参考图上叠加色偏与笔触网格，直观区分输入/输出
	if ttype == "image2image":
		var refs: Array = request.get("reference_images", [])
		if not refs.is_empty():
			var ref_path := str(refs[0])
			var abs_ref := ref_path if ref_path.begins_with("/") or (ref_path.length() > 2 and ref_path[1] == ":") else ProjectSettings.globalize_path(ref_path)
			if FileAccess.file_exists(abs_ref):
				var src := Image.new()
				if src.load(abs_ref) == OK and not src.is_empty():
					var copy := Image.new()
					copy.copy_from(src)
					copy.convert(Image.FORMAT_RGBA8)
					if copy.get_width() != size or copy.get_height() != size:
						copy.resize(size, size, Image.INTERPOLATE_BILINEAR)
					img = copy
	if img == null:
		img = Image.create(size, size, false, Image.FORMAT_RGBA8)
		var h := float(prompt.hash() & 0x7fffffff) / float(0x7fffffff)
		var c1 := Color.from_hsv(h, 0.32, 0.30, 1.0)
		var c2 := Color.from_hsv(fposmod(h + 0.12, 1.0), 0.46, 0.72, 1.0)
		var c3 := Color.from_hsv(fposmod(h + 0.55, 1.0), 0.30, 0.18, 1.0)
		for y in range(size):
			var fy := float(y) / float(size - 1)
			for x in range(size):
				var fx := float(x) / float(size - 1)
				var ridge := 0.58 + 0.10 * sin(fx * 6.2831 + h * 5.0) * (0.6 + 0.4 * fx)
				var col := c1.lerp(c2, clampf(fy * 0.95, 0.0, 1.0))
				if fy > ridge:
					col = c3.lerp(c2, clampf((fy - ridge) * 1.8, 0.0, 1.0) * 0.45)
				# 轻微宣纸颗粒
				var grain := 0.965 + 0.035 * sin(float((x * 13 + y * 7) % 17))
				col = Color(col.r * grain, col.g * grain, col.b * grain, 1.0)
				img.set_pixel(x, y, col)
		# 远处灯笼/光点
		var dots := 10
		for i in range(dots):
			var dx := int((0.12 + 0.76 * fmod(float(i) * 0.618 + h, 1.0)) * size)
			var dy := int((0.16 + 0.38 * fmod(float(i) * 0.377 + h * 2.0, 1.0)) * size)
			var col2 := Color(1.0, 0.78, 0.42, 1.0)
			for oy in range(-5, 6):
				for ox in range(-5, 6):
					if ox * ox + oy * oy <= 25:
						var px := clampi(dx + ox, 0, size - 1)
						var py := clampi(dy + oy, 0, size - 1)
						var old := img.get_pixel(px, py)
						img.set_pixel(px, py, old.lerp(col2, 0.55))
	# 模拟器水印：底部 6 条斜纹，明确不是真实 AI 产出
	var stripe_h := 18
	for y in range(size - stripe_h, size):
		for x in range(size):
			if ((x + y) / 12) % 2 == 0:
				var old2 := img.get_pixel(x, y)
				img.set_pixel(x, y, old2.lerp(Color(0.95, 0.80, 0.35, 1.0), 0.6))
	return img


## 生成一个合法的极简 GLB 占位方块（24 顶点 / 36 索引 / 12 三角面），用于图生 3D 模拟闭环。
func _build_cube_glb() -> PackedByteArray:
	var faces := [
		{"n": Vector3(1, 0, 0), "v": [Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1)]},
		{"n": Vector3(-1, 0, 0), "v": [Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(-1, 1, 1), Vector3(-1, -1, 1)]},
		{"n": Vector3(0, 1, 0), "v": [Vector3(-1, 1, -1), Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1)]},
		{"n": Vector3(0, -1, 0), "v": [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1)]},
		{"n": Vector3(0, 0, 1), "v": [Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]},
		{"n": Vector3(0, 0, -1), "v": [Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, -1, -1)]},
	]
	var pos_bytes := PackedByteArray()
	pos_bytes.resize(24 * 12)
	var norm_bytes := PackedByteArray()
	norm_bytes.resize(24 * 12)
	var idx_bytes := PackedByteArray()
	idx_bytes.resize(36 * 2)
	var vi := 0
	var ii := 0
	for f in faces:
		var n: Vector3 = f["n"]
		var verts: Array = f["v"]
		for c in verts:
			var p: Vector3 = c
			pos_bytes.encode_float(vi * 12 + 0, p.x)
			pos_bytes.encode_float(vi * 12 + 4, p.y)
			pos_bytes.encode_float(vi * 12 + 8, p.z)
			norm_bytes.encode_float(vi * 12 + 0, n.x)
			norm_bytes.encode_float(vi * 12 + 4, n.y)
			norm_bytes.encode_float(vi * 12 + 8, n.z)
			vi += 1
		var base := vi - 4
		for k in [0, 1, 2, 0, 2, 3]:
			idx_bytes.encode_u16(ii * 2, base + int(k))
			ii += 1
	var bin_bytes := PackedByteArray()
	bin_bytes.append_array(pos_bytes)
	bin_bytes.append_array(norm_bytes)
	bin_bytes.append_array(idx_bytes)
	while bin_bytes.size() % 4 != 0:
		bin_bytes.append(0)
	var doc := {
		"asset": {"version": "2.0", "generator": "CharacterStudio 2.6 mock image_to_3d (placeholder cube)"},
		"scene": 0,
		"scenes": [{"nodes": [0]}],
		"nodes": [{"name": "MockCube_Simulated", "mesh": 0}],
		"meshes": [{"name": "MockCubeMesh", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1}, "indices": 2, "material": 0}]}],
		"materials": [{"name": "MockWood", "doubleSided": true, "pbrMetallicRoughness": {"baseColorFactor": [0.72, 0.55, 0.32, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.85}}],
		"buffers": [{"byteLength": bin_bytes.size()}],
		"bufferViews": [
			{"buffer": 0, "byteOffset": 0, "byteLength": pos_bytes.size(), "target": 34962},
			{"buffer": 0, "byteOffset": pos_bytes.size(), "byteLength": norm_bytes.size(), "target": 34962},
			{"buffer": 0, "byteOffset": pos_bytes.size() + norm_bytes.size(), "byteLength": idx_bytes.size(), "target": 34963},
		],
		"accessors": [
			{"bufferView": 0, "byteOffset": 0, "componentType": 5126, "count": 24, "type": "VEC3", "min": [-1.0, -1.0, -1.0], "max": [1.0, 1.0, 1.0]},
			{"bufferView": 1, "byteOffset": 0, "componentType": 5126, "count": 24, "type": "VEC3"},
			{"bufferView": 2, "byteOffset": 0, "componentType": 5123, "count": 36, "type": "SCALAR"},
		],
	}
	var json_bytes := JSON.stringify(doc).to_utf8_buffer()
	while json_bytes.size() % 4 != 0:
		json_bytes.append(0x20)
	var total := 12 + 8 + json_bytes.size() + 8 + bin_bytes.size()
	var out := PackedByteArray()
	out.resize(12)
	out.encode_u32(0, 0x46546C67) # "glTF"
	out.encode_u32(4, 2)
	out.encode_u32(8, total)
	out.append_array(_u32_le(json_bytes.size()))
	out.append_array(_u32_le(0x4E4F534A)) # "JSON"
	out.append_array(json_bytes)
	out.append_array(_u32_le(bin_bytes.size()))
	out.append_array(_u32_le(0x004E4942)) # "BIN\0"
	out.append_array(bin_bytes)
	return out


func _u32_le(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_u32(0, v & 0xFFFFFFFF)
	return b