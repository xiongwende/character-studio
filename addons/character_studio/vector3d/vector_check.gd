@tool
extends RefCounted
class_name CsVectorCheck
## CharacterStudio v2.6 · SVG 矢量设定稿检查（vector_check.gd）
## 检查项：画布 1600×800、四格 view_* 分组、必画视角非空、不能嵌位图、不能有未转曲文字、渐变/滤镜仅提示。

const VectorTemplate := preload("res://addons/character_studio/vector3d/vector_template.gd")


static func strip_comments(svg: String) -> String:
	var re := RegEx.new()
	re.compile("(?s)<!--.*?-->")
	return re.sub(svg, "", true)


## 剥离模板 guide 层（只放辅助线/说明），返回只含用户画稿的 SVG。
static func strip_guide_layer(svg: String) -> String:
	var out := svg
	for _i in range(8):
		var g: Dictionary = _extract_group_info(out, "guide")
		if not bool(g.get("found", false)):
			break
		var a := int(g.get("start", -1))
		var b := int(g.get("end", -1))
		if a < 0 or b <= a:
			break
		out = out.substr(0, a) + out.substr(b)
	return out


## 提取 <g id="..."> 的内部内容与整段位置。返回 {found, inner, start, end}。
static func _extract_group_info(svg: String, group_id: String) -> Dictionary:
	var re_open := RegEx.new()
	re_open.compile("<g\\b[^>]*\\bid\\s*=\\s*[\"']" + group_id + "[\"'][^>]*>")
	var m := re_open.search(svg)
	if m == null:
		return {"found": false, "inner": "", "start": -1, "end": -1}
	var _tag := m.get_string(0)
	var content_start := m.get_end()
	# 自闭合 <g .../>
	if _tag.strip_edges().ends_with("/>"):
		return {"found": true, "inner": "", "start": m.get_start(), "end": m.get_end()}
	var tag_re := RegEx.new()
	tag_re.compile("<g\\b[^>]*>|</g\\s*>")
	var depth := 1
	var pos := content_start
	while depth > 0:
		var nm := tag_re.search(svg, pos)
		if nm == null:
			return {"found": false, "inner": "", "start": -1, "end": -1}
		var s := nm.get_string(0)
		if s.begins_with("</g"):
			depth -= 1
		elif not s.strip_edges().ends_with("/>"):
			depth += 1
		if depth == 0:
			return {"found": true, "inner": svg.substr(content_start, nm.get_start() - content_start), "start": m.get_start(), "end": nm.get_end()}
		pos = nm.get_end()
	return {"found": false, "inner": "", "start": -1, "end": -1}


static func extract_view_inner(svg: String, view: String) -> Dictionary:
	return _extract_group_info(svg, VectorTemplate.view_group_id(view))


static func _count_matches(text: String, pattern: String) -> int:
	var re := RegEx.new()
	re.compile(pattern)
	var all := re.search_all(text)
	return all.size()


static func _parse_viewbox(svg: String) -> Array:
	var re := RegEx.new()
	re.compile("viewBox\\s*=\\s*[\"']\\s*([\\-\\d\\.]+)[\\s,]+([\\-\\d\\.]+)[\\s,]+([\\-\\d\\.]+)[\\s,]+([\\-\\d\\.]+)")
	var m := re.search(svg)
	if m == null:
		return []
	return [float(m.get_string(1)), float(m.get_string(2)), float(m.get_string(3)), float(m.get_string(4))]


## 检查 SVG 文本，返回 {ok, errors, warnings, views, viewbox, asset_type, summary}。
static func check_svg(svg_text: String, asset_type: String = "character") -> Dictionary:
	var at := asset_type if VectorTemplate.REQUIRED_VIEWS.has(asset_type) else "character"
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var svg := svg_text if svg_text != null else ""
	var clean := strip_guide_layer(strip_comments(svg))
	var views: Dictionary = {}
	var total_drawables := 0
	if svg.strip_edges() == "":
		errors.append("SVG 内容为空。下一步：用插件生成空白模板，或导入一张有效的 SVG 设定稿。")
		return {"ok": false, "errors": errors, "warnings": warnings, "views": views, "viewbox": [], "asset_type": at, "summary": errors[0]}
	# 根元素与画布
	var re_root := RegEx.new()
	re_root.compile("<svg\\b")
	if re_root.search(svg) == null:
		errors.append("文件里找不到 <svg> 根元素，可能不是 SVG 文件。下一步：确认文件扩展名为 .svg 且用矢量软件导出为普通 SVG。")
	var vb := _parse_viewbox(svg)
	var vb_ok := vb.size() == 4 and absf(float(vb[0])) < 0.6 and absf(float(vb[1])) < 0.6 and absf(float(vb[2]) - VectorTemplate.SHEET_W) < 0.6 and absf(float(vb[3]) - VectorTemplate.SHEET_H) < 0.6
	if vb.is_empty():
		errors.append("SVG 缺少 viewBox，无法确认画布尺寸。下一步：请用插件生成的标准模板（1600×800）来画，不要改变画布大小。")
	elif not vb_ok:
		errors.append("画布尺寸不对：当前 viewBox 是 %s，模板要求 1600×800。下一步：在矢量软件里把画布改回模板大小，或重新用插件生成空白模板把画稿搬进去。" % str(vb))
	# 禁止项
	if _count_matches(clean, "<image\\b") > 0 or _count_matches(clean, "href\\s*=\\s*[\"']data:image") > 0:
		errors.append("SVG 里嵌入了位图（<image> 或 data:image）。下一步：删掉位图，只保留矢量路径/色块；位图会破坏比例和干净轮廓。")
	if _count_matches(clean, "<text\\b|<tspan\\b|<foreignObject\\b") > 0:
		errors.append("SVG 里还有未转曲的文字。下一步：在矢量软件里执行「文字 → 转轮廓 / 转曲 / Object to Path」后再导出；3D 模型不认字体。")
	if _count_matches(clean, "<filter\\b") > 0 or _count_matches(clean, "Gradient\\b") > 0:
		warnings.append("检测到渐变或滤镜：建议 3D 输入图用纯色平涂（4–6 个主色），细密渐变/发光容易在生成 3D 时糊成脏面。")
	# 四格检查
	for v in VectorTemplate.VIEW_ORDER:
		var info: Dictionary = _extract_group_info(clean, VectorTemplate.view_group_id(v))
		var found := bool(info.get("found", false))
		var inner := str(info.get("inner", ""))
		var drawables := _count_matches(strip_comments(inner), "<(path|rect|circle|ellipse|line|polyline|polygon|use)\\b")
		total_drawables += drawables
		views[v] = {"present": found, "has_content": found and drawables > 0, "drawable_count": drawables}
	var req := VectorTemplate.required_views(at)
	for rv in req:
		var vi: Dictionary = views.get(rv, {})
		if not bool(vi.get("present", false)):
			errors.append("缺少必画视角分组 id=\"%s\"（%s）。下一步：请用插件生成的标准模板来画，或把对应图形放回这个分组。" % [VectorTemplate.view_group_id(str(rv)), VectorTemplate.view_label(str(rv))])
		elif not bool(vi.get("has_content", false)):
			errors.append("必画视角「%s」还是空的。下一步：在模板的 id=\"%s\" 分组里画出这个视角（同一比例，脚/底边踩地面线 y=720）。" % [VectorTemplate.view_label(str(rv)), VectorTemplate.view_group_id(str(rv))])
	var opt := VectorTemplate.optional_views(at)
	for ov in opt:
		var vi2: Dictionary = views.get(ov, {})
		if not bool(vi2.get("has_content", false)):
			warnings.append("可选视角「%s」为空：不画也能导出，但 3D 模型该方向只能靠 AI 推断，效果可能不稳。" % VectorTemplate.view_label(str(ov)))
	if total_drawables == 0 and errors.is_empty():
		errors.append("四格里没有任何矢量图形。下一步：在模板的 view_front / view_side / view_back / view_top 分组里作画。")
	var ok := errors.is_empty()
	var summary := "检查通过：%d 个视角可用" % _count_content_views(views)
	if not ok:
		summary = "发现 %d 个问题：%s" % [errors.size(), errors[0]]
	elif not warnings.is_empty():
		summary += "；%d 条提醒" % warnings.size()
	return {"ok": ok, "errors": errors, "warnings": warnings, "views": views, "viewbox": vb, "asset_type": at, "summary": summary}


static func _count_content_views(views: Dictionary) -> int:
	var n := 0
	for k in views.keys():
		if bool((views[k] as Dictionary).get("has_content", false)):
			n += 1
	return n


static func check_svg_file(path: String, asset_type: String = "character") -> Dictionary:
	var p := path
	if not (p.begins_with("/") or (p.length() > 2 and p[1] == ":")):
		p = ProjectSettings.globalize_path(p)
	if not FileAccess.file_exists(p):
		return {"ok": false, "errors": ["找不到 SVG 文件：%s" % path], "warnings": [], "views": {}, "viewbox": [], "asset_type": asset_type, "summary": "找不到 SVG 文件"}
	var txt := FileAccess.get_file_as_string(p)
	return check_svg(txt, asset_type)