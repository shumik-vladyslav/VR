extends Node
## Выбор фона (автозагрузка SpaceSky): пять космосов, два дневных фона — голубое небо, небо и горы — и храм,
## внутри которого стоит сцена.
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
	# не картинка, а настоящий 3D-зал вокруг (temple/temple.gd); панорама того же зала — для отражений в золоте
	{"name": "Индуистский храм", "texture": "res://textures/temple/temple_pano.png", "gain": 1.0, "fixed": true, "temple": true},
]
const TEMPLE := "res://src/sky/temple/temple.gd"
const TEMPLE_FILES := ["res://models/temple/temple.glb", "res://models/temple/flames.json", "res://textures/temple/temple_arch.png",
	"res://textures/temple/temple_dome.png", "res://textures/temple/temple_wall.png", "res://textures/temple/temple_floor.png",
	"res://textures/temple/temple_flora.png", "res://textures/temple/temple_arch_n.png",
	"res://textures/temple/temple_dome_n.png", "res://textures/temple/temple_wall_n.png"]
## Как зал стоит в каждой сцене: at — середина пола, scale — размер, yaw — поворот (°), gain — яркость
const TEMPLE_PLACES := {
	"res://teurgia1.tscn": {"at": Vector3(0.05, -0.21, -0.36), "scale": 1.0, "yaw": 0.0, "gain": 1.0},
	"res://main.tscn": {"at": Vector3(0.05, -0.21, -0.36), "scale": 1.0, "yaw": 0.0, "gain": 1.0},
	"res://altar.tscn": {"at": Vector3(0.0, -0.4, 3.5), "scale": 0.66, "yaw": 0.0, "gain": 1.0},
	"res://src/app/App.tscn": {"at": Vector3(5.0, -2.9, -1.1), "scale": 1.0, "yaw": -77.8, "gain": 1.0},
}

var current := 0

func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CFG) == OK:
		current = clampi(int(cfg.get_value("sky", "preset", 0)), 0, PRESETS.size() - 1)
	if OS.has_environment("SPACE_SKY"):
		current = clampi(int(OS.get_environment("SPACE_SKY")), 0, PRESETS.size() - 1)
	if not _available(current):
		current = 0
	get_tree().node_added.connect(_on_node_added)
	# первая сцена попадает в дерево раньше, чем готова автозагрузка, — её окружение ищем сами
	for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		_register(we)

## Все ли файлы фона на месте: без них сцена остаётся с исходной туманностью, а не падает
func _available(index: int) -> bool:
	var p: Dictionary = PRESETS[index]
	var files: Array = [p["texture"]] if p["texture"] != "" else []
	if p.has("temple"):
		files.append_array(TEMPLE_FILES)
	return files.all(func(f: String) -> bool: return ResourceLoader.exists(f) or FileAccess.file_exists(f))

func preset_names() -> PackedStringArray:
	var out := PackedStringArray()
	for p in PRESETS:
		out.append(p["name"])
	return out

func set_current(index: int) -> void:
	current = clampi(index, 0, PRESETS.size() - 1)
	if not _available(current):
		push_warning("Фон «%s»: файлы ещё не готовы" % PRESETS[current]["name"])
		current = 0
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	cfg.set_value("sky", "preset", current)
	cfg.save(CFG)
	for we in get_tree().get_nodes_in_group("space_sky"):
		_apply((we as WorldEnvironment).environment)
		_place_temple(we)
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
	_place_temple.call_deferred(we)

## Ставит зал храма в сцену этого окружения или убирает его. Файлы зала читаются только когда он выбран
func _place_temple(we: WorldEnvironment) -> void:
	if not is_instance_valid(we) or not we.is_inside_tree():
		return
	var old := we.get_node_or_null("Temple")
	var wanted: bool = PRESETS[current].has("temple")
	if old:
		if wanted:
			return
		old.name = "OldTemple"   # имя освобождается сразу, а сам зал — в конце кадра
		old.queue_free()
	if not wanted:
		return
	var scene := we.owner.scene_file_path if we.owner else ""
	var place: Dictionary = TEMPLE_PLACES.get(scene, TEMPLE_PLACES["res://main.tscn"])
	var temple: Node3D = load(TEMPLE).new()
	temple.name = "Temple"
	temple.gain = place["gain"]
	temple.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(place["yaw"])).scaled(Vector3.ONE * float(place["scale"])), place["at"])
	we.add_child(temple)

## Поправка сцены для простого рендера: исходная туманность там проваливается в чёрное, а остальные фоны выбеливаются
func tune(env: Environment, nebula_gain: float, space_gain: float, day_gain: float) -> void:
	if env.has_meta("space_sky_orig"):
		env.set_meta("nebula_gain", nebula_gain)
		env.set_meta("space_gain", space_gain)
		env.set_meta("day_gain", day_gain)
		_apply(env)

func _apply(env: Environment) -> void:
	var orig: PanoramaSkyMaterial = env.get_meta("space_sky_orig")
	var p: Dictionary = PRESETS[current]
	if p["texture"] == "":
		env.sky.sky_material = orig
		if env.has_meta("nebula_gain"):
			var bright := orig.duplicate() as PanoramaSkyMaterial
			bright.energy_multiplier *= float(env.get_meta("nebula_gain"))
			env.sky.sky_material = bright
		return
	var m := PanoramaSkyMaterial.new()
	m.panorama = load(p["texture"])
	m.filter = orig.filter
	if p.get("fixed", false):
		m.energy_multiplier = float(p["gain"]) / maxf(env.background_energy_multiplier, 0.01)
		if not p.has("temple"):
			m.energy_multiplier *= float(env.get_meta("day_gain", 1.0))
	else:
		m.energy_multiplier = orig.energy_multiplier * float(p["gain"]) * float(env.get_meta("space_gain", 1.0))
	env.sky.sky_material = m
