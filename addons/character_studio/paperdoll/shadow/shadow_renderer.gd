extends RefCounted
## CharacterStudio v2.9 · 2D 矢量软椭圆影子渲染器
## 输出与角色同格的透明底影子图（默认 192×288，锚点 (96,270)），可单独导出或与角色合成预览。

const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const ShadowSpec := preload("res://addons/character_studio/paperdoll/shadow/shadow_spec.gd")

const CELL_W := 192
const CELL_H := 288
const ANCHOR_X := 96.0
const ANCHOR_Y := 270.0


static func cell_size() -> Vector2i:
	return Vector2i(CELL_W, CELL_H)


static func render_shadow(spec: Dictionary, direction: String = "down", options: Dictionary = {}) -> Image:
	var scale := clampi(int(options.get("scale", 1)), 1, 6)
	var action_id := String(options.get("action", ""))
	var frame := int(options.get("frame", 0))
	var frames := int(options.get("frames", 6))
	var res := ShadowSpec.resolve(spec, action_id, frame, frames)
	var w := CELL_W * scale
	var h := CELL_H * scale
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	if not bool(res.get("enabled", true)):
		return img
	# left/right 方向保持贴地椭圆；up 背面略窄一点，模拟视线俯角
	var dir_scale := 1.0
	if direction == "up":
		dir_scale = 0.94
	elif direction == "left" or direction == "right":
		dir_scale = 1.04
	var cx: float = (ANCHOR_X + float(res.get("offset_x", 0.0))) * float(scale)
	var cy: float = (ANCHOR_Y + float(res.get("offset_y", 0.0))) * float(scale)
	var rx: float = maxf(1.0, float(res.get("radius_x", 24.0)) * dir_scale * float(scale))
	var ry: float = maxf(1.0, float(res.get("radius_y", 7.5)) * float(scale))
	var opacity: float = clampf(float(res.get("opacity", 0.30)), 0.0, 1.0)
	var softness: float = clampf(float(res.get("softness", 0.65)), 0.0, 1.0)
	var skew: float = clampf(float(res.get("skew", 0.0)), -1.0, 1.0)
	var col := Color.from_string(String(res.get("color", "#1a1512")), Color(0.1, 0.08, 0.07))
	var x0: int = maxi(0, int(floor(cx - rx * (1.0 + absf(skew)) - 1.0)))
	var x1: int = mini(w - 1, int(ceil(cx + rx * (1.0 + absf(skew)) + 1.0)))
	var y0: int = maxi(0, int(floor(cy - ry - 1.0)))
	var y1: int = mini(h - 1, int(ceil(cy + ry + 1.0)))
	var falloff_pow: float = lerpf(1.8, 0.65, softness)
	for y in range(y0, y1 + 1):
		var ny: float = (float(y) + 0.5 - cy) / ry
		if absf(ny) > 1.0:
			continue
		var shift: float = skew * ny * rx
		for x in range(x0, x1 + 1):
			var nx: float = (float(x) + 0.5 - cx - shift) / rx
			var d2: float = nx * nx + ny * ny
			if d2 >= 1.0:
				continue
			# 软边：中心实、边缘渐隐；softness=0 时接近硬边圆盘
			var t: float = 1.0 - d2
			var core: float = 1.0
			if softness > 0.01:
				core = clampf(1.0 - d2, 0.0, 1.0)
				core = pow(core, falloff_pow)
				# 叠一层更实的核心，避免软边过淡看不出落点
				core = lerpf(core, clampf(t * 3.2, 0.0, 1.0), 0.35 * (1.0 - softness))
			var a: float = opacity * clampf(core, 0.0, 1.0)
			if a <= 0.002:
				continue
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return img


static func composite(character: Image, shadow: Image) -> Image:
	## 把影子叠在角色下面，输出新图；尺寸不一致时返回角色原图拷贝。
	if character == null or character.is_empty():
		return character
	var out := Image.create(character.get_width(), character.get_height(), false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	if shadow != null and not shadow.is_empty() and shadow.get_size() == character.get_size():
		out.blit_rect(shadow, Rect2i(0, 0, shadow.get_width(), shadow.get_height()), Vector2i.ZERO)
	out.blend_rect(character, Rect2i(0, 0, character.get_width(), character.get_height()), Vector2i.ZERO)
	return out


static func shadow_bbox(spec: Dictionary, direction: String = "down", scale: int = 1) -> Rect2:
	var res := ShadowSpec.resolve(spec, "", 0, 6)
	if not bool(res.get("enabled", true)):
		return Rect2()
	var cx: float = (ANCHOR_X + float(res.get("offset_x", 0.0))) * float(scale)
	var cy: float = (ANCHOR_Y + float(res.get("offset_y", 0.0))) * float(scale)
	var rx: float = float(res.get("radius_x", 24.0)) * float(scale)
	var ry: float = float(res.get("radius_y", 7.5)) * float(scale)
	return Rect2(cx - rx, cy - ry, rx * 2.0, ry * 2.0)