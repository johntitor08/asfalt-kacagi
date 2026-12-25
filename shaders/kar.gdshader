shader_type spatial;
// Kar: rengi köşelerden gelir (alfa: ezilmiş pist). Pistte ezme aracının şeritleri ve ince fitil çizgileri,
// dışında yumuşak dalgalar; yakında güneşte parlayan kristaller.

varying vec3 wpos;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float dalga(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float g = COLOR.a;
	float d = length(VERTEX);
	float serit = smoothstep(0.42, 0.5, abs(fract(UV.x / 5.2) - 0.5));
	float fitil = sin(UV.x * 42.0) * exp(-d / 13.0);
	float yumus = dalga(wpos.xz * 0.35) * 0.6 + dalga(wpos.xz * 1.3) * 0.4;
	c *= mix(0.93 + 0.1 * yumus, 1.0 - 0.09 * serit + 0.045 * fitil, g);
	ALBEDO = c;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
	vec2 cell = floor(wpos.xz * 26.0);
	float kristal = step(0.9965, hash(cell + floor(VIEW.xy * 14.0)));
	EMISSION = c * kristal * 0.7 * exp(-d / 16.0);
}
