extends Node3D

const Arena = preload("res://game/arena.gd")
const Player = preload("res://game/player.gd")
const Interface = preload("res://game/interface.gd")
const MAX_PLAYERS := 8
const WINS_REQUIRED := 5
const RIFLE_COST := 450
const TEAM_NAMES := ["EMBER", "TIDAL"]
const WAITING := 0
const BUY := 1
const LIVE := 2
const RESULT := 3
const FINISHED := 4
const PRACTICE := 5
const SHOT := 4
const RELOAD := 8
const CAPTURE := 16

@export var arena_scene: PackedScene
@export var player_model: PackedScene
@export var rifle_view_model: PackedScene
@export var sidearm_view_model: PackedScene

var ui: Interface
var map_root: Node3D
var sites: Array[Vector3] = []
# Spawn points by role, not team: index 0 = attacking side, 1 = defending side.
# When attack/defense swaps, the teams swap spawns too.
var spawns: Array = [[], []]
var spawn_yaws: Array = [[], []]
var actors: Dictionary = {}
var roster: Dictionary = {}
var scores := [0, 0]
var phase := WAITING
var round_time := 0.0
var round_number := 0
var attackers := 0
var site_progress := [0.0, 0.0]
var notice := ""
var practice := false
var running := false
var pending := false
var pending_time := 0.0
var player_name := ""
var packet_delay := 0.0
var hud_delay := 0.0
var life_index := 0
var last_life := -1
var input_sequence := 0
var predicted_positions: Dictionary = {}

func _ready() -> void:
	_bind("forward", KEY_W)
	_bind("back", KEY_S)
	_bind("left", KEY_A)
	_bind("right", KEY_D)
	_bind("jump", KEY_SPACE)
	_bind("walk", KEY_SHIFT)
	_bind("reload", KEY_R)
	_bind("capture", KEY_E)
	_bind("scoreboard", KEY_TAB)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.add_action("fire")
	InputMap.action_add_event("fire", click)
	multiplayer.peer_connected.connect(_peer_arrived)
	multiplayer.peer_disconnected.connect(_peer_left)
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_network_lost.bind("Connection failed. Check the address and port."))
	multiplayer.server_disconnected.connect(_network_lost.bind("The host closed the match."))
	var canvas := CanvasLayer.new()
	add_child(canvas)
	ui = Interface.new()
	ui.game = self
	canvas.add_child(ui)
	_build_map()

func _build_map() -> void:
	if arena_scene:
		var candidate := arena_scene.instantiate() as Node3D
		if candidate:
			var valid := true
			var custom_spawns: Array = [[], []]
			for side in range(2):
				# "Attack"/"Defense"; the older "Ember"/"Tidal" names still work.
				var group := candidate.get_node_or_null("Spawns/" + ["Attack", "Defense"][side])
				if group == null:
					group = candidate.get_node_or_null("Spawns/" + ["Ember", "Tidal"][side])
				if group:
					for child in group.get_children():
						if child is Marker3D:
							custom_spawns[side].append(child)
				valid = valid and custom_spawns[side].size() >= MAX_PLAYERS / 2
			var a := candidate.get_node_or_null("Relays/A") as Marker3D
			var b := candidate.get_node_or_null("Relays/B") as Marker3D
			if valid and a and b:
				add_child(candidate)
				map_root = candidate
				sites.assign([a.global_position, b.global_position])
				for side in range(2):
					for marker: Marker3D in custom_spawns[side]:
						spawns[side].append(marker.global_position)
						# Players face the marker's forward direction (-Z).
						var forward := -marker.global_basis.z
						spawn_yaws[side].append(atan2(-forward.x, -forward.z))
				return
			candidate.free()
		push_warning("Arena scene needs four spawn markers per team and two relay markers. Using the default arena.")
	var arena := Arena.new()
	add_child(arena)
	map_root = arena
	sites = arena.sites
	spawns = arena.spawns
	for side in range(2):
		for _point in spawns[side]:
			spawn_yaws[side].append(PI * (-0.5 if side == 0 else 0.5))

func _bind(action: StringName, key: Key) -> void:
	InputMap.add_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action, event)

func host(display_name: String, port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_server(port, MAX_PLAYERS - 1)
	if result != OK:
		ui.set_status("Could not host on UDP port %d." % port)
		return
	multiplayer.multiplayer_peer = peer
	player_name = _clean_name(display_name)
	running = true
	_send_to_game()
	_register_player(1, player_name)
	notice = "Hosting on UDP %d  •  Waiting for a second player" % port

func join(display_name: String, address: String, port: int) -> void:
	if address.strip_edges().is_empty():
		ui.set_status("Enter the host’s IP address or hostname.")
		return
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address.strip_edges(), port) != OK:
		ui.set_status("Could not connect to that address.")
		return
	multiplayer.multiplayer_peer = peer
	player_name = _clean_name(display_name)
	pending = true
	pending_time = 8.0
	ui.set_pending(true)
	ui.set_status("Connecting to %s:%d…" % [address, port])

func start_practice() -> void:
	practice = true
	running = true
	phase = PRACTICE
	_send_to_game()
	_register_player(1, "Operator")
	_register_player(-1, "Training target")
	_register_player(-2, "Training target")
	if map_root is Arena:
		actors[-1].respawn(Vector3(-13.0, 0.1, -5.4))
		actors[-2].respawn(Vector3(-12.0, 0.1, -8.7))
	notice = "Training  •  Targets respawn automatically"

func leave() -> void:
	_network_lost("")

func _send_to_game() -> void:
	last_life = -1
	ui.show_match()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _network_lost(message: String) -> void:
	running = false
	pending = false
	practice = false
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	for id in actors.keys():
		_remove_actor(id)
	roster.clear()
	phase = WAITING
	scores = [0, 0]
	site_progress = [0.0, 0.0]
	notice = ""
	round_number = 0
	round_time = 0.0
	life_index = 0
	last_life = -1
	input_sequence = 0
	predicted_positions.clear()
	packet_delay = 0.0
	hud_delay = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ui.show_menu()
	ui.set_pending(false)
	ui.set_status(message)

func _connected() -> void:
	if not pending:
		return
	pending = false
	running = true
	ui.set_pending(false)
	_send_to_game()
	announce.rpc_id(1, player_name)

func _peer_arrived(_id: int) -> void:
	packet_delay = 0.0

func _peer_left(id: int) -> void:
	if not running or not multiplayer.is_server():
		return
	_remove_actor(id)
	roster.erase(id)
	if not _both_teams_present():
		_reset_lobby("Waiting for a second player")

static func _clean_name(requested: String) -> String:
	var clean := requested.strip_edges().replace("\n", " ").replace("\r", " ").replace("\t", " ").left(18)
	return "Operator" if clean.is_empty() else clean

@rpc("any_peer", "call_remote", "reliable", 0)
func announce(requested_name: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or roster.has(id) or roster.size() >= MAX_PLAYERS:
		return
	_register_player(id, _clean_name(requested_name))
	if phase == WAITING and _both_teams_present():
		_begin_round()

func _register_player(id: int, display_name: String) -> void:
	var team := 0 if _team_count(0) <= _team_count(1) else 1
	if id < 0:
		team = 1
	roster[id] = {"name": display_name, "team": team, "credits": 650, "kills": 0, "deaths": 0, "slot": 1}
	var actor := _add_actor(id, team)
	actor.weapon = 0 if practice else 1
	var side := _side_of(team)
	var index := _available_spawn(side, id)
	actor.respawn(spawns[side][index], spawn_yaws[side][index])
	if phase in [LIVE, RESULT, FINISHED] and not practice:
		actor.apply_health(0)

func _add_actor(id: int, team: int) -> Player:
	var actor := Player.new()
	actor.team = team
	actor.player_id = id
	actor.local_view = id == multiplayer.get_unique_id()
	actor.model_scene = player_model
	actor.weapon_models.assign([rifle_view_model, sidearm_view_model])
	add_child(actor)
	actors[id] = actor
	return actor

func _side_of(team: int) -> int:
	return 0 if team == attackers else 1

func _available_spawn(side: int, new_id: int) -> int:
	for index in spawns[side].size():
		var point: Vector3 = spawns[side][index]
		var occupied := false
		for id in actors:
			if id != new_id and actors[id].health > 0 and actors[id].position.distance_squared_to(point) < 1.0:
				occupied = true
				break
		if not occupied:
			return index
	return 0

func _remove_actor(id: int) -> void:
	if not actors.has(id):
		return
	var actor: Player = actors[id]
	remove_child(actor)
	actor.queue_free()
	actors.erase(id)

func _team_count(team: int, alive_only := false) -> int:
	var count := 0
	for id in roster:
		if roster[id].team == team and (not alive_only or actors[id].health > 0):
			count += 1
	return count

func _both_teams_present() -> bool:
	return _team_count(0) > 0 and _team_count(1) > 0

func _reset_lobby(message: String) -> void:
	phase = WAITING
	notice = message
	round_time = 0.0
	round_number = 0
	scores = [0, 0]
	site_progress = [0.0, 0.0]
	for id in roster:
		roster[id].credits = 650
		roster[id].kills = 0
		roster[id].deaths = 0
	_spawn_round()

func _begin_round() -> void:
	round_number += 1
	attackers = int((round_number - 1) / 3.0) % 2
	phase = BUY
	round_time = 9.0
	site_progress = [0.0, 0.0]
	notice = "Loadout phase  •  B opens equipment"
	_spawn_round()

func _spawn_round() -> void:
	life_index += 1
	var counts := [0, 0]
	for id in roster:
		var actor: Player = actors[id]
		var side := _side_of(actor.team)
		var index: int = counts[side] % spawns[side].size()
		roster[id].slot = 1
		actor.weapon = 1
		actor.respawn(spawns[side][index], spawn_yaws[side][index])
		counts[side] += 1

func buy_weapon(slot: int) -> void:
	if not running:
		return
	if multiplayer.is_server():
		_buy(multiplayer.get_unique_id(), slot)
	else:
		request_buy.rpc_id(1, slot)

@rpc("any_peer", "call_remote", "reliable", 0)
func request_buy(slot: int) -> void:
	if multiplayer.is_server():
		_buy(multiplayer.get_remote_sender_id(), slot)

func _buy(id: int, slot: int) -> void:
	if phase not in [BUY, PRACTICE] or slot not in [0, 1] or not roster.has(id):
		return
	if phase == BUY:
		if slot != 0 or roster[id].slot == 0 or roster[id].credits < RIFLE_COST:
			return
		roster[id].credits -= RIFLE_COST
	roster[id].slot = slot
	actors[id].equip(slot)

func _physics_process(delta: float) -> void:
	if pending:
		pending_time -= delta
		if pending_time <= 0.0:
			_network_lost("The host did not respond. Check the address and port.")
	if not running:
		return
	var own_id := multiplayer.get_unique_id()
	var own: Player = actors.get(own_id)
	if own:
		_read_input(own)
	if multiplayer.is_server():
		for id in actors:
			var actor: Player = actors[id]
			if id != own_id:
				actor.input_age += delta
				if actor.input_age > 0.25:
					actor.input_move = Vector2.ZERO
					actor.input_flags = 0
			actor.simulate(delta, _can_move())
			_tick_weapon(actor, delta)
		_tick_round(delta)
		packet_delay -= delta
		if not practice and packet_delay <= 0.0:
			packet_delay = 0.05
			if multiplayer.get_peers().size() > 0:
				_send_snapshot()
	else:
		for id in actors:
			var actor: Player = actors[id]
			if id == own_id:
				own.simulate(delta, _can_move())
				input_sequence += 1
				predicted_positions[input_sequence] = own.position
				predicted_positions.erase(input_sequence - 120)
				submit_input.rpc_id(1, own.input_move, own.rotation.y, own.pitch, own.input_flags, input_sequence, last_life)
			else:
				actor.apply_remote(delta)
	if own:
		_update_view(own)
	hud_delay -= delta
	if hud_delay <= 0.0:
		hud_delay = 0.05
		ui.refresh(own)

func _update_view(own: Player) -> void:
	own.spectating = null
	if own.health > 0:
		return
	for actor: Player in actors.values():
		if actor.team == own.team and actor.health > 0:
			own.spectating = actor
			return

func _can_move() -> bool:
	return phase in [WAITING, LIVE, PRACTICE]

func _read_input(actor: Player) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		actor.input_move = Vector2.ZERO
		actor.input_flags = 0
		return
	actor.input_move = Input.get_vector("left", "right", "forward", "back")
	actor.input_flags = (int(Input.is_action_pressed("jump"))
		| (int(Input.is_action_pressed("walk")) << 1)
		| (int(Input.is_action_pressed("fire")) << 2)
		| (int(Input.is_action_pressed("reload")) << 3)
		| (int(Input.is_action_pressed("capture")) << 4))

func _unhandled_input(event: InputEvent) -> void:
	if not running or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var actor: Player = actors.get(multiplayer.get_unique_id())
		if actor and actor.health > 0:
			actor.rotation.y = wrapf(actor.rotation.y - event.relative.x * 0.0022, -PI, PI)
			actor.pitch = clampf(actor.pitch - event.relative.y * 0.0022, -1.48, 1.48)

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func submit_input(movement: Vector2, yaw: float, vertical_aim: float, flags: int, sequence: int, life: int) -> void:
	if not multiplayer.is_server() or life != life_index or not movement.is_finite() or not is_finite(yaw) or not is_finite(vertical_aim):
		return
	var actor: Player = actors.get(multiplayer.get_remote_sender_id())
	if actor and actor.health > 0 and sequence > actor.accepted_input:
		actor.accepted_input = sequence
		actor.input_move = movement.limit_length()
		actor.rotation.y = wrapf(yaw, -PI, PI)
		actor.pitch = clampf(vertical_aim, -1.48, 1.48)
		actor.input_flags = flags & 31
		actor.input_age = 0.0

func _tick_weapon(actor: Player, delta: float) -> void:
	if actor.health <= 0 or phase not in [PRACTICE, LIVE]:
		return
	actor.cooldown = maxf(0.0, actor.cooldown - delta)
	if actor.reload_time > 0.0:
		actor.reload_time = maxf(0.0, actor.reload_time - delta)
		if actor.reload_time == 0.0:
			var amount := mini(actor.reserve, Player.MAGAZINE[actor.weapon] - actor.ammo)
			actor.ammo += amount
			actor.reserve -= amount
		return
	if (actor.input_flags & RELOAD or actor.ammo == 0 and actor.input_flags & SHOT) and actor.reserve > 0 and actor.ammo < Player.MAGAZINE[actor.weapon]:
		actor.reload_time = 1.25
		return
	if not actor.input_flags & SHOT or actor.cooldown > 0.0 or actor.ammo == 0:
		return
	actor.ammo -= 1
	actor.cooldown = Player.FIRE_INTERVAL[actor.weapon]
	actor.play_shot()
	var hit := actor.shoot_ray()
	var victim = hit.get("collider")
	if not victim is Player or victim.team == actor.team or victim.health <= 0:
		return
	var damage: int = Player.DAMAGE[actor.weapon]
	if hit.position.y - victim.global_position.y > 1.46:
		damage *= 2
	victim.apply_health(maxi(0, victim.health - damage))
	if victim.health == 0:
		roster[actor.player_id].kills += 1
		roster[victim.player_id].deaths += 1
		roster[actor.player_id].credits += 120
		if practice:
			_respawn_target(victim, victim.position)

func _respawn_target(target: Player, at: Vector3) -> void:
	await get_tree().create_timer(1.4).timeout
	if running and practice and is_instance_valid(target):
		target.respawn(at, target.rotation.y)

func _tick_round(delta: float) -> void:
	if phase not in [BUY, LIVE, RESULT]:
		return
	round_time = maxf(0.0, round_time - delta)
	if phase == BUY and round_time == 0.0:
		phase = LIVE
		round_time = 85.0
		notice = ""
	if phase == RESULT and round_time == 0.0:
		if maxi(scores[0], scores[1]) >= WINS_REQUIRED:
			phase = FINISHED
			notice = "%s wins the match" % TEAM_NAMES[0 if scores[0] > scores[1] else 1]
		else:
			_begin_round()
	if phase != LIVE:
		return
	var defenders := 1 - attackers
	if _team_count(attackers, true) == 0:
		_end_round(defenders, "attackers eliminated")
	elif _team_count(defenders, true) == 0:
		_end_round(attackers, "defenders eliminated")
	elif round_time == 0.0:
		_end_round(defenders, "relays held")
	else:
		_tick_relays(delta)

func _tick_relays(delta: float) -> void:
	for index in sites.size():
		var capturing := false
		var contested := false
		for id in actors:
			var actor: Player = actors[id]
			if actor.health <= 0 or actor.global_position.distance_to(sites[index]) > Arena.SITE_RADIUS:
				continue
			if actor.team == attackers:
				capturing = capturing or bool(actor.input_flags & CAPTURE)
			else:
				contested = true
		var rate := 1.0 if capturing and not contested else -0.7
		site_progress[index] = clampf(site_progress[index] + delta * rate, 0.0, 4.0)
		if site_progress[index] >= 4.0:
			_end_round(attackers, "relay %s secured" % ["A", "B"][index])
			return

func _end_round(winner: int, reason: String) -> void:
	scores[winner] += 1
	phase = RESULT
	round_time = 4.0
	notice = "%s wins  /  %s" % [TEAM_NAMES[winner], reason]
	for id in roster:
		roster[id].credits = mini(2400, roster[id].credits + (400 if roster[id].team == winner else 550))

func rematch() -> void:
	if multiplayer.is_server() and phase == FINISHED and _both_teams_present():
		_reset_lobby("")
		_begin_round()

func _send_snapshot() -> void:
	var state := {}
	for id in actors:
		var actor: Player = actors[id]
		state[id] = [actor.position, actor.rotation.y, actor.health, actor.weapon, actor.ammo,
			actor.reserve, actor.reload_time > 0, actor.pitch, actor.accepted_input]
	receive_state.rpc(state, roster, [phase, round_time, scores, attackers, round_number, site_progress, notice, life_index])

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func receive_state(state: Dictionary, players: Dictionary, match_state: Array) -> void:
	if not running or multiplayer.is_server():
		return
	phase = match_state[0]
	round_time = match_state[1]
	scores = match_state[2]
	attackers = match_state[3]
	round_number = match_state[4]
	site_progress = match_state[5]
	notice = match_state[6]
	var new_life: bool = match_state[7] != last_life
	last_life = match_state[7]
	if new_life:
		predicted_positions.clear()
	roster = players
	for id in actors.keys():
		if not state.has(id):
			_remove_actor(id)
	for id in state:
		var entry: Array = state[id]
		var actor: Player = actors.get(id)
		if actor == null:
			actor = _add_actor(id, roster[id].team)
		var reset_position := new_life or not actor.has_snapshot
		actor.has_snapshot = true
		actor.apply_health(entry[2])
		var same_weapon: bool = actor.weapon == entry[3]
		if not same_weapon:
			actor.equip(entry[3])
		if same_weapon and not reset_position and entry[4] < actor.ammo:
			actor.play_shot()
		actor.ammo = entry[4]
		actor.reserve = entry[5]
		actor.reload_time = float(entry[6])
		actor.remote_target = entry[0]
		actor.remote_yaw = entry[1]
		actor.remote_pitch = entry[7]
		if reset_position:
			actor.position = entry[0]
			actor.rotation.y = entry[1]
			actor.pitch = entry[7]
			actor.velocity = Vector3.ZERO
		elif actor.local_view and predicted_positions.has(entry[8]):
			var correction: Vector3 = entry[0] - predicted_positions[entry[8]]
			for sequence in predicted_positions.keys():
				if sequence <= entry[8]:
					predicted_positions.erase(sequence)
			if correction.length() > 2.0:
				actor.position += correction
				actor.velocity = Vector3.ZERO
				predicted_positions.clear()
			elif correction.length() > 0.1:
				var before := actor.position
				actor.move_and_collide(correction.limit_length(0.25) * 0.35)
				var offset := actor.position - before
				for sequence in predicted_positions:
					predicted_positions[sequence] += offset
