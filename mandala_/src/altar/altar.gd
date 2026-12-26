extends Node3D
## ВР-алтарь: картинки в золотых рамках, вырезанные с фото алтаря (images/altar, cut_altar.py),
## стоят объёмными рамками на красной стене с золотым орнаментом — как настоящий алтарь перед тобой.
## Алтарь — триптих: средняя створка прямо, боковые повёрнуты к стоящему перед ним.
## Каждая рамка — отдельный объект чуть впереди стены, поэтому в VR при движении головы видна глубина.
##
## Управление (как в мандале 24): мышь — смотреть, WASD — идти, Shift — быстрее, E/Q — выше/ниже,
## стрелки — повернуться, 1 — перед алтарём, 2 — вплотную, 3 — издали, Esc — меню (altar_menu.gd):
## там плейлист практики по дням недели и список бхаджанов (bhajans.gd); Пробел — пауза, [ ] — записи.
## Подношения — как в «Теургии 1» (offering.gd): вдоль прохода к алтарю шесть столов — лепестки, цветы, плоды
## (слева), лампада, благовония, вода (справа). Подойти к столу, ЛКМ — взять, ещё раз ЛКМ — поднести:
## лепестки и цветы летят к картинкам, плоды встают горками на столе у алтаря, лампадой, благовониями
## и водой описывают круги перед алтарём. После подношения картинки светлеют.

const DIR := "res://images/altar/"
const FLAME_SHADER := preload("res://src/practice/flame.gdshader")
const Offering := preload("res://src/practice/offering.gd")
const AltarMenu := preload("res://src/altar/altar_menu.gd")

## Метров на пиксель исходной картинки: рамка (128 px) ≈ 0.55 м
const MPP := 0.0043
## Какая часть картинки — стена алтаря (пиксели): поле с орнаментом и «короной» сверху
const WALL_Y0 := 140.0
const WALL_Y1 := 800.0
const WALL_X0 := 20.0
const WALL_X1 := 1980.0
## Высота низа стены над полом (м) — под ней стол для ламп
const WALL_BOTTOM := 0.95
## Поворот боковых створок к стоящему (°)
const WING_ANGLE := 30.0
## Насколько рамка выступает из стены (м)
const FRAME_DEPTH := 0.045
## Алтарь стоит на круглой площадке среди космоса (Floor в altar.tscn): центр по z и докуда можно ходить
const PLATFORM_Z := 3.5
const PLATFORM_WALK := 6.3

## Места для клавиш 1/2/3: глаза (м), поворот (°, + — влево), наклон (° вверх)
const POSES := [
	[Vector3(0, 1.6, 4.6), 0.0, 9.0],
	[Vector3(0, 1.6, 2.3), 0.0, 18.0],
	[Vector3(0, 1.7, 8.5), 0.0, 6.0],
]

const VR := preload("res://src/vr/vr.gd")
const Compat := preload("res://src/graphics/compat.gd")
## Во сколько раз слабее лампы в простом рендере (compat.gd)
const COMPAT_LAMPS := 0.42

@export var move_speed := 1.6
@export var mouse_sensitivity := 0.15

@onready var _camera: Camera3D = $Camera
var _menu: AltarMenu
@onready var _env: Environment = $WorldEnvironment.environment

var _lamps: Array[OmniLight3D] = []
var _lamp_energy: Array[float] = []
var _key: DirectionalLight3D
var _offering
var _pics: Array[StandardMaterial3D] = []
var _pic_points: Array[Vector3] = []
var _altar_center := Vector3.ZERO
var _tray_points: Array[Vector3] = []
## Для проверки: ALTAR_OFFER="кадр взять,кадр поднести,…" — нажать «действие» на этих кадрах
var _offer_frames := PackedFloat64Array()
var _time := 0.0
var _pos := Vector3.ZERO
var _yaw := 0.0
var _pitch := 0.0
var _frames := 0
## проверочный запуск (кадры в PNG): мышь не захватывается, всё сразу проявлено
var _test_run := OS.has_environment("ALTAR_SHOWN")

func _ready() -> void:
	_key = $KeyLight
	_menu = AltarMenu.new()
	add_child(_menu)
	_menu.sensitivity_changed.connect(func(v: float) -> void: mouse_sensitivity = v)
	_menu.close_pressed.connect(_toggle_menu)
	_menu.setup(mouse_sensitivity)
	_build()
	_setup_offering()
	_adapt_for_compat()
	_offer_frames = OS.get_environment("ALTAR_OFFER").split_floats(",")
	_go_to((int(OS.get_environment("ALTAR_VIEW")) if OS.has_environment("ALTAR_VIEW") else 1) - 1)
	# ALTAR_POSE="x,y,z,поворот°,наклон°" — любая точка для кадра
	var custom := OS.get_environment("ALTAR_POSE").split_floats(",")
	if custom.size() == 5:
		_pos = Vector3(custom[0], custom[1], custom[2])
		_yaw = deg_to_rad(custom[3])
		_pitch = deg_to_rad(custom[4])
		_apply_camera()
	if _test_run:
		_time = 1000.0
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_light()

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# ---------- алтарь ----------

func _build() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "parts.json"))
	var size: Array = data["size"]
	var tex_w := float(size[0])
	var tex_h := float(size[1])
	var bg_arr: Array = data["bg"]
	var bg := Color(bg_arr[0], bg_arr[1], bg_arr[2])
	var wall_tex: Texture2D = load(DIR + "wall.png")

	# шарниры створок — посередине щели между крайними рамками соседних створок
	var wings: Array = data["wings"]
	var hinge_l := (float(wings[0]["x1"]) + float(wings[1]["x0"])) * 0.5
	var hinge_r := (float(wings[1]["x1"]) + float(wings[2]["x0"])) * 0.5
	var mid := (hinge_l + hinge_r) * 0.5
	var half := (hinge_r - hinge_l) * 0.5 * MPP
	_altar_center = Vector3(0, WALL_BOTTOM + (WALL_Y1 - WALL_Y0) * MPP * 0.5, 0)

	# узел створки: начало — в шарнире (у средней — в её середине), x вдоль створки, y — высота над полом
	var pivots := {}
	var spans := {
		"left": [WALL_X0, hinge_l, hinge_l, Vector3(-half, 0, 0), WING_ANGLE],
		"center": [hinge_l, hinge_r, mid, Vector3.ZERO, 0.0],
		"right": [hinge_r, WALL_X1, hinge_r, Vector3(half, 0, 0), -WING_ANGLE],
	}
	var wall_mat_back := _mat(bg.darkened(0.25), 0.0, 0.8)
	for wname in spans:
		var sp: Array = spans[wname]
		var pivot := Node3D.new()
		pivot.name = "Wing_" + wname
		pivot.position = sp[3]
		pivot.rotation_degrees.y = sp[4]
		add_child(pivot)
		pivots[wname] = [pivot, float(sp[2])]
		var x0: float = sp[0]
		var x1: float = sp[1]
		var w := (x1 - x0) * MPP
		var h := (WALL_Y1 - WALL_Y0) * MPP
		var cx := ((x0 + x1) * 0.5 - float(sp[2])) * MPP
		var cy := WALL_BOTTOM + h * 0.5
		# лицевая сторона стены — кусок картинки (фон с орнаментом)
		var face := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(w, h)
		face.mesh = q
		var m := StandardMaterial3D.new()
		m.albedo_texture = wall_tex
		m.uv1_scale = Vector3((x1 - x0) / tex_w, (WALL_Y1 - WALL_Y0) / tex_h, 1)
		m.uv1_offset = Vector3(x0 / tex_w, WALL_Y0 / tex_h, 0)
		m.roughness = 0.85
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		face.material_override = m
		face.position = Vector3(cx, cy, 0)
		pivot.add_child(face)
		# толщина стены (короб позади картинки) — до самого пола, створки не висят в воздухе
		var back := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(w, h + WALL_BOTTOM, 0.12)
		back.mesh = b
		back.material_override = wall_mat_back
		back.position = Vector3(cx, (h + WALL_BOTTOM) * 0.5, -0.061)
		pivot.add_child(back)

	# рамки с картинками: золотой короб (видны бока) и лицевая картинка на нём
	var gold := _mat(Color(0.86, 0.62, 0.24), 0.85, 0.32)
	for p in data["parts"]:
		var pv: Array = pivots[p["wing"]]
		var pivot: Node3D = pv[0]
		var origin_px: float = pv[1]
		var x0 := float(p["x0"]); var x1 := float(p["x1"])
		var y0 := float(p["y0"]); var y1 := float(p["y1"])
		var w := (x1 - x0) * MPP
		var h := (y1 - y0) * MPP
		var pos := Vector3(((x0 + x1) * 0.5 - origin_px) * MPP, WALL_BOTTOM + (WALL_Y1 - (y0 + y1) * 0.5) * MPP, 0)
		var box := MeshInstance3D.new()
		box.name = p["id"] + "_frame"
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, FRAME_DEPTH)
		box.mesh = bm
		box.material_override = gold
		box.position = pos + Vector3(0, 0, FRAME_DEPTH * 0.5)
		pivot.add_child(box)
		var pic := MeshInstance3D.new()
		pic.name = p["id"]
		var qm := QuadMesh.new()
		qm.size = Vector2(w, h)
		pic.mesh = qm
		var pm := StandardMaterial3D.new()
		pm.albedo_texture = load(DIR + "parts/" + p["id"] + ".png")
		pm.roughness = 0.55
		pm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		# после подношения картинка светлеет: свечение — та же картинка, сила — от offering.glow
		pm.emission_enabled = true
		pm.emission = Color(1.0, 0.9, 0.75)
		pm.emission_texture = pm.albedo_texture
		pm.emission_energy_multiplier = 0.0
		_pics.append(pm)
		pic.material_override = pm
		pic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pic.position = pos + Vector3(0, 0, FRAME_DEPTH + 0.001)
		pivot.add_child(pic)
		_pic_points.append(pic.global_position + pic.global_basis.z * 0.12)

	_build_table(half, gold)

## Стол перед алтарём во всю ширину средней створки и лампы на нём
func _build_table(half: float, gold: StandardMaterial3D) -> void:
	var depth := 0.55
	var top := WALL_BOTTOM - 0.05
	var table := MeshInstance3D.new()
	table.name = "Table"
	var tm := BoxMesh.new()
	tm.size = Vector3(half * 2.0, top, depth)
	table.mesh = tm
	table.material_override = _mat(Color(0.32, 0.06, 0.05), 0.0, 0.6)
	table.position = Vector3(0, top * 0.5, depth * 0.5)
	add_child(table)
	# золотая кромка по верху и низу стола; верхняя — на 3 мм ниже столешницы: когда их верх совпадал,
	# две плоскости спорили за глубину и стол мигал треугольниками
	for yy in [top - 0.033, 0.04]:
		var e := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(half * 2.0 + 0.02, 0.06, depth + 0.02)
		e.mesh = em
		e.material_override = gold
		e.position = Vector3(0, yy, depth * 0.5)
		add_child(e)
	# лампы: латунная чаша + огонёк + тёплый свет, чуть мерцает
	var n := 7
	for i in n:
		var x := lerpf(-half + 0.35, half - 0.35, float(i) / float(n - 1))
		# лампы у переднего края, за ними (между лампами) встают подносы с плодами
		var at := Vector3(x, top, depth * 0.8)
		if i > 0:
			_tray_points.append(Vector3(x - (2.0 * half - 0.7) / float(n - 1) * 0.5, top, depth * 0.35))
		var cup := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.035
		cm.height = 0.05
		cup.mesh = cm
		cup.material_override = gold
		cup.position = at + Vector3(0, 0.025, 0)
		add_child(cup)
		var f := MeshInstance3D.new()
		var fq := QuadMesh.new()
		fq.size = Vector2(1, 1)
		f.mesh = fq
		var fmat := ShaderMaterial.new()
		fmat.shader = FLAME_SHADER
		fmat.set_shader_parameter("seed", float(i) * 0.37)
		f.material_override = fmat
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.scale = Vector3.ONE * 0.09
		f.position = at + Vector3(0, 0.09, 0)
		add_child(f)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.68, 0.36)
		l.omni_range = 3.2
		l.omni_attenuation = 1.4
		l.position = at + Vector3(0, 0.14, 0.05)
		# тени только у трёх ламп — на Quest много теней дорого
		l.shadow_enabled = i % 3 == 0
		add_child(l)
		_lamps.append(l)
		_lamp_energy.append(0.45)

## Столы с подношениями вдоль прохода и куда что летит
func _setup_offering() -> void:
	_offering = Offering.new()
	# человеческий масштаб (в «Теургии» всё крупнее в 1.6 раза)
	_offering.world_scale = 1.0
	_offering.reach = 1.7
	_offering.orbit_radius = 0.55
	_offering.orbit_front = 1.1
	_offering.orbit_scale_mul = 0.55
	_offering.fruit_fly_scale = 3.0
	_offering.fly_targets = _pic_points
	_offering.tray_positions = _tray_points
	_offering.tray_radius = 0.15
	_offering.tray_fruit_scale = 0.45
	_offering.tray_count = 50
	add_child(_offering)
	var x := 1.5
	_offering.setup(_camera, Vector3(-x, 0, 2.2), Vector3(-x, 0, 3.2), _altar_center + Vector3(0, 0, 0.2))
	_offering.setup_puja({
		Offering.Kind.FRUIT: Vector3(-x, 0, 4.2), Offering.Kind.LAMP: Vector3(x, 0, 2.2),
		Offering.Kind.INCENSE: Vector3(x, 0, 3.2), Offering.Kind.WATER: Vector3(x, 0, 4.2),
	}, _altar_center, Vector3.ZERO)
	_offering.set_puja_visible(true)

func _mat(c: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metallic
	m.roughness = roughness
	return m

# ---------- свет: при входе алтарь проявляется из темноты, лампы мерцают ----------

func _adapt_for_compat() -> void:
	if not Compat.is_compat():
		return
	Compat.adapt(_env, _key, 1.0, 1.0)
	var sky := get_node_or_null("/root/SpaceSky")
	if sky:
		sky.tune(_env, 6.0, 1.0, 1.0)
	for i in _lamp_energy.size():
		_lamp_energy[i] *= COMPAT_LAMPS
	for l in _offering.find_children("*", "OmniLight3D", true, false):
		(l as OmniLight3D).light_energy *= COMPAT_LAMPS

func _apply_light() -> void:
	var a := smoothstep(0.3, 3.5, _time)
	_env.ambient_light_energy = 0.55 * a
	_key.light_energy = 0.45 * a
	for i in _lamps.size():
		var t := _time * (5.0 + float(i) * 0.7) + float(i) * 13.0
		var flicker := 0.9 + 0.06 * sin(t) + 0.04 * sin(t * 2.7 + 1.3)
		_lamps[i].light_energy = _lamp_energy[i] * flicker * smoothstep(0.0, 1.2, _time - float(i) * 0.12)
	var g: float = _offering.glow if _offering else 0.0
	for m in _pics:
		m.emission_energy_multiplier = 0.45 * g

# ---------- ходьба, как в мандале 24 ----------

func _go_to(i: int) -> void:
	var p: Array = POSES[clampi(i, 0, POSES.size() - 1)]
	_pos = p[0]
	_yaw = deg_to_rad(p[1])
	_pitch = deg_to_rad(p[2])
	_apply_camera()

func _toggle_menu() -> void:
	if _menu.is_open():
		_menu.close()
	else:
		_menu.open()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _menu.is_open() or _test_run else Input.MOUSE_MODE_CAPTURED

func _looking() -> bool:
	if VR.active:
		return not _menu.is_open()
	return not _test_run and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not _menu.is_open()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_toggle_menu()
		get_viewport().set_input_as_handled()
		return
	if _menu.is_open():
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _test_run and not VR.active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	# ЛКМ — взять со стола рядом / поднести
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and _looking():
		_offering.interact()
		return
	if event is InputEventMouseMotion and _looking():
		# при захвате мыши окно присылает рывок курсора — первые кадры и резкие скачки пропускаем
		if _frames < 15 or event.relative.length() > 300.0:
			return
		_yaw -= deg_to_rad(event.relative.x * mouse_sensitivity)
		_pitch = clampf(_pitch - deg_to_rad(event.relative.y * mouse_sensitivity), deg_to_rad(-85), deg_to_rad(85))
		_apply_camera()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).physical_keycode:
			KEY_1, KEY_KP_1: _go_to(0)
			KEY_2, KEY_KP_2: _go_to(1)
			KEY_3, KEY_KP_3: _go_to(2)

func _process(delta: float) -> void:
	_frames += 1
	_time += delta
	if _offer_frames.has(float(_frames)):
		_offering.interact()
	_move(delta)
	_apply_light()

func _move(delta: float) -> void:
	if _menu.is_open():
		return
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_LEFT): turn += 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT): turn -= 1.0
	var tilt := 0.0
	if Input.is_physical_key_pressed(KEY_UP): tilt += 1.0
	if Input.is_physical_key_pressed(KEY_DOWN): tilt -= 1.0
	if VR.active:
		_yaw += VR.take_turn()
		_pitch = 0.0
	_yaw += deg_to_rad(turn * 70.0 * delta)
	_pitch = clampf(_pitch + deg_to_rad(tilt * 50.0 * delta), deg_to_rad(-85), deg_to_rad(85))
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): dir.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S): dir.z += 1.0
	if Input.is_physical_key_pressed(KEY_A): dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): dir.x += 1.0
	var up := 0.0
	if Input.is_physical_key_pressed(KEY_E): up += 1.0
	if Input.is_physical_key_pressed(KEY_Q): up -= 1.0
	up += VR.lift()
	var speed := move_speed * (3.0 if Input.is_physical_key_pressed(KEY_SHIFT) or VR.running() else 1.0)
	_pos += VR.walk() * speed * delta
	if dir != Vector3.ZERO:
		_pos += Basis(Vector3.UP, _yaw) * dir.normalized() * speed * delta
	# не проходить сквозь стол и створки, не сходить с круглой площадки (центр 0,0,3.5, радиус 7)
	var flat := Vector2(_pos.x, _pos.z - PLATFORM_Z)
	if flat.length() > PLATFORM_WALK:
		flat = flat.normalized() * PLATFORM_WALK
	_pos.x = flat.x
	_pos.z = maxf(flat.y + PLATFORM_Z, 1.3)
	_pos.y = clampf(_pos.y + up * speed * delta, 0.6, 5.0)
	_apply_camera()

func _apply_camera() -> void:
	_camera.global_transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, 0.0)), _pos)
