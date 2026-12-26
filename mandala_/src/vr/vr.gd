extends Node
## VR (автозагрузка VRMode): очки Meta Quest через OpenXR. Без очков ничего не делает — игра работает как обычно.
## Сцены остаются прежними: у каждой есть обычная камера, которой она управляет (_pos, _yaw). Здесь к этой камере
## ставится XROrigin3D, а голова двигается относительно неё. Поэтому ходьба, подношения и эффекты общие для обоих режимов.
## Всё, что рисуется поверх экрана (CanvasLayer: меню, подсказки, заставки), уходит на парящую панель; по ней водят
## лучом из контроллера, курок — нажатие.
## Кнопки: левый стик — идти туда, куда смотришь; правый — поворот на 30° и выше/ниже; боковая кнопка — быстрее;
## курок — взять/поднести или нажать в меню; Y, B или ☰ — меню; X, A — пробел (пауза, полёт);
## нажать левый стик или долго держать кнопку Oculus — смотреть прямо (выровнять положение).
## Из скриптов: const VR := preload("res://src/vr/vr.gd"); VR.active, VR.walk(), VR.take_turn(), VR.lift(), VR.text().
## Проверка без очков: VR_FAKE=1 — та же сборка, но с обычной камерой; действия — VR_TEST (vr_test.gd).

## Идёт ли игра в очках
static var active := false
static var _self: Node = null

const UI_SIZE := Vector2i(1920, 1080)
const PANEL_WIDTH := 2.5            # м (в масштабе человека)
const PANEL_DISTANCE := 2.1
const PANEL_DROP := 0.12            # насколько середина панели ниже глаз
const PANEL_FOLLOW_ANGLE := 50.0    # отвернулись дальше — панель переезжает к взгляду
const SNAP := 30.0
const DEADZONE := 0.18
## Во сколько раз сцена крупнее человека: в «Теургии 1» глаза на высоте 2.9 м
const SCENE_SCALE := {"res://teurgia1.tscn": 1.8, "res://main.tscn": 1.8}
const SPLASH_COLOR := Color(0.13, 0.05, 0.23)
## Качество (GraphicsQuality): доля разрешения очков и насколько размыты края поля зрения (0..3)
const QUALITY := [[0.8, 3], [1.0, 2], [1.2, 1]]

const HELP_COMMON := [
	["Левый стик", "идти туда, куда смотрите"],
	["Правый стик ← →", "повернуться"],
	["Правый стик ↑ ↓", "выше / ниже"],
	["Боковая кнопка", "идти быстрее"],
]
const HELP_END := [
	["Нажать левый стик", "выровнять положение"],
	["Y, B или ☰", "открыть и закрыть меню"],
]

var fake := false
var origin: Node3D                  # XROrigin3D (или Node3D в проверке)
var head: Camera3D
var hands: Array[Node3D] = []       # левая, правая: поза прицела
var stick := [Vector2.ZERO, Vector2.ZERO]
var squeezed := [false, false]
var scale_now := 1.0

var _interface: XRInterface
var _flat: Camera3D                 # обычная камера сцены
var _scene: Node
var _ref := Transform3D.IDENTITY    # поза головы, которая считается «камерой сцены»
var _calibrated := false
var _settle := 0                    # кадров до выравнивания: новый масштаб доходит до позы головы не сразу
var _yaw_only := 0.0
var _zoom := 1.0
var _splash: CanvasItem             # заставка приложения (App.tscn)
var _turn := 0.0
var _turn_ready := true
var _ui: SubViewport
var _panel: MeshInstance3D
var _panel_mat: StandardMaterial3D
var _panel_known := false
var _was_open := false
var _hood: MeshInstance3D
var _hood_mat: StandardMaterial3D
var _lasers: Array[MeshInstance3D] = []
var _dot: MeshInstance3D
var _pointer := 1                   # какой рукой сейчас водят по меню
var _cursor := Vector2(-1, -1)
var _pressed_on_ui := false
var _layers: Array[CanvasLayer] = []
var _choice: CanvasLayer
var _shown_check := 0

# ---------- для сцен ----------

## Куда и насколько идти (длина 0..1), в мировых осях; free — в полёте, вместе с наклоном головы
static func walk(free := false) -> Vector3:
	if not active or _self == null:
		return Vector3.ZERO
	var s: Vector2 = _self.stick[0]
	if s.length() < DEADZONE:
		return Vector3.ZERO
	var b: Basis = _self.head.global_basis.orthonormalized()
	var v := b.x * s.x - b.z * s.y
	if not free:
		var fwd := -b.z
		fwd.y = 0.0
		if fwd.length() < 0.1:   # смотрит прямо вниз или вверх
			fwd = b.y * signf(-b.z.y) * -1.0
			fwd.y = 0.0
		fwd = fwd.normalized()
		v = fwd * s.y + fwd.cross(Vector3.UP) * s.x
	return v.limit_length(1.0)

## Поворот с прошлого вопроса (радианы, к _yaw)
static func take_turn() -> float:
	if not active or _self == null:
		return 0.0
	var t: float = _self._turn
	_self._turn = 0.0
	return t

static func lift() -> float:
	if not active or _self == null:
		return 0.0
	var s: Vector2 = _self.stick[1]
	return s.y if absf(s.y) > 0.6 and absf(s.y) > absf(s.x) * 1.5 else 0.0

static func running() -> bool:
	return active and _self != null and (_self.squeezed[0] or _self.squeezed[1])

## Где глаза на самом деле (обычная камера сцены — лишь место, вокруг которого двигается голова)
static func head_transform() -> Transform3D:
	return _self.head.global_transform.orthonormalized()

## Правая рука — для предмета, который держат
static func hand_transform() -> Transform3D:
	return _self.hands[1].global_transform.orthonormalized()

## Подсказки про клавиши — словами контроллера
static func text(s: String) -> String:
	if not active:
		return s
	if s.begins_with("клавиша"):
		return ""
	return s.replace("ЛКМ", "Курок").replace("Пробел", "A").replace("(Esc)", "(Y)").replace("Esc", "Y или B")

## Подсказка поверх сцены: в очках крупнее и по центру
static func note(l: Label) -> Label:
	if active:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 44)
	return l

## Список «Управление» для меню: own — строки сцены
static func help(own: Array) -> Array:
	return HELP_COMMON + own + HELP_END

# ---------- запуск ----------

func _ready() -> void:
	process_priority = 1000          # после сцены: камера уже на месте
	process_mode = Node.PROCESS_MODE_ALWAYS
	fake = OS.has_environment("VR_FAKE")
	_interface = XRServer.find_interface("OpenXR")
	var real := _interface != null and _interface.is_initialized()
	if not real and not fake:
		set_process(false)
		return
	active = true
	_self = self
	var root := get_tree().root
	# панель всегда 1920×1080, списки и подсказки не открывают окон
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root.gui_embed_subwindows = true
	_build_rig(real)
	_build_panel()
	if real:
		root.use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)   # ритм кадров задают очки
		# новая поза головы приходит через кадр-другой после сигнала
		_interface.connect("pose_recentered", func() -> void:
			_calibrated = false
			_settle = 3)
	get_tree().node_added.connect(_adopt)
	for n in root.find_children("*", "", true, false):
		_adopt(n)
	var quality := get_node_or_null("/root/GraphicsQuality")
	if quality:
		quality.changed.connect(_apply_quality)
		_apply_quality(quality.current)
	if fake:
		add_child(load("res://src/vr/vr_test.gd").new())

func _exit_tree() -> void:
	active = false
	_self = null

func _apply_quality(index: int) -> void:
	if fake or _interface == null:
		return
	var q: Array = QUALITY[clampi(index, 0, QUALITY.size() - 1)]
	_interface.set("render_target_size_multiplier", q[0])
	_interface.set("foveation_level", q[1])
	_interface.set("foveation_dynamic", true)

func _build_rig(real: bool) -> void:
	if real:
		origin = XROrigin3D.new()
		head = XRCamera3D.new()
	else:
		origin = Node3D.new()
		head = Camera3D.new()
		head.fov = 90.0
	origin.name = "Origin"
	add_child(origin)
	origin.add_child(head)
	for i in 2:
		var hand: Node3D
		if real:
			var c := XRController3D.new()
			c.tracker = &"left_hand" if i == 0 else &"right_hand"
			c.pose = &"aim"
			c.button_pressed.connect(_on_button.bind(i, true))
			c.button_released.connect(_on_button.bind(i, false))
			c.input_vector2_changed.connect(_on_stick.bind(i))
			hand = c
		else:
			hand = Node3D.new()
		origin.add_child(hand)
		hands.append(hand)
		hand.add_child(_make_pointer())
		var laser := MeshInstance3D.new()
		var beam := CylinderMesh.new()
		beam.top_radius = 0.0012
		beam.bottom_radius = 0.0025
		beam.height = 1.0
		beam.radial_segments = 8
		beam.rings = 1
		laser.mesh = beam
		laser.material_override = _flat_material(Color(1.0, 0.85, 0.5, 0.7), 121)
		laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		laser.visible = false
		add_child(laser)
		_lasers.append(laser)

## Рука — небольшая золотая указка: видно, куда она направлена
func _make_pointer() -> Node3D:
	var node := Node3D.new()
	node.name = "Pointer"
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95, 0.72, 0.32)
	gold.metallic = 0.6
	gold.roughness = 0.35
	gold.emission_enabled = true
	gold.emission = Color(0.35, 0.22, 0.06)
	for part in [[0.013, 0.017, 0.11, 0.045], [0.004, 0.012, 0.035, -0.027]]:
		var m := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = part[0]
		c.bottom_radius = part[1]
		c.height = part[2]
		c.radial_segments = 20
		c.rings = 1
		m.mesh = c
		m.material_override = gold
		m.rotation.x = -PI / 2.0      # остриё вперёд
		m.position.z = part[3]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.layers = 4                  # не попадает в «зеркало света» (transformation.gd, OVERLAY_LAYER)
		node.add_child(m)
	return node

func _flat_material(color: Color, priority: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.no_depth_test = true            # меню не прячется за столом или колонной
	m.disable_fog = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = priority
	return m

func _build_panel() -> void:
	_ui = SubViewport.new()
	_ui.size = UI_SIZE
	_ui.transparent_bg = true
	_ui.disable_3d = true
	_ui.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_ui)
	_panel = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(PANEL_WIDTH, PANEL_WIDTH * UI_SIZE.y / UI_SIZE.x)
	_panel.mesh = q
	_panel_mat = _flat_material(Color.WHITE, 120)
	_panel_mat.albedo_texture = _ui.get_texture()
	_panel_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	# цвета в текстуре уже умножены на прозрачность
	_panel_mat.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
	_panel.material_override = _panel_mat
	_panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_panel.layers = 4
	add_child(_panel)
	_dot = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.011
	s.height = 0.022
	s.radial_segments = 16
	s.rings = 8
	_dot.mesh = s
	_dot.material_override = _flat_material(Color(1.0, 0.93, 0.7), 122)
	_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dot.visible = false
	add_child(_dot)
	# вокруг заставки — её же фиолетовый цвет, а не полупустая сцена
	_hood = MeshInstance3D.new()
	var h := SphereMesh.new()
	h.radius = 3.0
	h.height = 6.0
	h.radial_segments = 24
	h.rings = 12
	_hood.mesh = h
	_hood_mat = _flat_material(SPLASH_COLOR, 110)
	_hood.material_override = _hood_mat
	_hood.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hood.extra_cull_margin = 100.0
	_hood.layers = 4
	_hood.visible = false
	add_child(_hood)

## Новый узел в дереве: слой интерфейса — на панель, выпадающий список — в свой список на панели
func _adopt(n: Node) -> void:
	if n is CanvasLayer:
		(n as CanvasLayer).custom_viewport = _ui
		if not _layers.has(n):
			_layers.append(n)
			n.tree_exiting.connect(func() -> void: _layers.erase(n))
	elif n is PanelContainer:
		_make_solid.call_deferred(n)
	elif n is OptionButton:
		var popup := (n as OptionButton).get_popup()
		if not popup.about_to_popup.is_connected(_open_choice):
			popup.about_to_popup.connect(_open_choice.bind(n))

## Сквозь меню в очках не должна просвечивать сцена — мелкий текст не прочесть
func _make_solid(panel: PanelContainer) -> void:
	if not is_instance_valid(panel) or not panel.is_inside_tree():
		return
	var box := panel.get_theme_stylebox("panel") as StyleBoxFlat
	if box and box.bg_color.a > 0.5 and box.bg_color.a < 1.0:
		box = box.duplicate()
		box.bg_color.a = 1.0
		panel.add_theme_stylebox_override("panel", box)

## Выпадающие списки Godot — отдельные окна, на панели их не видно. Вместо них — такой же список поверх меню
func _open_choice(option: OptionButton) -> void:
	option.get_popup().hide.call_deferred()
	_close_choice()
	_choice = CanvasLayer.new()
	_choice.layer = 90
	add_child(_choice)
	var dim := ColorRect.new()
	dim.color = Color.TRANSPARENT      # ловит нажатие мимо списка — закрыть
	_choice.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_close_choice())
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choice.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for p in _parents(option):         # вид — как у меню, из которого открыт список
		if p is Control and p.theme:
			center.theme = p.theme
			break
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 640.0
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	for i in option.item_count:
		var b := Button.new()
		b.text = option.get_item_text(i) + ("   ✓" if i == option.selected else "")
		b.custom_minimum_size.y = 72.0
		b.add_theme_font_size_override("font_size", 30)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			_close_choice()
			if is_instance_valid(option) and option.selected != i:
				option.select(i)
				option.item_selected.emit(i))
		box.add_child(b)

func _parents(n: Node) -> Array[Node]:
	var out: Array[Node] = []
	while n:
		out.append(n)
		n = n.get_parent()
	return out

func _close_choice() -> void:
	if is_instance_valid(_choice):
		_choice.queue_free()
	_choice = null

# ---------- кадр ----------

func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	if scene != _scene:
		_scene = scene
		_flat = null
		_calibrated = false
		_settle = 4
		_panel_known = false
		_turn = 0.0
		_splash = scene.find_child("Splash") as CanvasItem if scene else null
		_close_choice()
		scale_now = SCENE_SCALE.get(scene.scene_file_path, 1.0) if scene else 1.0
		if origin is XROrigin3D:
			(origin as XROrigin3D).world_scale = scale_now
	_find_flat_camera()
	_settle -= 1
	if not _calibrated and _settle <= 0 and _tracking():
		recenter()
	_place_origin()
	_update_ui()

func _tracking() -> bool:
	if fake:
		return true
	var t := XRServer.get_tracker(&"head") as XRPositionalTracker
	if t == null:
		return head.position != Vector3.ZERO
	var pose := t.get_pose(&"default")
	return pose != null and pose.has_tracking_data

func _find_flat_camera() -> void:
	var root := get_tree().root
	var now := root.get_camera_3d()
	if now != null and now != head:
		_flat = now
	if not is_instance_valid(_flat) or not _flat.is_inside_tree():
		_flat = null
		if _scene:
			for c in _scene.find_children("*", "Camera3D", true, false):
				if c.get_viewport() == root:
					_flat = c
					break
	if now != head:
		head.make_current()
	if _flat:
		head.cull_mask = _flat.cull_mask
		head.environment = _flat.environment
		head.near = 0.05 * scale_now
		head.far = maxf(_flat.far, 200.0)

## Теперешняя поза головы — это «смотреть прямо»
func recenter() -> void:
	_ref = Transform3D(Basis(Vector3.UP, _yaw_of(head.transform.basis)), head.transform.origin)
	_calibrated = true
	_panel_known = false

func _yaw_of(b: Basis) -> float:
	var f := -b.z
	if Vector2(f.x, f.z).length() < 0.2:
		f = b.y * signf(f.y) * -1.0
	return atan2(-f.x, -f.z)

func _place_origin() -> void:
	if _flat == null:
		return
	# наклон обычной камеры в очках не нужен: вверх и вниз смотрят головой
	var base := Transform3D(Basis(Vector3.UP, _yaw_of(_flat.global_basis)), _flat.global_position)
	origin.global_transform = base * _ref.affine_inverse()

# ---------- панель и луч ----------

## Открыто ли меню (тогда курок нажимает кнопки, а не берёт подношения)
func menu_open() -> bool:
	if is_instance_valid(_choice):
		return true
	for l in _layers:
		if l.has_method("is_open"):
			if l.is_open():
				return true
		elif l.get("IsOpened") == true:   # общее меню на C# (Menu.cs)
			return true
	return false

func _update_ui() -> void:
	var open := menu_open()
	var splash := _splash_alpha()
	_hood.visible = splash > 0.002
	if _hood.visible:
		_hood.global_position = head.global_position
		_hood.scale = Vector3.ONE * scale_now
		_hood_mat.albedo_color.a = splash
	# пустая панель не рисуется вовсе: в очках каждый слой на счету
	_shown_check -= 1
	if _shown_check <= 0 or open != _was_open:
		_shown_check = 6
		var any := open or splash > 0.0
		if not any:
			for l in _layers:
				if l.visible and _draws_something(l):
					any = true
					break
		_panel.visible = any
		_ui.render_target_update_mode = SubViewport.UPDATE_ALWAYS if any else SubViewport.UPDATE_DISABLED
	if open and not _was_open:
		_panel_known = false
	_zoom = _menu_zoom() if open else (1.6 if splash > 0.0 else 1.0)
	_was_open = open
	if _panel.visible:
		_place_panel(open)
	_aim(open)

## Маленькое меню показываем крупнее; затемнение экрана за ним в очках — лишний тёмный прямоугольник
func _menu_zoom() -> float:
	for l in _layers:
		var screen: Control = null
		if l.has_method("is_open") and l.is_open():
			screen = l.get("_screen")
		elif l.get("IsOpened") == true:
			screen = l.get_node_or_null("Panel")
		if screen == null:
			continue
		screen.self_modulate.a = 0.0
		var box := screen.get_child(0).get_child(0) as Control
		if box and box.size.x > 1.0:
			return clampf(2050.0 / box.size.x, 1.35, 2.4)
	return 1.35

func _draws_something(n: Node) -> bool:
	for c in n.get_children():
		if c is CanvasLayer or c is Window:
			continue
		if c is Control:
			if not c.visible or c.modulate.a < 0.01:
				continue
			if (c is Label and not c.text.is_empty()) or c is ColorRect or c is TextureRect or c is BaseButton or c is Panel:
				return true
		if _draws_something(c):
			return true
	return false

## Насколько сейчас видна заставка загрузки (scene_loader.gd, мандала 24, вступление в меню)
func _splash_alpha() -> float:
	var a := 0.0
	var loader := get_tree().root.get_node_or_null("SceneLoader")
	if loader and loader.get("_root") != null:
		a = loader._root.modulate.a
	if _scene:
		var own: Variant = _scene.get("_splash")
		if own is Control and is_instance_valid(own):
			a = maxf(a, own.modulate.a)
	if is_instance_valid(_splash) and _splash.is_visible_in_tree():
		a = maxf(a, _splash.modulate.a)
	return a

func _place_panel(open: bool) -> void:
	var h := head.global_transform.orthonormalized()
	var yaw := _yaw_of(h.basis)
	# меню стоит на месте, пока на него смотрят; подсказки и заставка переезжают вслед за взглядом
	if not _panel_known or absf(angle_difference(yaw, _yaw_only)) > deg_to_rad(PANEL_FOLLOW_ANGLE if open else 30.0):
		_yaw_only = yaw
		_panel_known = true
	var b := Basis(Vector3.UP, _yaw_only)
	var center := h.origin
	if _flat and _calibrated:
		center = _flat.global_position     # панель не качается вместе с головой
	_panel.global_transform = Transform3D(b.scaled(Vector3.ONE * scale_now * _zoom),
		center + b * Vector3(0.0, -PANEL_DROP, -PANEL_DISTANCE) * scale_now)

func _aim(open: bool) -> void:
	for i in 2:
		_lasers[i].visible = false
		var pointer := hands[i].get_node("Pointer") as Node3D
		pointer.scale = Vector3.ONE * scale_now
	_dot.visible = false
	if not open or not _panel.visible:
		_cursor = Vector2(-1, -1)
		return
	var hand := hands[_pointer].global_transform.orthonormalized()
	var inv := _panel.global_transform.affine_inverse()
	var from := inv * hand.origin
	var dir := inv.basis * (-hand.basis.z)
	var length := 3.0 * scale_now
	var at := Vector2(-1, -1)
	if dir.z < -0.001 and from.z > 0.0:
		var p := from + dir * (from.z / -dir.z)
		var size := (_panel.mesh as QuadMesh).size
		var uv := Vector2(p.x / size.x + 0.5, 0.5 - p.y / size.y)
		if Rect2(0, 0, 1, 1).has_point(uv):
			at = uv * Vector2(UI_SIZE)
			var hit := _panel.global_transform * p
			length = hand.origin.distance_to(hit)
			_dot.visible = true
			_dot.global_position = hit
			_dot.scale = Vector3.ONE * scale_now
	var laser := _lasers[_pointer]
	laser.visible = true
	var y := -hand.basis.z
	laser.global_transform = Transform3D(Basis(hand.basis.x * scale_now, y * length, hand.basis.y * scale_now), hand.origin + y * length * 0.5)
	if at.x >= 0.0 and at.distance_to(_cursor) > 0.4:
		var e := InputEventMouseMotion.new()
		e.position = at
		e.global_position = at
		e.relative = at - _cursor if _cursor.x >= 0.0 else Vector2.ZERO
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if _pressed_on_ui else 0
		_cursor = at
		get_tree().root.push_input(e, true)
	elif at.x < 0.0 and not _pressed_on_ui:
		_cursor = at
	# стик вверх-вниз прокручивает списки
	var s: float = stick[1].y if absf(stick[1].y) > absf(stick[0].y) else stick[0].y
	if absf(s) > 0.5 and _cursor.x >= 0.0 and Engine.get_process_frames() % 6 == 0:
		_mouse_button(MOUSE_BUTTON_WHEEL_UP if s > 0.0 else MOUSE_BUTTON_WHEEL_DOWN, true, _cursor)
		_mouse_button(MOUSE_BUTTON_WHEEL_UP if s > 0.0 else MOUSE_BUTTON_WHEEL_DOWN, false, _cursor)

func _mouse_button(button: MouseButton, pressed: bool, at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed and button == MOUSE_BUTTON_LEFT else 0
	get_tree().root.push_input(e, true)

# ---------- кнопки ----------

func _on_stick(stick_name: String, value: Vector2, hand: int) -> void:
	if stick_name != "primary":
		return
	stick[hand] = value
	if hand == 1:
		if absf(value.x) < 0.4:
			_turn_ready = true
		elif absf(value.x) > 0.7 and absf(value.x) > absf(value.y) and _turn_ready and not menu_open():
			_turn_ready = false
			_turn -= signf(value.x) * deg_to_rad(SNAP)

func _on_button(button: String, hand: int, pressed: bool) -> void:
	match button:
		"trigger_click":
			trigger(hand, pressed)
		"grip_click":
			squeezed[hand] = pressed
		"by_button", "menu_button":
			if pressed:
				if is_instance_valid(_choice):
					_close_choice()
				else:
					var e := InputEventAction.new()
					e.action = "ui_cancel"
					e.pressed = true
					Input.parse_input_event(e)
		"ax_button":
			if not menu_open():
				_key(KEY_SPACE, pressed)
		"primary_click":
			if pressed and hand == 0:
				recenter()

func trigger(hand: int, pressed: bool) -> void:
	if menu_open() or _pressed_on_ui:
		if pressed and _pointer != hand:
			_pointer = hand          # меню нажимает та рука, чей курок тронули последним
			_aim(true)
		if _cursor.x >= 0.0:
			_mouse_button(MOUSE_BUTTON_LEFT, pressed, _cursor)
		_pressed_on_ui = pressed and _cursor.x >= 0.0
		return
	# в сцене: взять или поднести, пропустить вступление. Точка вне экрана — чтобы не задеть спрятанные кнопки
	_mouse_button(MOUSE_BUTTON_LEFT, pressed, Vector2(-100, -100))
	if pressed and hands[hand] is XRController3D:
		(hands[hand] as XRController3D).trigger_haptic_pulse("haptic", 0.0, 0.3, 0.06, 0.0)

func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)
