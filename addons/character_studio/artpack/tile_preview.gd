@tool
extends Control
class_name ArtPackTilePreview
## ArtPack 资源槽 · 1×1 / 3×3 平铺预览（纯 CanvasItem 绘制，不依赖贴图 .import）

var preview_texture: Texture2D = null
var tiles: int = 3
var empty_hint: String = "该槽位暂无贴图（使用程序化兜底）"


func _init() -> void:
	custom_minimum_size = Vector2(232, 232)
	clip_contents = true


func _ready() -> void:
	resized.connect(queue_redraw)


func set_preview(tex: Texture2D, tile_count: int = 3, hint: String = "") -> void:
	preview_texture = tex
	tiles = maxi(1, tile_count)
	if hint != "":
		empty_hint = hint
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0, 0, w, h), Color(0.11, 0.12, 0.13, 1.0), true)
	if preview_texture == null:
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(10, h * 0.5), empty_hint, HORIZONTAL_ALIGNMENT_CENTER, w - 20, 13, Color(0.8, 0.8, 0.76, 0.85))
		return
	var cw := w / float(tiles)
	var ch := h / float(tiles)
	for iy in range(tiles):
		for ix in range(tiles):
			draw_texture_rect(preview_texture, Rect2(ix * cw, iy * ch, cw + 0.5, ch + 0.5), false, Color(1, 1, 1, 1))
	# 网格分隔线，方便判断接缝
	for i in range(1, tiles):
		draw_line(Vector2(i * cw, 0), Vector2(i * cw, h), Color(1, 1, 1, 0.16), 1.0)
		draw_line(Vector2(0, i * ch), Vector2(w, i * ch), Color(1, 1, 1, 0.16), 1.0)
	draw_rect(Rect2(0, 0, w, h), Color(0.78, 0.66, 0.42, 0.7), false, 1.0)