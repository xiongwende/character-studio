shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;
// 角色预览脚下柔和接触影（径向渐隐，避免方形平面硬边）
uniform vec4 tint : source_color = vec4(0.07, 0.055, 0.045, 0.46);

void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(1.0, 1.25);
	float d = length(p);
	ALBEDO = tint.rgb;
	ALPHA = smoothstep(0.5, 0.04, d) * tint.a;
}