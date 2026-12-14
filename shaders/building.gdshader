shader_type spatial;

// Her bina kendi rengini instance parametresiyle alır (tek materyal, çok bina).
instance uniform vec3 base_color = vec3(0.6, 0.6, 0.6);
global uniform float city_night; // 0 gündüz, 1 gece (DayNightCycle ayarlar)

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 base = pow(base_color, vec3(2.2));
	vec3 col = base;
	float rough = 0.85;
	float metal = 0.0;
	if (abs(n.y) < 0.5) {
		float u = abs(n.x) > 0.5 ? wpos.z : wpos.x;
		float v = wpos.y;
		vec2 g = vec2(u / 3.0, v / 3.5);
		vec2 cell = fract(g);
		bool win = cell.x > 0.15 && cell.x < 0.85 && cell.y > 0.22 && cell.y < 0.82 && v > 3.2;
		if (win) {
			float h = hash(floor(g) + floor(wpos.xz * 0.05));
			col = mix(vec3(0.015, 0.025, 0.04), vec3(0.08, 0.11, 0.15), h);
			rough = 0.08;
			metal = 0.35;
			// Gece: pencerelerin bir kısmı içeriden yanar (sıcak ya da soğuk ışık).
			vec2 wid = floor(g) + floor(wpos.xz * 0.05) * 13.0;
			float lit = step(0.6, hash(wid * 1.37 + 7.1));
			vec3 lamp = mix(vec3(1.0, 0.72, 0.4), vec3(0.75, 0.85, 1.0), step(0.75, hash(wid + 3.3)));
			EMISSION = lamp * lit * city_night * (0.7 + h * 1.0);
		} else if (v < 3.2) {
			col = base * 0.5;
		}
	} else {
		col = base * 0.45;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
}
