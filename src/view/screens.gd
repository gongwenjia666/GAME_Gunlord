class_name Screens
extends CanvasLayer
## The screens around a battle: the map, the pause overlay, the settings and
## the results. They only report choices through signals; the game loop decides.
## Each screen opens with a button in focus, so the keyboard works throughout:
## arrows move, Enter or Space presses, Escape steps back.

signal level_chosen(index: int)
signal resume_chosen
signal menu_chosen
signal setting_changed(key: StringName, value: Variant)   ## a Settings field and its new value
signal reset_chosen
signal update_chosen

const AHEAD := 4             ## locked nodes shown beyond the frontier
const ROW := 150.0           ## vertical distance between nodes on the map
const SWAY := 170.0          ## how far the path winds left and right
const STRIP := 720.0         ## the map is drawn in a strip this wide, centred on any screen
const DRAG := 14.0           ## pixels a press may travel and still count as a tap
const WHEEL := 90.0          ## pixels one mouse-wheel notch scrolls
const FLICK := 0.1           ## seconds of a drag's last motion that set the speed it glides on with
const GLIDE_MAX := 6000.0    ## pixels a second: the fastest a flick sends the map
const FRICTION := 2.5        ## a glide loses this share of its speed each second, continuously
const GLIDE_STOP := 30.0     ## pixels a second below which a glide is over; also what a touch must catch to not be a tap
const BUTTON := 72.0

var _menu: Control
var _window: Control         ## the map's visible area; the path scrolls inside it
var _path: Control           ## the whole line, (_last + 1) rows tall; holds only the rows near the view
var _offset := 0.0           ## how far the path is scrolled, 0 = its top at the window's top
var _drag_from := 0.0
var _dragging := false
var _dragged := false        ## this press became a scroll: the button it started on must not fire
var _trail: Array[Vector2] = []   ## the drag's recent motion: (seconds, y), the last FLICK seconds of it
var _glide := 0.0            ## pixels a second the map scrolls on by itself after a flick; 0 at rest
var _pause: Control
var _settings: Control
var _settings_back: Control  ## the overlay the settings return to
var _volume: Slider
var _music: Slider
var _sound: Slider
var _badges: Button
var _badge_side: StringName = &"right"
var _graphics: Button
var _graphics_mode: StringName = &"full"
var _stats: Button
var _stats_on := false
var _volume_buttons: Array[VolumeButton] = []
var _reset: Button
var _armed := false          ## reset asks twice
var _update: Button         ## on the map, when a newer build is out
var _frontier: Button        ## the map's first unbeaten node, while its row is built; else null
var _frontier_node := 0
var _last := 0               ## the highest node on the map: the frontier and the AHEAD locked ones above it
var _progress: Progress      ## what the map shows, read as rows are built
var _rows := {}              ## node -> its row: only those within a screen of the view (see _sync_rows)
var _current: Button         ## back to the frontier, shown while it is out of view
var _return: Tween           ## the glide back to the frontier, while it runs
var _resume: Button
var _result: Control
var _result_title: Label
var _result_line: Label
var _result_buttons: HBoxContainer


func _ready() -> void:
	layer = 10
	_build_map()
	_build_pause()
	_build_settings()
	_build_result()
	hide_all()


## ---- map --------------------------------------------------------------

func _build_map() -> void:
	_menu = _overlay(0.35)
	_window = Control.new()
	_window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window.offset_top = 290
	_window.clip_contents = true
	_window.mouse_filter = Control.MOUSE_FILTER_PASS
	_menu.add_child(_window)
	_path = Control.new()
	_path.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_path.mouse_filter = Control.MOUSE_FILTER_PASS
	_window.add_child(_path)
	_current = Ui.button(_window, "", Color(Ui.INK, 0.9), func() -> void:
		if not _dragged:
			_return_to_frontier())
	var up := Ui.icon("right").get_image()
	if up.is_compressed():
		up.decompress()
	up.rotate_90(COUNTERCLOCKWISE)
	_current.icon = ImageTexture.create_from_image(up)
	_current.add_theme_constant_override("icon_max_width", 40)
	_current.add_theme_font_size_override("font_size", 30)
	_current.custom_minimum_size = Vector2(0, 84)
	_current.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_current.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_current.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_current.offset_right = -24
	_current.offset_bottom = -160   # clear of the update offer below it
	_current.visible = false
	var head := VBoxContainer.new()
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_top = 100   # below the corner buttons, which sit at the top on narrow phones
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(head)
	Ui.label(head, "GUNLORD", 110, Ui.GOLD)
	Ui.label(head, "hold the bridge", 34, Color.WHITE)
	var corner := HBoxContainer.new()
	corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	corner.offset_top = 20
	corner.offset_right = -20
	corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner.add_theme_constant_override("separation", 10)
	_menu.add_child(corner)
	_controls(corner)
	_update = Ui.button(_menu, "", Ui.GOLD.darkened(0.15), func() -> void: update_chosen.emit())
	_update.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_update.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_update.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_update.offset_bottom = -54
	_update.custom_minimum_size = Vector2(560, 84)
	_update.add_theme_font_size_override("font_size", 30)
	_update.visible = false
	var version := Ui.label(_menu, "v" + Ui.version(), 22, Color(1, 1, 1, 0.6))
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	version.offset_left = 16
	version.offset_bottom = -10
	version.grow_vertical = Control.GROW_DIRECTION_BEGIN


## A newer build is out: the map offers to load it.
func show_update(version: String) -> void:
	_update.text = "NEW VERSION %s · TAP TO UPDATE" % version
	_update.visible = true


## The map: a winding line of nodes climbing from the first at the bottom to
## AHEAD locked ones past the frontier (the first unbeaten node), scrolled so
## the frontier is in view.
func show_map(progress: Progress) -> void:
	hide_all()
	_menu.visible = true
	refresh_map(progress)


## Rebuilds the map's nodes, wherever it is showing or not (e.g. after a reset).
func refresh_map(progress: Progress) -> void:
	_progress = progress
	for node: int in _rows:
		_drop(_rows[node])
	_rows.clear()
	_frontier = null
	_frontier_node = progress.unlocked - 1
	_last = _frontier_node + AHEAD
	await get_tree().process_frame   # the window's size, once laid out
	_offset = _frontier_offset()
	_glide = 0.0
	_scroll_by(0.0)
	if _menu.visible:
		_focus_frontier()


## Top of `node`'s row on the path: the highest node is at the top.
func _row_top(node: int) -> float:
	return (_last - node) * ROW


## The offset that shows the frontier a little above the window's middle.
func _frontier_offset() -> float:
	return -(_row_top(_frontier_node) + ROW * 0.5 - _window.size.y * 0.55)


## Builds the rows within a screen of the view and frees the rest, so the map
## costs the same however long it grows. A row holding keyboard focus stays.
## Also shows the way back to the frontier while it is out of view.
func _sync_rows() -> void:
	if _progress == null:
		return
	var top := -_offset - _window.size.y
	var bottom := -_offset + 2.0 * _window.size.y
	var hi := mini(_last, _last - floori(top / ROW))
	var lo := maxi(0, _last - ceili(bottom / ROW))
	var focus := get_viewport().gui_get_focus_owner()
	for node: int in _rows.keys():
		var row: Control = _rows[node]
		if (node < lo or node > hi) and not (focus and row.is_ancestor_of(focus)):
			_drop(row)
			_rows.erase(node)
			if node == _frontier_node:
				_frontier = null
	for node in range(lo, hi + 1):
		if not _rows.has(node):
			_rows[node] = _map_node(node)
	var y := _row_top(_frontier_node) + ROW * 0.5 + _offset
	_current.text = "LEVEL %d" % (_frontier_node + 1)
	_current.visible = y < 0.0 or y > _window.size.y


func _drop(row: Control) -> void:
	_path.remove_child(row)   # off the path at once, not at the frame's end
	row.queue_free()


## Glides back to the frontier.
func _return_to_frontier() -> void:
	_glide = 0.0
	if _return:
		_return.kill()
	_return = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_return.tween_method(func(at: float) -> void: _scroll_by(at - _offset), _offset, _frontier_offset(), 0.5)


## Gives the frontier keyboard focus, bringing its row into view first if it
## was scrolled away.
func _focus_frontier() -> void:
	if _frontier == null:
		_scroll_by(_frontier_offset() - _offset)
	_frontier.grab_focus(true)


## One node's row: the STRIP-wide band of the path it sits in, centred.
func _map_node(node: int) -> Control:
	var progress := _progress
	var frontier := _frontier_node
	var row := Control.new()
	row.anchor_left = 0.5
	row.anchor_right = 0.5
	row.offset_left = -STRIP / 2
	row.offset_right = STRIP / 2
	row.offset_top = _row_top(node)
	row.offset_bottom = _row_top(node) + ROW
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	_path.add_child(row)
	var x := sin(node * 0.9) * SWAY
	var open := node <= frontier
	var boss := Forge.is_boss(node)
	var spec := Stages.spec(node)
	# The trail down to the previous node.
	if node > 0:
		var below := sin((node - 1) * 0.9) * SWAY
		for k in range(1, 4):
			var dot := ColorRect.new()
			dot.color = Color(1, 1, 1, 0.55 if open else 0.2)
			dot.size = Vector2(12, 12)
			dot.position = Vector2(STRIP / 2 + lerpf(x, below, k / 4.0) - 6, ROW * 0.5 + ROW * k / 4.0 - 6)
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(dot)
	var color := Ui.GOLD.darkened(0.2) if boss else Ui.BLUE
	var b := Ui.button(row, str(node + 1), color if open else Color(Ui.INK, 0.75), func() -> void:
		if not _dragged:
			level_chosen.emit(node))
	b.disabled = not open
	if not open:
		b.focus_mode = Control.FOCUS_NONE
	b.focus_entered.connect(_scroll_into_view.bind(row))
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size = Vector2(104, 104)
	b.size = b.custom_minimum_size
	b.position = Vector2(STRIP / 2 + x - 52, ROW * 0.5 - 52)
	if node == frontier:
		_frontier = b
		var ring := b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		ring.border_color = Ui.GOLD
		ring.set_border_width_all(7)
		b.add_theme_stylebox_override("normal", ring)
	var caption: String = spec.name
	if boss:
		caption = "BOSS · " + caption
	if progress.best.has(node):
		caption += "\nbest %d" % progress.best[node]
	var label := Ui.label(row, caption, 26, Color.WHITE if open else Color(1, 1, 1, 0.45))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if x < 0 else HORIZONTAL_ALIGNMENT_RIGHT
	label.size = Vector2(300, 80)
	label.position = Vector2(STRIP / 2 + x + 66, ROW * 0.5 - 30) if x < 0 else Vector2(STRIP / 2 + x - 366, ROW * 0.5 - 30)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row


## Dragging (finger or mouse) and the mouse wheel scroll the map. Read here,
## before the buttons see the input, so a drag that starts on a node scrolls
## instead of choosing it. Touch reaches this as emulated mouse input.
## As on a phone's own lists: a flick glides on after the finger lifts and
## slows to a stop; a touch on a gliding map catches it, and is no tap.
func _input(event: InputEvent) -> void:
	if not _menu.visible or _volume_buttons.any(func(b: VolumeButton) -> bool: return b.is_open()):
		return   # a drag on an open volume slider is the slider's, not the map's
	if event is InputEventKey:
		_dragged = false   # a key press is never the tail of a drag
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_dragging = _window.get_global_rect().has_point(event.position)
					if _dragging and _return:
						_return.kill()   # a touch stops the way back, as it catches a glide
					# the level button holds still, so a touch on it is a tap even mid-glide
					var on_current := _current.visible and _current.get_global_rect().has_point(event.position)
					_dragged = _dragging and absf(_glide) >= GLIDE_STOP and not on_current
					if _dragging:
						_glide = 0.0
					_drag_from = event.position.y
					_trail.clear()
				elif _dragging:
					_dragging = false
					_glide = _flick() if _dragged else 0.0
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					_scroll_by(WHEEL)
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					_scroll_by(-WHEEL)
	elif event is InputEventMouseMotion and _dragging:
		if not _dragged and absf(event.position.y - _drag_from) > DRAG:
			_dragged = true
		if _dragged:
			_scroll_by(event.relative.y)
		var now := Time.get_ticks_usec() / 1e6
		_trail.append(Vector2(now, event.position.y))
		while _trail[0].x < now - FLICK:
			_trail.pop_front()


## The speed the drag's last FLICK seconds moved at, as the finger lifts: none
## if it rested longer than that before lifting.
func _flick() -> float:
	var now := Time.get_ticks_usec() / 1e6
	while not _trail.is_empty() and _trail[0].x < now - FLICK:
		_trail.pop_front()
	if _trail.size() < 2:
		return 0.0
	var span := maxf(_trail[-1].x - _trail[0].x, 1.0 / 120.0)   # events in one burst: at most a frame apart
	return clampf((_trail[-1].y - _trail[0].y) / span, -GLIDE_MAX, GLIDE_MAX)


func _process(delta: float) -> void:
	if _glide == 0.0:
		return
	if not _menu.visible or not _scroll_by(_glide * delta):
		_glide = 0.0   # the map left, or the glide ran into an end
		return
	_glide *= exp(-FRICTION * delta)
	if absf(_glide) < GLIDE_STOP:
		_glide = 0.0


## Escape steps back: from settings to where they opened, from pause into the
## battle, from the results to the map.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return
	if _settings.visible:
		_close_settings()
	elif _pause.visible:
		resume_chosen.emit()
	elif _result.visible:
		menu_chosen.emit()
	else:
		return
	get_viewport().set_input_as_handled()


## Keyboard focus moved to a node: scroll just enough to keep its row in view.
func _scroll_into_view(row: Control) -> void:
	var top := row.offset_top + _offset
	if top < 0.0:
		_scroll_by(-top)
	elif top + ROW > _window.size.y:
		_scroll_by(_window.size.y - top - ROW)


## Scrolls the path by `dy`, as far as its ends allow; whether it moved.
func _scroll_by(dy: float) -> bool:
	var height := (_last + 1) * ROW
	var lowest := minf(0.0, _window.size.y - height)
	var was := _offset
	_offset = clampf(_offset + dy, lowest, 0.0)
	_path.offset_top = _offset
	_path.offset_bottom = _offset + height
	_sync_rows()
	return _offset != was


## ---- pause and settings ------------------------------------------------

func _build_pause() -> void:
	_pause = _overlay(0.55)
	var p := _column(_pause)
	Ui.label(p, "PAUSED", 80, Color.WHITE)
	_space(p, 20)
	_resume = Ui.button(p, "RESUME", Ui.BLUE, func() -> void: resume_chosen.emit())
	Ui.button(p, "LEVELS", Color(Ui.INK, 0.9), func() -> void: menu_chosen.emit())
	_space(p, 10)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	p.add_child(row)
	_controls(row)


## The volume button and the settings gear, as on the map and the pause overlay.
func _controls(parent: Control) -> void:
	var volume := VolumeButton.new(BUTTON, Color(Ui.INK, 0.7))
	volume.changed.connect(func(v: float) -> void: setting_changed.emit(&"master", v))
	parent.add_child(volume)
	_volume_buttons.append(volume)
	Ui.icon_button(parent, "gear", BUTTON, Color(Ui.INK, 0.7), func() -> void: _open_settings())


func _build_settings() -> void:
	_settings = _overlay(0.7)
	var c := _column(_settings)
	Ui.label(c, "SETTINGS", 72, Color.WHITE)
	_space(c, 16)
	_volume = _level(c, "audioOn", "VOLUME", &"master")
	_music = _level(c, "musicOn", "MUSIC", &"music")
	_sound = _level(c, "target", "EFFECTS", &"sound")
	_space(c, 12)
	_badges = Ui.button(c, "", Ui.BLUE, func() -> void:
		setting_changed.emit(&"badges", &"left" if _badge_side == &"right" else &"right"))
	_badges.custom_minimum_size = Vector2(460, 88)
	_graphics = Ui.button(c, "", Ui.BLUE, func() -> void:
		setting_changed.emit(&"graphics", &"light" if _graphics_mode == &"full" else &"full"))
	_graphics.custom_minimum_size = Vector2(460, 88)
	_stats = Ui.button(c, "", Ui.BLUE, func() -> void: setting_changed.emit(&"stats", not _stats_on))
	_stats.custom_minimum_size = Vector2(460, 88)
	_space(c, 16)
	_reset = Ui.button(c, "", Color("8a2a2a"), func() -> void: _reset_pressed())
	_reset.custom_minimum_size = Vector2(460, 88)
	_space(c, 16)
	Ui.button(c, "BACK", Color(Ui.INK, 0.9), func() -> void: _close_settings())
	_space(c, 12)
	Ui.label(c, "Gunlord v" + Ui.version(), 24, Color(1, 1, 1, 0.6))


## One volume row: an icon, a name, a slider bound to a Settings field.
func _level(parent: Control, icon: String, name: String, key: StringName) -> Slider:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var pic := TextureRect.new()
	pic.texture = Ui.icon(icon)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.custom_minimum_size = Vector2(44, 44)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pic)
	var l := Ui.label(row, name, 34, Color.WHITE)
	l.custom_minimum_size = Vector2(150, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return Ui.slider(row, 250.0, func(v: float) -> void: setting_changed.emit(key, v))


## Shows the current settings everywhere they appear, without re-sending them.
func show_settings(settings: Settings) -> void:
	for b in _volume_buttons:
		b.set_level(settings.master)
	_volume.set_value_no_signal(settings.master)
	_music.set_value_no_signal(settings.music)
	_sound.set_value_no_signal(settings.sound)
	_badge_side = settings.badges
	_badges.text = "BADGES ON THE %s" % String(settings.badges).to_upper()
	_graphics_mode = settings.graphics
	_graphics.text = "GRAPHICS: %s" % String(settings.graphics).to_upper()
	_stats_on = settings.stats
	_stats.text = "PERFORMANCE: %s" % ("SHOWN" if settings.stats else "HIDDEN")


func _open_settings() -> void:
	_settings_back = _pause if _pause.visible else _menu
	_settings_back.visible = false
	_armed = false
	_reset.text = "RESET PROGRESS"
	_settings.visible = true
	_volume.grab_focus(true)


func _close_settings() -> void:
	_settings.visible = false
	_settings_back.visible = true
	if _settings_back == _pause:
		_resume.grab_focus(true)
	else:
		_focus_frontier()


func _reset_pressed() -> void:
	if not _armed:
		_armed = true
		_reset.text = "TAP AGAIN TO RESET"
		return
	_armed = false
	_reset.text = "PROGRESS RESET"
	reset_chosen.emit()


func show_pause() -> void:
	hide_all()
	_pause.visible = true
	_resume.grab_focus(true)


## ---- results -----------------------------------------------------------

func _build_result() -> void:
	_result = _overlay(0.55)
	var r := _column(_result)
	_result_title = Ui.label(r, "", 96, Ui.GOLD)
	_result_line = Ui.label(r, "", 36, Color.WHITE)
	_space(r, 24)
	_result_buttons = HBoxContainer.new()
	_result_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_buttons.add_theme_constant_override("separation", 16)
	r.add_child(_result_buttons)


## The battle's outcome, with the choices that follow it.
func show_result(won: bool, line: String, index: int, has_next: bool) -> void:
	hide_all()
	_result_title.text = "VICTORY" if won else "DEFEAT"
	_result_title.add_theme_color_override("font_color", Ui.GOLD if won else Color("ff8a7a"))
	_result_line.text = line
	for child in _result_buttons.get_children():
		_result_buttons.remove_child(child)
		child.queue_free()
	if won and has_next:
		Ui.button(_result_buttons, "NEXT", Ui.BLUE, func() -> void: level_chosen.emit(index + 1))
	Ui.button(_result_buttons, "REPLAY" if won else "RETRY", Ui.BLUE if not won else Color(Ui.INK, 0.9),
			func() -> void: level_chosen.emit(index))
	Ui.button(_result_buttons, "LEVELS", Color(Ui.INK, 0.9), func() -> void: menu_chosen.emit())
	_result.visible = true
	_result_buttons.get_child(0).grab_focus(true)


func hide_all() -> void:
	get_viewport().gui_release_focus()   # nothing hidden keeps the keyboard
	_menu.visible = false
	_pause.visible = false
	_settings.visible = false
	_result.visible = false


func _overlay(dim: float) -> Control:
	var bg := ColorRect.new()
	bg.color = Color(Ui.INK, dim)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	return bg


func _column(parent: Control) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(col)
	return col


func _space(parent: Control, height: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	parent.add_child(c)
