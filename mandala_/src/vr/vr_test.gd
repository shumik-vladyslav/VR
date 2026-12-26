extends Node
## Проверка VR без очков (VR_FAKE=1): голова и руки двигаются по списку VR_TEST="кадр:действие аргументы;…"
## head <поворот°> <наклон°> · ui <x> <y> — навести луч на точку панели · click · menu · a · stick <0|1> <x> <y> ·
## print — что сейчас в сцене ·
## shot <имя> — кадр в папку VR_OUT · quit
var _steps := {}
var _frame := 0
var _head := Vector2.ZERO
var _ui := Vector2(-1, -1)

func _ready() -> void:
	process_priority = 999
	for s in OS.get_environment("VR_TEST").split(";", false):
		var p := s.split(":")
		_steps.get_or_add(int(p[0]), []).append(p[1].strip_edges().split(" ", false))

func _process(_d: float) -> void:
	_frame += 1
	var vr := get_parent()
	for a: PackedStringArray in _steps.get(_frame, []):
		match a[0]:
			"head": _head = Vector2(deg_to_rad(float(a[1])), deg_to_rad(float(a[2])))
			"ui": _ui = Vector2(float(a[1]), float(a[2]))
			"click":
				vr.trigger(1, true)
				vr.trigger(1, false)
			"menu": vr._on_button("by_button", 1, true)
			"a": vr._on_button("ax_button", 1, true)
			"stick": vr._on_stick("primary", Vector2(float(a[2]), float(a[3])), int(a[1]))
			"shot": _shot(a[1])
			"quit": get_tree().quit()
			"print":
				var s: Node = vr._scene
				print("[VR] кадр %d сцена %s меню %s голова %s камера %s поворот %.0f панель %s" % [_frame, s.scene_file_path if s else "-",
					vr.menu_open(), vr.head.global_position, vr._flat.global_position if vr._flat else Vector3.ZERO,
					rad_to_deg(vr._yaw_of(vr._flat.global_basis)) if vr._flat else 0.0, vr._panel.visible])
	var k: float = vr.scale_now
	vr.head.transform = Transform3D(Basis.from_euler(Vector3(_head.y, _head.x, 0.0)), Vector3(0.0, 1.6, 0.0) * k)
	vr.hands[0].transform = Transform3D(Basis.IDENTITY, Vector3(-0.22, 1.25, -0.38) * k)
	vr.hands[1].transform = Transform3D(Basis.IDENTITY, Vector3(0.22, 1.25, -0.38) * k)
	if _ui.x >= 0.0 and vr._panel.visible:
		var size: Vector2 = (vr._panel.mesh as QuadMesh).size
		var at: Vector3 = vr._panel.global_transform * Vector3((_ui.x / 1920.0 - 0.5) * size.x, (0.5 - _ui.y / 1080.0) * size.y, 0.0)
		vr.hands[1].look_at(at)

func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
	img.save_jpg(OS.get_environment("VR_OUT").path_join(shot_name + ".jpg"), 0.9)
