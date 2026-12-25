shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Hortumun indiği dönen duvar bulutu: ortası aşağı sarkan disk. UV disk üstünde -1..1.

uniform sampler2D doku : repeat_enable, filter_linear_mipmap;
uniform float guc = 1.0;
uniform float isik = 1.0;
uniform float sark = 26.0;
uniform vec3 koyu : source_color = vec3(0.12, 0.14, 0.14);
uniform vec3 acik : source_color = vec3(0.38, 0.42, 0.4);

void vertex() {
	float r = length(UV);
	VERTEX.y -= sark * exp(-r * r * 9.0) - 16.0 * r * r;
}

void fragment() {
	float r = length(UV);
	float d = TIME * 0.05 / (0.25 + r) + 1.25 / (0.45 + r);       // içe doğru daha hızlı döner
	mat2 m = mat2(vec2(cos(d), sin(d)), vec2(-sin(d), cos(d)));
	vec2 p = m * UV;
	float n = texture(doku, p * 0.55 + 0.5).r * 0.62 + texture(doku, p * 1.4).r * 0.26 + texture(doku, UV * 2.6 + TIME * 0.01).r * 0.12;
	ALBEDO = mix(koyu, acik, smoothstep(0.2, 1.05, n + r * 0.3)) * isik;
	ALPHA = clamp((1.0 - smoothstep(0.4, 1.0, r + (n - 0.5) * 0.7)) * guc * 0.96, 0.0, 1.0);
}
