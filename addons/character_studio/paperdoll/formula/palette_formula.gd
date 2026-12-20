extends RefCounted
## 随机人物工坊 R1 · 配色约束公式 F11
## 主色最多 4–6 个；随机只在主色板附近做小幅度 HSL 偏移；校验对比度，避免糊成一团。

const LibraryData := preload("res://addons/character_studio/paperdoll/library/library_data.gd")

const COLOR_KEYS: Array = [
	"skin", "skin_shadow", "hair", "hair_shadow", "cloth_main", "cloth_secondary",
	"accent", "trousers", "shoes", "inner", "outline",
]

# 每类颜色的浮动幅度（乘以 variation 与相位）
const SHIFT := {
	"cloth_main": {"h": 8.0, "s": 0.06, "l": 0.030},
	"cloth_secondary": {"h": 6.0, "s": 0.04, "l": 0.025},
	"accent": {"h": 10.0, "s": 0.06, "l": 0.030},
	"skin": {"h": 2.5, "s": 0.025, "l": 0.015},
	"skin_shadow": {"h": 2.5, "s": 0.025, "l": 0.015},
	"hair": {"h": 4.0, "s": 0.03, "l": 0.020},
	"hair_shadow": {"h": 4.0, "s": 0.03, "l": 0.020},
	"trousers": {"h": 6.0, "s": 0.04, "l": 0.020},
	"shoes": {"h": 4.0, "s": 0.03, "l": 0.015},
	"inner": {"h": 4.0, "s": 0.02, "l": 0.012},
	"outline": {"h": 0.0, "s": 0.0, "l": 0.0},
}

# 对比度阈值（HSL 明度差）：[硬下限, 软下限]
const THRESHOLDS := {
	"skin_cloth": [0.05, 0.12],
	"cloth_accent": [0.04, 0.10],
	"cloth_outline": [0.20, 0.35],
	"skin_hair": [0.08, 0.20],
}


static func rgb_to_hsl(c: Color) -> Vector3:
	var r := c.r
	var g := c.g
	var b := c.b
	var mx := maxf(r, maxf(g, b))
	var mn := minf(r, minf(g, b))
	var l := (mx + mn) * 0.5
	if absf(mx - mn) < 0.00001:
		return Vector3(0.0, 0.0, l)
	var d := mx - mn
	var s := d / (1.0 - absf(2.0 * l - 1.0))
	var h := 0.0
	if mx == r:
		h = fposmod((g - b) / d, 6.0)
	elif mx == g:
		h = (b - r) / d + 2.0
	else:
		h = (r - g) / d + 4.0
	h /= 6.0
	return Vector3(h * 360.0, s, l)


static func hsl_to_rgb(h: float, s: float, l: float) -> Color:
	h = fposmod(h, 360.0) / 360.0
	s = clampf(s, 0.0, 1.0)
	l = clampf(l, 0.0, 1.0)
	if s <= 0.00001:
		return Color(l, l, l, 1.0)
	var q := l * (1.0 + s) if l < 0.5 else l + s - l * s
	var p := 2.0 * l - q
	var r := _hue2rgb(p, q, h + 1.0 / 3.0)
	var g := _hue2rgb(p, q, h)
	var b := _hue2rgb(p, q, h - 1.0 / 3.0)
	return Color(r, g, b, 1.0)


static func _hue2rgb(p: float, q: float, t: float) -> float:
	if t < 0.0:
		t += 1.0
	if t > 1.0:
		t -= 1.0
	if t < 1.0 / 6.0:
		return p + (q - p) * 6.0 * t
	if t < 0.5:
		return q
	if t < 2.0 / 3.0:
		return p + (q - p) * (2.0 / 3.0 - t) * 6.0
	return p


static func _phase(key: String, salt: String) -> float:
	# 稳定相位 0..1，避免 Math.random 带来的不确定性
	var h := (key + "|" + salt).sha256_text().substr(0, 8).hex_to_int()
	return float(h % 1000) / 1000.0


static func base_colors(palette_id: String) -> Dictionary:
	var pal := LibraryData.get_palette(palette_id)
	if pal.is_empty():
		var ids := LibraryData.get_palette_ids()
		if ids.size() > 0:
			pal = LibraryData.get_palette(String(ids[0]))
	var cols_raw: Dictionary = pal.get("colors", {})
	var out := {}
	for k in COLOR_KEYS:
		var hex := String(cols_raw.get(k, "#808080"))
		out[k] = Color(hex)
	return out


static func resolve(palette_id: String, variation: float = 0.0, seed_salt: String = "") -> Dictionary:
	var base := base_colors(palette_id)
	var v := clampf(variation, 0.0, 1.0)
	var out := {}
	for k in COLOR_KEYS:
		var c: Color = base.get(k, Color(0.5, 0.5, 0.5, 1.0))
		var sh: Dictionary = SHIFT.get(k, {"h": 0.0, "s": 0.0, "l": 0.0})
		if v > 0.00001 and (float(sh["h"]) > 0.0 or float(sh["l"]) > 0.0):
			var hsl := rgb_to_hsl(c)
			var salt := seed_salt if seed_salt != "" else palette_id
			var ph := _phase(k, salt)
			# 相位折成 -1..1，再乘以幅度
			var n1 := ph * 2.0 - 1.0
			var n2 := _phase(k + "_b", salt) * 2.0 - 1.0
			var nh := fposmod(hsl.x + n1 * float(sh["h"]) * v, 360.0)
			var ns := clampf(hsl.y + n2 * float(sh["s"]) * v, 0.0, 1.0)
			var nl := clampf(hsl.z + n1 * float(sh["l"]) * v, 0.02, 0.98)
			out[k] = hsl_to_rgb(nh, ns, nl)
		else:
			out[k] = c
	return out


static func color_lightness(c: Color) -> float:
	return rgb_to_hsl(c).z


static func color_luminance(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


static func validate_resolved(colors: Dictionary) -> Dictionary:
	var errs: Array = []
	var softs: Array = []
	var L := {}
	for k in COLOR_KEYS:
		if colors.has(k):
			L[k] = color_lightness(colors[k])
	var checks := [
		["skin_cloth", absf(float(L["skin"]) - float(L["cloth_main"])), "肤色与主衣明度太接近"],
		["cloth_accent", absf(float(L["cloth_main"]) - float(L["accent"])), "主衣与强调色明度太接近"],
		["cloth_outline", absf(float(L["cloth_main"]) - float(L["outline"])), "主衣与描边明度差不足"],
		["skin_hair", absf(float(L["skin"]) - float(L["hair"])), "肤色与头发明度太接近"],
	]
	for item in checks:
		var key := String(item[0])
		var diff: float = float(item[1])
		var msg := String(item[2])
		var th: Array = THRESHOLDS[key]
		if diff < float(th[0]) - 0.00001:
			errs.append("%s（%.1f%% < 硬下限 %.0f%%）" % [msg, diff * 100.0, float(th[0]) * 100.0])
		elif diff < float(th[1]) - 0.00001:
			softs.append("%s（%.1f%% < 默认下限 %.0f%%）" % [msg, diff * 100.0, float(th[1]) * 100.0])
	return {"ok": errs.is_empty(), "errors": errs, "soft_errors": softs, "lightness": L}


static func validate(palette_id: String, variation: float, seed_salt: String = "") -> Dictionary:
	var cols := resolve(palette_id, variation, seed_salt)
	var r := validate_resolved(cols)
	r["colors"] = cols
	return r


static func palette_name(palette_id: String) -> String:
	var p := LibraryData.get_palette(palette_id)
	return String(p.get("name", palette_id))