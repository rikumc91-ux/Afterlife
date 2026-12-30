# Touch HUD: joystick, chips, minimap, action buttons, menus, dialogue box and title screen.
extends CanvasLayer

signal act
signal open_god
signal tool_done
signal descend(held: bool)
signal ascend(held: bool)
signal jump
signal open_style
signal open_home
signal open_journal
signal toggle_sound
signal started(player_name: String)

const PANEL = Color(0.06, 0.05, 0.16, 0.92)
const EDGE = Color("00e5ff")
const PINK = Color("ff2bd6")

class Stick extends Control:
	var origin := Vector2.ZERO
	var value := Vector2.ZERO
	var active := false
	func _draw() -> void:
		var c = origin if active else Vector2(170, size.y - 170)
		draw_circle(c, 92, Color(0, 0.9, 1, 0.10))
		draw_arc(c, 92, 0, TAU, 48, Color(0, 0.9, 1, 0.55), 3.0, true)
		draw_circle(c + value * 70, 38, Color(1, 0.17, 0.84, 0.65))

class MiniMap extends Control:
	var me := Vector2.ZERO
	var heading := 0.0
	var spots := []
	var target = null
	const WORLD = 46.0
	func to_map(p: Vector2) -> Vector2:
		return size / 2 + p / WORLD * (size.x / 2 - 6)
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.05, 0.16, 0.85))
		draw_rect(Rect2(Vector2(0, size.y / 2 - 7), Vector2(size.x, 14)), Color(1, 1, 1, 0.12))
		draw_rect(Rect2(Vector2(size.x / 2 - 7, 0), Vector2(14, size.y)), Color(1, 1, 1, 0.12))
		for s in spots:
			draw_circle(to_map(s[0]), 4.5, s[1])
		if target != null:
			var t = to_map(target)
			draw_arc(t, 9 + sin(Time.get_ticks_msec() / 150.0) * 2, 0, TAU, 20, Color("ffd54f"), 3.0, true)
		var p = to_map(me)
		var f = Vector2(0, -1).rotated(-heading)
		draw_colored_polygon(PackedVector2Array([p + f * 10, p + f.rotated(2.5) * 8, p + f.rotated(-2.5) * 8]), Color.WHITE)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0.9, 1, 0.7), false, 2.0)

var root: Control
var stick: Stick
var minimap: MiniMap
var credits: Label
var goal: Label
var timer: Label
var toast: Label
var toast_box: PanelContainer
var action_button: Button
var panel: PanelContainer
var panel_title: Label
var panel_body: Label
var panel_list: GridContainer
var title_screen: Control
var god_button: Button
var tool_bar: HBoxContainer
var tool_label: Label
var jump_button: Button
var down_button: Button
var toast_time := 0.0

static func style(bg: Color, edge: Color, radius := 18, width := 2) -> StyleBoxFlat:
	var s = StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s

func _theme() -> Theme:
	var t = Theme.new()
	t.default_font_size = 24
	t.set_stylebox("normal", "Button", style(PANEL, EDGE))
	t.set_stylebox("hover", "Button", style(PANEL, EDGE))
	t.set_stylebox("pressed", "Button", style(Color(0.55, 0.1, 0.5, 0.95), PINK))
	t.set_stylebox("disabled", "Button", style(Color(0.1, 0.1, 0.14, 0.8), Color(0.3, 0.3, 0.35)))
	t.set_stylebox("panel", "PanelContainer", style(PANEL, PINK))
	t.set_stylebox("normal", "LineEdit", style(Color(0.02, 0.02, 0.08), EDGE))
	return t

func _ready() -> void:
	root = Control.new()
	root.theme = _theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stick = Stick.new()
	stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(stick)
	stick.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var top = VBoxContainer.new()
	top.position = Vector2(20, 16)
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)
	credits = _chip(top, Color("ffd54f"), 28)
	goal = _chip(top, Color.WHITE, 22)
	timer = _chip(top, Color("00e5ff"), 30)

	minimap = MiniMap.new()
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(minimap)
	_pin(minimap, Control.PRESET_TOP_RIGHT, Vector2(-206, 16), Vector2(190, 190))

	var side = HBoxContainer.new()
	side.add_theme_constant_override("separation", 10)
	root.add_child(side)
	_pin(side, Control.PRESET_TOP_RIGHT, Vector2(-206, 216), Vector2.ZERO)
	side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	side.offset_left = -16
	side.offset_right = -16
	_button(side, "Quests", func(): open_journal.emit(), Vector2(110, 58))
	_button(side, "Style", func(): open_style.emit(), Vector2(100, 58))
	_button(side, "Home", func(): open_home.emit(), Vector2(100, 58))
	_button(side, "Sound", func(): toggle_sound.emit(), Vector2(100, 58))

	action_button = _button(root, "Talk", func(): act.emit(), Vector2(210, 110))
	action_button.add_theme_font_size_override("font_size", 32)
	action_button.add_theme_stylebox_override("normal", style(Color(0.6, 0.08, 0.5, 0.92), PINK, 55, 3))
	action_button.add_theme_stylebox_override("hover", style(Color(0.6, 0.08, 0.5, 0.92), PINK, 55, 3))
	_pin(action_button, Control.PRESET_BOTTOM_RIGHT, Vector2(-370, -134), Vector2(210, 110))
	var j = _button(root, "Jump", func(): jump.emit(), Vector2(120, 110))
	j.add_theme_stylebox_override("normal", style(PANEL, EDGE, 55, 3))
	_pin(j, Control.PRESET_BOTTOM_RIGHT, Vector2(-144, -134), Vector2(120, 110))

	jump_button = j
	j.button_down.connect(func(): ascend.emit(true))
	j.button_up.connect(func(): ascend.emit(false))
	down_button = _button(root, "Down", func(): pass, Vector2(120, 100))
	down_button.button_down.connect(func(): descend.emit(true))
	down_button.button_up.connect(func(): descend.emit(false))
	_pin(down_button, Control.PRESET_BOTTOM_RIGHT, Vector2(-144, -250), Vector2(120, 100))
	down_button.visible = false

	god_button = _button(root, "GOD", func(): open_god.emit(), Vector2(130, 90))
	god_button.add_theme_font_size_override("font_size", 34)
	for state in ["normal", "hover"]:
		god_button.add_theme_stylebox_override(state, style(Color(0.55, 0.38, 0.0, 0.95), Color("ffd54f"), 45, 4))
	_pin(god_button, Control.PRESET_TOP_RIGHT, Vector2(-356, 16), Vector2(130, 90))

	tool_bar = HBoxContainer.new()
	tool_bar.add_theme_constant_override("separation", 10)
	root.add_child(tool_bar)
	tool_label = _chip(tool_bar, Color("ffd54f"), 24)
	_button(tool_bar, "Done", func(): tool_done.emit(), Vector2(120, 64))
	_pin(tool_bar, Control.PRESET_CENTER_BOTTOM, Vector2(-260, -90), Vector2(520, 70))
	tool_bar.visible = false

	toast_box = PanelContainer.new()
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_box)
	toast = Label.new()
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.custom_minimum_size = Vector2(560, 0)
	toast_box.add_child(toast)
	_pin(toast_box, Control.PRESET_CENTER_TOP, Vector2(-300, 16), Vector2(600, 0))
	toast_box.visible = false

	panel = PanelContainer.new()
	root.add_child(panel)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	panel_title = Label.new()
	panel_title.add_theme_font_size_override("font_size", 34)
	panel_title.add_theme_color_override("font_color", EDGE)
	v.add_child(panel_title)
	panel_body = Label.new()
	panel_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel_body.custom_minimum_size = Vector2(640, 0)
	v.add_child(panel_body)
	panel_list = GridContainer.new()
	panel_list.add_theme_constant_override("h_separation", 12)
	panel_list.add_theme_constant_override("v_separation", 12)
	v.add_child(panel_list)
	panel.visible = false

func set_hidden(value: bool) -> void:
	root.visible = not value

func _pin(c: Control, preset: int, offset: Vector2, extent: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x + extent.x
	c.offset_bottom = offset.y + extent.y

func _chip(parent: Node, color: Color, font_size: int) -> Label:
	var l = Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_stylebox_override("normal", style(PANEL, Color(0, 0.9, 1, 0.5), 14, 1))
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, action: Callable, min_size := Vector2(200, 66)) -> Button:
	var b = Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b

# entries: [label, callable] or [label, callable, enabled]
func show_panel(title: String, body: String, entries: Array, columns := 3) -> void:
	panel_title.text = title
	panel_body.text = body
	panel_body.visible = body != ""
	for c in panel_list.get_children():
		panel_list.remove_child(c)
		c.queue_free()
	panel_list.columns = columns
	for e in entries:
		var b = _button(panel_list, e[0], e[1], Vector2(206, 66))
		if e.size() > 2:
			b.disabled = not e[2]
	_button(panel_list, "Close", close_panel, Vector2(206, 66))
	panel.visible = true
	panel.reset_size()
	_centre_panel.call_deferred()

func _centre_panel() -> void:
	panel.reset_size()
	var view = root.size
	panel.position = Vector2((view.x - panel.size.x) / 2.0, view.y - panel.size.y - 16)

func close_panel() -> void:
	panel.visible = false

func say(text: String, seconds := 4.5) -> void:
	toast.text = text
	toast_time = seconds
	toast_box.visible = true
	toast_box.reset_size()

func show_title(saved_name: String, returning: bool) -> void:
	title_screen = ColorRect.new()
	title_screen.color = Color(0.03, 0.02, 0.1, 0.72)
	root.add_child(title_screen)
	title_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre = CenterContainer.new()
	title_screen.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 22)
	centre.add_child(v)
	var h = Label.new()
	h.text = "AFTERLIFE"
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_size_override("font_size", 110)
	h.add_theme_color_override("font_color", EDGE)
	h.add_theme_color_override("font_outline_color", PINK)
	h.add_theme_constant_override("outline_size", 16)
	v.add_child(h)
	var sub = Label.new()
	sub.text = "The city that wakes after midnight"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var entry = LineEdit.new()
	entry.placeholder_text = "Your name"
	entry.text = saved_name
	entry.max_length = 14
	entry.alignment = HORIZONTAL_ALIGNMENT_CENTER
	entry.custom_minimum_size = Vector2(420, 68)
	entry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(entry)
	var go = _button(v, "Continue" if returning else "Enter the city", func():
		var n = entry.text.strip_edges()
		title_screen.queue_free()
		title_screen = null
		started.emit(n if n != "" else "Traveller"), Vector2(420, 84))
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

func _process(delta: float) -> void:
	if toast_time > 0.0:
		toast_time -= delta
		if toast_time <= 0.0:
			toast_box.visible = false
	stick.queue_redraw()
	minimap.queue_redraw()
