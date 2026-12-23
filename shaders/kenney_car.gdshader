shader_type spatial;
// Hazır araç modelleri (Kenney Car Kit) gölgeli tonlar içeren tek bir renk paleti dokusu kullanır.
// Gövde boyasının renk tonundaki (paint_hue) pikseller, parlaklıkları korunarak araca özel
// renge (paint_to) çevrilir. burnt yanmış aracı karartır. Hesap sRGB'de yapılır.
// Kendi modellerimizin (tools/blender) paletindeki bazı renkler malzeme de seçer: cam, krom, jant, far, stop.

uniform sampler2D tex : filter_nearest;
uniform float paint_hue = 0.0;
uniform float paint_val = 1.0;
uniform float hue_tol = 0.045;
uniform vec3 paint_to = vec3(1.0, 0.0, 0.0);
uniform float recolor = 1.0;
uniform float burnt = 0.0;
uniform float head_em = 0.0;  // farın ve stopun parlaklığı
uniform float tail_em = 0.0;

float is(vec3 c, vec3 ref) {
	return 1.0 - step(0.035, distance(c, ref));
}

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
	float glass = is(c, vec3(0.30, 0.34, 0.38));
	float chrome = is(c, vec3(0.80, 0.81, 0.83));
	float rim = is(c, vec3(0.62, 0.64, 0.67));
	float gloss = is(c, vec3(0.07, 0.08, 0.10));
	float head = is(c, vec3(1.0, 0.92, 0.25));
	float tail = is(c, vec3(0.85, 0.06, 0.06));
	vec3 lin = to_linear(o);
	lin = mix(lin, vec3(0.012, 0.016, 0.02), glass);
	lin = mix(lin, vec3(0.75, 0.76, 0.74), head);
	// boya: eğik bakışta koyulaşan metalik ton, üstünde vernik
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	lin *= mix(1.0, mix(0.72, 1.08, ndv), max(paint, gloss));
	ALBEDO = mix(lin, vec3(0.03), burnt);
	float rough = mix(0.62, 0.34, max(paint, gloss));
	rough = mix(rough, 0.06, glass);
	rough = mix(rough, 0.16, chrome);
	rough = mix(rough, 0.32, rim);
	rough = mix(rough, 0.12, max(head, tail));
	ROUGHNESS = mix(rough, 0.95, burnt);
	METALLIC = (0.28 * paint + 0.85 * chrome + 0.6 * rim) * (1.0 - burnt);
	SPECULAR = mix(0.5, 0.75, glass);
	EMISSION = (vec3(1.0, 0.94, 0.8) * head_em * head + vec3(1.0, 0.03, 0.02) * tail_em * tail) * (1.0 - burnt);
}
