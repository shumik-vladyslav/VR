extends CanvasLayer
## Переход в сцену через заставку загрузки — фиолетовый фон с золотыми лучами и знак Ом, как у мандалы 24 божеств.
## Заставка закрывает экран сразу, сцена грузится в фоне, первые тяжёлые кадры (сборка шейдеров) проходят за ней,
## потом заставка тает, а Ом чуть раскрывается.
## Запуск: SceneLoader.go(get_tree(), "res://main.tscn"); из C# — через узел этого скрипта (Menu.cs, OpenScene).
## Сцена со своей такой же заставкой (mandala24_3d.gd) забирает её себе: take_over() отдаёт время лучей и убирает эту.

const SPLASH_SHADER := preload("res://src/mandala24_3d/splash_bg.gdshader")
const OM_TEX := preload("res://images/om_big.png")
const NODE_NAME := "SceneLoader"
## сколько кадров новой сцены держать заставку (за ней Godot собирает шейдеры и шлёт текстуры в видеокарту)
const HOLD_FRAMES := 12
## и не меньше стольких секунд (чтобы заставка не мелькнула на лёгкой сцене)
const MIN_SHOWN := 0.8
const FADE := 1.0
## шаг времени лучей не больше 1/30 с, чтобы после подвисшего кадра они не прыгали
const MAX_STEP := 1.0 / 30.0

var _path := ""
var _t := 0.0                 # время анимации лучей
var _shown := 0.0             # сколько секунд заставка на экране
var _phase := 0               # 0 — ждём кадр с заставкой, 1 — грузим, 2 — держим за новой сценой, 3 — тает
var _hold := 0
var _fade := 0.0
var _root: Control
var _mat: ShaderMaterial
var _om: TextureRect

## Открыть сцену через заставку
static func go(tree: SceneTree, path: String) -> void:
	var old := tree.root.get_node_or_null(NODE_NAME)
	if old != null:
		old.free()
	var loader: CanvasLayer = load("res://src/loading/scene_loader.gd").new()
	loader.name = NODE_NAME
	tree.root.add_child(loader)
	loader.start(path)

## Для C#: та же go, но у уже созданного узла
func start(path: String) -> void:
	_path = path
	_build()
	process_mode = Node.PROCESS_MODE_ALWAYS

## Сцена со своей заставкой забирает её: возвращает время лучей, а эта заставка исчезает сразу
func take_over() -> float:
	queue_free()
	return _t

func _build() -> void:
	layer = 100
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP  # пока заставка на экране, клики до сцены не доходят
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = SPLASH_SHADER
	bg.material = _mat
	_root.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_om = TextureRect.new()
	_om.texture = OM_TEX
	_om.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_om.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_om.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_om.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_om)
	_om.set_anchors_preset(Control.PRESET_CENTER)
	_layout(0.0)

func _process(delta: float) -> void:
	var step := minf(delta, MAX_STEP)
	_t += step
	_shown += step
	_mat.set_shader_parameter("t", _t)
	match _phase:
		0:
			# первый кадр с заставкой уже нарисован — теперь можно грузить
			ResourceLoader.load_threaded_request(_path)
			_phase = 1
		1:
			var st := ResourceLoader.load_threaded_get_status(_path)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(_path))
				_phase = 2
			elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				push_error("Не удалось загрузить сцену " + _path)
				get_tree().change_scene_to_file(_path)
				_phase = 2
		2:
			_hold += 1
			if _hold >= HOLD_FRAMES and _shown >= MIN_SHOWN:
				_phase = 3
		3:
			_fade += step
			if _fade >= FADE:
				queue_free()
				return
	_layout(clampf(_fade / FADE, 0.0, 1.0))

func _layout(k: float) -> void:
	# Ом — треть высоты экрана при любом разрешении; пока заставка тает, он чуть раскрывается
	var half := get_viewport().get_visible_rect().size.y * 0.17
	_om.offset_left = -half
	_om.offset_top = -half
	_om.offset_right = half
	_om.offset_bottom = half
	_om.pivot_offset = Vector2(half, half)
	_om.scale = Vector2.ONE * (1.0 + 0.25 * k)
	_root.modulate.a = 1.0 - smoothstep(0.0, 1.0, k)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE if k > 0.0 else Control.MOUSE_FILTER_STOP
