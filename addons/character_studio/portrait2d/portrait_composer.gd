extends RefCounted
## CharacterStudio v3.1 · 2D 立绘分层合成 / 眨眼口型预览 / 分层包导出（试点最小链路）
## 输入：PortraitSpec 分层 PNG 包；输出：合成 Image 或分层包目录（portrait.json + layers + preview + credits）。

const PortraitSpec := preload("res://addons/character_studio/portrait2d/portrait_spec.gd")


static func _abs_join(base_dir: String, rel: String) -> String:
	if rel.begins_with("res://") or rel.begins_with("user://"):
		return ProjectSettings.globalize_path(rel)
	if rel.is_absolute_path():
		return rel
	if base_dir.begins_with("res://") or base_dir.begins_with("user://"):
		return ProjectSettings.globalize_path(base_dir.path_join(rel))
	return base_dir.path_join(rel)


static func compose(spec: Dictionary, base_dir: String, expression: String = "neutral", mouth: String = "closed", blink: bool = false, overrides: Dictionary = {}, allow_fallback_image: bool = true) -> Dictionary:
	## 按当前表情/口型/眨眼合成一张透明底立绘。缺层跳过并记录；无任何图层时回退 fallback_image。
	## 返回 {ok, image, drawn_layers, skipped_layers, missing_refs, used_fallback, warnings}
	var cv: Array = spec.get("canvas", [768, 960]) if spec.get("canvas", []) is Array and (spec.get("canvas", []) as Array).size() >= 2 else [768, 960]
	var canvas := Image.create(maxi(1, int(cv[0])), maxi(1, int(cv[1])), false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0, 0, 0, 0))
	var state := PortraitSpec.resolve_state(spec, expression, mouth, blink, overrides)
	var ordered := PortraitSpec.ordered_visible_layers(spec, state)
	var drawn: Array = []
	var skipped: Array = []
	var warnings: Array = []
	for l in ordered:
		var ld: Dictionary = l as Dictionary
		var lid := String(ld.get("id", ""))
		var fpath := _abs_join(base_dir, String(ld.get("file", "")))
		if not FileAccess.file_exists(fpath):
			skipped.append(lid)
			warnings.append("缺层：%s（%s）" % [lid, String(ld.get("file", ""))])
			continue
		var img := Image.load_from_file(fpath)
		if img == null or img.is_empty():
			skipped.append(lid)
			warnings.append("图层无法解码：%s" % lid)
			continue
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		if img.get_size() != canvas.get_size():
			# 只有显式声明整画布适配（fit_canvas=true）才缩放；否则按原始尺寸 + offset 摆放，避免眼睛/嘴等小图层被拉满整张画布
			if bool(ld.get("fit_canvas", false)):
				img.resize(canvas.get_width(), canvas.get_height(), Image.INTERPOLATE_LANCZOS)
		var off_v: Variant = ld.get("offset", [0, 0])
		var ox := int((off_v as Array)[0]) if (off_v is Array and (off_v as Array).size() >= 2) else 0
		var oy := int((off_v as Array)[1]) if (off_v is Array and (off_v as Array).size() >= 2) else 0
		var opacity := clampf(float(ld.get("opacity", 1.0)), 0.0, 1.0)
		if opacity < 0.999:
			for yy in range(img.get_height()):
				for xx in range(img.get_width()):
					var c := img.get_pixel(xx, yy)
					if c.a > 0.0:
						img.set_pixel(xx, yy, Color(c.r, c.g, c.b, c.a * opacity))
		_blend_clipped(canvas, img, ox, oy)
		drawn.append(lid)
	if drawn.is_empty() and allow_fallback_image:
		var fb := String(spec.get("fallback_image", ""))
		if fb != "":
			var fb_abs := _abs_join(base_dir, fb)
			if FileAccess.file_exists(fb_abs):
				var fimg := Image.load_from_file(fb_abs)
				if fimg != null and not fimg.is_empty():
					if fimg.get_format() != Image.FORMAT_RGBA8:
						fimg.convert(Image.FORMAT_RGBA8)
					canvas = fimg
					return {"ok": true, "image": canvas, "drawn_layers": [], "skipped_layers": skipped, "missing_refs": state.get("missing_refs", []), "used_fallback": true, "fallback_image": fb, "warnings": warnings}
			warnings.append("回退立绘也不存在：%s" % fb)
		return {"ok": false, "image": canvas, "error": "没有可合成的立绘图层（缺层 %s）" % str(skipped), "drawn_layers": [], "skipped_layers": skipped, "missing_refs": state.get("missing_refs", []), "used_fallback": false, "warnings": warnings}
	return {"ok": true, "image": canvas, "drawn_layers": drawn, "skipped_layers": skipped, "missing_refs": state.get("missing_refs", []), "used_fallback": false, "warnings": warnings}


static func _blend_clipped(dst: Image, src: Image, ox: int, oy: int) -> void:
	# 简单逐像素 source-over，支持偏移与越界裁剪
	var sw := src.get_width(); var sh := src.get_height()
	var dw := dst.get_width(); var dh := dst.get_height()
	for sy in range(sh):
		var dy := oy + sy
		if dy < 0 or dy >= dh:
			continue
		for sx in range(sw):
			var dx := ox + sx
			if dx < 0 or dx >= dw:
				continue
			var s := src.get_pixel(sx, sy)
			if s.a <= 0.002:
				continue
			var d := dst.get_pixel(dx, dy)
			var oa: float = s.a + d.a * (1.0 - s.a)
			if oa <= 0.0001:
				continue
			var r: float = (s.r * s.a + d.r * d.a * (1.0 - s.a)) / oa
			var g: float = (s.g * s.a + d.g * d.a * (1.0 - s.a)) / oa
			var b: float = (s.b * s.a + d.b * d.a * (1.0 - s.a)) / oa
			dst.set_pixel(dx, dy, Color(r, g, b, oa))


static func blink_sequence(spec: Dictionary, base_dir: String, expression: String = "neutral", mouth: String = "closed", pattern: Array = [false, false, false, true, false]) -> Array:
	## 生成一组眨眼帧（默认 5 帧：睁睁睁闭睁），每项为 {ok, image, blink, drawn_layers}
	var out: Array = []
	for b in pattern:
		var r := compose(spec, base_dir, expression, mouth, bool(b))
		r["blink"] = bool(b)
		out.append(r)
	return out


static func mouth_sequence(spec: Dictionary, base_dir: String, expression: String = "neutral", sequence: Array = ["closed", "A", "I", "U", "E", "O"]) -> Array:
	var out: Array = []
	for m in sequence:
		var r := compose(spec, base_dir, expression, String(m), false)
		r["mouth"] = String(m)
		out.append(r)
	return out


static func build_credits(spec: Dictionary) -> String:
	var lines: Array[String] = ["CharacterStudio 2D 立绘分层包许可清单", "================================", ""]
	lines.append("角色 ID：%s" % String(spec.get("character_id", "")))
	lines.append("作者：%s" % String(spec.get("author", "")))
	lines.append("来源：%s" % String(spec.get("source", "")))
	lines.append("许可：%s" % (String(spec.get("license", "")) if String(spec.get("license", "")) != "" else "local_only"))
	lines.append("说明：分层 PNG 由人工/AI/外部工具制作，本包只做协议与合成；默认纯本地，不上传。")
	return "\n".join(lines) + "\n"


static func export_package(spec: Dictionary, base_dir: String, out_dir: String, strict_files: bool = false) -> Dictionary:
	## 导出可移植分层包：out_dir/portrait.json + layers/*.png（复制存在文件）+ preview.png + credits.txt + manifest.json
	var v := PortraitSpec.validate(spec, base_dir)
	if not bool(v.get("ok", false)):
		return {"ok": false, "error": "PortraitSpec 校验失败：%s" % str(v.get("blocks", [])), "files": []}
	var norm: Dictionary = v["normalized"]
	var out_abs := ProjectSettings.globalize_path(out_dir) if (out_dir.begins_with("res://") or out_dir.begins_with("user://")) else out_dir
	DirAccess.make_dir_recursive_absolute(out_abs.path_join("layers"))
	var copied: Array = []
	var missing: Array = []
	var files: Array = []
	for l in (norm["layers"] as Array):
		var ld: Dictionary = l as Dictionary
		var src := _abs_join(base_dir, String(ld["file"]))
		if FileAccess.file_exists(src):
			var dst_rel := "layers/%s.png" % String(ld["id"])
			var dst_abs := out_abs.path_join(dst_rel)
			if DirAccess.copy_absolute(src, dst_abs) == OK:
				copied.append(dst_rel)
				files.append(out_dir.path_join(dst_rel))
				ld["file"] = dst_rel
			else:
				missing.append(String(ld["id"]))
		else:
			missing.append(String(ld["id"]))
		if strict_files and not FileAccess.file_exists(src):
			return {"ok": false, "error": "严格模式缺图层 %s" % String(ld["id"]), "files": []}
	# 回退图一并复制进包，保证包搬到别处后仍可回退
	var fb_rel := String(norm.get("fallback_image", ""))
	if fb_rel != "":
		var fb_src := _abs_join(base_dir, fb_rel)
		if FileAccess.file_exists(fb_src):
			var fb_ext := fb_rel.get_extension().to_lower()
			if fb_ext == "":
				fb_ext = "png"
			var fb_dst_rel := "fallback.%s" % fb_ext
			if DirAccess.copy_absolute(fb_src, out_abs.path_join(fb_dst_rel)) == OK:
				norm["fallback_image"] = fb_dst_rel
				files.append(out_dir.path_join(fb_dst_rel))
			else:
				missing.append("fallback_image")
		else:
			missing.append("fallback_image")
			if strict_files:
				return {"ok": false, "error": "严格模式缺回退图 %s" % fb_rel, "files": []}
	# 写回新 portrait.json
	var f := FileAccess.open(out_abs.path_join("portrait.json"), FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "写不了 portrait.json", "files": []}
	f.store_string(JSON.stringify(norm, "  ", true, true) + "\n")
	f.close()
	files.append(out_dir.path_join("portrait.json"))
	# 预览（默认表情，允许缺层回退）
	var comp := compose(norm, out_dir, "neutral", "closed", false)
	var prev_path := out_dir.path_join("preview.png")
	var preview_saved := false
	if bool(comp.get("ok", false)):
		if (comp["image"] as Image).save_png(out_abs.path_join("preview.png")) == OK:
			preview_saved = true
			files.append(prev_path)
	var cf := FileAccess.open(out_abs.path_join("credits.txt"), FileAccess.WRITE)
	if cf != null:
		cf.store_string(build_credits(norm))
		cf.close()
		files.append(out_dir.path_join("credits.txt"))
	var manifest := {
		"contract_version": PortraitSpec.CONTRACT_VERSION, "character_id": String(norm.get("character_id", "")),
		"canvas": norm.get("canvas", []), "anchor": norm.get("anchor", []),
		"layer_count": (norm["layers"] as Array).size(), "copied_layers": copied, "missing_layers": missing,
		"preview_ok": bool(comp.get("ok", false)), "preview_saved": preview_saved, "used_fallback": bool(comp.get("used_fallback", false)),
		"warnings": (v.get("warnings", []) as Array) + (comp.get("warnings", []) as Array),
		"license": String(norm.get("license", "")), "engine": String(norm.get("engine", "layered_png")),
	}
	var mf := FileAccess.open(out_abs.path_join("manifest.json"), FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(manifest, "  ", true, true) + "\n")
		mf.close()
		files.append(out_dir.path_join("manifest.json"))
	return {"ok": true, "dir": out_dir, "files": files, "copied_layers": copied, "missing_layers": missing, "preview_ok": bool(comp.get("ok", false)), "manifest": manifest}