// Храм (temple.gd): свет и цвет уже запечены в текстуру, лампы сцены его не меняют — поэтому он одинаков во всех сценах.
// Золото и полированный пол отражают сам зал: панорама зала из середины (pano) с поправкой на место точки в зале.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform sampler2D baked : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D pano : source_color, filter_linear_mipmap, repeat_enable;
uniform float gain = 1.0;
uniform float shine = 0.0;    // золото
uniform float polish = 0.0;   // пол
uniform float sheen = 0.0;    // блик на резном мраморе
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;

const vec3 EYE = vec3(0.0, 2.9, 0.0);          // откуда снята панорама
const vec3 LO = vec3(-18.0, 0.0, -18.0);
const vec3 HI = vec3(18.0, 13.0, 18.0);

varying vec3 at;      // точка и взгляд в осях всего зала (деталь — повёрнутая четверть, поворот — в MODEL_MATRIX)
varying vec3 ray;
varying vec3 hall_n;
varying vec3 hall_t;
varying vec3 hall_b;
uniform mat3 turn = mat3(1.0);

void vertex() {
	at = turn * VERTEX;
	ray = turn * (VERTEX - (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz);
	hall_n = turn * NORMAL;
	hall_t = turn * TANGENT;
	hall_b = turn * BINORMAL;
}

vec3 hall(vec3 r, float lod) {
	vec3 k = max((LO - at) / r, (HI - at) / r);      // до стен коробки зала
	vec3 d = normalize(at + r * max(min(k.x, min(k.y, k.z)), 0.0) - EYE);
	return textureLod(pano, vec2(0.5 + atan(d.x, -d.z) / TAU, acos(clamp(d.y, -1.0, 1.0)) / PI), lod).rgb;
}

void fragment() {
	vec3 c = texture(baked, UV).rgb;
	if (shine + polish + sheen > 0.0) {
		vec3 v = normalize(ray);
		vec3 n = normalize(hall_n);
		if (polish == 0.0) {   // рельеф резьбы: блик идёт по каждой складке
			vec3 m = texture(relief, UV).rgb * 2.0 - 1.0;
			m.z = sqrt(max(1.0 - dot(m.xy, m.xy), 0.0));
			n = normalize(hall_t * m.x + hall_b * m.y + n * m.z);
		}
		float bumpy = clamp(length(fwidth(n)) * 1.6, 0.0, 1.0);   // мелкая резьба вдали: отражение мягче, без мельтешения
		vec3 r = reflect(v, n);
		r += vec3(lessThan(abs(r), vec3(1e-4))) * 1e-4;
		float f = pow(1.0 - clamp(-dot(v, n), 0.0, 1.0), 5.0);
		if (shine > 0.0) {
			// металл: своего цвета почти нет, видно отражение зала, окрашенное золотом; запечённая яркость — сколько
			// света доходит до точки (в углублениях резьбы отражение гаснет)
			float light = dot(c, vec3(0.45, 0.50, 0.05));
			float open = smoothstep(0.0, 0.30, light);
			vec3 wide = hall(r, 4.6);
			vec3 sharp = hall(r, 3.2 + 1.5 * bumpy);
			float glint = max(dot(sharp, vec3(0.35, 0.45, 0.20)) - 0.42, 0.0);   // окна и огни вспыхивают ярче
			vec3 m = wide * 0.50 + sharp * 0.50;
			m = m / (1.0 + 0.55 * max(m.r, max(m.g, m.b)));   // яркое сжимается, а не выгорает в белое
			m *= 1.2;
			vec3 tint = mix(vec3(1.0, 0.60, 0.17), vec3(1.0, 0.86, 0.55), max(f, clamp(glint * 0.9, 0.0, 0.7)));
			c = c / (1.0 + 0.8 * light) * mix(1.0, 0.36, shine) + (m + glint * 0.55) * tint * mix(0.18, 1.0, open) * shine;
		} else if (sheen > 0.0) {
			float open = smoothstep(0.03, 0.30, dot(c, vec3(0.4, 0.5, 0.1)));
			c = c * (1.0 - 0.3 * f * sheen) + hall(r, 3.0) * (0.05 + 0.45 * f) * open * sheen;
		} else {
			vec3 m = hall(r, 2.2);
			m = mix(vec3(dot(m, vec3(0.3, 0.6, 0.1))), m, 0.55);   // отражение в камне бледнее самого зала
			c = c * (1.0 - 0.6 * f) + m * (0.07 + 0.75 * f) * polish;
		}
	}
	ALBEDO = c * gain;
}
