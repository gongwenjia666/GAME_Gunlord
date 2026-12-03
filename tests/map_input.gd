extends SceneTree
## Map input, headless: a drag that starts on a node scrolls the map and does
## not open the node, and one held still before lifting stays put; a tap opens
## it; the mouse wheel scrolls; a flick glides on after lifting, and a touch
## catches the glide without opening the node under it. Far along (node 60),
## the map still reaches node 1 at its bottom while building only the rows
## near the view, and a button there glides back to the frontier.
##   godot --headless --path . -s tests/map_input.gd     (prints PASS or FAIL lines)

var _main: Node
var _chosen := -1
var _step := 0
var _at := 0.0               ## the map's offset when a check began
var _since := 0              ## ticks (ms) when the way back was tapped; 0 before


func _init() -> void:
	_main = load("res://main.tscn").instantiate()
	_main._progress = Progress.new()
	_main._progress.path = ""
	_main._progress.unlocked = 20
	_main._settings = Settings.new()
	_main._settings.path = ""
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_step += 1
	var screens: Screens = _main._screens
	match _step:
		3:
			_main._show_menu()
		6:
			screens.level_chosen.disconnect(_main.start_level)
			screens.level_chosen.connect(func(i: int) -> void: _chosen = i)
			var b := _frontier_button(screens)
			var from: float = screens._offset
			var at := b.get_global_rect().get_center()
			_press(at, true)
			for k in 10:
				_move(at + Vector2(0, 12.0 * (k + 1)), Vector2(0, 12))
			OS.delay_msec(150)   # the finger rests before lifting
			_press(at + Vector2(0, 120), false)
			_check("drag scrolls the map", screens._offset != from, "offset %.0f -> %.0f" % [from, screens._offset])
			_check("drag does not open a node", _chosen == -1, "chosen %d" % _chosen)
			_at = screens._offset
		7:
			_check("a drag that rested before lifting stays put", screens._offset == _at, "offset %.0f -> %.0f" % [_at, screens._offset])
		8:
			var b := _frontier_button(screens)
			var at := b.get_global_rect().get_center()
			_press(at, true)
			_press(at, false)
		10:
			_check("tap opens the node", _chosen == 19, "chosen %d" % _chosen)
			var from: float = screens._offset
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN   # the drag left the map at its top
			wheel.pressed = true
			wheel.position = _window(screens._window.get_global_rect().get_center())
			Input.parse_input_event(wheel)
			var up := wheel.duplicate()   # a notch is a press and a release, as a real wheel sends
			up.pressed = false
			Input.parse_input_event(up)
			Input.flush_buffered_events()
			_check("wheel scrolls the map", screens._offset != from, "offset %.0f -> %.0f" % [from, screens._offset])
			# A flick up the screen, toward the finished nodes below.
			var at := screens._window.get_global_rect().get_center()
			_press(at, true)
			for k in 10:
				OS.delay_msec(2)
				_move(at - Vector2(0, 12.0 * (k + 1)), Vector2(0, -12))
			_press(at - Vector2(0, 120), false)
			_at = screens._offset
		14:
			_check("a flick glides on after lifting", screens._offset < _at, "offset %.0f -> %.0f, speed %.0f" % [_at, screens._offset, screens._glide])
			var b := _visible_node(screens)   # the touch lands on a node, which a tap would open
			var at := b.get_global_rect().get_center()
			_chosen = -1
			_press(at, true)
			_press(at, false)
			_at = screens._offset
		18:
			_check("a touch catches the glide", screens._offset == _at and screens._glide == 0.0, "offset %.0f -> %.0f" % [_at, screens._offset])
			_check("catching does not open a node", _chosen == -1, "chosen %d" % _chosen)
			_main._progress.unlocked = 60
			screens.refresh_map(_main._progress)
		22:
			_check("far along, the map opens on the frontier", not screens._current.visible and screens._frontier != null, "frontier %s" % screens._frontier)
			for k in 120:   # a long way down, past the first node
				_wheel(screens, MOUSE_BUTTON_WHEEL_DOWN)
			var first := _node_button(screens, "1")
			_check("the map reaches node 1", first != null and screens._window.get_global_rect().intersects(first.get_global_rect()), "lowest built %s" % _lowest(screens))
			_check("only the rows near the view are built", screens._path.get_child_count() <= 25, "%d rows" % screens._path.get_child_count())
			_check("away from the frontier, the way back shows", screens._current.visible and screens._current.text == "LEVEL 60", screens._current.text)
			screens._glide = 2000.0   # still gliding from a flick: the button takes the first tap
			var at := screens._current.get_global_rect().get_center()
			_press(at, true)
			_press(at, false)
			_since = Time.get_ticks_msec()
		_ when _since > 0 and Time.get_ticks_msec() - _since > 900:
			var b := screens._frontier
			_check("the way back brings the frontier into view", b != null and screens._window.get_global_rect().encloses(b.get_global_rect()), "offset %.0f" % screens._offset)
			_check("and then hides", not screens._current.visible, "")
			return true
	return false


func _node_button(screens: Screens, text: String) -> Button:
	for row in screens._path.get_children():
		for c in row.get_children():
			if c is Button and c.text == text:
				return c
	return null


func _lowest(screens: Screens) -> int:
	var low := 9999
	for row in screens._path.get_children():
		for c in row.get_children():
			if c is Button:
				low = mini(low, int(c.text))
	return low


func _wheel(screens: Screens, button: MouseButton) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = true
	e.position = _window(screens._window.get_global_rect().get_center())
	Input.parse_input_event(e)
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()


func _frontier_button(screens: Screens) -> Button:
	for row in screens._path.get_children():
		for c in row.get_children():
			if c is Button and c.text == "20":
				return c
	return null


## The first node button wholly inside the map's window.
func _visible_node(screens: Screens) -> Button:
	for row in screens._path.get_children():
		for c in row.get_children():
			if c is Button and not c.disabled and screens._window.get_global_rect().encloses(c.get_global_rect()):
				return c
	return null


## Input arrives in window pixels; the UI lays out in its 720×1280 design space.
func _window(at: Vector2) -> Vector2:
	return root.get_final_transform() * at


func _press(at: Vector2, down: bool) -> void:
	at = _window(at)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _move(at: Vector2, rel: Vector2) -> void:
	at = _window(at)
	rel = root.get_final_transform().basis_xform(rel)
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _check(what: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", what, detail])
