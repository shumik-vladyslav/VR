extends Node
## Качество графики (автозагрузка GraphicsQuality) — одно на все сцены, выбирается в любом меню и запоминается.
## Почти всё время кадра занимает видеокарта, и больше всего зависит от числа пикселей: на экране 2880×1800 их
## в 2,5 раза больше, чем в Full HD. Поэтому 3D рисуется не выше max_height строк и растягивается на экран (FSR —
## он держит края и подписи чёткими), а меню всегда в полном разрешении. На экране не выше max_height картинка та же.
## dense_lod — lod_bias очень плотных фигур мандалы 24 (mandala24_3d.gd): меньше 1 — раньше упрощаются вдали.
## Общий mesh_lod_threshold окна не трогаем: от него у Датты вблизи пропадали тилак и бусы.
## Для проверки кадром: GRAPHICS_QUALITY=<номер с 0> — качество на этот запуск, без записи в настройки.

signal changed(index: int)

const CFG := "user://graphics.cfg"
const PRESETS := [
	{"name": "Быстро", "max_height": 900, "dense_lod": 0.25},
	{"name": "Баланс", "max_height": 1200, "dense_lod": 0.25},
	{"name": "Максимум", "max_height": 0, "dense_lod": 1.0},  # 0 — без ограничения: полное разрешение экрана
]
const DEFAULT := 1

var current := DEFAULT

func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CFG) == OK:
		current = clampi(int(cfg.get_value("graphics", "preset", DEFAULT)), 0, PRESETS.size() - 1)
	if OS.has_environment("GRAPHICS_QUALITY"):
		current = clampi(int(OS.get_environment("GRAPHICS_QUALITY")), 0, PRESETS.size() - 1)
	# окно одно на все сцены; при смене его размера (полный экран и обратно) доля считается заново
	get_tree().root.size_changed.connect(_apply)
	_apply()

func preset_names() -> PackedStringArray:
	var out := PackedStringArray()
	for p in PRESETS:
		out.append(p["name"])
	return out

func dense_lod() -> float:
	return PRESETS[current]["dense_lod"]

func set_current(index: int) -> void:
	current = clampi(index, 0, PRESETS.size() - 1)
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "preset", current)
	cfg.save(CFG)
	_apply()
	changed.emit(current)

func _apply() -> void:
	var root := get_tree().root
	if preload("res://src/vr/vr.gd").active or OS.has_feature("android"):   # разрешением очков управляет vr.gd
		root.scaling_3d_scale = 1.0
		return
	var limit := float(PRESETS[current]["max_height"])
	var scale := minf(1.0, limit / maxf(root.size.y, 1.0)) if limit > 0.0 else 1.0
	# FSR есть только у Forward+ (у «Теургии 1» для слабых компьютеров рендер Compatibility)
	var fsr := scale < 1.0 and RenderingServer.get_rendering_device() != null
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if fsr else Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale = scale
