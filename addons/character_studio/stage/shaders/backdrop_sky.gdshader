shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never, blend_mix;

// 舞台背景天幕：上实下虚的国风天色渐变 + 云带，作为远山/云雾卡片的底。
uniform vec4 top_color : source_color = vec4(0.38, 0.56, 0.66, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.94, 0.85, 0.74, 1.0);
uniform vec4 mist_color : source_color = vec4(0.80, 0.86, 0.82, 1.0);
uniform vec4 haze_color : source_color = vec4(0.84, 0.88, 0.84, 1.0);
uniform float opacity = 1.0;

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
	float t = clamp(v_uv.y, 0.0, 1.0);
	vec3 col = mix(top_color.rgb, horizon_color.rgb, smoothstep(0.0, 0.72, t));
	col = mix(col, mist_color.rgb, smoothstep(0.35, 0.95, t) * 0.55);
	// 横向云带与柔和棉絮云
	float band = vnoise(vec2(v_uv.x * 5.5, v_uv.y * 10.0 + 1.7)) * 0.55
		+ vnoise(vec2(v_uv.x * 13.0 + 3.0, v_uv.y * 18.0)) * 0.45;
	float cloud = smoothstep(0.55, 0.88, band) * (1.0 - t * 0.55);
	col = mix(col, vec3(0.98, 0.95, 0.90), cloud * 0.12);
	col = mix(col, haze_color.rgb, smoothstep(0.58, 1.0, t));
	ALBEDO = col;
	ALPHA = smoothstep(1.0, 0.58, t) * opacity;
}