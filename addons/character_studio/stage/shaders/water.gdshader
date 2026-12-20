shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 国风 2.5D 舞台水面：程序化波光 + 浅滩色 + 泡沫带，不依赖外部贴图。
uniform vec3 deep_color : source_color = vec3(0.07, 0.18, 0.20);
uniform vec3 shallow_color : source_color = vec3(0.24, 0.43, 0.40);
uniform vec3 foam_color : source_color = vec3(0.86, 0.92, 0.88);
uniform float flow_speed = 0.55;
uniform float foam_strength = 0.35;
uniform float emission_strength = 0.12;

varying vec3 world_pos;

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
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * 0.42;
	float t = TIME * flow_speed;
	float n1 = vnoise(uv * vec2(1.3, 2.6) + vec2(t, -t * 0.55));
	float n2 = vnoise(uv * vec2(3.4, 5.8) + vec2(-t * 1.25, t * 0.8));
	float w = n1 * 0.68 + n2 * 0.32;
	vec3 col = mix(deep_color, shallow_color, smoothstep(0.28, 0.78, w));
	float ripple = 0.5 + 0.5 * sin((uv.x + uv.y * 0.65) * 14.0 + t * 2.2);
	float streak = smoothstep(0.62, 0.78, w) * (0.45 + 0.55 * ripple);
	col += shallow_color * 0.65 * streak;
	float foam_n = vnoise(uv * vec2(7.0, 9.5) + vec2(t * 0.7, -t * 0.5));
	float foam = smoothstep(0.78, 0.90, foam_n) * foam_strength;
	col = mix(col, foam_color, foam);
	ALBEDO = col;
	ROUGHNESS = mix(0.14, 0.05, w) + foam * 0.45;
	METALLIC = 0.32;
	SPECULAR = 0.72;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = col * (emission_strength + streak * 0.55) + shallow_color * fres * 0.35;
}