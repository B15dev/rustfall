extends CanvasLayer
class_name HUD

var game: Node
var player: Player
var root: Control

var hp_fill: ColorRect
var hunger_fill: ColorRect
var thirst_fill: ColorRect
var res_labels := {}
var toast: Label
var toast_t := 0.0
var prompt: Label
var vignette: ColorRect
var hotbar_panels := []
var hotbar_names := ["fist", "hatchet", "pickaxe", "spear", "torch"]
var hotbar_labels := ["FIST", "AXE", "PICK", "SPEAR", "TORCH"]

var action_rect := Rect2()
var jump_rect := Rect2()
var craft_rect := Rect2()
var slot_rects := []
var craft_panel: Panel
var craft_rows := []
var death_panel: Panel
var help_label: Label
var help_t := 12.0

var joy_id := -1
var joy_origin := Vector2.ZERO
var joy_vec := Vector2.ZERO
var joy_base: ColorRect
var joy_knob: ColorRect
var look_id := -1
var look_last := Vector2.ZERO
var touch_mode := false
var held_action := false
var joy_radius := 92.0
var action_panel: Panel
var jump_panel: Panel
var craft_btn: Panel
var day_label: Label
var title_label: Label
var title_t := 0.0
var font_items: Array = []
var bar_w := 208.0
var ui_u := 1.0

func _ready() -> void:
	layer = 2
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build()
	_layout()
	get_viewport().size_changed.connect(_layout)

func _sb(color: Color, radius := 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	return sb

func _panel(parent: Node, color: Color, radius := 8) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", _sb(color, radius))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p

func _label(parent: Node, text: String, size: int, color := Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	font_items.append([l, size])
	return l

func _build() -> void:
	vignette = ColorRect.new()
	vignette.color = Color(0.6, 0.05, 0.05, 0.0)
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vignette)

	var stats := _panel(root, Color(0.05, 0.06, 0.07, 0.55), 10)
	stats.name = "Stats"
	_label(stats, "HEALTH", 11, Color(0.85, 0.85, 0.85)).name = "HPLabel"
	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0.15, 0.15, 0.16, 0.9)
	hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bg.name = "HPBg"
	stats.add_child(hp_bg)
	hp_fill = ColorRect.new()
	hp_fill.color = Color(0.78, 0.16, 0.14)
	hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_fill.name = "HPFill"
	stats.add_child(hp_fill)
	var hunger_bg := ColorRect.new()
	hunger_bg.color = Color(0.15, 0.15, 0.16, 0.9)
	hunger_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hunger_bg.name = "HungerBg"
	stats.add_child(hunger_bg)
	hunger_fill = ColorRect.new()
	hunger_fill.color = Color(0.83, 0.55, 0.16)
	hunger_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hunger_fill.name = "HungerFill"
	stats.add_child(hunger_fill)
	var thirst_bg := ColorRect.new()
	thirst_bg.color = Color(0.15, 0.15, 0.16, 0.9)
	thirst_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thirst_bg.name = "ThirstBg"
	stats.add_child(thirst_bg)
	thirst_fill = ColorRect.new()
	thirst_fill.color = Color(0.24, 0.55, 0.80)
	thirst_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thirst_fill.name = "ThirstFill"
	stats.add_child(thirst_fill)

	var res := _panel(root, Color(0.05, 0.06, 0.07, 0.5), 10)
	res.name = "Resources"
	for i in range(6):
		var l := _label(res, "", 13, Color(0.92, 0.90, 0.86))
		l.name = "R%d" % i
		res_labels[i] = l

	prompt = _label(root, "", 15, Color(0.95, 0.93, 0.88))
	prompt.name = "Prompt"

	toast = _label(root, "", 17, Color(1, 0.92, 0.72))
	toast.name = "Toast"

	joy_base = ColorRect.new()
	joy_base.color = Color(1, 1, 1, 0.09)
	joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_base.name = "JoyBase"
	root.add_child(joy_base)
	joy_knob = ColorRect.new()
	joy_knob.color = Color(1, 1, 1, 0.22)
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_knob.name = "JoyKnob"
	root.add_child(joy_knob)

	for i in range(5):
		var p := _panel(root, Color(0.08, 0.09, 0.10, 0.62), 8)
		p.name = "Slot%d" % i
		var l := _label(p, hotbar_labels[i], 11, Color(0.85, 0.85, 0.85))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		hotbar_panels.append(p)
		hotbar_labels[i] = l

	help_label = _label(root, "", 12, Color(0.75, 0.75, 0.72))
	help_label.name = "Help"

	action_panel = _panel(root, Color(0.85, 0.82, 0.72, 0.20), 58)
	action_panel.name = "ActionBtn"
	var al := _label(action_panel, "HIT", 22, Color(1, 0.97, 0.9))
	al.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	al.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	al.set_anchors_preset(Control.PRESET_FULL_RECT)
	jump_panel = _panel(root, Color(0.85, 0.82, 0.72, 0.16), 39)
	jump_panel.name = "JumpBtn"
	var jl := _label(jump_panel, "JUMP", 13, Color(1, 0.97, 0.9))
	jl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	jl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	jl.set_anchors_preset(Control.PRESET_FULL_RECT)
	craft_btn = _panel(root, Color(0.85, 0.82, 0.72, 0.16), 10)
	craft_btn.name = "CraftBtn"
	var cl := _label(craft_btn, "CRAFT", 15, Color(1, 0.97, 0.9))
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cl.set_anchors_preset(Control.PRESET_FULL_RECT)
	day_label = _label(root, "DAY 1", 14, Color(0.95, 0.93, 0.88))
	day_label.name = "DayLabel"
	day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label = _label(root, "RUSTFALL", 40, Color(0.97, 0.95, 0.9))
	title_label.name = "TitleLabel"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_t = 4.5
	_build_craft()
	_build_death()

func _build_craft() -> void:
	craft_panel = _panel(root, Color(0.06, 0.07, 0.08, 0.94), 14)
	craft_panel.name = "CraftPanel"
	craft_panel.visible = false
	_label(craft_panel, "CRAFTING", 22, Color(0.95, 0.93, 0.88)).name = "Title"
	var close := _label(craft_panel, "CLOSE", 14, Color(0.85, 0.7, 0.4))
	close.name = "Close"
	close.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _build_death() -> void:
	death_panel = _panel(root, Color(0.03, 0.03, 0.03, 0.82), 0)
	death_panel.name = "DeathPanel"
	death_panel.visible = false
	var t := _label(death_panel, "YOU DIED", 46, Color(0.85, 0.2, 0.16))
	t.name = "Title"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var s := _label(death_panel, "Tap to respawn on the shore", 16, Color(0.9, 0.9, 0.88))
	s.name = "Sub"
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func ui_scale() -> float:
	var vs := get_viewport().get_visible_rect().size
	return clampf(minf(vs.x, vs.y) / 430.0, 1.0, 3.0)

func _layout() -> void:
	if root == null:
		return
	var vs := get_viewport().get_visible_rect().size
	var w := vs.x
	var h := vs.y
	var u := ui_scale()
	ui_u = u
	for it in font_items:
		it[0].add_theme_font_size_override("font_size", int(round(float(it[1]) * u)))
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	var stats := root.get_node("Stats")
	stats.position = Vector2(16, 14) * u
	stats.size = Vector2(228, 78) * u
	stats.get_node("HPLabel").position = Vector2(10, 6) * u
	bar_w = 208.0 * u
	for pair in [["HPBg", 24], ["HungerBg", 40], ["ThirstBg", 56]]:
		var n: ColorRect = stats.get_node(pair[0])
		n.position = Vector2(10, pair[1]) * u
		n.size = Vector2(bar_w, 9 * u)
	hp_fill.position = Vector2(10, 24) * u
	hp_fill.size = Vector2(bar_w, 9 * u)
	hunger_fill.position = Vector2(10, 40) * u
	hunger_fill.size = Vector2(bar_w, 9 * u)
	thirst_fill.position = Vector2(10, 56) * u
	thirst_fill.size = Vector2(bar_w, 9 * u)
	var res := root.get_node("Resources")
	res.size = Vector2(170, 132) * u
	res.position = Vector2(w - res.size.x - 16 * u, 86 * u)
	for i in range(6):
		res_labels[i].position = Vector2(12, 8 + i * 20) * u
	prompt.position = Vector2(w * 0.5 - 150 * u, h - 178 * u)
	prompt.size = Vector2(300 * u, 22 * u)
	toast.position = Vector2(w * 0.5 - 160 * u, h - 218 * u)
	toast.size = Vector2(320 * u, 26 * u)
	help_label.position = Vector2(16 * u, h - 26 * u)
	help_label.size = Vector2(w - 32 * u, 18 * u)
	var slot_w := 64.0 * u
	var gap := 6.0 * u
	var total := slot_w * 5 + gap * 4
	slot_rects.clear()
	for i in range(5):
		var x := w * 0.5 - total * 0.5 + i * (slot_w + gap)
		var y := h - slot_w - 26 * u
		hotbar_panels[i].position = Vector2(x, y)
		hotbar_panels[i].size = Vector2(slot_w, slot_w)
		slot_rects.append(Rect2(x, y, slot_w, slot_w))
	action_rect = Rect2(w - 168 * u, h - 168 * u, 124 * u, 124 * u)
	jump_rect = Rect2(w - 190 * u, h - 282 * u, 84 * u, 84 * u)
	craft_rect = Rect2(w - 166 * u, 22 * u, 128 * u, 50 * u)
	action_panel.position = action_rect.position
	action_panel.size = action_rect.size
	jump_panel.position = jump_rect.position
	jump_panel.size = jump_rect.size
	craft_btn.position = craft_rect.position
	craft_btn.size = craft_rect.size
	day_label.position = Vector2(16 * u + 150 * u, 6 * u)
	day_label.size = Vector2(90 * u, 20 * u)
	day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title_label.position = Vector2(0, h * 0.3)
	title_label.size = Vector2(w, 60 * u)
	craft_panel.size = Vector2(minf(560 * u, w - 40 * u), minf(470 * u, h - 80 * u))
	craft_panel.position = Vector2((w - craft_panel.size.x) * 0.5, (h - craft_panel.size.y) * 0.5)
	craft_panel.get_node("Title").position = Vector2(24, 16) * u
	craft_panel.get_node("Close").position = Vector2(craft_panel.size.x - 110 * u, 22 * u)
	craft_panel.get_node("Close").size = Vector2(90 * u, 22 * u)
	death_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	death_panel.size = vs
	death_panel.position = Vector2.ZERO
	death_panel.get_node("Title").position = Vector2(0, h * 0.38)
	death_panel.get_node("Title").size = Vector2(w, 70 * u)
	death_panel.get_node("Sub").position = Vector2(0, h * 0.38 + 78 * u)
	death_panel.get_node("Sub").size = Vector2(w, 30 * u)
	joy_radius = 96.0 * u
	joy_base.position = Vector2(24 * u, h - 250 * u)
	joy_base.size = Vector2(150, 150) * u
	joy_knob.size = Vector2(48, 48) * u
	_layout_craft_rows()

func _layout_craft_rows() -> void:
	if game == null:
		return
	var recipes: Array = game.recipes
	var u := ui_u
	var y := 58.0 * u
	for i in range(mini(recipes.size(), craft_rows.size())):
		var row: Control = craft_rows[i]
		row.position = Vector2(20 * u, y)
		row.size = Vector2(craft_panel.size.x - 40 * u, 38 * u)
		row.add_theme_font_size_override("font_size", int(round(15.0 * u)))
		y += 44.0 * u

func refresh_craft() -> void:
	for c in craft_panel.get_children():
		if c is Button:
			c.queue_free()
	craft_rows.clear()
	if game == null:
		return
	var recipes: Array = game.recipes
	for i in range(recipes.size()):
		var r: Dictionary = recipes[i]
		var b := Button.new()
		b.text = "  %s" % r.name
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 14)
		var can: bool = game.can_craft(r)
		b.disabled = not can
		var cost: String = game.cost_text(r)
		b.text = "  %s    %s" % [r.name, cost]
		b.pressed.connect(game.craft.bind(r.id))
		craft_panel.add_child(b)
		craft_rows.append(b)
	_layout_craft_rows()

func show_craft(open: bool) -> void:
	craft_panel.visible = open
	if open:
		refresh_craft()

func _process(delta: float) -> void:
	if player == null:
		return
	var vs := get_viewport().get_visible_rect().size
	hp_fill.size.x = bar_w * clampf(player.health / 100.0, 0, 1)
	hunger_fill.size.x = bar_w * clampf(player.hunger / 100.0, 0, 1)
	thirst_fill.size.x = bar_w * clampf(player.thirst / 100.0, 0, 1)
	var keys := ["wood", "stone", "fiber", "berries", "scrap", "cloth"]
	for i in range(6):
		res_labels[i].text = "%-8s %d" % [keys[i].to_upper(), int(player.inventory.get(keys[i], 0))]
	for i in range(5):
		var on: bool = player.equip == hotbar_names[i]
		hotbar_panels[i].add_theme_stylebox_override("panel", _sb(Color(0.55, 0.42, 0.16, 0.85) if on else Color(0.08, 0.09, 0.10, 0.62), 8))
	if player.target_node != null:
		var n = player.target_node
		if n is ResourceNode:
			prompt.text = "HOLD HIT TO GATHER  %s" % n.kind.to_upper()
		else:
			prompt.text = "RAIDER  -  ATTACK"
	else:
		prompt.text = ""
	if toast_t > 0.0:
		toast_t -= delta
		toast.modulate.a = clampf(toast_t, 0.0, 1.0)
	else:
		toast.text = ""
	vignette.color.a = clampf(player.hurt_flash, 0.0, 1.0) * 0.5
	player.hurt_flash = maxf(0.0, player.hurt_flash - delta * 2.5)
	help_t -= delta
	help_label.text = "" if help_t <= 0.0 else "Drag left side to move  -  drag right side to look  -  hold HIT to gather  -  keys WASD/E/C on desktop"
	death_panel.visible = not player.alive
	if title_t > 0.0:
		title_t -= delta
		title_label.modulate.a = clampf(title_t / 1.2, 0.0, 1.0)
		title_label.visible = title_t > 0.0
	else:
		title_label.visible = false
	day_label.text = "DAY %d" % int(game.day)
	# joystick visual
	if joy_id >= 0:
		joy_base.visible = true
		joy_knob.visible = true
		joy_base.position = joy_origin - Vector2(joy_radius, joy_radius)
		joy_base.size = Vector2(joy_radius * 2, joy_radius * 2)
		joy_knob.position = joy_origin + joy_vec * joy_radius - Vector2(24, 24)
		joy_knob.size = Vector2(48, 48)
	else:
		joy_base.visible = false
		joy_knob.visible = false

func say(text: String) -> void:
	toast.text = text
	toast_t = 1.6
	toast.modulate.a = 1.0

func _input(event: InputEvent) -> void:
	if player == null:
		return
	if event is InputEventScreenTouch:
		touch_mode = true
		_pointer(event.index, event.position, event.pressed)
		return
	if event is InputEventScreenDrag:
		touch_mode = true
		_drag(event.index, event.position)
		return
	if touch_mode:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pointer(0, event.position, event.pressed)
	elif event is InputEventMouseMotion and look_id == 0:
		_drag(0, event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event.keycode)

func _key(k: int) -> void:
	match k:
		KEY_SPACE: player.jump_requested = true
		KEY_1: player.set_equip("fist")
		KEY_2: player.set_equip("hatchet")
		KEY_3: player.set_equip("pickaxe")
		KEY_4: player.set_equip("spear")
		KEY_5: player.set_equip("torch")
		KEY_C: show_craft(not craft_panel.visible)
		KEY_ESCAPE: show_craft(false)

func _pointer(id: int, pos: Vector2, pressed: bool) -> void:
	if not pressed:
		if id == joy_id:
			joy_id = -1
			joy_vec = Vector2.ZERO
			player.move_input = Vector2.ZERO
		if id == look_id:
			look_id = -1
		if _action_pointer == id:
			_action_pointer = -1
			held_action = false
			player.action_held = false
		return
	if death_panel.visible:
		game.respawn_player()
		return
	if craft_panel.visible:
		var cp := craft_panel.get_global_rect()
		var close_rect := Rect2(cp.position + Vector2(cp.size.x - 110, 10), Vector2(100, 36))
		if close_rect.has_point(pos) or not cp.grow(0).has_point(pos):
			show_craft(false)
		return
	if action_rect.has_point(pos):
		_action_pointer = id
		held_action = true
		player.action_held = true
		return
	if jump_rect.has_point(pos):
		player.jump_requested = true
		return
	if craft_rect.has_point(pos):
		show_craft(true)
		return
	for i in range(5):
		if slot_rects[i].has_point(pos):
			player.set_equip(hotbar_names[i])
			return
	if pos.x < get_viewport().get_visible_rect().size.x * 0.5:
		joy_id = id
		joy_origin = pos
		joy_vec = Vector2.ZERO
		player.move_input = Vector2.ZERO
	else:
		look_id = id
		look_last = pos

var _action_pointer := -1

func _drag(id: int, pos: Vector2) -> void:
	if id == joy_id:
		var d := pos - joy_origin
		if d.length() > joy_radius:
			d = d.normalized() * joy_radius
		joy_vec = d / joy_radius
		player.move_input = joy_vec
	elif id == look_id:
		var delta := pos - look_last
		look_last = pos
		player.yaw -= delta.x * 0.0055
		player.pitch = clampf(player.pitch - delta.y * 0.0045, -1.05, 0.55)
