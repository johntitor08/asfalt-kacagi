shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Su yüzünden inen ışık huzmesi (kesişen iki levha). UV.y: 0 yüzeyde, 1 dipte.

uniform float isik = 1.0;
varying float faz;

void vertex() { faz = dot(MODEL_MATRIX[3].xz, vec2(0.37, 0.61)); }

void fragment() {
	float s = sin(UV.x * 3.14159);
	float bant = 0.6 + 0.4 * sin(UV.x * 17.0 + faz * 3.0 + TIME * 0.5);
	float d = length(VERTEX);
	float k = smoothstep(2.0, 9.0, d) * exp(-d / 26.0) * pow(1.0 - UV.y, 1.3) * smoothstep(0.0, 0.16, UV.y) * s * s * bant * (0.65 + 0.35 * sin(TIME * 0.6 + faz));
	ALBEDO = vec3(0.45, 0.85, 0.85);
	ALPHA = clamp(k * isik * 0.34, 0.0, 1.0);
}
