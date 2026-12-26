extends CanvasLayer
## Меню ВР-алтаря (Esc) и плеер практики: плейлист дня недели (bhajans.gd), список его записей,
## пауза, перемотка, переход по записям. Музыка играет и при закрытом меню; плейлист идёт подряд до конца.
## Вид — как у меню «Теургии» (practice_menu.gd). Громкость, чувствительность мыши и выбор плейлиста
## запоминаются (user://altar.cfg). Сегодняшний день недели выбран сразу; в воскресенье — последний выбранный.

signal close_pressed
signal sensitivity_changed(value: float)

const Bhajans := preload("res://src/altar/bhajans.gd")
const CONFIG_PATH := "user://altar.cfg"
const MAIN_MENU_SCENE := "res://src/app/App.tscn"
const ESC_HINT_TIME := 12.0
const NOW_PLAYING_TIME := 6.0
## «Все записи» — после дней недели
const ALL := 6

const GOLD := Color(0.96, 0.8, 0.42)
const TEXT := Color(0.95, 0.93, 0.88)
const DIM := Color(0.72, 0.71, 0.8)

const VR := preload("res://src/vr/vr.gd")
const KEYS := [
	["Мышь", "смотреть вокруг"],
	["W A S D", "ходить"],
	["E / Q", "выше / ниже"],
	["Shift", "идти быстрее"],
	["Левая кнопка мыши", "взять и поднести подношение"],
	["1 / 2 / 3", "перед алтарём / вплотную / издали"],
	["Пробел", "пауза"],
	["[ / ]", "предыдущая / следующая запись"],
	["Esc", "открыть и закрыть меню"],
]

var _config := ConfigFile.new()
var _player: AudioStreamPlayer
## Что играет: записи подряд (id из Bhajans.TRACKS), номер текущей, из какого плейлиста
var _queue: Array[String] = []
var _queue_index := -1
var _queue_list := -1
var _finished := false
## Какой плейлист показан в списке
var _shown := 0
var _row_buttons: Array[Button] = []
## Номер записи в очереди показанного плейлиста для каждой кнопки
var _row_pos: Array[int] = []
var _current_row := -2

var _screen: Control
var _esc_hint: Label
var _now_note: Label
var _now_label: Label
var _state_label: Label
var _time_label: Label
var _total_label: Label
var _timeline: HSlider
var _scrubbing := false
var _pause_button: Button
var _transport_buttons: Array[Button] = []
var _playlist_buttons: Array[Button] = []
var _playlist_title: Label
var _list: VBoxContainer
var _scroll: ScrollContainer
var _volume: HSlider
var _sensitivity: HSlider
var _fullscreen: CheckButton

func setup(sensitivity: float) -> void:
	layer = 10
	_config.load(CONFIG_PATH)
	_player = AudioStreamPlayer.new()
	_player.finished.connect(_on_finished)
	add_child(_player)
	_build()
	_volume.value = _config.get_value("altar", "volume", 1.0)
	_sensitivity.value = _config.get_value("altar", "sensitivity", sensitivity)
	_volume.value_changed.connect(_set_volume)
	_sensitivity.value_changed.connect(sensitivity_changed.emit)
	_set_volume(_volume.value)
	sensitivity_changed.emit(_sensitivity.value)
	# сегодняшний день: weekday 0 — воскресенье, для него практики нет — берём последний выбранный
	var wd: int = Time.get_datetime_dict_from_system()["weekday"]
	_show_playlist(wd - 1 if wd >= 1 and wd <= 6 else int(_config.get_value("altar", "playlist", 0)))

func is_open() -> bool:
	return _screen.visible

func open() -> void:
	_fullscreen.set_pressed_no_signal(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	_esc_hint.visible = false
	_now_note.visible = false
	_screen.visible = true
	_refresh()

func close() -> void:
	_scrubbing = false
	_screen.visible = false
	_save()

func _exit_tree() -> void:
	_save()

func _save() -> void:
	_config.set_value("altar", "volume", _volume.value)
	_config.set_value("altar", "sensitivity", _sensitivity.value)
	_config.set_value("altar", "playlist", _shown)
	_config.save(CONFIG_PATH)

# ---------- плеер ----------

func _items(list: int) -> Array:
	return Bhajans.all_items() if list == ALL else Bhajans.PLAYLISTS[list][2]

func _play_from(list: int, pos: int) -> void:
	_queue = Bhajans.queue(_items(list))
	_queue_list = list
	_finished = false
	_start(pos)

func _start(pos: int) -> void:
	if pos < 0 or pos >= _queue.size():
		return
	_queue_index = pos
	_player.stream = load(Bhajans.path(_queue[pos]))
	_player.play()
	_player.stream_paused = false
	_stop_background_music()
	if not is_open():
		_now_note.text = "♪  " + Bhajans.title(_queue[pos])
		_now_note.visible = true
		get_tree().create_timer(NOW_PLAYING_TIME).timeout.connect(func() -> void:
			if _queue_index == pos:
				_now_note.visible = false)
	_refresh()

func _on_finished() -> void:
	if _queue_index + 1 < _queue.size():
		_start(_queue_index + 1)
	else:
		_finished = true
		_queue_index = -1
		_refresh()

func _playing() -> bool:
	return _queue_index >= 0

func _toggle_pause() -> void:
	if not _playing():
		_play_from(_shown, 0)
		return
	_player.stream_paused = not _player.stream_paused
	_refresh()

## Назад: если запись идёт дольше 3 с — к её началу, иначе к предыдущей
func _step(direction: int) -> void:
	if not _playing():
		return
	if direction < 0 and _player.get_playback_position() > 3.0:
		_seek_to(0.0)
		return
	var pos := clampi(_queue_index + direction, 0, _queue.size() - 1)
	if pos != _queue_index or direction < 0:
		_start(pos)

func _seek_by(seconds: float) -> void:
	if _playing():
		_seek_to(_player.get_playback_position() + seconds)

func _seek_to(t: float) -> void:
	if not _playing():
		return
	var paused := _player.stream_paused
	_player.seek(clampf(t, 0.0, maxf(_player.stream.get_length() - 0.5, 0.0)))
	_player.stream_paused = paused

func _set_volume(v: float) -> void:
	_player.volume_db = linear_to_db(maxf(v, 0.0001))

## Музыка главного меню (AudioManager) не должна звучать поверх практики
func _stop_background_music() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("Stop")

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).physical_keycode:
		KEY_SPACE: _toggle_pause()
		KEY_BRACKETLEFT: _step(-1)
		KEY_BRACKETRIGHT: _step(1)
		_: return
	get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if is_open():
		_refresh_time()

func _refresh() -> void:
	if not is_open():
		return
	var running := _playing()
	_pause_button.text = "Пауза" if running and not _player.stream_paused else "Играть"
	for b in _transport_buttons:
		if b != _pause_button:
			b.disabled = not running
	_timeline.editable = running
	if running:
		_now_label.text = Bhajans.title(_queue[_queue_index])
		_state_label.text = ("На паузе" if _player.stream_paused else "Играет") + "  ·  " + _list_name(_queue_list) + \
				"  ·  %d из %d" % [_queue_index + 1, _queue.size()]
	else:
		_now_label.text = "Плейлист «%s» доигран" % _list_name(_queue_list) if _finished else "Выбери плейлист и запись — или нажми «Играть»"
		_state_label.text = ""
	_refresh_time()
	# подсветить играющую запись, если показан её плейлист
	var current := -1
	if running and _queue_list == _shown:
		current = _row_pos.find(_queue_index)
	if current != _current_row:
		_current_row = current
		for i in _row_buttons.size():
			_row_buttons[i].add_theme_color_override("font_color", GOLD if i == current else TEXT)

func _refresh_time() -> void:
	if not _playing():
		_timeline.value = 0.0
		_time_label.text = _clock(0.0)
		_total_label.text = _clock(0.0)
		return
	var length := _player.stream.get_length()
	_timeline.max_value = maxf(length, 0.1)
	_total_label.text = _clock(length)
	if not _scrubbing:
		var t := _player.get_playback_position()
		_timeline.set_value_no_signal(t)
		_time_label.text = _clock(t)

func _list_name(list: int) -> String:
	return "Все записи" if list == ALL else Bhajans.PLAYLISTS[list][0]

func _clock(t: float) -> String:
	return "%d:%02d" % [floori(t / 60.0), int(t) % 60]

# ---------- список ----------

func _show_playlist(list: int) -> void:
	_shown = clampi(list, 0, ALL)
	_playlist_buttons[_shown].set_pressed_no_signal(true)
	_playlist_title.text = "Практика: " + _list_name(_shown) if _shown != ALL else "Все записи из архива"
	for c in _list.get_children():
		c.queue_free()
	_row_buttons.clear()
	_row_pos.clear()
	_current_row = -2
	var pos := 0
	for r in Bhajans.rows(_items(_shown)):
		match r[0]:
			"group":
				var l := _label(r[1], 19, GOLD)
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_list.add_child(l)
			"empty":
				_list.add_child(_label("      " + r[1], 18, DIM))
			"track":
				# записи группы — с отступом под её заголовком
				var b := _button(("      " if r[3] else "") + r[1], _play_from.bind(_shown, pos))
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.add_theme_font_size_override("font_size", 19)
				_list.add_child(b)
				_row_buttons.append(b)
				_row_pos.append(pos)
				pos += 1
	_scroll.scroll_vertical = 0
	_refresh()

# ---------- вид ----------

func _build() -> void:
	var base := Control.new()
	base.theme = _make_theme()
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_esc_hint = _note("Esc — меню: плейлисты практики и бхаджаны")
	base.add_child(_esc_hint)
	_esc_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 36)
	get_tree().create_timer(ESC_HINT_TIME).timeout.connect(_esc_hint.hide)
	_now_note = _note("")
	base.add_child(_now_note)
	_now_note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 36)
	_now_note.visible = false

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
	panel.custom_minimum_size.x = 1300.0
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	panel.add_child(body)

	body.add_child(_label("ВР алтарь", 34, GOLD))
	var head := HBoxContainer.new()
	body.add_child(head)
	_now_label = _label("", 24, TEXT)
	_now_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_now_label.clip_text = true
	head.add_child(_now_label)
	_state_label = _label("", 20, GOLD)
	head.add_child(_state_label)
	body.add_child(_build_timeline())
	body.add_child(_build_transport())

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 40)
	body.add_child(columns)
	columns.add_child(_build_playlists())
	columns.add_child(_build_help())

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	body.add_child(footer)
	var back := _button("Вернуться к алтарю (Esc)", close_pressed.emit)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(back)
	footer.add_child(_button("Главное меню", _to_main_menu))
	footer.add_child(_button("Выйти из программы", get_tree().quit))

func _build_timeline() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_time_label = _label("0:00", 22, TEXT)
	row.add_child(_time_label)
	_timeline = _slider(0.0, 1.0, 0.1)
	_timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_timeline.scrollable = false
	_timeline.drag_started.connect(func() -> void: _scrubbing = true)
	_timeline.value_changed.connect(func(v: float) -> void:
		if _scrubbing:
			_time_label.text = _clock(v)
		else:
			_seek_to(v))   # щелчок по полосе без перетаскивания
	_timeline.drag_ended.connect(func(_changed: bool) -> void:
		_scrubbing = false
		_seek_to(_timeline.value))
	row.add_child(_timeline)
	_total_label = _label("0:00", 22, TEXT)
	row.add_child(_total_label)
	return row

func _build_transport() -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.add_child(_transport_button("« Запись", "клавиша [", _step.bind(-1)))
	row.add_child(_transport_button("−15 с", "", _seek_by.bind(-15.0)))
	row.add_child(_transport_button("Играть", "Пробел", _toggle_pause))
	_pause_button = _transport_buttons.back()
	row.add_child(_transport_button("+15 с", "", _seek_by.bind(15.0)))
	row.add_child(_transport_button("Запись »", "клавиша ]", _step.bind(1)))
	return row

func _transport_button(text: String, hint: String, on_press: Callable) -> Control:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 2)
	var b := _button(text, on_press)
	b.custom_minimum_size = Vector2(156.0, 50.0)
	_transport_buttons.append(b)
	cell.add_child(b)
	var l := _label(hint, 16, DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(l)
	return cell

func _build_playlists() -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 680.0
	col.add_theme_constant_override("separation", 6)
	col.add_child(_label("Плейлист", 24, GOLD))
	var days := HBoxContainer.new()
	days.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	for i in ALL + 1:
		var b := _button("Все" if i == ALL else Bhajans.PLAYLISTS[i][1], _show_playlist.bind(i))
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size.x = 76.0
		if i == ALL:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_playlist_buttons.append(b)
		days.add_child(b)
	col.add_child(days)
	var title_row := HBoxContainer.new()
	_playlist_title = _label("", 21, TEXT)
	_playlist_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_playlist_title)
	var play_all := _button("Играть с начала", func() -> void: _play_from(_shown, 0))
	play_all.add_theme_font_size_override("font_size", 18)
	title_row.add_child(play_all)
	col.add_child(title_row)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size.y = 430.0
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	_scroll.add_child(_list)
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
	for k in (VR.help([["Курок", "взять и поднести подношение"], ["A или X", "пауза"]]) if VR.active else KEYS):
		keys.add_child(_label(k[0], 18, GOLD))
		keys.add_child(_label(k[1], 18, TEXT))
	col.add_child(keys)

	col.add_child(_label("Настройки", 24, GOLD))
	var settings := GridContainer.new()
	settings.columns = 2
	settings.add_theme_constant_override("h_separation", 20)
	settings.add_theme_constant_override("v_separation", 4)
	_volume = _slider(0.0, 1.0, 0.01)
	_sensitivity = _slider(0.05, 0.4, 0.01)
	_fullscreen = CheckButton.new()
	_fullscreen.toggled.connect(_set_fullscreen)
	for row in [["Громкость", _volume], ["Чувствительность мыши", _sensitivity], ["Фон", _build_sky_choice()], ["Качество графики", _build_quality_choice()], ["Полный экран", _fullscreen]]:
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

## Фон — общий для всех сцен (автозагрузка SpaceSky, src/sky/space_sky.gd), запоминается
func _build_sky_choice() -> Control:
	var opt := OptionButton.new()
	var sky := get_node_or_null("/root/SpaceSky")
	if sky == null:
		opt.disabled = true
		return opt
	for n in sky.preset_names():
		opt.add_item(n)
	opt.selected = sky.current
	opt.item_selected.connect(sky.set_current)
	return opt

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

## Без фокуса клавиатуры: Пробел и при открытом меню — пауза, а не нажатие кнопки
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
	var panel := _box(Color(0.06, 0.05, 0.13, 0.95), GOLD, 24.0)
	panel.set_corner_radius_all(16)
	th.set_stylebox("panel", "PanelContainer", panel)
	th.set_stylebox("normal", "Button", _box(Color(1.0, 1.0, 1.0, 0.06), edge, 6.0))
	th.set_stylebox("hover", "Button", _box(Color(GOLD.r, GOLD.g, GOLD.b, 0.2), GOLD, 6.0))
	th.set_stylebox("pressed", "Button", _box(Color(GOLD.r, GOLD.g, GOLD.b, 0.35), GOLD, 6.0))
	th.set_stylebox("hover_pressed", "Button", _box(Color(GOLD.r, GOLD.g, GOLD.b, 0.35), GOLD, 6.0))
	th.set_stylebox("disabled", "Button", _box(Color(1.0, 1.0, 1.0, 0.02), Color(1.0, 1.0, 1.0, 0.08), 6.0))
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
	th.set_stylebox("scroll", "VScrollBar", _box(Color(1.0, 1.0, 1.0, 0.06), Color(0, 0, 0, 0), 0.0))
	th.set_stylebox("grabber", "VScrollBar", _box(Color(GOLD.r, GOLD.g, GOLD.b, 0.5), Color(0, 0, 0, 0), 0.0))
	th.set_stylebox("grabber_highlight", "VScrollBar", _box(GOLD, Color(0, 0, 0, 0), 0.0))
	th.set_stylebox("grabber_pressed", "VScrollBar", _box(GOLD, Color(0, 0, 0, 0), 0.0))
	return th
