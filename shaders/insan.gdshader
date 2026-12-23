shader_type spatial;
// Kendi insan modellerimiz (tools/blender/insanlar.py). Dosyada renk yoktur: UV.x renk yuvasını, UV.y'nin
// kesri ton çarpanını (0.5 = aynen), tam kısmı bölümü verir (1 saç, 2 şapka, 3 sakal bölgesi, 4 bıyık).
// Renkleri HumanModel kişiye göre koyar (pal, SLOTS sırasıyla).

uniform vec3 pal[16] : source_color;
uniform float sakal = 0.0;  // sakal bölgesi: 0 ten, 1 saç rengi
uniform int gizle = 0;      // çizilmeyen bölümler (bit): oyuncunun saçı ve şapkası ayrı parçadır

varying flat float beard;

void vertex() {
	int part = int(UV.y);
	beard = part == 3 ? sakal : 0.0;
	if (((gizle >> part) & 1) == 1 && part > 0) {
		VERTEX = vec3(0.0, 1.0, 0.0);  // yüzler bir noktada toplanır
	}
}

void fragment() {
	int k = int(UV.x * 16.0);
	vec3 c = mix(pal[k], pal[3], beard) * (fract(UV.y) * 2.0);
	float skin = (k == 0 || k == 10) ? 1.0 - beard : 0.0;
	float eye = (k == 8 || k == 9) ? 1.0 : 0.0;
	float metal = k == 12 ? 1.0 : 0.0;
	float band = k == 15 ? 1.0 : 0.0;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// tende kenara doğru sıcak ton, kumaşta kadife gibi hafif açılma
	c = mix(c, c * vec3(1.12, 0.92, 0.86), skin * edge * 0.6);
	c += c * (1.0 - skin) * (1.0 - metal) * pow(edge, 3.0) * 0.35;
	ALBEDO = c;
	ROUGHNESS = mix(mix(mix(0.88, 0.62, skin), 0.18, eye), 0.34, metal);
	METALLIC = metal * 0.75;
	SPECULAR = mix(0.35, 0.6, max(eye, metal));
	EMISSION = c * band * 0.12;
}
