shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never, blend_mix;

// 远山卡片：把程序化山体贴图按预设染成不同时辰的色调，底部融入雾色。
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint_color : source_color = vec4(0.62, 0.72, 0.74, 1.0);
uniform vec4 haze_color : source_color = vec4(0.86, 0.90, 0.86, 1.0);
uniform float tint_mix = 0.55;
uniform float haze_strength = 0.55;
uniform float opacity = 0.9;

varying vec2 v_uv;

void vertex() {
	v_uv = UV;
}

void fragment() {
	vec4 t = texture(tex, v_uv);
	vec3 col = mix(t.rgb, tint_color.rgb, tint_mix);
	// 山脊线附近提亮一点，像被天光勾边
	float ridge = smoothstep(0.38, 0.62, 1.0 - v_uv.y) * (1.0 - smoothstep(0.62, 0.88, 1.0 - v_uv.y));
	col += vec3(0.10, 0.09, 0.07) * ridge;
	col = mix(col, haze_color.rgb, smoothstep(0.42, 1.0, v_uv.y) * haze_strength);
	ALBEDO = col;
	ALPHA = clamp(t.a * opacity, 0.0, 1.0);
}