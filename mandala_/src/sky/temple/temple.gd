extends Node3D
## Зал индуистского храма — фон «Индуистский храм» (выбирает и ставит в сцену автозагрузка SpaceSky, space_sky.gd).
## Белый мрамор с золотом, дневной свет.
## Модель — четверть зала (models/temple/temple.glb), остальные три — её повороты. Свет запечён в textures/temple/*.png,
## поэтому лампы сцены на храм не действуют, а сам он почти ничего не стоит видеокарте.
## Строит и запекает зал temple_build.py + temple_mix.py (навык mandala-godot-workflow); flames.json — места огней.

const SHADER := preload("res://src/sky/temple/temple.gdshader")
const FLAME := preload("res://src/sky/temple/temple_flame.gdshader")
const BACKING := Color(0.34, 0.31, 0.27)
const POLISH := 0.75   # сила отражения в полу
const SHINE := 0.9     # золото: 0 — краска, 1 — чистый металл
const SHEEN := 1.0     # блик на резном мраморе

## Яркость храма: у сцен с сильным сиянием (glow) — меньше 1
var gain := 1.0

func _ready() -> void:
	var model: Node = load("res://models/temple/temple.glb").instantiate()
	var pano: Texture2D = load("res://textures/temple/temple_pano.png")
	for src: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var part := String(src.name)
		var baked: Texture2D = load("res://textures/temple/temple_%s.png" % part)
		var relief: Texture2D = null   # у пола и гирлянд рельефа для бликов нет
		if part in ["arch", "dome", "wall"]:
			relief = load("res://textures/temple/temple_%s_n.png" % part)
		for q in 4:
			var mi := MeshInstance3D.new()
			mi.mesh = src.mesh
			mi.rotation.y = q * PI / 2.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			for s in src.mesh.get_surface_count():
				var m := ShaderMaterial.new()
				m.shader = SHADER
				m.set_shader_parameter("baked", baked)
				m.set_shader_parameter("pano", pano)
				m.set_shader_parameter("gain", gain)
				m.set_shader_parameter("turn", Basis(Vector3.UP, q * PI / 2.0))
				m.set_shader_parameter("shine", SHINE if src.mesh.surface_get_material(s).resource_name == "temple_gold" else 0.0)
				if relief:
					m.set_shader_parameter("relief", relief)
					m.set_shader_parameter("sheen", SHEEN)
				m.set_shader_parameter("polish", POLISH if part == "floor" else 0.0)
				mi.set_surface_override_material(s, m)
			add_child(mi)
	model.free()
	_add_backing()
	_add_flames()

## Подложка за стенами: в стыках резных деталей видна она, а не небо
func _add_backing() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r: Rect2 in [Rect2(-18.7, -0.1, 16.1, 11.0), Rect2(2.6, -0.1, 16.1, 11.0), Rect2(-2.6, 6.9, 5.2, 4.0)]:
		for q in 4:
			var p: Array[Vector3] = []
			for c: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
				p.append(Vector3(c.x, c.y, -18.6).rotated(Vector3.UP, q * PI / 2.0))
			for k in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(p[k])
	for i in 48:   # над потолком галерей, вокруг купола
		var a := Vector3(sin(i * TAU / 48.0), 0, cos(i * TAU / 48.0))
		var b := Vector3(sin((i + 1) * TAU / 48.0), 0, cos((i + 1) * TAU / 48.0))
		var y := Vector3(0, 10.16, 0)
		for v: Vector3 in [a * 12.3 + y, b * 12.3 + y, b * 27.0 + y, a * 12.3 + y, b * 27.0 + y, a * 27.0 + y]:
			st.add_vertex(v)
	for i in 48:   # и вокруг купола
		for j in 8:
			var p: Array[Vector3] = []
			for c: Vector2 in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
				var up := c.y / 8.0 * PI / 2.0
				p.append(Vector3(sin(c.x * TAU / 48.0) * cos(up) * 12.4, 10.16 + sin(up) * 7.9, cos(c.x * TAU / 48.0) * cos(up) * 12.4))
			for k in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(p[k])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	mat.albedo_color = BACKING * gain
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _add_flames() -> void:
	var data: Array = JSON.parse_string(FileAccess.get_file_as_string("res://models/temple/flames.json"))
	var quad := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = FLAME
	mat.set_shader_parameter("gain", gain)
	mat.render_priority = -10   # прозрачное сцены (сияние, лучи) рисуется поверх огней
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = data.size() * 4
	for i in data.size():
		var f: Array = data[i]   # x, y вперёд, высота, размер
		var size := float(f[3]) * 3.0   # квадрат втрое выше пламени: вокруг сияние
		for q in 4:
			var at := Vector3(f[0], f[2] + size * 0.5 / 3.0, -f[1]).rotated(Vector3.UP, q * PI / 2.0)
			mm.set_instance_transform(i * 4 + q, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
