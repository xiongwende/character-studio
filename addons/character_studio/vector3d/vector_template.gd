@tool
extends RefCounted
class_name CsVectorTemplate
## CharacterStudio v2.6 · 标准矢量三视图模板（vector_template.gd）
## 画布固定 1600×800，四格各 400×800：正面 / 侧面 / 背面 / 顶面。
## guide 层只放辅助线与说明，导出 3D 输入图前会自动剥离；用户画稿请放进 view_front / view_side / view_back / view_top。

const TEMPLATE_VERSION := "vector_tpl_v1"
const SHEET_W := 1600.0
const SHEET_H := 800.0
const VIEW_W := 400.0
const VIEW_H := 800.0
const GROUND_Y := 720.0
const VIEW_ORDER: Array[String] = ["front", "side", "back", "top"]
const VIEW_LABELS := {"front": "正面 FRONT", "side": "侧面 SIDE", "back": "背面 BACK", "top": "顶面 TOP"}
const REQUIRED_VIEWS := {
	"character": ["front", "side", "back"],
	"object": ["front", "side", "top"],
}
const OPTIONAL_VIEWS := {
	"character": ["top"],
	"object": ["back"],
}


static func view_group_id(view: String) -> String:
	return "view_" + view


static func view_label(view: String) -> String:
	return str(VIEW_LABELS.get(view, view))


static func required_views(asset_type: String) -> Array:
	return (REQUIRED_VIEWS.get(asset_type, REQUIRED_VIEWS["character"]) as Array).duplicate()


static func optional_views(asset_type: String) -> Array:
	return (OPTIONAL_VIEWS.get(asset_type, OPTIONAL_VIEWS["character"]) as Array).duplicate()


static func _xml_escape(text: String) -> String:
	return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")


## 生成空白标准模板 SVG。asset_type: character / object。
static func build_template_svg(asset_type: String = "character", asset_name: String = "") -> String:
	var at := asset_type if REQUIRED_VIEWS.has(asset_type) else "character"
	var title := asset_name.strip_edges()
	if title == "":
		title = "未命名人物" if at == "character" else "未命名物件"
	var req := required_views(at)
	var opt := optional_views(at)
	var req_txt := ""
	for v in req:
		req_txt += ("、" if req_txt != "" else "") + view_label(v)
	var opt_txt := ""
	for v in opt:
		opt_txt += ("、" if opt_txt != "" else "") + view_label(v)
	var lines: Array[String] = []
	lines.append("<?xml version=\"1.0\" encoding=\"UTF-8\"?>")
	lines.append("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"0 0 %d %d\">" % [int(SHEET_W), int(SHEET_H), int(SHEET_W), int(SHEET_H)])
	lines.append("  <!-- CharacterStudio %s · %s · %s · 画布 1600×800；guide 层导出时自动隐藏 -->" % [TEMPLATE_VERSION, "人物" if at == "character" else "物件", _xml_escape(title)])
	lines.append("  <g id=\"guide\">")
	lines.append("    <rect x=\"0\" y=\"0\" width=\"1600\" height=\"800\" fill=\"#ffffff\"/>")
	for i in range(VIEW_ORDER.size()):
		var v: String = VIEW_ORDER[i]
		var x := VIEW_W * float(i)
		var is_req := req.has(v)
		var fill := "#fbfaf6" if is_req else "#f4f4f0"
		var border := "#6d7774" if is_req else "#aeb5b0"
		var dash := "" if is_req else " stroke-dasharray=\"10 8\""
		lines.append("    <rect x=\"%.1f\" y=\"8\" width=\"%.1f\" height=\"784\" fill=\"%s\" stroke=\"%s\" stroke-width=\"2\"%s/>" % [x + 8.0, VIEW_W - 16.0, fill, border, dash])
		lines.append("    <line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"#8e9a95\" stroke-width=\"2\" stroke-dasharray=\"12 8\"/>" % [x + 20.0, GROUND_Y, x + VIEW_W - 20.0, GROUND_Y])
		lines.append("    <line x1=\"%.1f\" y1=\"48\" x2=\"%.1f\" y2=\"756\" stroke=\"#d7dcd7\" stroke-width=\"1\" stroke-dasharray=\"6 8\"/>" % [x + VIEW_W * 0.5, x + VIEW_W * 0.5])
		lines.append("    <line x1=\"%.1f\" y1=\"352\" x2=\"%.1f\" y2=\"352\" stroke=\"#dfe3de\" stroke-width=\"1\"/>" % [x + VIEW_W * 0.5 - 26.0, x + VIEW_W * 0.5 + 26.0])
		lines.append("    <text x=\"%.1f\" y=\"38\" font-family=\"sans-serif\" font-size=\"20\" font-weight=\"bold\" fill=\"%s\">%s %s%s</text>" % [x + 24.0, "#3a4442" if is_req else "#8a928d", "①" if is_req else "○", _xml_escape(view_label(v)), "" if is_req else "（可选）"])
		var tick_x := x + 24.0
		for t in range(5):
			var ty := GROUND_Y - float(t) * 100.0
			lines.append("    <line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"#c7cec8\" stroke-width=\"1\"/>" % [tick_x, ty, tick_x + (14.0 if t % 2 == 0 else 8.0), ty])
		if i == 0:
			lines.append("    <text x=\"24\" y=\"770\" font-family=\"sans-serif\" font-size=\"15\" fill=\"#6d7774\">%s｜必画：%s；可选：%s。把完成稿导入插件；导出会自动隐藏本 guide 层，只按四格裁切。</text>" % [_xml_escape(title), _xml_escape(req_txt), _xml_escape(opt_txt)])
			lines.append("    <text x=\"24\" y=\"790\" font-family=\"sans-serif\" font-size=\"13\" fill=\"#8a928d\">规则：纯矢量（不要嵌位图、不要滤镜、文字转曲）；四格同一比例、脚/底边踩在 y=720 地面线上；建议 4–6 个平涂主色。</text>")
	lines.append("  </g>")
	for v2 in VIEW_ORDER:
		lines.append("  <g id=\"%s\" transform=\"translate(%.1f,0)\"></g>" % [view_group_id(v2), VIEW_W * float(VIEW_ORDER.find(v2))])
	lines.append("</svg>")
	return "\n".join(lines) + "\n"