@tool
extends RefCounted
class_name CsVectorViewExporter
## CharacterStudio v2.6 · 矢量设定稿 → 3D 输入图导出（view_exporter.gd）
## 从 1600×800 标准四格 SVG 裁出各视角 PNG（默认 2× 即每格 800×1600、白底），并写入 clean_sheet.png 供回看。

const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const VectorTemplate := preload("res://addons/character_studio/vector3d/vector_template.gd")
const VectorCheck := preload("res://addons/character_studio/vector3d/vector_check.gd")

const EXPORT_SCALE := 2.0


static func export_views(svg_text: String, asset_type: String, out_dir: String, options: Dictionary = {}) -> Dictionary:
	var at := asset_type if VectorTemplate.REQUIRED_VIEWS.has(asset_type) else "character"
	var chk: Dictionary = VectorCheck.check_svg(svg_text, at)
	if not bool(chk.get("ok", false)):
		var errs: Array = chk.get("errors", [])
		return {
			"ok": false, "error": str(errs[0]) if not errs.is_empty() else "SVG 检查未通过",
			"errors": errs, "warnings": chk.get("warnings", []), "check": chk, "files": {},
		}
	var warnings: Array = (chk.get("warnings", []) as Array).duplicate()
	var clean := VectorCheck.strip_guide_layer(VectorCheck.strip_comments(svg_text))
	var scale := float(options.get("scale", EXPORT_SCALE))
	if scale < 0.25 or scale > 4.0:
		return {"ok": false, "error": "导出倍率必须在 0.25–4.0 之间（当前 %s）" % str(scale), "errors": ["导出倍率越界"], "warnings": warnings, "check": chk, "files": {}}
	var transparent := bool(options.get("transparent", false))
	var img := Image.new()
	var err := img.load_svg_from_buffer(clean.to_utf8_buffer(), scale)
	if err != OK or img.is_empty() or img.get_width() <= 0 or img.get_height() <= 0:
		return {"ok": false, "error": "SVG 渲染失败（错误码 %d）。下一步：检查 SVG 是否包含 Godot 不支持的滤镜/蒙版，或重新用模板导出。" % err, "errors": ["SVG 渲染失败"], "warnings": warnings, "check": chk, "files": {}}
	img.convert(Image.FORMAT_RGBA8)
	var exp_w := int(round(VectorTemplate.SHEET_W * scale))
	var exp_h := int(round(VectorTemplate.SHEET_H * scale))
	if img.get_width() != exp_w or img.get_height() != exp_h:
		img.resize(exp_w, exp_h, Image.INTERPOLATE_LANCZOS)
	var sheet := img
	if not transparent:
		sheet = Image.create(exp_w, exp_h, false, Image.FORMAT_RGBA8)
		sheet.fill(Color(1.0, 1.0, 1.0, 1.0))
		sheet.blend_rect(img, Rect2i(0, 0, exp_w, exp_h), Vector2i.ZERO)
	var panel_w := int(round(VectorTemplate.VIEW_W * scale))
	var panel_h := int(round(VectorTemplate.VIEW_H * scale))
	DirAccess.make_dir_recursive_absolute(CsPaths.abs_path(out_dir))
	var files: Dictionary = {}
	var written: Array[String] = []
	var skipped: Array[String] = []
	var views: Dictionary = chk.get("views", {})
	for i in range(VectorTemplate.VIEW_ORDER.size()):
		var v: String = VectorTemplate.VIEW_ORDER[i]
		var has_content := bool((views.get(v, {}) as Dictionary).get("has_content", false))
		if not has_content:
			skipped.append(v)
			continue
		var crop := sheet.get_region(Rect2i(i * panel_w, 0, panel_w, panel_h))
		var res_path := out_dir.path_join("%s.png" % v)
		var abs_out := CsPaths.abs_path(res_path)
		DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
		var se := crop.save_png(abs_out)
		if se != OK:
			return {"ok": false, "error": "写入 %s 失败（错误码 %d）。下一步：检查输出目录是否可写。" % [res_path, se], "errors": ["PNG 写入失败"], "warnings": warnings, "check": chk, "files": files}
		files[v] = res_path
		written.append(v)
	# 干净整版预览（1×，方便回看和给外部工具当参考）
	var clean_sheet := ""
	var img1 := Image.new()
	if img1.load_svg_from_buffer(clean.to_utf8_buffer(), 1.0) == OK and not img1.is_empty():
		img1.convert(Image.FORMAT_RGBA8)
		var flat1 := Image.create(img1.get_width(), img1.get_height(), false, Image.FORMAT_RGBA8)
		flat1.fill(Color(1.0, 1.0, 1.0, 1.0))
		flat1.blend_rect(img1, Rect2i(0, 0, img1.get_width(), img1.get_height()), Vector2i.ZERO)
		var cs_res := out_dir.path_join("clean_sheet.png")
		if flat1.save_png(CsPaths.abs_path(cs_res)) == OK:
			clean_sheet = cs_res
	return {
		"ok": true, "files": files, "written": written, "skipped": skipped,
		"width": panel_w, "height": panel_h, "scale": scale, "clean_sheet": clean_sheet,
		"errors": [], "warnings": warnings, "check": chk, "summary": "已导出 %d 张 3D 输入图（%d×%d，%s底）：%s" % [written.size(), panel_w, panel_h, "透明" if transparent else "白", "、".join(written)],
	}


static func export_from_file(svg_path: String, asset_type: String, out_dir: String, options: Dictionary = {}) -> Dictionary:
	var p := CsPaths.abs_path(svg_path)
	if not FileAccess.file_exists(p):
		return {"ok": false, "error": "找不到设定稿文件：%s" % svg_path, "errors": ["找不到设定稿文件"], "warnings": [], "files": {}}
	return export_views(FileAccess.get_file_as_string(p), asset_type, out_dir, options)