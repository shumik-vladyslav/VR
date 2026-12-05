shader_type spatial;
// Фигура как золотая статуя: цвет — золото, а яркость берётся из обычной текстуры модели (чтобы были видны глаза,
// узоры, украшения), впадины чуть темнее по AO. Рельеф — та же normal map. Лёгкое собственное свечение
// не даёт фиолетовому небу мандалы перекрасить металл в розовый.
// Материал собирает deity_kit.gd (gold_material) из обычного материала модели.
render_mode cull_back;

uniform sampler2D base_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool has_base = true;
uniform vec4 base_color = vec4(1.0);   // линейный цвет материала (у текстурных — белый)
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal = false;
uniform float normal_depth = 1.0;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 ao_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform bool has_ao = false;
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);
uniform float alpha_clip = 0.0;        // для листьев, волос и т. п. с вырезанием по прозрачности

uniform vec3 gold = vec3(1.0, 0.78, 0.28);   // золото в sRGB
uniform float dark = 0.7;       // насколько темнеют самые тёмные места текстуры
uniform float lum_lo = 0.16;
uniform float lum_hi = 0.92;
uniform float ao_pow = 0.2;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.25;
uniform float glow = 0.1;

void vertex() {
	UV = UV * uv1_scale.xy + uv1_offset.xy;
}

void fragment() {
	vec4 c = has_base ? texture(base_tex, UV) * base_color : base_color;
	vec3 s = pow(max(c.rgb, vec3(0.0)), vec3(1.0 / 2.2));
	float lum = dot(s, vec3(0.2126, 0.7152, 0.0722));
	float f = dark + (1.0 - dark) * clamp((lum - lum_lo) / (lum_hi - lum_lo), 0.0, 1.0);
	if (has_ao) {
		float occ = clamp(dot(texture(ao_tex, UV), ao_channel), 0.0, 1.0);
		f *= pow(occ, ao_pow);
		AO = occ;   // как у обычного материала: во впадинах меньше отражений неба и пола
	}
	vec3 a = pow(gold * f, vec3(2.2));
	ALBEDO = a;
	METALLIC = 1.0;
	ROUGHNESS = roughness_value;
	EMISSION = a * glow;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
	}
	// ALPHA_CLIP — deity_kit.gd подставляет сюда вырезание по прозрачности только для таких материалов (листья, волосы):
	// без него у проступающей фигуры часть деталей рисуется непрозрачной
}
