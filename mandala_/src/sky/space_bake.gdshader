// Космос для запекания в панораму (bake_space_skies.gd): прямоугольник = вся сфера (равнопромежуточная проекция,
// как читает её PanoramaSkyMaterial). Считается один раз, поэтому можно дорого: многослойный шум, звёзды с ореолом.
// Пресеты (цвета и доли) задаёт bake_space_skies.gd.
shader_type canvas_item;

uniform vec3 bg_top = vec3(0.004, 0.006, 0.02);
uniform vec3 bg_bottom = vec3(0.002, 0.003, 0.01);
// туманность: два цвета облаков, цвет ярких сгустков, сколько облаков и их яркость
uniform vec3 neb_a = vec3(0.1, 0.25, 0.8);
uniform vec3 neb_b = vec3(0.6, 0.1, 0.5);
uniform vec3 neb_hot = vec3(1.0, 0.8, 0.6);
uniform float neb_amount = 0.5;
uniform float neb_bright = 1.0;
uniform float neb_scale = 1.6;
// полоса млечного пути: наклон (нормаль плоскости полосы), ширина, яркость, тёмные пылевые прожилки
uniform vec3 band_normal = vec3(0.3, 0.9, 0.3);
uniform float band_width = 0.22;
uniform float band_bright = 0.0;
uniform vec3 band_color = vec3(0.9, 0.85, 1.0);
uniform float dust = 0.6;
// звёзды: плотность и яркость
uniform float star_density = 1.0;
uniform float star_bright = 1.0;
// спиральная галактика (0 — нет): направление, размер (рад), цвет ядра и рукавов, наклон диска
uniform float galaxy = 0.0;
uniform vec3 galaxy_dir = vec3(-0.35, 0.6, -1.0);
uniform float galaxy_size = 0.45;
uniform vec3 galaxy_core = vec3(1.0, 0.85, 0.55);
uniform vec3 galaxy_arm = vec3(0.6, 0.7, 1.0);
uniform float galaxy_tilt = 0.55;
uniform float seed = 0.0;
// вид: 0 — космос, 1 — голубое небо над морем облаков, 2 — небо и горы
uniform float mode = 0.0;
uniform vec3 sun_dir = vec3(0.35, 0.32, -0.88);
uniform float cloud_cover = 0.5;
uniform float dbg = 0.0;

float hash13(vec3 p) {
	p = fract(p * 0.1031 + seed * 0.0173);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}
vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973) + seed * 0.0131);
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}
float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
float fbm(vec3 p, int oct) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < oct; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s;
}
// тонкие «нити» туманности: 1 − |шум| даёт гребни
float ridged(vec3 p, int oct) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < oct; i++) {
		float n = 1.0 - abs(vnoise(p) * 2.0 - 1.0);
		s += a * n * n;
		p = p * 2.07 + vec3(4.1, 1.3, 7.7);
		a *= 0.5;
	}
	return s;
}

// звёзды одного слоя: в каждой клетке 3D-сетки — одна звезда (или нет), ищем в соседних клетках
vec3 stars(vec3 d, float scale, float prob, float px, float bright, float halo_k) {
	vec3 c = vec3(0.0);
	vec3 p = d * scale;
	vec3 cell = floor(p);
	for (int x = -1; x <= 1; x++)
	for (int y = -1; y <= 1; y++)
	for (int z = -1; z <= 1; z++) {
		vec3 id = cell + vec3(float(x), float(y), float(z));
		vec3 h = hash33(id);
		if (h.x > prob) continue;
		vec3 sp = normalize((id + hash33(id + 17.0)) / scale);
		float ang = length(d - sp);   // ≈ угол между направлениями
		float m = pow(hash13(id + 5.0), 14.0);   // яркость: почти все слабые, редкие — яркие
		float core = exp(-pow(ang / (px * (0.5 + 0.8 * m)), 2.0));
		// ореол только у ярких и не шире соседних клеток (иначе обрезается квадратом)
		float halo = exp(-pow(ang / (px * (2.0 + 6.0 * m) * halo_k + 1e-6), 2.0)) * 0.25 * m * step(0.01, halo_k);
		// цвет по «температуре»: красноватые, белые, голубые
		float t = h.y;
		vec3 col = t < 0.2 ? vec3(1.0, 0.7, 0.45) : (t < 0.6 ? vec3(1.0, 0.95, 0.88) : vec3(0.75, 0.85, 1.0));
		c += col * (core + halo) * (0.05 + 3.0 * m) * bright;
	}
	return c;
}

vec3 galaxy_color(vec3 d) {
	vec3 gz = normalize(galaxy_dir);
	float ang = acos(clamp(dot(d, gz), -1.0, 1.0));
	if (ang > galaxy_size * 1.6) return vec3(0.0);
	vec3 gx = normalize(cross(vec3(0.0, 1.0, 0.0), gz));
	vec3 gy = cross(gz, gx);
	// координаты на «экране» вокруг центра галактики, диск наклонён (сжат по одной оси)
	vec2 q = vec2(dot(d, gx), dot(d, gy)) / galaxy_size;
	float ct = cos(0.5), st = sin(0.5);
	q = vec2(ct * q.x - st * q.y, st * q.x + ct * q.y);
	q.y /= galaxy_tilt;
	float r = length(q);
	float a = atan(q.y, q.x);
	// два логарифмических спиральных рукава
	float arms = 0.5 + 0.5 * cos(2.0 * (a - 2.6 * log(r + 0.05)));
	arms = pow(arms, 3.0);
	float clumps = fbm(vec3(q * 9.0, 2.0), 4);
	float disc = exp(-r * 3.2) * (0.25 + 1.4 * arms * (0.5 + clumps));
	float dustl = 1.0 - 0.7 * smoothstep(0.45, 0.8, fbm(vec3(q * 6.0, 7.0), 4)) * smoothstep(0.08, 0.3, r);
	float core = exp(-pow(r / 0.09, 2.0)) * 3.0 + exp(-r / 0.12) * 0.8;
	vec3 col = galaxy_arm * disc * dustl + galaxy_core * core;
	return col * galaxy;
}

// ---------- дневное небо ----------

vec3 day_sky(vec3 d) {
	vec3 sun = normalize(sun_dir);
	float y = max(d.y, 0.0);
	// глубокая синева вверху, светлая лазурь у горизонта, тёплое сияние вокруг солнца
	vec3 c = mix(vec3(0.62, 0.78, 0.95), vec3(0.12, 0.3, 0.72), pow(smoothstep(0.0, 0.85, y), 0.6));
	float s = max(dot(d, sun), 0.0);
	c += vec3(1.0, 0.92, 0.75) * (pow(s, 8.0) * 0.35 + pow(s, 64.0) * 0.6);
	c += vec3(1.0, 0.98, 0.9) * smoothstep(0.9993, 0.9997, s) * 6.0;   // диск солнца
	return c;
}

// кучевые облака на «потолке»: проекция на плоскость, к горизонту гуще и мельче
vec3 clouds(vec3 d, vec3 c) {
	if (d.y < 0.015) return c;
	vec2 p = d.xz / (d.y + 0.06) * 0.55;
	float n = fbm(vec3(p, 1.3), 7);
	float cover = smoothstep(1.0 - cloud_cover - 0.05, 1.0 - cloud_cover + 0.25, n);
	// освещённость: сравнить с шумом чуть ближе к солнцу — сторона к солнцу светлее
	vec3 sun = normalize(sun_dir);
	float n2 = fbm(vec3(p + sun.xz * 0.08, 1.3), 5);
	float lit = clamp(0.75 + (n - n2) * 3.0, 0.45, 1.15);
	vec3 cc = mix(vec3(0.62, 0.68, 0.8), vec3(1.0, 0.98, 0.95), lit - 0.15);
	float fade = smoothstep(0.015, 0.12, d.y);
	return mix(c, cc, cover * fade * 0.92);
}

// море облаков внизу (стоишь над облаками)
vec3 cloud_sea(vec3 d) {
	float y = -d.y;
	vec2 p = d.xz / (y + 0.04) * 0.8;
	float n = fbm(vec3(p, 4.7), 7);
	float n2 = fbm(vec3(p + vec2(0.05, 0.05), 4.7), 5);
	float lit = clamp(0.8 + (n - n2) * 4.0, 0.5, 1.15);
	vec3 c = mix(vec3(0.7, 0.76, 0.88), vec3(1.0, 0.99, 0.96), lit * smoothstep(0.3, 0.7, n));
	// к горизонту — дымка цвета неба
	return mix(vec3(0.72, 0.84, 0.97), c, smoothstep(0.0, 0.25, y));
}

// гребень гряды по азимуту: шум по окружности (без шва), острые вершины
float range_h(float a, float freq, float sd) {
	vec3 q = vec3(cos(a), sin(a), sd) * freq;
	float h = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 6; i++) {
		float n = 1.0 - abs(vnoise(q) * 2.0 - 1.0);
		h += amp * n * n;
		q = q * 2.1 + vec3(3.1, 7.3, 1.9);
		amp *= 0.5;
	}
	return h;
}

vec3 mountains(vec3 d) {
	vec3 c = clouds(d, day_sky(d));
	vec3 haze = vec3(0.7, 0.8, 0.93);
	float a = atan(d.x, -d.z);
	vec3 sun = normalize(sun_dir);
	float sa = atan(sun.x, -sun.z);
	// четыре гряды от дальней к ближней: дальние высокие, в снегу и голубые от дымки; ближние ниже, в лесу
	for (int i = 0; i < 4; i++) {
		float k = float(i) / 3.0;
		float freq = mix(1.2, 3.2, k);
		float sd = 5.0 + float(i) * 7.0;
		float top = mix(0.0, -0.05, k) + mix(0.6, 0.26, k) * range_h(a, freq, sd);
		if (d.y >= top) continue;
		float below = top - d.y;
		// освещённость склона: наклон гребня (сглаженно) + рельеф из шума — сторона к солнцу светлее
		float slope = (range_h(a + 0.03, freq, sd) - range_h(a - 0.03, freq, sd)) * sign(sin(a - sa));
		vec2 q = vec2(a * mix(10.0, 22.0, k), d.y * mix(10.0, 22.0, k));
		float relief = ridged(vec3(q.x, q.y * 0.6, sd), 5);   // вытянуто по вертикали — промоины на склонах
		float face = clamp(0.5 - slope * 4.0 + (relief - 0.35) * 1.5 + (fbm(vec3(q * 2.5, sd), 4) - 0.5) * 0.6, 0.08, 1.0);
		vec3 rock = mix(vec3(0.1, 0.1, 0.12), vec3(0.46, 0.43, 0.41), face);
		vec3 forest = mix(vec3(0.04, 0.09, 0.05), vec3(0.13, 0.22, 0.12), face);
		// лес у подножия ближних гряд, выше — камень
		vec3 m = mix(rock, forest, smoothstep(0.03, 0.14, below) * smoothstep(0.2, 0.6, k));
		// снег: на высоких вершинах, неровной кромкой, на солнечной стороне ярче
		float snow_line = (0.02 + 0.09 * fbm(vec3(q * 0.7, sd + 1.0), 5)) * (1.0 - smoothstep(0.3, 0.7, k));
		float snow = (1.0 - smoothstep(snow_line, snow_line + 0.03, below)) * smoothstep(0.18, 0.32, top) * smoothstep(0.35, 0.65, relief + 0.15);
		m = mix(m, vec3(0.94, 0.95, 1.0) * (0.6 + 0.45 * face), snow);
		// дымка: дальние гряды почти цвета неба, к подножию дымка гуще
		float mist = mix(0.42, 0.03, k) + 0.15 * smoothstep(0.1, 0.5, below) * (1.0 - k);
		c = mix(m, haze, clamp(mist, 0.0, 0.9));
	}
	// ниже ближней гряды — лесистая долина, к горизонту в дымке
	if (d.y < -0.05) {
		vec2 g = d.xz / (-d.y + 0.05);
		vec3 valley = mix(vec3(0.04, 0.09, 0.05), vec3(0.15, 0.22, 0.1), smoothstep(0.3, 0.7, fbm(vec3(g * 4.0, 9.0), 6)));
		valley = mix(haze * 0.7, valley, smoothstep(-0.05, -0.2, d.y));
		c = mix(c, valley, smoothstep(-0.05, -0.1, d.y));
	}
	return c;
}

void fragment() {
	// UV → направление (как в PanoramaSkyMaterial: u = (atan(x, −z) + π) / 2π, v = acos(y) / π)
	float th = UV.x * 6.2831853 - 3.14159265;
	float ph = UV.y * 3.14159265;
	vec3 d = vec3(sin(th) * sin(ph), cos(ph), -cos(th) * sin(ph));
	float px = 6.2831853 / 4096.0;   // угол одного пикселя панорамы
	if (dbg > 0.5) {
		float best = 10.0;
		vec3 cell = floor(d * 45.0);
		for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
			vec3 id = cell + vec3(float(x), float(y), float(z));
			vec3 sp = normalize((id + hash33(id + 17.0)) / 45.0);
			best = min(best, length(d - sp));
		}
		vec3 hh = vec3(hash13(cell + 5.0), hash33(cell).x, pow(hash13(cell + 5.0), 6.0));
		COLOR = vec4(dbg < 1.5 ? vec3(best * 20.0) : hh, 1.0);
	}

	if (mode > 0.5) {
		vec3 c = mode < 1.5 ? (d.y >= 0.0 ? clouds(d, day_sky(d)) : cloud_sea(d)) : mountains(d);
		if (dbg < 0.5) COLOR = vec4(pow(clamp(c / (1.0 + c * 0.15), 0.0, 1.0), vec3(1.0 / 2.2)), 1.0);
	} else {
	vec3 col = mix(bg_bottom, bg_top, d.y * 0.5 + 0.5);

	// полоса млечного пути: мягкий свет из множества слабых звёзд + тёмные прожилки пыли
	float bd = dot(d, normalize(band_normal));
	float band = exp(-pow(bd / band_width, 2.0));
	float bn = fbm(d * 5.0, 6);
	float dl = smoothstep(0.42, 0.7, fbm(d * 7.0 + 3.0, 6)) * exp(-pow(bd / (band_width * 0.45), 2.0));
	col += band_color * band * band_bright * (0.35 + 0.9 * bn) * (1.0 - dust * dl);

	// туманность: облака (fbm с искажением координат) + нити (ridged) + горячие сгустки
	vec3 w = d * neb_scale;
	vec3 warp = vec3(fbm(w + 1.3, 4), fbm(w + 7.9, 4), fbm(w + 4.4, 4)) - 0.5;
	vec3 wp = w + warp * 1.6;
	float cloud = fbm(wp * 1.5, 7);
	float fil = ridged(wp * 2.2 + 5.0, 6);
	float mask = smoothstep(1.0 - neb_amount - 0.15, 1.0 - neb_amount + 0.35, fbm(w * 0.7 + 11.0, 4) + 0.25);
	float dens = smoothstep(0.35, 0.85, cloud) * mask;
	vec3 neb = mix(neb_a, neb_b, smoothstep(0.3, 0.7, fbm(wp * 0.9 + 2.0, 5)));
	col += neb * dens * neb_bright * 0.55;
	col += mix(neb_b, neb_hot, 0.5) * pow(fil, 4.0) * mask * neb_bright * 0.35;
	col += neb_hot * pow(smoothstep(0.6, 0.95, cloud), 3.0) * mask * neb_bright * 0.6;
	// тёмные облака пыли перед туманностью
	col *= 1.0 - 0.6 * smoothstep(0.55, 0.8, fbm(wp * 2.6 + 21.0, 5)) * mask;

	col += galaxy_color(d);

	// звёзды: мелкие частые, средние, редкие яркие; в полосе млечного пути — гуще
	float sd = star_density * (1.0 + 2.5 * band * band_bright);
	col += stars(d, 260.0, 0.05 * sd, px, 0.45 * star_bright, 0.0);
	col += stars(d, 120.0, 0.035 * star_density, px, 1.0 * star_bright, 0.0);
	col += stars(d, 45.0, 0.05 * star_density, px, 2.2 * star_bright, 0.6);

	// линейный цвет → sRGB для PNG
	col = max(col, vec3(0.0));
	col = col / (1.0 + col * 0.15);   // мягко поджать самые яркие места
	if (dbg < 0.5) COLOR = vec4(pow(clamp(col, 0.0, 1.0), vec3(1.0 / 2.2)), 1.0);
	}
}
