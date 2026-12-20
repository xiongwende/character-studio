shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
// CharacterStudio v2.0 · 角色 3D 预览背景板：纵向渐变 + 背后柔光 + 淡墨环 + 轻微纸纹颗粒

uniform vec4 color_top : source_color = vec4(0.93, 0.90, 0.83, 1.0);
uniform vec4 color_bottom : source_color = vec4(0.82, 0.78, 0.69, 1.0);
uniform vec4 halo_color : source_color = vec4(1.0, 0.95, 0.82, 1.0);
uniform float halo_strength = 0.55;
uniform float vignette = 0.35;
uniform float grain = 0.035;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = UV;
	vec3 col = mix(color_bottom.rgb, color_top.rgb, smoothstep(0.0, 1.0, uv.y));
	// 人物构图中心偏上：背后柔光
	vec2 c = (uv - vec2(0.5, 0.56)) * vec2(1.0, 0.85);
	float d = length(c);
	float halo = smoothstep(0.42, 0.02, d) * halo_strength;
	col = mix(col, halo_color.rgb, halo);
	// 淡墨圆环（国风月洞门意象）
	float ring = smoothstep(0.012, 0.0, abs(d - 0.30));
	col *= 1.0 - ring * 0.16;
	// 四角压暗
	float vig = smoothstep(0.42, 0.95, length((uv - 0.5) * vec2(1.05, 1.0)));
	col *= 1.0 - vig * vignette;
	// 细纸纹
	float g = (hash12(floor(uv * vec2(900.0, 1100.0))) - 0.5) * grain;
	col += g;
	ALBEDO = clamp(col, 0.0, 1.0);
	ALPHA = 1.0;
}