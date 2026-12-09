extends SceneTree
## Запекает фоны космоса (space_bake.gdshader) в панорамы textures/space/<id>.png 4096×2048.
## Нужен настоящий рендер (не --headless):
##   Godot --path mandala_ --windowed -s res://src/sky/bake_space_skies.gd [-- id …]
## Кроме космоса — дневные фоны (sky, mountains: mode в шейдере).
## Печатает среднюю яркость каждой панорамы (линейную) — по ней в space_sky.gd подобран множитель gain,
## чтобы любой фон был в сцене примерно так же светел, как исходная туманность.

const SHADER := preload("res://src/sky/space_bake.gdshader")
const OUT := "res://textures/space/"
const W := 4096
const H := 2048

## Пресеты: параметры шейдера
const PRESETS := {
	"starry": {
		"seed": 3.0,
		"bg_top": Vector3(0.006, 0.008, 0.025), "bg_bottom": Vector3(0.003, 0.004, 0.014),
		"neb_a": Vector3(0.12, 0.18, 0.55), "neb_b": Vector3(0.35, 0.12, 0.45), "neb_hot": Vector3(0.8, 0.75, 1.0),
		"neb_amount": 0.22, "neb_bright": 0.35, "neb_scale": 1.3,
		"band_normal": Vector3(0.45, 0.8, 0.4), "band_width": 0.2, "band_bright": 0.16, "band_color": Vector3(0.9, 0.88, 1.0), "dust": 0.85,
		"star_density": 1.0, "star_bright": 1.0,
	},
	"golden": {
		"seed": 11.0,
		"bg_top": Vector3(0.014, 0.006, 0.012), "bg_bottom": Vector3(0.008, 0.003, 0.006),
		"neb_a": Vector3(0.75, 0.32, 0.06), "neb_b": Vector3(0.45, 0.1, 0.18), "neb_hot": Vector3(1.0, 0.82, 0.45),
		"neb_amount": 0.42, "neb_bright": 0.55, "neb_scale": 1.5,
		"band_normal": Vector3(-0.3, 0.85, 0.5), "band_width": 0.18, "band_bright": 0.07, "band_color": Vector3(1.0, 0.85, 0.6), "dust": 0.8,
		"star_density": 0.85, "star_bright": 1.0,
		"galaxy": 0.9, "galaxy_dir": Vector3(-0.35, 0.55, -1.0), "galaxy_size": 0.42,
		"galaxy_core": Vector3(1.0, 0.82, 0.5), "galaxy_arm": Vector3(1.0, 0.7, 0.4), "galaxy_tilt": 0.5,
	},
	"blue": {
		"seed": 23.0,
		"bg_top": Vector3(0.004, 0.01, 0.025), "bg_bottom": Vector3(0.002, 0.005, 0.014),
		"neb_a": Vector3(0.05, 0.3, 0.85), "neb_b": Vector3(0.05, 0.6, 0.7), "neb_hot": Vector3(0.75, 0.9, 1.0),
		"neb_amount": 0.5, "neb_bright": 0.6, "neb_scale": 1.7,
		"band_normal": Vector3(0.6, 0.7, -0.3), "band_width": 0.2, "band_bright": 0.05, "band_color": Vector3(0.8, 0.9, 1.0), "dust": 0.7,
		"star_density": 0.9, "star_bright": 1.0,
	},
	"violet": {
		"seed": 37.0,
		"bg_top": Vector3(0.012, 0.004, 0.022), "bg_bottom": Vector3(0.006, 0.002, 0.012),
		"neb_a": Vector3(0.55, 0.08, 0.6), "neb_b": Vector3(0.2, 0.1, 0.75), "neb_hot": Vector3(1.0, 0.55, 0.65),
		"neb_amount": 0.55, "neb_bright": 0.7, "neb_scale": 1.6,
		"band_normal": Vector3(-0.5, 0.75, -0.4), "band_width": 0.2, "band_bright": 0.05, "band_color": Vector3(1.0, 0.85, 1.0), "dust": 0.7,
		"star_density": 0.9, "star_bright": 1.0,
	},
	# дневные фоны (не космос): голубое небо над морем облаков; небо и горы
	"sky": {"mode": 1.0, "seed": 5.0, "cloud_cover": 0.45},
	# mountains.png теперь — 3D-рельеф из Blender (.claude/skills/mandala-godot-workflow/scripts/sky_mountains.py);
	# mode 2 в шейдере остался, но рисованные горы выглядели плоско: здесь их не запекаем, чтобы не затереть панораму.
}

var _queue: Array = []
var _vp: SubViewport
var _rect: ColorRect
var _wait := 0
var _current := ""

func _initialize() -> void:
	var only := Array(OS.get_cmdline_user_args()).filter(func(a): return not "=" in a)
	for id in PRESETS:
		if only.is_empty() or id in only:
			_queue.append(id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_vp = SubViewport.new()
	_vp.size = Vector2i(W, H)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.transparent_bg = false
	root.add_child(_vp)
	_rect = ColorRect.new()
	_rect.size = Vector2(W, H)
	var m := ShaderMaterial.new()
	m.shader = SHADER
	_rect.material = m
	_vp.add_child(_rect)
	_next()

func _next() -> bool:
	if _queue.is_empty():
		return false
	_current = _queue.pop_front()
	var m := _rect.material as ShaderMaterial
	# сначала всё по умолчанию (как в шейдере), затем параметры пресета
	for u in SHADER.get_shader_uniform_list():
		m.set_shader_parameter(u.name, null)
	var p: Dictionary = PRESETS[_current]
	for k in p:
		m.set_shader_parameter(k, p[k])
	# для отладки: аргументы вида параметр=число переопределяют пресет
	for a in OS.get_cmdline_user_args():
		if "=" in a:
			m.set_shader_parameter(a.get_slice("=", 0), float(a.get_slice("=", 1)))
	_wait = 4
	return true

func _process(_delta: float) -> bool:
	if _current == "":
		return true
	_wait -= 1
	if _wait > 0:
		return false
	var img := _vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var path := OUT + _current + ".png"
	img.save_png(path)
	# средняя линейная яркость (по уменьшенной копии)
	var small := img.duplicate() as Image
	small.resize(512, 256, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for y in small.get_height():
		for x in small.get_width():
			var c := small.get_pixel(x, y).srgb_to_linear()
			sum += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	print("BAKED ", _current, " mean ", sum / float(small.get_width() * small.get_height()))
	if not _next():
		_current = ""
		return true
	return false
