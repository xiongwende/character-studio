shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never, blend_mix;

// 横向雾带：盖住地面/远山交界的硬线，按预设换雾色与浓度。
uniform vec4 mist_color : source_color = vec4(0.84, 0.88, 0.84, 1.0);
uniform float opacity = 0.62;
uniform float center = 0.50;
uniform float spread = 0.38;

varying vec2 v_uv;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	v_uv = UV;
}

void fragment() {
	float d = (v_uv.y - center) / spread;
	float band = exp(-d * d * 2.0);
	float n = 0.78 + 0.22 * vnoise(vec2(v_uv.x * 18.0, v_uv.y * 5.0 + 2.0));
	float edge = smoothstep(0.0, 0.08, v_uv.x) * smoothstep(1.0, 0.92, v_uv.x);
	ALBEDO = mist_color.rgb;
	ALPHA = clamp(band * n * edge * opacity, 0.0, 1.0);
}