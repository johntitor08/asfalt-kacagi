shader_type spatial;

// Yol çizgileri dünya koordinatından hesaplanır: yollar BLOCK katlarında.
uniform float block = 70.0;
uniform float road_w = 14.0;
uniform bool highway = false;  // Poyraz Yolu: yan yol ve yaya geçidi yok, şeritler kesik çizgili
global uniform float city_wet;  // 0 kuru, 1 sırılsıklam (Weather ayarlar)
global uniform float city_rain; // yağmur şiddeti: su birikintilerinde halkalar

varying vec3 wpos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// yumuşak değer gürültüsü (su birikintilerinin yuvarlak kenarları için)
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 c = p - block * round(p / block);
	vec2 a = abs(c);
	float hw = road_w * 0.5;
	float grain = hash(floor(p * 3.0)) * 0.035;
	vec3 col = vec3(0.13, 0.13, 0.14) + grain;
	vec3 white = vec3(0.8);
	vec3 yellow = vec3(0.85, 0.62, 0.1);
	bool xr = a.y < hw; // X yönünde uzanan yol
	bool zr = a.x < hw; // Z yönünde uzanan yol

	if (highway) {
		if (a.y > 0.1 && a.y < 0.26) col = yellow;
		if (abs(a.y - (hw - 0.45)) < 0.09) col = white;
	} else if (xr && !zr) {
		if (a.y > 0.1 && a.y < 0.26) col = yellow;
		if (abs(a.y - (hw - 0.45)) < 0.09) col = white;
		if (a.x > hw + 0.6 && a.x < hw + 3.6 && a.y < hw - 0.7 && fract(p.y / 1.2) < 0.5) col = white;
	}
	if (zr && !xr && !highway) {
		if (a.x > 0.1 && a.x < 0.26) col = yellow;
		if (abs(a.x - (hw - 0.45)) < 0.09) col = white;
		if (a.y > hw + 0.6 && a.y < hw + 3.6 && a.x < hw - 0.7 && fract(p.x / 1.2) < 0.5) col = white;
	}
	// ıslak yol: koyulaşır ve parlar; çukurlarda su birikintisi
	float wet = city_wet;
	float n = vnoise(p * 0.3) * 0.65 + vnoise(p * 1.1 + 17.0) * 0.35;
	float puddle = smoothstep(0.6, 0.68, n) * smoothstep(0.35, 0.8, wet);
	col *= mix(1.0, 0.62, wet);
	col = mix(col, col * 0.55, puddle);
	float rough = mix(0.88, 0.32, wet);
	rough = mix(rough, 0.04, puddle);
	// yağmur damlası halkaları (birikintide)
	if (puddle > 0.01 && city_rain > 0.05) {
		vec2 cell = floor(p * 2.0);
		vec2 f = fract(p * 2.0) - 0.5;
		float ph = fract(TIME * 1.3 + hash(cell) * 7.0);
		float r = length(f) - ph * 0.5;
		float ring = (1.0 - smoothstep(0.0, 0.03, abs(r))) * (1.0 - ph) * city_rain * puddle;
		NORMAL_MAP = normalize(vec3(f * ring * 3.0 + 0.5, 1.0));
		NORMAL_MAP_DEPTH = 1.0;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.5, 0.8, wet);
}
