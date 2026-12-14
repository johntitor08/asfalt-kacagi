shader_type spatial;
// Blender bina modellerinin pencere camı. Her pencere dünya konumundan bir kimlik alır; gece
// (city_night) bunların bir kısmı içeriden sıcak ya da soğuk ışıkla yanar (building.gdshader gibi).

global uniform float city_night;

varying vec3 wpos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 id = floor(wpos.xz * 0.6) + floor(wpos.y / 2.8) * vec2(17.0, 31.0);
	float h = hash(id);
	ALBEDO = mix(vec3(0.02, 0.03, 0.045), vec3(0.09, 0.12, 0.16), h);
	ROUGHNESS = 0.08;
	METALLIC = 0.35;
	float lit = step(0.55, hash(id * 1.37 + 7.1));
	vec3 lamp = mix(vec3(1.0, 0.72, 0.4), vec3(0.75, 0.85, 1.0), step(0.75, hash(id + 3.3)));
	EMISSION = lamp * lit * city_night * (0.7 + h);
}
