shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, cull_disabled, depth_draw_never;
// Mağara göleti: gökyüzünü yansıtmaz; kendi renginde hafifçe parlar, kıyısı girintili çıkıntılıdır.

uniform vec3 renk : source_color = vec3(0.05, 0.4, 0.4);
varying vec3 yer;

// Web çizim motoru gölgelendiriciden sRGB kodlu renk bekler; kodlanmazsa koyu tonlar siyaha düşer.
vec3 kodla(vec3 c, bool srgb) {
	return srgb ? max(1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, vec3(0.0)) : c;
}

void vertex() {
	yer = VERTEX;
}

void fragment() {
	float a = atan(yer.z, yer.x);
	float r = length(yer.xz);
	float kiyi = 0.86 + 0.07 * sin(a * 3.0 + 1.0) + 0.05 * sin(a * 7.0);
	float halka = 0.0;
	for (int i = 0; i < 3; i++) {   // damla halkaları
		float f = float(i);
		vec2 m = 0.45 * vec2(cos(f * 2.3 + 0.6), sin(f * 2.3 + 0.6));
		float t = fract(TIME * 0.23 + f * 0.37);
		float d = length(yer.xz - m);
		halka += smoothstep(0.03, 0.0, abs(d - t * 0.5)) * (1.0 - t);
	}
	float derin = 1.0 - smoothstep(0.2, kiyi, r);
	vec3 c = OUTPUT_IS_SRGB ? pow(renk, vec3(2.2)) : renk;
	ALBEDO = kodla(c * 0.25, OUTPUT_IS_SRGB);
	ROUGHNESS = 0.25;
	EMISSION = kodla(c * (0.10 + 0.22 * derin + 0.5 * halka), OUTPUT_IS_SRGB);
	ALPHA = (1.0 - smoothstep(kiyi - 0.06, kiyi, r)) * 0.88;
}
