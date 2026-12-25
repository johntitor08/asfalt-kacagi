shader_type spatial;
render_mode cull_disabled;
// Su altındaki her şey: rengi paletten ya da köşe renginden alır, üstüne güneşin dalgalardan geçerken
// çizdiği oynak ışık ağı düşer. Derine indikçe ışık söner. isik: güneşin gücü (Dive.tint yazar).

uniform sampler2D palet : source_color, filter_nearest;
uniform bool boyali = false;
uniform float isik = 1.0;

varying vec3 wpos;
varying vec3 wn;

float ag(vec2 p, float t) {
	p = mod(p, 6.2831853) - 250.0;
	vec2 i = p;
	float c = 1.0;
	for (int n = 0; n < 3; n++) {
		float s = t * (1.0 - 3.5 / float(n + 1));
		i = p + vec2(cos(s - i.x) + sin(s + i.y), sin(s - i.y) + cos(s + i.x));
		c += 1.0 / length(vec2(p.x / (sin(i.x + s) / 0.005), p.y / (cos(i.y + s) / 0.005)));
	}
	c = 1.17 - pow(c / 3.0, 1.4);
	return clamp(pow(abs(c), 8.0), 0.0, 1.6);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = boyali ? COLOR.rgb * COLOR.rgb : texture(palet, UV).rgb;
	ALBEDO = c;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	float up = clamp((FRONT_FACING ? wn.y : -wn.y) * 0.75 + 0.35, 0.0, 1.0);
	float near = exp(-length(VERTEX) / 34.0);
	EMISSION = c * ag(wpos.xz * 0.62 + wpos.y * 0.11, TIME * 0.42) * up * isik * near * exp(wpos.y * 0.045) * 1.9;
}
