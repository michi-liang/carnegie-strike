extends Control

const INK := Color("#111b2c")
const PANEL := Color("#16243a")
const LINE := Color("#344b66")
const WHITE := Color("#edf5ff")
const MUTED := Color("#a7bdd6")
const AQUA := Color("#70e1ed")
const GOLD := Color("#ffae71")

var game: Node3D
var menu: Control
var hud: Control
var equipment: PanelContainer
var pause: PanelContainer
var scoreboard: PanelContainer
var roster_lines: Label
var player_name: LineEdit
var address: LineEdit
var port: SpinBox
var host_button: Button
var join_button: Button
var training_button: Button
var status: Label
var score: Label
var timer: Label
var phase_label: Label
var objective: Label
var health: Label
var ammo: Label
var weapon: Label
var credits: Label
var prompt: Label
var crosshair: Control
var buy_label: Label
var buy_rifle: Button
var buy_sidearm: Button
var rematch_button: Button
var overview: Camera3D

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skin := Theme.new()
	skin.default_font_size = 16
	skin.set_color("font_color", "Label", WHITE)
	skin.set_color("font_color", "Button", WHITE)
	skin.set_color("font_disabled_color", "Button", MUTED.darkened(0.27))
	skin.set_stylebox("normal", "Button", _style(Color("#233950"), LINE))
	skin.set_stylebox("hover", "Button", _style(Color("#2e4e65"), AQUA))
	skin.set_stylebox("pressed", "Button", _style(Color("#113745"), AQUA))
	skin.set_stylebox("disabled", "Button", _style(INK, LINE))
	skin.set_stylebox("focus", "Button", _style(Color.TRANSPARENT, AQUA))
	skin.set_stylebox("normal", "LineEdit", _style(INK, LINE))
	skin.set_stylebox("focus", "LineEdit", _style(INK, AQUA))
	theme = skin
	overview = Camera3D.new()
	overview.position = Vector3(-28, 34, 34)
	overview.rotation_degrees = Vector3(-37.6, -39.5, 0)
	overview.fov = 53.0
	game.add_child.call_deferred(overview)
	overview.make_current.call_deferred()
	_make_menu()
	_make_hud()
	show_menu()

func _style(background: Color, border: Color, radius := 5, padding := 10) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = background
	result.border_color = border
	result.set_border_width_all(1)
	result.set_corner_radius_all(radius)
	result.content_margin_left = padding
	result.content_margin_right = padding
	result.content_margin_top = padding
	result.content_margin_bottom = padding
	return result

func _surface(parent: Control, preset: int, offset: Vector2, width: float, padding := 18) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color("#121e33f4"), LINE, 8, padding))
	panel.custom_minimum_size.x = width
	parent.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	var lay_out := _position_surface.bind(panel, offset)
	panel.minimum_size_changed.connect(lay_out, CONNECT_DEFERRED)
	lay_out.call_deferred()
	return panel

func _position_surface(panel: PanelContainer, inset: Vector2) -> void:
	var dimensions := panel.get_combined_minimum_size()
	panel.offset_left = inset.x - dimensions.x * panel.anchor_left
	panel.offset_top = inset.y - dimensions.y * panel.anchor_top
	panel.offset_right = panel.offset_left + dimensions.x
	panel.offset_bottom = panel.offset_top + dimensions.y

func _column(parent: Control, gap := 8) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	parent.add_child(box)
	return box

func _label(parent: Control, value: String, font_size: int, color := WHITE) -> Label:
	var result := Label.new()
	result.text = value
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	parent.add_child(result)
	return result

func _rule(parent: Control, color := LINE) -> void:
	var bar := ColorRect.new()
	bar.color = color
	bar.custom_minimum_size.y = 1
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bar)

func _button(parent: Control, text: String, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 40
	button.pressed.connect(action)
	parent.add_child(button)
	if primary:
		button.add_theme_stylebox_override("normal", _style(Color("#214653"), Color("#508697")))
	return button

func _field(parent: Control, hint: String, value: String, max_length: int) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = hint
	field.text = value
	field.max_length = max_length
	field.custom_minimum_size.y = 40
	parent.add_child(field)
	return field

func _fill(parent: Control) -> Control:
	var layer := Control.new()
	parent.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return layer

func _make_menu() -> void:
	menu = _fill(self)
	var tint := ColorRect.new()
	tint.color = Color("#090f1f6c")
	menu.add_child(tint)
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := _surface(menu, Control.PRESET_CENTER_LEFT, Vector2(54, 0), 425, 24)
	var stack := _column(panel, 9)
	_label(stack, "PRIVATE MULTIPLAYER", 14, AQUA)
	_label(stack, "RELAYLINE", 49)
	_label(stack, "Two teams. Two relays. First to five.", 18, MUTED)
	_rule(stack)
	_label(stack, "CALLSIGN", 13, MUTED)
	player_name = _field(stack, "Operator", "", 18)
	_label(stack, "HOST ADDRESS", 13, MUTED)
	address = _field(stack, "Host IP or hostname", "127.0.0.1", 253)
	var port_row := HBoxContainer.new()
	port_row.alignment = BoxContainer.ALIGNMENT_END
	stack.add_child(port_row)
	var port_caption := _label(port_row, "UDP PORT", 13, MUTED)
	port_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port = SpinBox.new()
	port.min_value = 1024
	port.max_value = 65535
	port.value = 7000
	port.custom_minimum_size.x = 105
	port_row.add_child(port)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	stack.add_child(buttons)
	host_button = _button(buttons, "Host match", _host_pressed, true)
	join_button = _button(buttons, "Join match", _join_pressed)
	host_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	training_button = _button(stack, "Solo practice", game.start_practice)
	status = _label(stack, "", 13, GOLD)
	status.custom_minimum_size = Vector2(0, 36)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var info := _surface(menu, Control.PRESET_BOTTOM_RIGHT, Vector2(-48, -35), 298)
	var briefing := _column(info, 5)
	_label(briefing, "RELAY YARD", 21, AQUA)
	_label(briefing, "Capture A or B on attack.", 16)
	_label(briefing, "On defense, keep both relays secure.", 15, MUTED)
	_label(briefing, "2–8 players online", 14, MUTED)

func _host_pressed() -> void:
	port.apply()
	game.host(player_name.text, int(port.value))

func _join_pressed() -> void:
	port.apply()
	game.join(player_name.text, address.text, int(port.value))

func _make_hud() -> void:
	hud = _fill(self)
	var match_panel := _surface(hud, Control.PRESET_CENTER_TOP, Vector2(0, 18), 390, 10)
	match_panel.mouse_filter = MOUSE_FILTER_IGNORE
	var match_box := _column(match_panel, 1)
	score = _label(match_box, "", 20)
	timer = _label(match_box, "", 27, AQUA)
	phase_label = _label(match_box, "", 14, MUTED)
	objective = _label(match_box, "", 14, GOLD)
	for line in [score, timer, phase_label, objective]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var vitals := _surface(hud, Control.PRESET_BOTTOM_LEFT, Vector2(25, -24), 186)
	vitals.mouse_filter = MOUSE_FILTER_IGNORE
	var stats := _column(vitals, 1)
	var health_title := _label(stats, "VITALS", 13, MUTED)
	health_title.mouse_filter = MOUSE_FILTER_IGNORE
	health = _label(stats, "", 29)
	credits = _label(stats, "", 15, AQUA)

	var loadout := _surface(hud, Control.PRESET_BOTTOM_RIGHT, Vector2(-25, -24), 190)
	loadout.mouse_filter = MOUSE_FILTER_IGNORE
	var arms := _column(loadout, 1)
	weapon = _label(arms, "", 14, MUTED)
	ammo = _label(arms, "", 29)
	prompt = _label(hud, "", 18)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -275
	prompt.offset_right = 275
	prompt.offset_top = -131
	prompt.offset_bottom = -101

	crosshair = _fill(hud)
	for rect in [Rect2(-9, -1, 6, 2), Rect2(4, -1, 6, 2), Rect2(-1, -9, 2, 6), Rect2(-1, 4, 2, 6)]:
		var mark := ColorRect.new()
		mark.color = Color("#edffff")
		mark.mouse_filter = MOUSE_FILTER_IGNORE
		crosshair.add_child(mark)
		mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		mark.offset_left = rect.position.x
		mark.offset_top = rect.position.y
		mark.offset_right = rect.end.x
		mark.offset_bottom = rect.end.y

	scoreboard = _surface(hud, Control.PRESET_CENTER, Vector2.ZERO, 480)
	var board := _column(scoreboard)
	_label(board, "MATCH SCOREBOARD", 23, AQUA)
	_rule(board)
	roster_lines = _label(board, "", 17)
	roster_lines.custom_minimum_size.y = 235

	equipment = _surface(hud, Control.PRESET_CENTER, Vector2.ZERO, 360)
	var selections := _column(equipment)
	_label(selections, "EQUIPMENT", 24, AQUA)
	buy_label = _label(selections, "", 15, MUTED)
	buy_rifle = _button(selections, "ARC-24  /  Rifle", _buy.bind(0), true)
	buy_sidearm = _button(selections, "SPUR-12  /  Sidearm", _buy.bind(1))
	_button(selections, "Return to match", _capture_mouse)

	pause = _surface(hud, Control.PRESET_CENTER, Vector2.ZERO, 360)
	var pause_items := _column(pause)
	_label(pause_items, "MATCH MENU", 24, AQUA)
	_label(pause_items, "WASD move   ·   Space jump   ·   Shift walk", 15, MUTED)
	_label(pause_items, "LMB fire   ·   R reload   ·   E capture", 15, MUTED)
	_label(pause_items, "B equipment   ·   Tab scoreboard", 15, MUTED)
	_button(pause_items, "Resume", _capture_mouse, true)
	rematch_button = _button(pause_items, "Start rematch", _rematch)
	_button(pause_items, "Leave match", game.leave)

func _buy(slot: int) -> void:
	game.buy_weapon(slot)
	_capture_mouse()

func _rematch() -> void:
	game.rematch()
	_capture_mouse()

func show_menu() -> void:
	menu.show()
	hud.hide()
	if overview.is_inside_tree():
		overview.make_current()

func show_match() -> void:
	menu.hide()
	hud.show()
	equipment.hide()
	pause.hide()
	scoreboard.hide()

func set_status(message: String) -> void:
	status.text = message

func set_pending(active: bool) -> void:
	host_button.disabled = active
	join_button.disabled = active
	training_button.disabled = active

func _capture_mouse() -> void:
	pause.hide()
	equipment.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if not game.running or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_ESCAPE:
		if pause.visible or equipment.visible:
			_capture_mouse()
		else:
			pause.show()
			rematch_button.visible = multiplayer.is_server() and game.phase == game.FINISHED
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_B and not pause.visible and game.phase in [game.BUY, game.PRACTICE]:
		if equipment.visible:
			_capture_mouse()
		else:
			equipment.show()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()

func refresh(actor) -> void:
	var mode: int = game.phase
	var local_id := multiplayer.get_unique_id()
	var entry: Dictionary = game.roster.get(local_id, {})
	var balance: int = entry.get("credits", 0)
	var team: int = entry.get("team", -1)
	var in_practice: bool = mode == game.PRACTICE
	if equipment.visible and mode not in [game.BUY, game.PRACTICE]:
		_capture_mouse()
	var seconds := ceili(game.round_time)
	score.text = "SOLO PRACTICE" if in_practice else "EMBER  %d     /     %d  TIDAL" % game.scores
	timer.text = "%d:%02d" % [floori(seconds / 60.0), seconds % 60] if mode in [game.BUY, game.LIVE, game.RESULT] else "—"
	timer.visible = mode in [game.BUY, game.LIVE, game.RESULT]
	phase_label.text = ["WAITING FOR PLAYERS", "LOADOUT", "LIVE ROUND", "ROUND COMPLETE", "MATCH COMPLETE", "RELAY YARD"][mode]
	if game.round_number > 0:
		phase_label.text += "   /   ROUND %02d" % game.round_number
	objective.text = ""
	if mode == game.LIVE and team >= 0:
		objective.text = "%s    A %d%%   /   B %d%%" % [
			"ATTACK" if team == game.attackers else "DEFEND",
			roundi(game.site_progress[0] * 25.0), roundi(game.site_progress[1] * 25.0)]
	objective.visible = not objective.text.is_empty()
	var alive: bool = actor != null and actor.health > 0
	crosshair.visible = alive and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	health.text = "%d HP" % actor.health if actor else "—"
	health.add_theme_color_override("font_color", GOLD if actor and actor.health <= 35 else WHITE)
	credits.text = "Training" if in_practice else "%s  /  %d CR" % [game.TEAM_NAMES[team] if team >= 0 else "—", balance]
	weapon.text = actor.WEAPON_NAMES[actor.weapon] if actor else "EQUIPMENT"
	ammo.text = "%02d  /  %02d" % [actor.ammo, actor.reserve] if actor else "—"
	prompt.text = game.notice if game.notice else "Esc menu  ·  Tab scores"
	if mode == game.LIVE and alive:
		if actor.reload_time > 0.0:
			prompt.text = "Reloading…"
		elif team == game.attackers:
			for i in range(game.sites.size()):
				if actor.global_position.distance_to(game.sites[i]) < 3.4:
					prompt.text = "Hold E to capture relay %s" % ["A", "B"][i]
	elif mode == game.LIVE and actor and not alive:
		var viewing = actor.spectating
		prompt.text = "Eliminated  /  Rejoin next round" if not is_instance_valid(viewing) else "Watching %s  /  Rejoin next round" % game.roster[viewing.player_id].name
	elif mode == game.FINISHED:
		prompt.text += "  ·  Esc opens match menu"
	buy_label.text = "Try either weapon" if in_practice else "%d credits available" % balance
	buy_rifle.text = "ARC-24  /  Rifle" if in_practice else "ARC-24  /  %d CR" % game.RIFLE_COST
	buy_rifle.disabled = not in_practice and (balance < game.RIFLE_COST or entry.get("slot", 1) == 0)
	buy_sidearm.visible = in_practice
	scoreboard.visible = Input.is_action_pressed("scoreboard") and not pause.visible and not equipment.visible
	if scoreboard.visible:
		var lines := PackedStringArray()
		for group in range(2):
			lines.append("%s     %d rounds" % [game.TEAM_NAMES[group], game.scores[group]])
			for id in game.roster:
				var player: Dictionary = game.roster[id]
				if player.team == group:
					lines.append("    %s%s   ·   %d eliminations   /   %d deaths" % [
						player.name, " (you)" if id == local_id else "", player.kills, player.deaths])
		roster_lines.text = "\n".join(lines)
