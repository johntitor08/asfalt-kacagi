shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Suyun alttan görünen yüzü: tepeye bakınca aydınlık bir pencere, yana doğru denizin kendi rengi.

uniform vec3 gok : source_color = vec3(0.62, 0.9, 0.95);
uniform vec3 deniz : source_color = vec3(0.05, 0.36, 0.44);
varying vec3 wpos;

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wpos.xz;
	float a = sin(p.x * 0.9 + TIME * 1.3) + sin(p.y * 0.7 - TIME * 1.1 + p.x * 0.3) + 0.6 * sin(p.x * 2.3 - p.y * 1.9 + TIME * 2.2);
	float b = sin(p.y * 1.1 + TIME * 1.6) + sin(p.x * 0.5 + p.y * 0.4 - TIME * 0.9) + 0.6 * sin(p.y * 2.7 + p.x * 1.3 - TIME * 2.6);
	vec3 v = normalize(wpos - CAMERA_POSITION_WORLD);
	float up = v.y + (a * v.x + b * v.z) * 0.07;
	float win = smoothstep(0.5, 0.74, up);
	float glint = pow(clamp(0.5 + 0.17 * (a + b), 0.0, 1.0), 4.0);
	ALBEDO = mix(deniz * (0.8 + 0.5 * glint), gok * (0.75 + 0.6 * glint), win);
}
