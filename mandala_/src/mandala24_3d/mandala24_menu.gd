extends CanvasLayer
## Меню 3D-мандалы (Esc), в стиле меню «Теургии 1» (src/practice/practice_menu.gd):
## вид каждой 3D-фигуры (цветная или золотая статуя), подсказки по управлению, настройки, выход.
## При каждом запуске все фигуры цветные; остальные настройки запоминаются.

signal close_pressed
signal gold_changed(model_id: String, gold: bool)
signal labels_changed(on: bool)
signal face_viewer_changed(on: bool)
signal sensitivity_changed(value: float)

const CONFIG_PATH := "user://mandala24.cfg"
const MAIN_MENU_SCENE := "res://src/app/App.tscn"
const ESC_HINT_TIME := 12.0

const GOLD := Color(0.96, 0.8, 0.42)
const TEXT := Color(0.95, 0.93, 0.88)
const DIM := Color(0.72, 0.71, 0.8)

const VR := preload("res://src/vr/vr.gd")
const KEYS := [
	["Мышь", "смотреть вокруг"],
	["W A S D", "ходить"],
	["← → ↑ ↓", "поворот и наклон взгляда"],
	["Q / E", "ниже / выше"],
	["Shift", "быстрее"],
	["Пробел", "взлететь / опуститься"],
	["1 / 2 / 3", "у ворот / перед Даттой / сверху"],
	["L", "подписи"],
	["F", "фигуры поворачиваются к вам"],
	["R", "проявление мандалы заново"],
	["Esc", "открыть и закрыть меню"],
]

## false — выбор не сохраняется (проверочные запуски)
var save_enabled := true

var _config := ConfigFile.new()
var _screen: Control
var _esc_hint: Label
var _gold := {}                  # id модели → золотая ли (нет в списке — цветная)
var _gold_buttons := {}          # id модели → [кнопка «Цвет», кнопка «Золото»]
var _labels: CheckButton
var _face: CheckButton
var _sensitivity: HSlider
var _fullscreen: CheckButton

## figures — [[id модели, подпись], …] фигур, у которых есть 3D-модель
func setup(figures: Array, sensitivity: float) -> void:
	_config.load(CONFIG_PATH)
	layer = 20
	_build(figures)
	_sensitivity.value = _config.get_value("mandala24", "sensitivity", sensitivity)
	_sensitivity.value_changed.connect(sensitivity_changed.emit)
	sensitivity_changed.emit(_sensitivity.value)
	for id: String in _gold_buttons:
		_show_choice(id)

func is_gold(model_id: String) -> bool:
	return bool(_gold.get(model_id, false))

## Для проверочных запусков: сделать фигуру золотой без кнопки
func force_gold(model_id: String, gold: bool) -> void:
	_set_gold(model_id, gold)
	if _gold_buttons.has(model_id):
		_show_choice(model_id)

## Отметить выбранную кнопку. Вторую снимаем сами: без сигнала группа кнопок её не отпускает
func _show_choice(model_id: String) -> void:
	var gold := is_gold(model_id)
	_gold_buttons[model_id][0].set_pressed_no_signal(not gold)
	_gold_buttons[model_id][1].set_pressed_no_signal(gold)

func is_open() -> bool:
	return _screen.visible

## labels_on, face_viewer — что сейчас в сцене (их можно переключить и клавишами L и F)
func open(labels_on: bool, face_viewer: bool) -> void:
	_labels.set_pressed_no_signal(labels_on)
	_face.set_pressed_no_signal(face_viewer)
	_fullscreen.set_pressed_no_signal(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	_esc_hint.visible = false
	_screen.visible = true

func close() -> void:
	_screen.visible = false
	_save()

## Подсказка про меню — когда мандала уже видна
func show_hint() -> void:
	_esc_hint.visible = true
	get_tree().create_timer(ESC_HINT_TIME).timeout.connect(_esc_hint.hide)

func _exit_tree() -> void:
	_save()

func _save() -> void:
	if not save_enabled:
		return
	if _config.has_section_key("mandala24", "gold"):
		_config.erase_section_key("mandala24", "gold")   # раньше выбор золота запоминался
	_config.set_value("mandala24", "sensitivity", _sensitivity.value)
	_config.save(CONFIG_PATH)

func _set_gold(model_id: String, gold: bool) -> void:
	if is_gold(model_id) == gold:
		return
	_gold[model_id] = gold
	gold_changed.emit(model_id, gold)

func _set_all_gold(gold: bool) -> void:
	for id: String in _gold_buttons:
		force_gold(id, gold)

func _build(figures: Array) -> void:
	var base := Control.new()
	base.theme = _make_theme()
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_esc_hint = _note("Esc — меню и подсказки")
	base.add_child(_esc_hint)
	_esc_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 36)
	_esc_hint.visible = false

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.visible = false
	base.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen = dim

	var center := CenterContainer.new()
	_screen.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 1480.0
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	panel.add_child(body)

	body.add_child(_label("Мандала 24 божеств", 34, GOLD))

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 40)
	body.add_child(columns)
	columns.add_child(_build_figures(figures))
	columns.add_child(_build_help())

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	body.add_child(footer)
	var back := _button("Вернуться к мандале (Esc)", close_pressed.emit)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(back)
	footer.add_child(_button("Главное меню", _to_main_menu))
	footer.add_child(_button("Выйти из программы", get_tree().quit))

## Вид каждой 3D-фигуры: цветная или золотая статуя
func _build_figures(figures: Array) -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 780.0
	col.add_theme_constant_override("separation", 5)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	var title := _label("Вид фигур", 24, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	for gold: bool in [false, true]:
		var b := _button("Все золотые" if gold else "Все цветные", _set_all_gold.bind(gold))
		b.add_theme_font_size_override("font_size", 18)
		head.add_child(b)
	col.add_child(head)
	# в две колонки: всех фигур больше, чем помещается по высоте экрана
	var grids := HBoxContainer.new()
	grids.add_theme_constant_override("separation", 32)
	var rows := ceili(figures.size() / 2.0)
	var grid: GridContainer
	for i in figures.size():
		if i % rows == 0:
			grid = GridContainer.new()
			grid.columns = 2
			grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_theme_constant_override("h_separation", 14)
			grid.add_theme_constant_override("v_separation", 4)
			grids.add_child(grid)
		var f: Array = figures[i]
		var id: String = f[0]
		var caption := _label(f[1], 20, TEXT)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(caption)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var group := ButtonGroup.new()
		var pair: Array[Button] = []
		for gold: bool in [false, true]:
			var b := _button("Золото" if gold else "Цвет", _set_gold.bind(id, gold))
			b.toggle_mode = true
			b.button_group = group
			b.custom_minimum_size.x = 92.0
			pair.append(b)
			row.add_child(b)
		_gold_buttons[id] = pair
		grid.add_child(row)
	col.add_child(grids)
	var note := _label("Золото — фигура как статуя: тот же рельеф, но вся из золота. Картинки не меняются.", 17, DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(note)
	return col

func _build_help() -> Control:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 5)
	col.add_child(_label("Управление", 24, GOLD))
	var keys := GridContainer.new()
	keys.columns = 2
	keys.add_theme_constant_override("h_separation", 20)
	keys.add_theme_constant_override("v_separation", 1)
	for k in (VR.help([["A или X", "взлететь / опуститься"]]) if VR.active else KEYS):
		keys.add_child(_label(k[0], 19, GOLD))
		keys.add_child(_label(k[1], 19, TEXT))
	col.add_child(keys)

	col.add_child(_label("Настройки", 24, GOLD))
	var settings := GridContainer.new()
	settings.columns = 2
	settings.add_theme_constant_override("h_separation", 20)
	settings.add_theme_constant_override("v_separation", 2)
	_labels = CheckButton.new()
	_labels.toggled.connect(labels_changed.emit)
	_face = CheckButton.new()
	_face.toggled.connect(face_viewer_changed.emit)
	_sensitivity = _slider(0.05, 0.4, 0.01)
	_fullscreen = CheckButton.new()
	_fullscreen.toggled.connect(_set_fullscreen)
	for row in [["Подписи", _labels], ["Фигуры смотрят на вас", _face], ["Чувствительность мыши", _sensitivity], ["Качество графики", _build_quality_choice()], ["Полный экран", _fullscreen]]:
		settings.add_child(_label(row[0], 19, TEXT))
		var control: Control = row[1]
		if VR.active and row[0] in ["Чувствительность мыши", "Полный экран"]:
			settings.get_child(-1).visible = false
			control.visible = false
		control.focus_mode = Control.FOCUS_NONE
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL if control is HSlider else Control.SIZE_SHRINK_BEGIN
		control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		settings.add_child(control)
	col.add_child(settings)
	return col

## Качество графики — общее для всех сцен (автозагрузка GraphicsQuality, src/graphics/graphics_quality.gd), запоминается
func _build_quality_choice() -> Control:
	var opt := OptionButton.new()
	var quality := get_node_or_null("/root/GraphicsQuality")
	if quality == null:
		opt.disabled = true
		return opt
	for n in quality.preset_names():
		opt.add_item(n)
	opt.selected = quality.current
	opt.item_selected.connect(quality.set_current)
	return opt

func _set_fullscreen(on: bool) -> void:
	var settings := get_node_or_null("/root/SettingsManager")
	if settings:
		settings.call("SetFullscreen", on)

func _to_main_menu() -> void:
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)

func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = VR.text(text)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l

## Надпись поверх сцены, когда меню закрыто
func _note(text: String) -> Label:
	var l := _label(text, 24, TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return VR.note(l)

## Без фокуса клавиатуры: клавиши сцены и при открытом меню работают как обычно
func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = VR.text(text)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b

func _slider(from: float, to: float, step: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = from
	s.max_value = to
	s.step = step
	s.focus_mode = Control.FOCUS_NONE
	return s

func _box(color: Color, border: Color, margin: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.border_color = border
	b.set_border_width_all(1)
	b.set_corner_radius_all(8)
	b.set_content_margin_all(margin)
	return b

func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 21
	var edge := Color(GOLD.r, GOLD.g, GOLD.b, 0.35)
	var panel := _box(Color(0.06, 0.05, 0.13, 0.95), GOLD, 26.0)
	panel.set_corner_radius_all(16)
	th.set_stylebox("panel", "PanelContainer", panel)
	th.set_stylebox("normal", "Button", _box(Color(1.0, 1.0, 1.0, 0.06), edge, 7.0))
	th.set_stylebox("hover", "Button", _box(Color(GOLD.r, GOLD.g, GOLD.b, 0.2), GOLD, 7.0))
	th.set_stylebox("pressed", "Button", _box(Color(GOLD.r, GOLD.g, GOLD.b, 0.35), GOLD, 7.0))
	th.set_stylebox("hover_pressed", "Button", _box(Color(GOLD.r, GOLD.g, GOLD.b, 0.35), GOLD, 7.0))
	th.set_stylebox("disabled", "Button", _box(Color(1.0, 1.0, 1.0, 0.02), Color(1.0, 1.0, 1.0, 0.08), 7.0))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		th.set_color(state, "Button", TEXT)
	th.set_color("font_disabled_color", "Button", Color(TEXT.r, TEXT.g, TEXT.b, 0.3))
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		th.set_stylebox(state, "CheckButton", StyleBoxEmpty.new())
	var track := _box(Color(1.0, 1.0, 1.0, 0.15), Color(0, 0, 0, 0), 3.0)
	var filled := _box(GOLD, Color(0, 0, 0, 0), 3.0)
	th.set_stylebox("slider", "HSlider", track)
	th.set_stylebox("grabber_area", "HSlider", filled)
	th.set_stylebox("grabber_area_highlight", "HSlider", filled)
	return th
