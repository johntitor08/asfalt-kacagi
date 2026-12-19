shader_type spatial;
// Polis helikopterinin ışık huzmesi (koni) ve yerdeki ışık lekesi: gündüz görünmez (guc = 0).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 renk : source_color = vec3(0.86, 0.93, 1.0);
uniform float guc = 1.0;
uniform bool leke = false;

void fragment() {
	float a;
	if (leke) {
		float r = length(UV - vec2(0.5)) * 2.0;
		a = smoothstep(1.0, 0.8, r) * (0.75 + 0.25 * smoothstep(0.75, 0.95, r));
	} else {
		float kenar = abs(dot(normalize(NORMAL), normalize(VIEW)));
		// yere doğru söner; kamera huzmenin içindeyken ekranı beyazlatmaz
		a = kenar * kenar * mix(1.0, 0.1, smoothstep(0.0, 0.9, UV.y)) * smoothstep(3.0, 30.0, -VERTEX.z);
	}
	ALBEDO = renk;
	ALPHA = a * guc;
}
