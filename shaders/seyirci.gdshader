shader_type spatial;
// Hurda Arenası'nın seyircileri: tek MultiMesh. UV.x: 0 gömlek (örnek rengi), 0.5 pantolon, 1 ten;
// UV.y: 1 kollar (coşunca kalkar). INSTANCE_CUSTOM: x faz, y ten tonu, z yerinde durmazlık.

uniform float cosku = 0.0;

varying vec3 renk;

void vertex() {
	float faz = INSTANCE_CUSTOM.x * 6.283;
	float k = cosku * (0.35 + 0.65 * INSTANCE_CUSTOM.z);
	float zip = max(0.0, sin(TIME * (7.0 + 3.0 * INSTANCE_CUSTOM.z) + faz));
	VERTEX.y += zip * 0.32 * k + UV.y * 0.38 * smoothstep(0.1, 0.5, k);
	VERTEX.x += sin(TIME * 1.4 + faz) * 0.03 * VERTEX.y;
	vec3 ten = mix(vec3(0.95, 0.76, 0.6), vec3(0.45, 0.29, 0.19), INSTANCE_CUSTOM.y);
	renk = UV.x < 0.25 ? COLOR.rgb : (UV.x < 0.75 ? vec3(0.12, 0.13, 0.17) : ten);
}

void fragment() {
	ALBEDO = renk;
	ROUGHNESS = 0.95;
}
