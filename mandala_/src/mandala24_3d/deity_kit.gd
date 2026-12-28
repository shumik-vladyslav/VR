extends RefCounted
## 3D-фигуры мандалы 24 божеств.
## Готовые модели: Датта (как в «Теургии 1»), Шива и его пять форм-Брахм. Остальные делаются на основе божества медитации по своим картинкам
## (images/mandala24/parts/<id>.png) и лежать в models/gods/mandala24_3d/<id>.glb — сцена подхватит файл сама.
## Пока модели нет, сцена ставит на это место картинку.

const KIT_DIR := "res://models/gods/mandala24_3d/"

## Датта — как в «Теургии 1»: несколько моделей в одной точке (со своим лотосом)
const DATTA_PARTS := [
	"res://models/gods/teurgia1/Shkura.glb",
	"res://models/gods/teurgia1/rose/rose.tscn",
	"res://models/gods/teurgia1/mala/mala.tscn",
	"res://models/gods/teurgia1/main/datta.tscn",
	"res://models/gods/teurgia1/others/chetki.tscn",
	"res://models/gods/teurgia1/others/lotos.tscn",
	"res://models/gods/teurgia1/others/tilaki.tscn",
]
## Шива и его формы — готовые модели (Шива из «Теургии 1», пять Брахм из «Мандалы 5»)
const READY := {
	"shiva": "res://models/gods/teurgia1/shiva/Shiva.tscn",
	"sadyojata": "res://models/gods/round1/sadjodjata/Sadjodzata.glb",
	"vamadeva": "res://models/gods/round1/vamadeva/Vamadeva.glb",
	"aghora": "res://models/gods/round1/aghora/Aghora.glb",
	"tatpurusha": "res://models/gods/round1/tatpurusha/Tatpurusha.glb",
	"ishana_brahma": "res://models/gods/round1/ishana/Ishana.glb",
}
## Основа для остальных божеств — божество медитации из «Теургии 1» (этап 6, src/practice/transformation.gd):
## копия Датты с одной головой и двумя руками, без атрибутов, на лотосе Датты
const Transformation := preload("res://src/practice/transformation.gd")
## Брахма в зените и Вишну в надире — те же фигуры
const SAME_AS := {"brahma_zenith": "brahma", "vishnu_nadir": "vishnu"}

## Середина тела — отсюда расходится сияние. В долях роста фигуры: вправо и вперёд от середины модели, вверх от её низа.
## Середина самой модели не подходит: её сдвигают лебедь, бык, флаг, оружие, а снизу лотос или камень.
## Нет в списке — берётся BODY_CENTER_DEFAULT; поменялась модель — проверить и её строку
const BODY_CENTER := {
	"datta": Vector3(-0.015, 0.65, 0.0),
	"sadyojata": Vector3(-0.02, 0.64, -0.03),
	"vamadeva": Vector3(0.0, 0.59, -0.02),
	"aghora": Vector3(0.0, 0.6, -0.06),
	"tatpurusha": Vector3(0.0, 0.66, -0.01),
	"ishana_brahma": Vector3(-0.005, 0.55, -0.12),
	"brahma": Vector3(-0.02, 0.6, -0.08),
	"sarasvati": Vector3(-0.01, 0.6, -0.06),
	"vishnu": Vector3(-0.01, 0.6, -0.02),
	"lakshmi": Vector3(0.0, 0.56, -0.09),
	"shiva": Vector3(-0.005, 0.55, -0.12),
	"parvati": Vector3(0.01, 0.56, -0.11),
	"maheshvara": Vector3(0.01, 0.6, -0.04),
	"ganesha": Vector3(-0.01, 0.58, -0.07),
	"kubera": Vector3(0.0, 0.6, -0.06),
	"ishana": Vector3(0.03, 0.58, -0.01),
	"indra": Vector3(-0.1, 0.64, 0.09),
	"agni": Vector3(0.03, 0.58, 0.0),
	"dharmaraja": Vector3(-0.115, 0.66, 0.0),
	"nirriti": Vector3(-0.005, 0.59, -0.03),
	"varuna": Vector3(-0.02, 0.6, -0.03),
	"vayu": Vector3(-0.05, 0.53, -0.06),
}
const BODY_CENTER_DEFAULT := Vector3(0.0, 0.58, 0.0)

## Золотая статуя вместо цвета (переключается в меню сцены): шейдер берёт текстуры обычного материала
const GOLD_SHADER := preload("res://src/mandala24_3d/gold_statue.gdshader")
static var _gold_variants := {}          # варианты шейдера: двусторонний и/или с вырезанием (_gold_shader)
static var _gold_mats := {}              # обычный материал → его золотой вариант (один на всех)

## Какая модель стоит за божеством (Брахма в зените — тот же Брахма)
static func model_id(id: String) -> String:
	return SAME_AS.get(id, id)

## Сделать фигуру золотой или вернуть ей цвет
static func set_gold(root: Node, gold: bool) -> void:
	for c in root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		if not mi.has_meta("colour_mats"):
			if not gold:
				continue
			var own := []
			for s in mi.get_surface_override_material_count():
				own.append(mi.get_surface_override_material(s))
			mi.set_meta("colour_mats", own)
			mi.set_meta("colour_override", mi.material_override)
		var own: Array = mi.get_meta("colour_mats")
		var over: Material = mi.get_meta("colour_override")
		if gold:
			if over is BaseMaterial3D:
				mi.material_override = gold_material(over)
			for s in own.size():
				var src: Material = own[s] if own[s] != null else mi.mesh.surface_get_material(s)
				mi.set_surface_override_material(s, gold_material(src) if src is BaseMaterial3D else own[s])
		else:
			mi.material_override = over
			for s in own.size():
				mi.set_surface_override_material(s, own[s])

static func gold_material(src: BaseMaterial3D) -> ShaderMaterial:
	var key: Material = src
	if _gold_mats.has(key):
		return _gold_mats[key]
	var m := ShaderMaterial.new()
	var clip := src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
	m.shader = _gold_shader(src.cull_mode == BaseMaterial3D.CULL_DISABLED, clip)
	m.set_shader_parameter("base_color", src.albedo_color.srgb_to_linear())
	m.set_shader_parameter("has_base", src.albedo_texture != null)
	if src.albedo_texture != null:
		m.set_shader_parameter("base_tex", src.albedo_texture)
	if src.normal_enabled and src.normal_texture != null:
		m.set_shader_parameter("has_normal", true)
		m.set_shader_parameter("normal_tex", src.normal_texture)
		m.set_shader_parameter("normal_depth", src.normal_scale)
	var ao: Texture2D = null
	var ch := BaseMaterial3D.TEXTURE_CHANNEL_RED
	if src is ORMMaterial3D and (src as ORMMaterial3D).orm_texture != null:
		ao = (src as ORMMaterial3D).orm_texture
	elif src.ao_enabled and src.ao_texture != null:
		ao = src.ao_texture
		ch = src.ao_texture_channel
	if ao != null:
		var mask := [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1), Vector4(0.333, 0.333, 0.333, 0)]
		m.set_shader_parameter("has_ao", true)
		m.set_shader_parameter("ao_tex", ao)
		m.set_shader_parameter("ao_channel", mask[clampi(ch, 0, 4)])
	m.set_shader_parameter("uv1_scale", src.uv1_scale)
	m.set_shader_parameter("uv1_offset", src.uv1_offset)
	if src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		m.set_shader_parameter("alpha_clip", src.alpha_scissor_threshold)
	elif src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		m.set_shader_parameter("alpha_clip", 0.5)
	_gold_mats[key] = m
	return m

## Варианты шейдера золота: двусторонний (лепестки, ткань) и с вырезанием по прозрачности (листья, волосы)
static func _gold_shader(double_sided: bool, clip: bool) -> Shader:
	if not double_sided and not clip:
		return GOLD_SHADER
	var key := "%s%s" % [double_sided, clip]
	if not _gold_variants.has(key):
		var code := GOLD_SHADER.code
		if double_sided:
			code = code.replace("render_mode cull_back;", "render_mode cull_disabled;")
		if clip:
			code = code.replace("\t// ALPHA_CLIP", "\tALPHA = c.a;\n\tALPHA_SCISSOR_THRESHOLD = alpha_clip;\n\t//")
		var sh := Shader.new()
		sh.code = code
		_gold_variants[key] = sh
	return _gold_variants[key]

## Середина тела божества (BODY_CENTER)
static func body_center(id: String) -> Vector3:
	return BODY_CENTER.get(model_id(id), BODY_CENTER_DEFAULT)

static func model_path(id: String) -> String:
	return KIT_DIR + SAME_AS.get(id, id) + ".glb"

## Есть ли у божества 3D-фигура
static func has_model(id: String) -> bool:
	return id in ["datta", "meditation"] or READY.has(id) or _generated(id)

## Модель из нейросети по картинке (models/gods/mandala24_3d/<id>.glb) — главнее готовой из READY
static func _generated(id: String) -> bool:
	return ResourceLoader.exists(model_path(id))

## Все сцены, из которых собираются фигуры (сцена мандалы грузит их в фоне)
static func scene_paths(ids: Array) -> Array[String]:
	var out: Array[String] = []
	for id in ids:
		if id == "datta":
			out.append_array(DATTA_PARTS)
		elif _generated(id):
			if not out.has(model_path(id)):
				out.append(model_path(id))
		elif READY.has(id):
			out.append(READY[id])
	return out

## 3D-фигура божества или null, если её ещё нет
static func build(id: String) -> Node3D:
	if not has_model(id):
		return null
	var root := Node3D.new()
	root.name = id
	if id == "datta":
		for p in DATTA_PARTS:
			root.add_child((load(p) as PackedScene).instantiate())
	elif id == "meditation":
		for p in DATTA_PARTS:
			var part := (load(p) as PackedScene).instantiate() as Node3D
			root.add_child(part)
			Transformation.make_meditation_body(part)
	elif _generated(id):
		root.add_child((load(model_path(id)) as PackedScene).instantiate())
	else:
		root.add_child((load(READY[id]) as PackedScene).instantiate())
	return root

## Габариты всех видимых мешей узла (в его координатах)
static func bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for c in root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.is_queued_for_deletion() or not _visible_in(root, mi):
			continue
		var b := _local_xf(root, mi) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

static func _visible_in(root: Node3D, n: Node3D) -> bool:
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D and not (cur as Node3D).visible:
			return false
		cur = cur.get_parent()
	return true

static func _local_xf(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
