shader_type spatial;
render_mode cull_disabled;
// Balık sürüsü: her örnek düğümün çevresinde kendi yolunda döner, kuyruğunu sallar, dalgıçtan kaçar.
// INSTANCE_CUSTOM: x evre, y uzaklık, z yükseklik (hepsi 0-1), w boy.

uniform sampler2D palet : source_color, filter_nearest;
uniform float yaricap = 7.0;
uniform float hiz = 0.25;
uniform float kat = 2.0;
uniform float boy = 0.4;
uniform vec3 dalgic = vec3(0.0, 900.0, 0.0);
uniform float isik = 1.0;

vec3 yer(vec4 c, float t) {
	float a = c.x * 6.2831853 + t * hiz;
	float r = yaricap * (0.5 + 0.5 * c.y) + sin(t * 0.6 + c.x * 31.0) * 0.5;
	return vec3(cos(a) * r, (c.z - 0.5) * kat + sin(t * 0.5 + c.x * 19.0) * 0.45, sin(a) * r * 0.72);
}

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	vec3 p = yer(c, TIME);
	vec3 f = normalize(yer(c, TIME + 0.25) - p) * sign(hiz);
	vec3 w = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	vec3 away = w - dalgic;
	float k = smoothstep(4.5, 1.0, length(away));
	vec3 q = normalize(away + vec3(0.001, 0.0, 0.0));
	p += q * k * 3.2;
	f = normalize(mix(f, q, k * 0.8));
	vec3 r = normalize(cross(f, vec3(0.0, 1.0, 0.0)));
	vec3 u = cross(r, f);
	float s = boy * (0.7 + 0.6 * c.w);
	vec3 v = VERTEX;
	v.x += sin(TIME * (9.0 + 6.0 * k) + c.x * 40.0 - v.z * 5.0) * 0.1 * (v.z + 0.5);
	mat3 m = mat3(r, u, -f);
	VERTEX = p + m * v * s;
	NORMAL = m * NORMAL;
}

void fragment() {
	vec3 c = texture(palet, UV).rgb;
	ALBEDO = c;
	ROUGHNESS = 0.45;
	EMISSION = c * 0.22 * isik;
}
