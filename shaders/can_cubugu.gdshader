shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Arenadaki rakiplerin üstündeki can çubuğu: kameraya döner, soldan doluluk kadar boyanır.

uniform float dolu = 1.0;
uniform vec3 renk : source_color = vec3(1.0, 0.5, 0.12);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 k = min(UV, 1.0 - UV) * vec2(10.0, 1.0);
	bool kenar = min(k.x, k.y) < 0.17;
	float x = (UV.x - 0.017) / 0.966;
	ALBEDO = kenar || x > dolu ? vec3(0.02) : renk;
}
