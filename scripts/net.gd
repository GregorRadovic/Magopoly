extends Node

# Networking hub for online multiplayer -- direct-IP ENet, host-authoritative.
#
# Phase 1 (this file's current scope): the lobby. Host opens a server, clients
# connect by IP, the host assigns each connecting peer to an open player slot,
# and pressing Start hands every peer into main.tscn with a matching player
# config. No in-game state is networked yet -- once main.tscn loads, the host's
# game is the only real one (see _is_authority() in main.gd).
#
# Later phases hang the intent RPCs, state snapshots, and the prompt router off
# this same autoload.

signal lobby_updated
signal join_succeeded
signal join_failed(reason: String)
signal kicked(reason: String)
# Host, in-game: a dropped client came back and reclaimed its seat. main.gd
# clears that slot's inactive state and hands control back.
signal player_reconnected(slot: int, peer_id: int)

const DEFAULT_PORT: int = 27015
# Host + up to 7 clients = the game's 8 player slots (keep in step with
# GameState.MAX_PLAYERS).
const MAX_CLIENTS: int = 7
const SLOT_COUNT: int = 8
# Sent to a client whose reconnect token the host doesn't know -- i.e. the
# game they're trying to get back into no longer exists.
const NO_SUCH_GAME: String = "This game is already in progress."

# What a lobby slot is currently set to. HOST is always slot 0. TAKEN means a
# remote peer has claimed a slot that was OPEN. The host can freely retype
# OPEN/COMPUTER/DISABLED slots; a TAKEN one is locked until that peer leaves.
enum Slot { HOST, OPEN, TAKEN, COMPUTER, DISABLED }

# Authoritative on the host; mirrored on clients purely for lobby display.
# Index == player_id (0..SLOT_COUNT-1).
var slots: Array[int] = [
	Slot.HOST, Slot.OPEN, Slot.COMPUTER, Slot.DISABLED,
	Slot.DISABLED, Slot.DISABLED, Slot.DISABLED, Slot.DISABLED,
]
# player_id -> the multiplayer peer id controlling that slot. 1 = host,
# >1 = a client peer, 0 = nobody (an OPEN / COMPUTER / DISABLED slot).
var slot_peer: Array[int] = [1, 0, 0, 0, 0, 0, 0, 0]
# peer id -> display name, for the lobby's per-slot status text.
var peer_names: Dictionary = {1: "Host"}
# Seat -> chosen playing piece (player_markers.gd). Authoritative on the
# host, mirrored to clients with the lobby. Seats in play never share one
# (_fix_markers); an Open / Disabled seat's entry is just a placeholder.
var marker_picks: Array[String] = PlayerMarkers.defaults()

var online: bool = false
var hosting: bool = false
var my_name: String = "Player"
# True once _recv_start has handed everyone into main.tscn. From then on a
# peer drop is a gameplay event (main.gd handles it), not a lobby change.
var game_started: bool = false

# --- Reconnect support (Phase 1) ---------------------------------------
# This client's stable identity for the current session, unchanged across a
# drop + rejoin (the ENet peer id changes, this doesn't). Deliberately NOT
# cleared by leave() -- a disconnected client keeps it so the host can match
# them back to their seat. Generated lazily on the first join.
var reconnect_token: String = ""
# The last host address this client dialed, so the Join screen can pre-fill it
# for a quick reconnect. Also survives leave().
var last_join_address: String = ""
# Host, lobby: peer id -> that peer's reconnect_token.
var peer_token: Dictionary = {}
# Host, in-game: reconnect_token -> player slot. Built at game start; an entry
# is removed when the host deliberately kicks that seat (note_kick), so a
# kicked player can't wander back in.
var token_slot: Dictionary = {}
# --- Hero selection (Hero Mode) ----------------------------------------
# Between the lobby and the game: everyone is on the hero selection screen.
# New players can't join, and a player who leaves loses their seat.
var hero_select_active: bool = false
# Seat -> chosen hero id ("" = not chosen yet). Authoritative on the host,
# mirrored to clients.
var hero_picks: Array[String] = ["", "", "", "", "", "", "", ""]
# The lobby's mode checkboxes, held until the host starts from the hero
# screen.
var pending_options: Dictionary = {}
signal hero_state_updated

# The lobby's pages, mirrored from the host to every joined player so they
# see the same screen read-only: which page the host is on (0 = Players &
# Options, 1 = Expansions), the host's unlocked expansions and which are
# switched on, and the mode options ({admin, quick, blitz, hero}). Players
# can join only while the host is on page 0.
var lobby_page: int = 0
var lobby_available: Array = []
var lobby_expansions: Array = []
var lobby_options: Dictionary = {}
signal lobby_view_updated
const JOIN_LATER: String = "The host is choosing expansions -- try again in a moment."

# Host: the start-game config, kept so a reconnecting client can be handed
# back into main.tscn with the same setup via _recv_start.
var _started_types: Array = []
var _started_admin: bool = false
var _started_quick: bool = false
var _started_blitz: bool = false
var _started_names: Array = []
var _started_expansions: Array = []
var _started_heroes: Array = []
var _started_markers: Array = []


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


# --- Connection lifecycle -------------------------------------------------

func host_game(port: int = DEFAULT_PORT) -> bool:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		return false
	multiplayer.multiplayer_peer = peer
	online = true
	hosting = true
	_reset_slots()
	peer_names = {1: my_name}
	marker_picks = PlayerMarkers.defaults()
	lobby_updated.emit()
	return true


func join_game(address: String, port: int = DEFAULT_PORT) -> bool:
	# Heading back to the host of an unfinished game (even after the app was
	# closed): present the same token, so the host hands back our old seat.
	var session: Dictionary = Saves.load_session()
	if not session.is_empty() and str(session["address"]) == address:
		reconnect_token = str(session["token"])
	_ensure_token()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return false
	multiplayer.multiplayer_peer = peer
	online = true
	hosting = false
	last_join_address = address
	return true


func _ensure_token() -> void:
	if reconnect_token == "":
		reconnect_token = "%d-%d" % [Time.get_ticks_usec(), randi()]


func leave() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	online = false
	hosting = false
	game_started = false
	hero_select_active = false
	hero_picks = ["", "", "", "", "", "", "", ""] as Array[String]
	marker_picks = PlayerMarkers.defaults()
	lobby_page = 0
	lobby_available = []
	lobby_expansions = []
	lobby_options = {}
	_reset_slots()
	peer_names = {1: my_name}
	# reconnect_token / last_join_address deliberately survive -- a client that
	# just got dropped needs them to reconnect.
	peer_token.clear()
	token_slot.clear()
	lobby_updated.emit()


func _reset_slots() -> void:
	slots = [
		Slot.HOST, Slot.OPEN, Slot.COMPUTER, Slot.DISABLED,
		Slot.DISABLED, Slot.DISABLED, Slot.DISABLED, Slot.DISABLED,
	]
	slot_peer = [1, 0, 0, 0, 0, 0, 0, 0]


# --- Host: slot management ----------------------------------------------

# Client -> host, right after it finishes connecting: claim the first open
# slot and register a display name. Once the game is running the same call
# means "I'm a dropped player trying to get back in" -- see _try_reconnect.
@rpc("any_peer", "reliable")
func _register_client(client_name: String, token: String = "") -> void:
	if not hosting:
		return
	var id := multiplayer.get_remote_sender_id()
	# Same rules as Saves.set_player_name -- don't trust the client to have
	# applied them (names go into the BBCode game log).
	client_name = client_name.replace("[", "").replace("]", "").strip_edges().left(Saves.NAME_MAX_LENGTH)
	if game_started:
		_try_reconnect(id, client_name, token)
		return
	if hero_select_active:
		_kick.rpc_id(id, "The game is starting -- heroes are being chosen.")
		return
	if lobby_page != 0:
		_kick.rpc_id(id, JOIN_LATER)
		return
	peer_names[id] = client_name
	peer_token[id] = token
	var placed := -1
	for i in SLOT_COUNT:
		if slots[i] == Slot.OPEN:
			slots[i] = Slot.TAKEN
			slot_peer[i] = id
			placed = i
			break
	if placed == -1:
		_kick.rpc_id(id, "The lobby is full.")
		peer_names.erase(id)
		return
	_broadcast_lobby()
	_recv_lobby_view.rpc_id(id, lobby_page, lobby_available, lobby_expansions, lobby_options)
	lobby_updated.emit()


func _on_peer_disconnected(id: int) -> void:
	# In-game drops are a gameplay event -- main.gd's _on_peer_gone marks the
	# seat inactive and the token_slot entry stays put so the player can
	# reconnect. Nothing to do here.
	if not hosting or game_started:
		return
	for i in SLOT_COUNT:
		if slot_peer[i] == id:
			slot_peer[i] = 0
			# Mid hero selection the seat can't be refilled, so it's dropped.
			slots[i] = Slot.DISABLED if hero_select_active else Slot.OPEN
			hero_picks[i] = ""
	peer_names.erase(id)
	peer_token.erase(id)
	_broadcast_lobby()
	lobby_updated.emit()
	if hero_select_active:
		_broadcast_hero_state()


# Host, in-game: `id` (a freshly connected peer) is claiming to be a player who
# dropped. If their token still maps to a seat, splice the new peer id in and
# hand them back into main.tscn; main.gd clears their inactive state.
func _try_reconnect(id: int, client_name: String, token: String) -> void:
	if token == "" or not token_slot.has(token):
		_kick.rpc_id(id, NO_SUCH_GAME)
		return
	var slot: int = token_slot[token]
	var old_id: int = GameState.slot_peer[slot] if slot < GameState.slot_peer.size() else 0
	peer_names.erase(old_id)
	peer_token.erase(old_id)
	peer_names[id] = client_name
	peer_token[id] = token
	GameState.slot_peer[slot] = id
	if old_id > 1 and multiplayer.get_peers().has(old_id):
		multiplayer.multiplayer_peer.disconnect_peer(old_id)
	player_reconnected.emit(slot, id)
	_recv_start.rpc_id(id, _started_types, GameState.slot_peer, _started_admin, _started_quick, _started_blitz, _started_names, _started_expansions, _started_heroes, _started_markers)


# Host: called just before deliberately kicking a seat, so that player can't
# use the reconnect path to rejoin.
func note_kick(slot: int) -> void:
	for t in token_slot.keys():
		if token_slot[t] == slot:
			token_slot.erase(t)


# Host UI: retype an OPEN/COMPUTER/DISABLED slot. Slot 0 (host) and TAKEN
# slots are immutable here.
func set_slot_kind(slot: int, kind: int) -> void:
	if not hosting or slot <= 0 or slot >= SLOT_COUNT:
		return
	if slots[slot] == Slot.TAKEN or slots[slot] == Slot.HOST:
		return
	slots[slot] = kind
	_broadcast_lobby()
	lobby_updated.emit()


func active_slot_count() -> int:
	var n := 0
	for kind in slots:
		if kind != Slot.DISABLED and kind != Slot.OPEN:
			n += 1
	return n


# --- Client: receiving lobby state ------------------------------------

func _on_connected_to_server() -> void:
	_register_client.rpc_id(1, profile_name(), reconnect_token)
	join_succeeded.emit()


func _on_connection_failed() -> void:
	online = false
	multiplayer.multiplayer_peer = null
	join_failed.emit("Could not connect to host.")


func _on_server_disconnected() -> void:
	online = false
	hosting = false
	multiplayer.multiplayer_peer = null
	_reset_slots()
	kicked.emit("The host closed the game.")


@rpc("authority", "reliable")
func _kick(reason: String) -> void:
	# The host has no seat for our token: that game is gone, so stop
	# offering to rejoin it.
	if reason == NO_SUCH_GAME:
		Saves.clear_session()
	kicked.emit(reason)
	leave()


func _broadcast_lobby() -> void:
	_fix_markers()
	_recv_lobby.rpc(slots, slot_peer, peer_names, marker_picks)


@rpc("authority", "reliable")
func _recv_lobby(new_slots: Array, new_slot_peer: Array, new_names: Dictionary, markers: Array = []) -> void:
	slots = _to_int_array(new_slots)
	slot_peer = _to_int_array(new_slot_peer)
	peer_names = new_names.duplicate()
	for i in mini(markers.size(), SLOT_COUNT):
		marker_picks[i] = str(markers[i])
	lobby_updated.emit()


# --- Lobby pages ---------------------------------------------------------

# Host: the lobby's page / expansions / options changed -- show everyone.
func set_lobby_view(page: int, available: Array, expansions: Array, options: Dictionary) -> void:
	if not hosting:
		return
	lobby_page = page
	lobby_available = available.duplicate()
	lobby_expansions = expansions.duplicate()
	lobby_options = options.duplicate()
	_recv_lobby_view.rpc(page, available, expansions, options)
	lobby_view_updated.emit()


@rpc("authority", "reliable")
func _recv_lobby_view(page: int, available: Array, expansions: Array, options: Dictionary) -> void:
	lobby_page = page
	lobby_available = available.duplicate()
	lobby_expansions = expansions.duplicate()
	lobby_options = options.duplicate()
	lobby_view_updated.emit()


# Host, from the hero screen's Back: everyone returns to the lobby's
# Expansions page with the choices as they were.
func cancel_hero_select() -> void:
	if not hosting or not hero_select_active:
		return
	hero_select_active = false
	hero_picks = ["", "", "", "", "", "", "", ""] as Array[String]
	_recv_back_to_lobby.rpc(lobby_page, lobby_available, lobby_expansions, lobby_options)
	get_tree().change_scene_to_file("res://scenes/host_lobby.tscn")


@rpc("authority", "reliable")
func _recv_back_to_lobby(page: int, available: Array, expansions: Array, options: Dictionary) -> void:
	hero_select_active = false
	hero_picks = ["", "", "", "", "", "", "", ""] as Array[String]
	_recv_lobby_view(page, available, expansions, options)
	get_tree().change_scene_to_file("res://scenes/join_menu.tscn")


# --- Player markers ----------------------------------------------------

func seat_in_play(slot: int) -> bool:
	return slots[slot] == Slot.HOST or slots[slot] == Slot.TAKEN or slots[slot] == Slot.COMPUTER


# Host: seats in play keep their pieces unless two collide, in which case
# the later seat takes the first free one.
func _fix_markers() -> void:
	var taken: Array[String] = []
	for i in SLOT_COUNT:
		if not seat_in_play(i):
			continue
		if taken.has(marker_picks[i]) or not PlayerMarkers.LIST.has(marker_picks[i]):
			for m in PlayerMarkers.LIST:
				if not taken.has(m):
					marker_picks[i] = m
					break
		taken.append(marker_picks[i])


# The pieces the other seats in play are using (greyed out in a dropdown).
func markers_taken_by_others(slot: int) -> Array[String]:
	var out: Array[String] = []
	for i in SLOT_COUNT:
		if i != slot and seat_in_play(i):
			out.append(marker_picks[i])
	return out


# The seat this machine plays (-1 if none yet).
func my_slot() -> int:
	if multiplayer.multiplayer_peer == null:
		return -1
	return slot_peer.find(multiplayer.get_unique_id())


# This machine's player chose a piece in the lobby. The host records it
# directly; a client asks the host, which checks it's free.
func pick_marker(marker: String) -> void:
	if hosting:
		_set_marker(0, marker)
	else:
		_submit_marker_pick.rpc_id(1, marker)


@rpc("any_peer", "reliable")
func _submit_marker_pick(marker: String) -> void:
	if not hosting or game_started:
		return
	var slot: int = slot_peer.find(multiplayer.get_remote_sender_id())
	if slot > 0 and slots[slot] == Slot.TAKEN:
		_set_marker(slot, marker)
	else:
		_broadcast_lobby()


# Host UI: the host chooses for its own seat and the Computer seats.
func set_slot_marker(slot: int, marker: String) -> void:
	if hosting and slot >= 0 and slot < SLOT_COUNT and (slots[slot] == Slot.HOST or slots[slot] == Slot.COMPUTER):
		_set_marker(slot, marker)


func _set_marker(slot: int, marker: String) -> void:
	if PlayerMarkers.LIST.has(marker) and not markers_taken_by_others(slot).has(marker):
		marker_picks[slot] = marker
	# Rebroadcast either way, so a refused pick snaps back on the client.
	_broadcast_lobby()
	lobby_updated.emit()


func _start_markers() -> Array[String]:
	_fix_markers()
	var picks: Array = []
	for i in SLOT_COUNT:
		picks.append(marker_picks[i] if seat_in_play(i) else "")
	return PlayerMarkers.make_unique(picks)


# --- Starting the game -------------------------------------------------

func _seat_types() -> Array[int]:
	var types: Array[int] = []
	for i in SLOT_COUNT:
		match slots[i]:
			Slot.HOST, Slot.TAKEN:
				types.append(GameState.PlayerType.HUMAN)
			Slot.COMPUTER:
				types.append(GameState.PlayerType.COMPUTER)
			_:
				types.append(GameState.PlayerType.DISABLED)
	return types


# Each human seat is named after its player's profile name.
func _seat_names() -> Array:
	var overrides: Dictionary = {}
	for i in SLOT_COUNT:
		if slots[i] == Slot.HOST:
			overrides[i] = profile_name()
		elif slots[i] == Slot.TAKEN:
			overrides[i] = str(peer_names.get(slot_peer[i], ""))
	return GameState.names_with(overrides)


# Host, from the lobby with Hero Mode on: send everyone to the hero
# selection screen. The game itself starts later, from that screen
# (start_game), once every human has picked.
func begin_hero_select(admin_mode: bool, quickstart: bool, blitzstart: bool) -> void:
	if not hosting:
		return
	pending_options = {"admin": admin_mode, "quick": quickstart, "blitz": blitzstart}
	hero_select_active = true
	var types: Array[int] = _seat_types()
	for i in SLOT_COUNT:
		hero_picks[i] = ""   # Computer seats get theirs at the start (start_game)
	_broadcast_hero_state()


func _broadcast_hero_state() -> void:
	_recv_hero_state.rpc(_seat_types(), slot_peer, _seat_names(), hero_picks)


@rpc("authority", "call_local", "reliable")
func _recv_hero_state(types: Array, peer_map: Array, names: Array, picks: Array) -> void:
	var player_types: Array[GameState.PlayerType] = []
	for t in types:
		player_types.append(t)
	GameState.player_types = player_types
	GameState.slot_peer = _to_int_array(peer_map)
	GameState.local_peer_id = multiplayer.get_unique_id()
	GameState.online = true
	var player_names: Array[String] = []
	for n in names:
		player_names.append(str(n))
	GameState.player_names = player_names
	for i in mini(picks.size(), SLOT_COUNT):
		hero_picks[i] = str(picks[i])
	hero_select_active = true
	var cs: Node = get_tree().current_scene
	if cs == null or cs.scene_file_path != "res://scenes/hero_select.tscn":
		get_tree().change_scene_to_file("res://scenes/hero_select.tscn")
	hero_state_updated.emit()


# This machine's player picked a hero (online). The host records it directly;
# a client asks the host, which checks it's really that player's seat.
func pick_hero(hero_id: String) -> void:
	if hosting:
		_set_pick(1, hero_id)
	else:
		_submit_hero_pick.rpc_id(1, hero_id)


@rpc("any_peer", "reliable")
func _submit_hero_pick(hero_id: String) -> void:
	if hosting:
		_set_pick(multiplayer.get_remote_sender_id(), hero_id)


func _set_pick(peer_id: int, hero_id: String) -> void:
	if not hero_select_active or Heroes.get_hero(hero_id).is_empty():
		return
	# No two players with the same hero: someone else already has it.
	for i in SLOT_COUNT:
		if hero_picks[i] == hero_id and slot_peer[i] != peer_id:
			_broadcast_hero_state()
			return
	for i in SLOT_COUNT:
		if slot_peer[i] == peer_id and (slots[i] == Slot.HOST or slots[i] == Slot.TAKEN):
			hero_picks[i] = hero_id
	_broadcast_hero_state()


# Host: every human seat has a hero.
func all_heroes_picked() -> bool:
	var types: Array[int] = _seat_types()
	for i in SLOT_COUNT:
		if types[i] == GameState.PlayerType.HUMAN and hero_picks[i] == "":
			return false
	return true


func start_game(admin_mode: bool, quickstart: bool, blitzstart: bool) -> void:
	if not hosting:
		return
	var types: Array[int] = _seat_types()
	# Remember which seat each connected client owns, keyed by their stable
	# token, so a reconnect can find its way back.
	token_slot.clear()
	for i in SLOT_COUNT:
		if slot_peer[i] > 1 and peer_token.has(slot_peer[i]) and peer_token[slot_peer[i]] != "":
			token_slot[peer_token[slot_peer[i]]] = i
	var names: Array = _seat_names()
	if hero_select_active:
		var st: Array[int] = _seat_types()
		for i in SLOT_COUNT:
			if st[i] == GameState.PlayerType.COMPUTER:
				hero_picks[i] = Heroes.default_ai_hero(hero_picks)
	var heroes: Array = hero_picks.duplicate() if hero_select_active else []
	hero_select_active = false
	_recv_start.rpc(types, slot_peer, admin_mode, quickstart, blitzstart, names, GameState.expansions, heroes, _start_markers())


@rpc("authority", "call_local", "reliable")
func _recv_start(types: Array, peer_map: Array, admin_mode: bool, quickstart: bool, blitzstart: bool, names: Array = [], expansions: Array = [], heroes: Array = [], markers: Array = []) -> void:
	var player_types: Array[GameState.PlayerType] = []
	for t in types:
		player_types.append(t)
	GameState.player_types = player_types
	GameState.admin_mode = admin_mode
	GameState.quickstart_mode = quickstart
	GameState.blitzstart_mode = blitzstart
	GameState.tutorial_mode = false
	GameState.online = true
	GameState.slot_peer = _to_int_array(peer_map)
	GameState.local_peer_id = multiplayer.get_unique_id()
	var player_names: Array[String] = GameState.default_player_names()
	for i in mini(names.size(), player_names.size()):
		player_names[i] = str(names[i])
	GameState.player_names = player_names
	var exp: Array[String] = []
	for id in expansions:
		exp.append(str(id))
	GameState.expansions = exp
	var hero_ids: Array[String] = ["", "", "", "", "", "", "", ""]
	for i in mini(heroes.size(), hero_ids.size()):
		hero_ids[i] = str(heroes[i])
	GameState.player_heroes = hero_ids
	GameState.hero_mode = not heroes.is_empty()
	GameState.player_markers = PlayerMarkers.make_unique(markers if not markers.is_empty() else PlayerMarkers.defaults())
	hero_select_active = false
	game_started = true
	# Host keeps the config so a reconnecting client can be re-sent this same
	# call (runs locally here too, so the host stashes it on start).
	_started_types = types.duplicate()
	_started_admin = admin_mode
	_started_quick = quickstart
	_started_blitz = blitzstart
	_started_names = names.duplicate()
	_started_expansions = expansions.duplicate()
	_started_heroes = heroes.duplicate()
	_started_markers = markers.duplicate()
	# Client: remember how to get back in, even if the app is closed.
	if not hosting:
		Saves.save_session(last_join_address, reconnect_token)
	get_tree().change_scene_to_file("res://scenes/main.tscn")


# --- Resuming a saved online game --------------------------------------

# Host, from the Start Menu's Continue: reopen the server for a saved game
# and go straight to "in progress" -- no lobby. Every remote seat starts out
# empty; its player reclaims it by connecting with the same reconnect token
# (_register_client -> _try_reconnect), exactly like a mid-game reconnect.
func resume_hosting(save: Dictionary) -> bool:
	if not host_game():
		return false
	var cfg: Dictionary = save.get("config", {})
	var types: Array = cfg.get("player_types", [])
	token_slot = (save.get("online", {}) as Dictionary).get("token_slot", {}).duplicate()
	_started_types = types.duplicate()
	_started_admin = bool(cfg.get("admin", false))
	_started_quick = bool(cfg.get("quick", false))
	_started_blitz = bool(cfg.get("blitz", false))
	_started_names = cfg.get("player_names", GameState.default_player_names()).duplicate()
	_started_expansions = cfg.get("expansions", []).duplicate()
	_started_heroes = cfg.get("heroes", []).duplicate() if bool(cfg.get("hero_mode", false)) else []
	_started_markers = cfg.get("markers", PlayerMarkers.defaults()).duplicate()
	game_started = true
	var peers: Array[int] = [1, 0, 0, 0, 0, 0, 0, 0]
	GameState.online = true
	GameState.slot_peer = peers
	GameState.local_peer_id = 1
	return true


# --- Helpers ----------------------------------------------------------

# This player's name from their Player Profile ("" if they haven't set one;
# the seat then stays "Player N").
func profile_name() -> String:
	return Saves.get_player_name()


# Arrays that arrive over RPC come back untyped; the game code expects
# Array[int].
func _to_int_array(a: Array) -> Array[int]:
	var out: Array[int] = []
	for v in a:
		out.append(int(v))
	return out
