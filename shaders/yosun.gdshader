shader_type spatial;
render_mode cull_disabled;
// Yosun ve deniz çayırı: kökü sabit, ucu akıntıyla salınır. UV.y: kökten yükseklik (0-1).

uniform float isik = 1.0;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float k = UV.y * UV.y;
	float t = TIME * 0.8 + o.x * 0.21 + o.z * 0.17;
	VERTEX.x += (sin(t - UV.y * 2.4) * 0.16 + 0.07) * k * length(MODEL_MATRIX[1].xyz) / length(MODEL_MATRIX[0].xyz);
	VERTEX.z += cos(t * 0.8 - UV.y * 2.0) * 0.1 * k * length(MODEL_MATRIX[1].xyz) / length(MODEL_MATRIX[2].xyz);
}

void fragment() {
	vec3 c = COLOR.rgb * COLOR.rgb;
	ALBEDO = c;
	ROUGHNESS = 0.8;
	EMISSION = c * (0.08 + 0.3 * UV.y) * isik;
}
