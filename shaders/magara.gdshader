shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;
// Mağaranın içi: güneş ve gökyüzü girmez. Işığı köşelere işlenmiştir (UV + UV2.x: lamba ve kristallerin rengi,
// UV2.y: ağızdan giren gün ışığı); fener ve far gibi yakın ışıklar üstüne eklenir. Renk köşelerden gelir (alfa: ıslaklık).

global uniform float city_night;

varying vec3 wpos;
varying vec3 isik;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

// Web çizim motoru gölgelendiriciden sRGB kodlu renk bekler; kodlanmazsa koyu tonlar siyaha düşer.
vec3 kodla(vec3 c, bool srgb) {
	return srgb ? max(1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, vec3(0.0)) : c;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	isik = vec3(UV, UV2.x) + vec3(0.92, 0.96, 1.0) * UV2.y * mix(1.0, 0.06, city_night);
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	c *= 0.86 + 0.28 * hash(floor(wpos * 2.3));   // iri taş lekeleri
	float tas = hash(floor(wpos * 21.0));
	float damla = hash(floor(wpos * 46.0) + 7.0);
	c *= 0.93 + 0.14 * tas;
	ALBEDO = kodla(c, OUTPUT_IS_SRGB);
	ROUGHNESS = 1.0;
	float parla = step(0.992, damla) * COLOR.a * exp(-length(VERTEX) / 4.0) * 0.6;   // ıslak yüzeydeki damlalar
	EMISSION = kodla(c * isik + isik * parla * 0.5, OUTPUT_IS_SRGB);
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
