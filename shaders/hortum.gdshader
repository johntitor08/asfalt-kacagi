shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Hortumun gövdesi. Ağ birim silindirdir: UV.x çevre, UV.y yükseklik (0 yerde, 1 bulutta); biçimi burada verilir.
// etek > 0: yerdeki toz eteği.

uniform sampler2D doku : repeat_enable, filter_linear_mipmap;
uniform float cekirdek = 8.0;
uniform float boy = 125.0;
uniform float guc = 1.0;          // 0..1: buluttan iner, dağılırken geri çekilir
uniform float etek = 0.0;
uniform float kat = 0.0;          // iç katman 0, dış katman 1
uniform float hiz = 1.0;
uniform float isik = 1.0;
uniform vec2 yatis = vec2(0.0);
uniform vec3 koyu : source_color = vec3(0.17, 0.18, 0.19);
uniform vec3 acik : source_color = vec3(0.52, 0.54, 0.53);
uniform vec3 toz : source_color = vec3(0.33, 0.29, 0.235);
varying vec3 disari;      // yüzeyin dışa bakan yönü (görüş uzayında)
varying float icinde;     // kamera hortumun içinde mi

vec2 egri(float y) {
	return yatis * y * y * 26.0 + vec2(sin(y * 4.2 + TIME * 0.7), cos(y * 3.6 + TIME * 0.55)) * y * (1.0 - y * 0.45) * 7.0;
}

void vertex() {
	float y = UV.y;
	vec2 d = vec2(cos(UV.x * TAU), sin(UV.x * TAU));
	float r;
	float h;
	if (etek > 0.0) {
		float dal = sin(UV.x * TAU * 3.0 + TIME * 2.3) + 0.6 * sin(UV.x * TAU * 5.0 - TIME * 1.7);
		r = cekirdek * (0.85 + 0.75 * sin(y * 2.2) + 0.12 * dal) * (1.0 + kat * 0.55);
		h = (y * (1.0 + 0.2 * dal) - 0.04) * cekirdek * (2.1 - 0.5 * kat);
	} else {
		r = cekirdek * (0.62 + 0.22 * exp(-y * 22.0) + 0.75 * y + 4.6 * y * y * y * y) * (1.0 + kat * 0.42);
		r *= 1.0 + 0.09 * sin(y * 17.0 - TIME * 3.1) + 0.06 * sin(UV.x * TAU * 2.0 + y * 9.0 - TIME * 4.0);
		h = y * boy;
	}
	vec2 o = egri(h / boy);
	VERTEX = vec3(d.x * r + o.x, h, d.y * r + o.y);
	NORMAL = normalize(vec3(d.x, -0.25 * y, d.y));
	disari = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float uzak = distance(CAMERA_POSITION_WORLD.xz, MODEL_MATRIX[3].xz);
	icinde = 1.0 - smoothstep(cekirdek * 1.5, cekirdek * 2.4, uzak);  // ön duvar yakında saydam: arka duvar ondan önce belirir
}

void fragment() {
	float y = UV.y;
	float don = TIME * (0.42 - 0.2 * kat) * hiz;
	vec2 a = vec2(UV.x * 2.0 + don + y * 1.4, y * 2.2 - TIME * 0.12);
	vec2 b = vec2(UV.x * 5.0 + don * 2.3 + y * 3.1, y * 5.0 - TIME * 0.3);
	float n = texture(doku, a).r * 0.65 + texture(doku, b).g * 0.35;
	float serit = texture(doku, vec2(UV.x * 1.0 + don + y * 2.6, y * 0.35)).g;
	float yuz = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float k = smoothstep(0.0, 0.62, yuz);
	vec3 c = mix(koyu, acik, clamp(n * 1.25 - 0.12 + serit * 0.35 - 0.2, 0.0, 1.0));
	float alfa;
	if (etek > 0.0) {
		c = mix(toz * 0.6, toz * 1.2, n);
		alfa = smoothstep(0.3, 0.85, n + 0.45 * (1.0 - y) - 0.12) * smoothstep(0.0, 0.8, yuz) * (1.0 - smoothstep(0.15, 1.0, y)) * smoothstep(0.0, 0.16, y) * mix(0.8, 0.5, kat) * guc;
	} else {
		c = mix(c, toz * (0.5 + n * 0.8), exp(-y * 13.0) * 0.8);
		alfa = k * mix(0.93 + 0.2 * n, smoothstep(0.38, 0.8, n) * 0.6, kat);
		alfa *= 1.0 - smoothstep(0.86, 1.0, y);
		float uc = 1.02 - guc * 1.08;                          // aşağıya doğru uzar
		alfa *= smoothstep(uc - 0.02, uc + 0.12, y + (n - 0.5) * 0.08);
	}
	if (etek <= 0.0) {  // arka yüz öndekinin üstüne çizilip tırtık yapmasın; içerideyken yalnızca o görünür
		alfa *= max(smoothstep(-0.05, 0.05, dot(disari, VIEW)), icinde);
	}
	float yakin = length(VERTEX);  // kameranın dibindeki duvar, içinde savrulan aracı örtmesin
	alfa *= etek > 0.0 ? mix(0.22, 1.0, smoothstep(5.0, 24.0, yakin)) : mix(0.12, 1.0, smoothstep(9.0, 22.0, yakin));
	c *= isik;
	c *= min(1.0, 0.62 / max(max(c.r, c.g), max(c.b, 0.001)));  // öğle güneşinde ve şimşekte beyaza patlamasın
	ALBEDO = c;
	ALPHA = clamp(alfa, 0.0, 1.0);
}
