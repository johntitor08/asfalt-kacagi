shader_type spatial;
// Hazır araç modelleri (Kenney Car Kit) gölgeli tonlar içeren tek bir renk paleti dokusu kullanır.
// Gövde boyasının renk tonundaki (paint_hue) pikseller, parlaklıkları korunarak araca özel
// renge (paint_to) çevrilir. burnt yanmış aracı karartır. Hesap sRGB'de yapılır.

uniform sampler2D tex : filter_nearest;
uniform float paint_hue = 0.0;
uniform float paint_val = 1.0;
uniform float hue_tol = 0.045;
instance uniform vec3 paint_to = vec3(1.0, 0.0, 0.0);
instance uniform float recolor = 1.0;
instance uniform float burnt = 0.0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	vec3 h = rgb2hsv(c);
	float dh = abs(h.x - paint_hue);
	dh = min(dh, 1.0 - dh);
	float paint = recolor * step(dh, hue_tol) * step(0.3, h.y) * step(0.25, h.z);
	vec3 rc = clamp(paint_to * clamp(h.z / paint_val, 0.55, 1.35), 0.0, 1.0);
	vec3 o = mix(c, rc, paint);
	ALBEDO = mix(to_linear(o), vec3(0.03), burnt);
	ROUGHNESS = mix(mix(0.62, 0.3, paint), 0.95, burnt);
	METALLIC = 0.25 * paint * (1.0 - burnt);
}
