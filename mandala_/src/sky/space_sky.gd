extends Node
## Выбор фона космоса (автозагрузка SpaceSky): пять космосов и два дневных фона — голубое небо, небо и горы.
## Сцены с туманностью Nebula 4 4k — главное меню, Датта, «Теургия 1»,
## ВР-алтарь — менять не нужно: при появлении WorldEnvironment модуль сам узнаёт в нём эту туманность
## и ставит выбранный фон. Яркость берётся из сцены (energy_multiplier туманности × gain фона),
## поэтому каждая сцена остаётся такой же светлой, как была.
## Выбор запоминается в user://space_sky.cfg. Фоны 2–5 запекает bake_space_skies.gd в textures/space/.
## Для проверки кадром: SPACE_SKY=<номер с 0> — фон на этот запуск, без записи в настройки.

signal changed(index: int)

const CFG := "user://space_sky.cfg"
## Чем узнаётся «космос» в сцене: панорама неба — одна из этих картинок
const SPACE_PANORAMAS := ["res://textures/Nebula 4 4k.hdr", "res://textures/teurgia1_sky.hdr"]
## texture "" — исходная туманность сцены
const PRESETS := [
	{"name": "Туманность", "texture": "", "gain": 1.0},
	{"name": "Звёздное небо", "texture": "res://textures/space/starry.png", "gain": 0.4},
	{"name": "Золотая галактика", "texture": "res://textures/space/golden.png", "gain": 0.4},
	{"name": "Синяя туманность", "texture": "res://textures/space/blue.png", "gain": 0.4},
	{"name": "Фиолетовая туманность", "texture": "res://textures/space/violet.png", "gain": 0.4},
	# дневные фоны: яркость не зависит от того, как в сцене подобрана туманность (fixed — energy = gain / яркость фона сцены)
	{"name": "Голубое небо", "texture": "res://textures/space/sky.png", "gain": 1.0, "fixed": true},
	{"name": "Небо и горы", "texture": "res://textures/space/mountains.png", "gain": 1.0, "fixed": true},
]

var current := 0

func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CFG) == OK:
		current = clampi(int(cfg.get_value("sky", "preset", 0)), 0, PRESETS.size() - 1)
	if OS.has_environment("SPACE_SKY"):
		current = clampi(int(OS.get_environment("SPACE_SKY")), 0, PRESETS.size() - 1)
	get_tree().node_added.connect(_on_node_added)
	# первая сцена попадает в дерево раньше, чем готова автозагрузка, — её окружение ищем сами
	for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		_register(we)

func preset_names() -> PackedStringArray:
	var out := PackedStringArray()
	for p in PRESETS:
		out.append(p["name"])
	return out

func set_current(index: int) -> void:
	current = clampi(index, 0, PRESETS.size() - 1)
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	cfg.set_value("sky", "preset", current)
	cfg.save(CFG)
	for we in get_tree().get_nodes_in_group("space_sky"):
		_apply((we as WorldEnvironment).environment)
	changed.emit(current)

func _on_node_added(node: Node) -> void:
	if node is WorldEnvironment:
		_register(node)

func _register(we: WorldEnvironment) -> void:
	var env := we.environment
	if env == null or env.sky == null:
		return
	# ресурсы сцены общие для всех её запусков: исходный материал неба запоминается в самом Environment
	if not env.has_meta("space_sky_orig"):
		var mat := env.sky.sky_material as PanoramaSkyMaterial
		if mat == null or mat.panorama == null or not mat.panorama.resource_path in SPACE_PANORAMAS:
			return
		env.set_meta("space_sky_orig", mat)
	we.add_to_group("space_sky")
	_apply(env)

func _apply(env: Environment) -> void:
	var orig: PanoramaSkyMaterial = env.get_meta("space_sky_orig")
	var p: Dictionary = PRESETS[current]
	if p["texture"] == "":
		env.sky.sky_material = orig
		return
	var m := PanoramaSkyMaterial.new()
	m.panorama = load(p["texture"])
	m.filter = orig.filter
	if p.get("fixed", false):
		m.energy_multiplier = float(p["gain"]) / maxf(env.background_energy_multiplier, 0.01)
	else:
		m.energy_multiplier = orig.energy_multiplier * float(p["gain"])
	env.sky.sky_material = m
