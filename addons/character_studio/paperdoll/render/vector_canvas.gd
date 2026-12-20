extends RefCounted
## 随机人物工坊 R1 · 轻量二维矢量软件光栅器
## 纯 GDScript + PackedByteArray，无 GPU/Viewport 依赖，headless 下也能稳定产出同一张图。
## 支持：多边形扫描线填充、椭圆填充、粗线（圆头）、折线、降采样抗锯齿。

var width: int = 0
var height: int = 0
var pixels: PackedByteArray


func _init(w: int, h: int) -> void:
	width = w
	height = h
	pixels = PackedByteArray()
	pixels.resize(w * h * 4)
	pixels.fill(0)


func clear() -> void:
	pixels.fill(0)


func _span(y: int, x0: int, x1: int, r: int, g: int, b: int, a: int) -> void:
	if y < 0 or y >= height:
		return
	if x0 < 0:
		x0 = 0
	if x1 >= width:
		x1 = width - 1
	if x0 > x1 or a <= 0:
		return
	if a >= 254:
		var idx := (y * width + x0) * 4
		for _x in range(x0, x1 + 1):
			pixels[idx] = r
			pixels[idx + 1] = g
			pixels[idx + 2] = b
			pixels[idx + 3] = 255
			idx += 4
		return
	for x in range(x0, x1 + 1):
		var idx2 := (y * width + x) * 4
		var da := int(pixels[idx2 + 3])
		if da <= 0:
			pixels[idx2] = r
			pixels[idx2 + 1] = g
			pixels[idx2 + 2] = b
			pixels[idx2 + 3] = a
		elif da >= 255:
			continue
		else:
			var wa := a
			var wd := da * (255 - a) / 255
			var out_a := wa + wd
			if out_a <= 0:
				continue
			var r0 := int(pixels[idx2])
			var g0 := int(pixels[idx2 + 1])
			var b0 := int(pixels[idx2 + 2])
			pixels[idx2] = (r * wa + r0 * wd) / out_a
			pixels[idx2 + 1] = (g * wa + g0 * wd) / out_a
			pixels[idx2 + 2] = (b * wa + b0 * wd) / out_a
			pixels[idx2 + 3] = out_a


func fill_polygon(points: PackedVector2Array, color: Color) -> void:
	var n := points.size()
	if n < 3 or color.a <= 0.001:
		return
	var r := int(clampf(color.r, 0.0, 1.0) * 255.0 + 0.5)
	var g := int(clampf(color.g, 0.0, 1.0) * 255.0 + 0.5)
	var b := int(clampf(color.b, 0.0, 1.0) * 255.0 + 0.5)
	var a := int(clampf(color.a, 0.0, 1.0) * 255.0 + 0.5)
	var min_y := points[0].y
	var max_y := points[0].y
	var min_x := points[0].x
	var max_x := points[0].x
	for i in range(1, n):
		var p: Vector2 = points[i]
		if p.y < min_y:
			min_y = p.y
		if p.y > max_y:
			max_y = p.y
		if p.x < min_x:
			min_x = p.x
		if p.x > max_x:
			max_x = p.x
	if max_x < 0.0 or min_x > float(width) or max_y < 0.0 or min_y > float(height):
		return
	var y0 := maxi(0, int(floor(min_y - 0.5)))
	var y1 := mini(height - 1, int(ceil(max_y + 0.5)))
	for yi in range(y0, y1 + 1):
		var yc := float(yi) + 0.5
		var xs: Array = []
		for i in range(n):
			var p1: Vector2 = points[i]
			var p2: Vector2 = points[(i + 1) % n]
			var c1 := p1.y <= yc
			var c2 := p2.y <= yc
			if c1 != c2:
				var t: float = (yc - p1.y) / (p2.y - p1.y)
				xs.append(p1.x + t * (p2.x - p1.x))
		if xs.size() < 2:
			continue
		xs.sort()
		var pairs := xs.size() / 2
		for j in range(pairs):
			var xa: float = xs[j * 2]
			var xb: float = xs[j * 2 + 1]
			var px0 := int(ceil(xa - 0.5))
			var px1 := int(floor(xb - 0.5))
			if px1 >= px0:
				_span(yi, px0, px1, r, g, b, a)


func fill_circle(cx: float, cy: float, rx: float, ry: float, color: Color) -> void:
	if rx <= 0.0 or ry <= 0.0 or color.a <= 0.001:
		return
	var r := int(clampf(color.r, 0.0, 1.0) * 255.0 + 0.5)
	var g := int(clampf(color.g, 0.0, 1.0) * 255.0 + 0.5)
	var b := int(clampf(color.b, 0.0, 1.0) * 255.0 + 0.5)
	var a := int(clampf(color.a, 0.0, 1.0) * 255.0 + 0.5)
	var y0 := maxi(0, int(floor(cy - ry - 0.5)))
	var y1 := mini(height - 1, int(ceil(cy + ry + 0.5)))
	for yi in range(y0, y1 + 1):
		var dy := (float(yi) + 0.5 - cy) / ry
		if absf(dy) > 1.0:
			continue
		var hw := rx * sqrt(maxf(0.0, 1.0 - dy * dy))
		if hw < 0.35:
			continue
		var x0 := int(ceil(cx - hw - 0.5))
		var x1 := int(floor(cx + hw - 0.5))
		if x1 >= x0:
			_span(yi, x0, x1, r, g, b, a)


func fill_rect(x0: float, y0: float, x1: float, y1: float, color: Color) -> void:
	fill_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]), color)


func stroke_line(a: Vector2, b: Vector2, width_px: float, color: Color, round_caps: bool = true) -> void:
	if width_px <= 0.0 or color.a <= 0.001:
		return
	var half := width_px * 0.5
	var d := b - a
	if d.length() < 0.0001:
		fill_circle(a.x, a.y, half, half, color)
		return
	var dir := d.normalized()
	var perp := Vector2(-dir.y, dir.x) * half
	fill_polygon(PackedVector2Array([a + perp, b + perp, b - perp, a - perp]), color)
	if round_caps:
		fill_circle(a.x, a.y, half, half, color)
		fill_circle(b.x, b.y, half, half, color)


func stroke_polyline(points: PackedVector2Array, width_px: float, color: Color, closed: bool = false, round_caps: bool = true) -> void:
	var n := points.size()
	if n < 2:
		return
	for i in range(n - 1):
		stroke_line(points[i], points[i + 1], width_px, color, false)
	if closed:
		stroke_line(points[n - 1], points[0], width_px, color, false)
	if round_caps:
		for i in range(n):
			var p: Vector2 = points[i]
			fill_circle(p.x, p.y, width_px * 0.5, width_px * 0.5, color)


func composite_from(src: RefCounted, dst_x: int, dst_y: int) -> void:
	var sw: int = int(src.width)
	var sh: int = int(src.height)
	var sp: PackedByteArray = src.pixels
	for sy in range(sh):
		var dy := dst_y + sy
		if dy < 0 or dy >= height:
			continue
		for sx in range(sw):
			var dx := dst_x + sx
			if dx < 0 or dx >= width:
				continue
			var si := (sy * sw + sx) * 4
			var a := int(sp[si + 3])
			if a <= 0:
				continue
			if a >= 255:
				var di := (dy * width + dx) * 4
				pixels[di] = sp[si]
				pixels[di + 1] = sp[si + 1]
				pixels[di + 2] = sp[si + 2]
				pixels[di + 3] = 255
			else:
				_span(dx, dx, dy, int(sp[si]), int(sp[si + 1]), int(sp[si + 2]), a)


func to_image(downsample: int = 1) -> Image:
	if downsample <= 1:
		return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, pixels)
	var ds := maxi(2, downsample)
	var dw := width / ds
	var dh := height / ds
	var out := PackedByteArray()
	out.resize(dw * dh * 4)
	var inv_n := 1.0 / float(ds * ds)
	for oy in range(dh):
		for ox in range(dw):
			var sr := 0.0
			var sg := 0.0
			var sb := 0.0
			var sa := 0.0
			for j in range(ds):
				var row := (oy * ds + j) * width
				for i in range(ds):
					var idx := (row + ox * ds + i) * 4
					var a := int(pixels[idx + 3])
					if a > 0:
						sr += float(int(pixels[idx])) * float(a)
						sg += float(int(pixels[idx + 1])) * float(a)
						sb += float(int(pixels[idx + 2])) * float(a)
						sa += float(a)
			var oi := (oy * dw + ox) * 4
			if sa > 0.0:
				out[oi] = int(sr / sa + 0.5)
				out[oi + 1] = int(sg / sa + 0.5)
				out[oi + 2] = int(sb / sa + 0.5)
				out[oi + 3] = int(clampf(sa * inv_n, 0.0, 255.0) + 0.5)
			else:
				out[oi] = 0
				out[oi + 1] = 0
				out[oi + 2] = 0
				out[oi + 3] = 0
	return Image.create_from_data(dw, dh, false, Image.FORMAT_RGBA8, out)