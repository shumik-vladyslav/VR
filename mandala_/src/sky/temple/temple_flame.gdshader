// Огни светильников храма (MultiMesh в temple.gd): живое пламя лицом к камере, стоит вертикально. У каждого свой ритм,
// а медленный сквозняк общий. Квадрат втрое больше самого пламени — вокруг дрожащее тёплое сияние.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float gain = 1.0;
varying flat float seed;
varying flat float flicker;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	seed = fract(sin(dot(at, vec3(12.99, 78.23, 37.72))) * 4375.85);
	flicker = 0.80 + 0.28 * noise(vec2(TIME * 5.0 + seed * 91.0, seed * 7.0)) + 0.10 * noise(vec2(TIME * 13.0, seed * 31.0));
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 side = normalize(cross(vec3(0, 1, 0), CAMERA_POSITION_WORLD - at) + vec3(1e-5, 0, 0));
	vec3 w = at + side * VERTEX.x * s + vec3(0, 1, 0) * VERTEX.y * s;
	VERTEX = w;
	MODELVIEW_MATRIX = VIEW_MATRIX;
}

void fragment() {
	// 1 = высота пламени; фитиль — в (0, 0)
	vec2 p = vec2((UV.x - 0.5) * 3.0, (1.0 - UV.y) * 3.0 - 1.0);
	float t = TIME + seed * 40.0;
	float high = 0.86 + 0.30 * noise(vec2(t * 2.1, seed * 9.0));     // тянется вверх и оседает
	float y = p.y / high;
	float up = clamp(y, 0.0, 1.0);
	float draught = sin(TIME * 0.9 + seed * 2.0) * 0.05 + (noise(vec2(TIME * 0.6, 3.7)) - 0.5) * 0.16;
	float x = p.x - draught * up * up;
	x -= (noise(vec2(seed * 17.0, y * 2.2 - t * 2.6)) - 0.5) * 0.24 * up * up;   // языки бегут вверх
	x -= (noise(vec2(seed * 53.0, y * 4.0 - t * 4.0)) - 0.5) * 0.06 * up * up;
	float w = 0.33 * pow(max(up, 0.0001), 0.55) * pow(1.0 - up, 0.85) + 0.0001;
	float d = abs(x) / w;
	float inside = step(0.0, y) * step(y, 1.0);
	float body = (1.0 - smoothstep(0.60, 1.0, d)) * inside * smoothstep(0.0, 0.05, y) * (1.0 - smoothstep(0.88, 1.0, y));
	float core = (1.0 - smoothstep(0.0, 0.75, d)) * smoothstep(0.10, 0.32, y) * (1.0 - smoothstep(0.40, 0.92, y));
	vec3 col = mix(vec3(1.0, 0.26, 0.02), vec3(1.0, 0.58, 0.08), smoothstep(0.1, 1.0, body));
	col = mix(col, vec3(1.0, 0.90, 0.55), core * 0.9);
	float blue = (1.0 - smoothstep(0.0, 0.14, y)) * inside;
	col = mix(col, vec3(0.16, 0.34, 1.0), blue * 0.45);
	float dense = body * mix(1.0, 0.55, blue);
	float r = length(vec2(p.x, (p.y - 0.42) * 0.85));
	float halo = (exp(-r * r * 9.0) * 0.42 + exp(-r * r * 2.6) * 0.13) * flicker * (1.0 - smoothstep(0.9, 1.4, r));
	float a = dense + halo * (1.0 - dense);
	ALBEDO = (col * 1.2 * flicker * dense + vec3(1.0, 0.60, 0.22) * 1.15 * halo * (1.0 - dense)) / max(a, 0.001) * gain;
	ALPHA = a;
}
