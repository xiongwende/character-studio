extends RefCounted
## CharacterStudio v2.9 · 2D 画面风格预设（首版，纯后处理，不改公式几何）
## xuanzhi 为默认：不做任何改动，保证 v2.8.2 旧输出逐像素不变。

const PRESETS := {
	"xuanzhi": {"label": "宣纸平涂（默认）", "desc": "保持 R2 原有宣纸平涂效果，逐像素不变", "saturation": 1.0, "brightness": 1.0, "contrast": 1.0, "warm": 0.0, "grain": 0.0, "ink_rim": 0.0},
	"ink_light": {"label": "墨线淡彩", "desc": "降饱和、微暖纸色、边缘加一圈淡墨压边，偏水墨淡彩", "saturation": 0.78, "brightness": 1.03, "contrast": 1.04, "warm": 0.035, "grain": 0.05, "ink_rim": 0.55},
	"clean_cartoon": {"label": "清晰卡通", "desc": "提高饱和度与对比度，轮廓更利落，适合明亮卡通场景", "saturation": 1.16, "brightness": 1.01, "contrast": 1.08, "warm": 0.0, "grain": 0.0, "ink_rim": 0.25},
	"plain_low": {"label": "朴素低配", "desc": "略降饱和与对比度并做轻微色阶压缩，适合低配/远景批量", "saturation": 0.88, "brightness": 1.0, "contrast": 0.95, "warm": 0.01, "grain": 0.0, "ink_rim": 0.0},
}


static func preset_ids() -> Array:
	return ["xuanzhi", "ink_light", "clean_cartoon", "plain_low"]


static func get_preset(id: String) -> Dictionary:
	var p: Dictionary = PRESETS.get(id, PRESETS["xuanzhi"]).duplicate(true)
	p["id"] = id if PRESETS.has(id) else "xuanzhi"
	return p


static func is_valid(id: String) -> bool:
	return PRESETS.has(id)


static func apply(img: Image, preset_id: String, seed_value: int = 1) -> Image:
	## 原地修改并返回 img；xuanzhi/未知 直接返回，保证默认渲染零改动。
	if img == null or img.is_empty():
		return img
	if not PRESETS.has(preset_id) or preset_id == "xuanzhi":
		return img
	var p: Dictionary = PRESETS[preset_id]
	var sat: float = float(p["saturation"])
	var bri: float = float(p["brightness"])
	var con: float = float(p["contrast"])
	var warm: float = float(p["warm"])
	var grain: float = float(p["grain"])
	var w := img.get_width()
	var h := img.get_height()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var c := img.get_pixel(x, y)
			if c.a <= 0.004:
				continue
			var l: float = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			var r: float = l + (c.r - l) * sat
			var g: float = l + (c.g - l) * sat
			var b: float = l + (c.b - l) * sat
			r = (r - 0.5) * con + 0.5
			g = (g - 0.5) * con + 0.5
			b = (b - 0.5) * con + 0.5
			r = r * bri + warm
			g = g * bri + warm * 0.55
			b = b * bri - warm * 0.25
			if grain > 0.0:
				# 确定性纸纹：由像素坐标与种子决定，同一角色同种子可复现
				var n: float = float(((x * 73856093) ^ (y * 19349663) ^ (seed_value * 83492791)) & 255) / 255.0
				var gv: float = (n - 0.5) * grain
				r += gv; g += gv; b += gv
			img.set_pixel(x, y, Color(clampf(r, 0.0, 1.0), clampf(g, 0.0, 1.0), clampf(b, 0.0, 1.0), c.a))
	return img