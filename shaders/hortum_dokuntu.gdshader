shader_type spatial;
render_mode cull_disabled, shadows_disabled, fog_disabled;
// Hortumun çevresinde dönen tahta, dal ve teneke parçaları. INSTANCE_CUSTOM: başlangıç açısı, uzaklık, yükseklik, hız (0..1).

uniform float cekirdek = 8.0;
uniform float guc = 1.0;

void vertex() {
	vec4 u = INSTANCE_CUSTOM;
	float t = TIME * (1.6 + 1.8 * u.w);
	float a = u.x * TAU + t;
	float h = fract(u.z + TIME * 0.05 * (0.5 + u.w));
	float r = cekirdek * (0.9 + 1.9 * u.y) * (0.75 + 0.8 * h);
	vec3 boyut = vec3(0.25 + 1.7 * fract(u.x * 7.3), 0.08 + 0.1 * u.y, 0.2 + 0.5 * fract(u.z * 11.7)) * guc * smoothstep(0.0, 0.08, h) * (1.0 - smoothstep(0.85, 1.0, h));
	vec3 v = VERTEX * boyut;
	float s = t * 2.1 + u.y * 9.0;
	v.xy = mat2(vec2(cos(s), sin(s)), vec2(-sin(s), cos(s))) * v.xy;
	float q = t * 1.3 + u.z * 7.0;
	v.yz = mat2(vec2(cos(q), sin(q)), vec2(-sin(q), cos(q))) * v.yz;
	VERTEX = v + vec3(cos(a) * r, 0.6 + h * 34.0, sin(a) * r);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
