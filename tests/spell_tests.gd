extends Node

# Magopoly spell tests -- runs every level of every spell in the real game
# code, headless, and writes a report of:
#   1. WHEN it can be cast (the game's own timing + validity checks, in seven
#      standard situations),
#   2. WHAT it lets you target (every prompt the cast raises, with every
#      option offered),
#   3. WHAT HAPPENS when it resolves (a before/after diff of the game state
#      plus the game-log lines it wrote).
#
# Run it (from the project folder):
#   godot --headless --path . res://tests/spell_tests.tscn
# Optional, after a "--":  --out=<folder>   --only=<Spell Name>[,<Spell Name>...]
# Output: tests/output/spell_report.md and spell_report.json (git-ignored).
#
# Each case gets a FRESH copy of scenes/main.tscn with the same hand-built
# board (see _setup_baseline), so cases can't affect each other. Your real
# autosave is backed up first and put back afterwards.

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const Answerer = preload("res://tests/test_answerer.gd")
const SpellScenarios = preload("res://tests/spell_scenarios.gd")

const CASE_TIMEOUT_MS: int = 8000
const FOLLOWUP_TIMEOUT_MS: int = 20000

# The seven standard situations every spell level is checked in.
const CONTEXTS: Array[String] = ["own_turn", "own_turn_after_doubles", "own_turn_after_roll", "opp_turn", "own_roll", "opp_roll", "opp_spell"]
const CONTEXT_LABELS: Dictionary = {
	"own_turn": "Your turn, before rolling",
	"own_turn_after_doubles": "Your turn, rolled doubles (another roll to come)",
	"own_turn_after_roll": "Your turn, after your last roll",
	"opp_turn": "Opponent's turn (no window open)",
	"own_roll": "Your roll in flight (you paused)",
	"opp_roll": "Opponent's roll in flight (you paused)",
	"opp_spell": "Opponent's spell on the stack (you paused)",
}
# Which situation to actually cast in, if a scenario doesn't name one: the
# first of these the spell is castable in.
const RUN_ORDER: Array[String] = ["own_turn", "own_roll", "opp_roll", "opp_spell", "own_turn_after_doubles", "own_turn_after_roll", "opp_turn"]

const CASTER: int = 0
const OPP: int = 1
const OPP2: int = 2
const SEATS: int = 3

var _out_dir: String = ""
var _only: Array[String] = []
var _errors: Array = []
var _logger: Logger = null
var _dummy_resolved: bool = false
var _observations: Array = []


class ErrorCatcher extends Logger:
	var sink: Array

	func _init(s: Array) -> void:
		sink = s

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		var msg: String = rationale if rationale != "" else code
		sink.append("%s: %s (%s:%d in %s)" % ["SCRIPT ERROR" if error_type == ERROR_TYPE_SCRIPT else "ERROR", msg, file.get_file(), line, function])

	func _log_message(_message: String, _error: bool) -> void:
		pass


func _ready() -> void:
	_parse_args()
	_logger = ErrorCatcher.new(_errors)
	OS.add_logger(_logger)
	var backup: PackedByteArray = _backup_autosave()
	_configure_game_state()
	var results: Array = []
	var names: Array = SpellData.SPELLS.keys()
	var t0: int = Time.get_ticks_msec()
	for spell_name in names:
		if not _only.is_empty() and not _only.has(spell_name):
			continue
		var levels: Array = SpellData.SPELLS[spell_name].get("levels", {}).keys()
		levels.sort()
		for level in levels:
			var r: Dictionary = await _run_case(spell_name, int(level))
			results.append(r)
			print("[%3d] %s L%d -> %s" % [results.size(), spell_name, level, r.get("status", "?")])
	_restore_autosave(backup)
	_write_reports(results, Time.get_ticks_msec() - t0)
	OS.remove_logger(_logger)
	# Exit code 1 if anything crashed, hung or logged a script error, so a CI
	# run (.github/workflows/spell-tests.yml) shows up as failed.
	var failed: int = 0
	for r in results:
		if str(r["status"]) != "resolved":
			failed += 1
			print("FAILED: %s L%d -- %s" % [r["spell"], r["level"], r["status"]])
	print("%d of %d spell levels resolved cleanly." % [results.size() - failed, results.size()])
	get_tree().quit(1 if failed > 0 else 0)


func _parse_args() -> void:
	_out_dir = ProjectSettings.globalize_path("res://tests/output")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_dir = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			for s in a.trim_prefix("--only=").split(","):
				_only.append(s.strip_edges())


func _configure_game_state() -> void:
	GameState.online = false
	GameState.admin_mode = false
	GameState.tutorial_mode = false
	GameState.hero_mode = false
	GameState.quickstart_mode = false
	GameState.blitzstart_mode = false
	for i in GameState.player_types.size():
		GameState.player_types[i] = GameState.PlayerType.HUMAN if i < SEATS else GameState.PlayerType.DISABLED
	var ids: Array[String] = []
	for e in Expansions.LIST:
		ids.append(str(e["id"]))
	GameState.expansions = ids
	Saves.pending_load = {}


func _backup_autosave() -> PackedByteArray:
	if FileAccess.file_exists(Saves.AUTOSAVE_PATH):
		return FileAccess.get_file_as_bytes(Saves.AUTOSAVE_PATH)
	return PackedByteArray()


func _restore_autosave(bytes: PackedByteArray) -> void:
	if bytes.is_empty():
		if FileAccess.file_exists(Saves.AUTOSAVE_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(Saves.AUTOSAVE_PATH))
		return
	var f: FileAccess = FileAccess.open(Saves.AUTOSAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_buffer(bytes)
		f.close()


# --- One case -------------------------------------------------------------

func _run_case(spell_name: String, level: int) -> Dictionary:
	var info: Dictionary = SpellData.SPELLS[spell_name]
	var level_info: Dictionary = info["levels"][level]
	var scenario: Dictionary = SpellScenarios.get_scenario(spell_name, level)
	var r: Dictionary = {
		"spell": spell_name, "level": level, "color": str(info.get("color", "")),
		"kind": str(info.get("kind", "")),
		"description": str(level_info.get("description", "")),
		"declared_timings": level_info.get("timings", ["turn"]),
		"flags": _level_flags(level_info),
		"scenario_note": str(scenario.get("note", "")),
		"matrix": {}, "status": "",
	}

	# 1. When can it be cast?
	var m: Node = await _new_main()
	for ctx in CONTEXTS:
		_setup_baseline(m, spell_name, level)
		_set_context(m, ctx, level)
		_apply_scenario(m, scenario, level, ctx)
		var caster: Node2D = m.players[CASTER]
		var timing_ok: bool = m._level_timing_allowed(caster, spell_name, level)
		var block: String = m._spell_extra_validation(caster, spell_name, level)
		var attuned: bool = m._color_attunement(caster, r["color"]) >= level
		var free: bool = m._spell_free_cast_allowed(caster, spell_name, level)
		if timing_ok and block == "" and not attuned and not free:
			block = "not enough %s Attunement (has %d)" % [r["color"], m._color_attunement(caster, r["color"])]
		r["matrix"][ctx] = {"timing": timing_ok, "block": block, "castable": timing_ok and block == "", "free": free and not attuned}
	await _free_main(m)

	# 2 + 3. Cast it for real in one situation and see what it offers / does.
	var run_ctx: String = str(scenario.get("context", ""))
	if run_ctx == "":
		for ctx in RUN_ORDER:
			if r["matrix"][ctx]["castable"]:
				run_ctx = ctx
				break
	if run_ctx == "":
		r["status"] = "NOT CASTABLE in any standard situation"
		return r
	r["run_context"] = run_ctx

	m = await _new_main()
	_setup_baseline(m, spell_name, level)
	_set_context(m, run_ctx, level)
	_apply_scenario(m, scenario, level, run_ctx)
	var answerer = m.ai_spells
	answerer.reset()
	answerer.scripted = scenario.get("answers", {}).duplicate(true)
	_errors.clear()
	var caster2: Node2D = m.players[CASTER]
	r["castable_in_run"] = m._level_timing_allowed(caster2, spell_name, level) and m._spell_extra_validation(caster2, spell_name, level) == ""
	var before: Dictionary = _snapshot(m)
	var log_start: int = m._log_buffer.length()
	m.toast_label.text = ""

	m._casting_spell = true
	m._prompt_slot = CASTER
	var prep: Dictionary = await _with_timeout(func() -> Variant: return await m._prepare_spell_cast(caster2, 0, spell_name, level))
	m._casting_spell = false
	m._prompt_slot = -1
	r["prompts"] = answerer.prompts.duplicate(true)
	if not prep["done"]:
		r["status"] = "HANG while choosing targets"
		r["errors"] = _errors.duplicate()
		await _free_main(m)
		return r
	var resolve: Callable = prep["value"] if prep["value"] is Callable else Callable()
	if not resolve.is_valid():
		r["status"] = "CAST ABANDONED during targeting"
		r["toast"] = m.toast_label.text
		r["errors"] = _errors.duplicate()
		r["log"] = _log_lines(m, log_start)
		await _free_main(m)
		return r

	# What _finish_cast + _resolve_top_of_stack do, minus the response window.
	answerer.prompts = []
	m._spell_remove_first(caster2, spell_name)
	m._spell_stack.append({
		"id": m._next_stack_id, "caster_id": CASTER, "spell_name": spell_name,
		"level": level, "display_name": "%s (Level %d)" % [spell_name, level], "resolve": resolve,
		"target_marks": [], "target_text": "", "caster_was_paused": run_ctx in ["own_roll", "opp_roll", "opp_spell"],
	})
	m._next_stack_id += 1
	var after_cast: Dictionary = _snapshot(m)
	after_cast["deck copies"] = m._spell_deck.count(spell_name)
	m._resolving_stack = true
	var res: Dictionary = await _with_timeout(func() -> Variant: return await m._resolve_top_of_stack())
	m._resolving_stack = false
	r["resolve_prompts"] = answerer.prompts.duplicate(true)
	var after: Dictionary = _snapshot(m)
	r["changes"] = _diff(before, after)
	after["deck copies"] = m._spell_deck.count(spell_name)
	r["log"] = _log_lines(m, log_start)
	r["errors"] = _errors.duplicate()
	r["dummy_spell"] = ""
	if run_ctx == "opp_spell":
		var still_there: bool = false
		for e in m._spell_stack:
			if e.get("spell_name", "") == "T1 Burn Spell" and int(e.get("caster_id", -1)) == OPP:
				still_there = true
		r["dummy_spell"] = "still on the stack" if still_there else "REMOVED from the stack (countered)"
	if not res["done"]:
		r["status"] = "HANG while resolving"
	elif not r["errors"].is_empty():
		r["status"] = "RESOLVED with errors"
	else:
		r["status"] = "resolved"
	r["card_went"] = _where_card_went(after_cast, after, spell_name)

	# 4. Delayed effects: play out the event that triggers them for real.
	var followup: Callable = scenario.get("followup", Callable())
	if followup.is_valid() and res["done"]:
		r["followup_note"] = str(scenario.get("followup_note", ""))
		answerer.prompts = []
		answerer.decline_by_default = true
		answerer.scripted = scenario.get("followup_answers", {}).duplicate(true)
		_errors.clear()
		_observations = []
		var before2: Dictionary = _snapshot(m)
		var log2: int = m._log_buffer.length()
		var fu: Dictionary = await _with_timeout(func() -> Variant: return await followup.call(m, self), FOLLOWUP_TIMEOUT_MS)
		var after2: Dictionary = _snapshot(m)
		r["followup_changes"] = _diff(before2, after2)
		r["followup_log"] = _log_lines(m, log2)
		r["followup_prompts"] = answerer.prompts.duplicate(true)
		r["followup_checks"] = _observations.duplicate()
		r["followup_errors"] = _errors.duplicate()
		if not fu["done"]:
			r["status"] = "HANG in follow-up"
		elif not r["followup_errors"].is_empty() and r["status"] == "resolved":
			r["status"] = "follow-up had errors"
	await _free_main(m)
	return r


func _level_flags(li: Dictionary) -> Array:
	var out: Array = []
	for k in ["exclude_current_player", "requires_current_player", "requires_not_yet_rolled"]:
		if li.get(k, false):
			out.append(k)
	return out


func _with_timeout(c: Callable, timeout_ms: int = CASE_TIMEOUT_MS) -> Dictionary:
	var state: Dictionary = {"done": false, "value": null}
	var runner: Callable = func() -> void:
		state["value"] = await c.call()
		state["done"] = true
	runner.call()
	var t0: int = Time.get_ticks_msec()
	while not state["done"] and Time.get_ticks_msec() - t0 < timeout_ms:
		await get_tree().process_frame
	return state


func _new_main() -> Node:
	var m: Node = MAIN_SCENE.instantiate()
	add_child(m)
	await get_tree().process_frame
	m.ai_spells = Answerer.new(m)
	for i in SEATS:
		m.players[i].is_ai = true
	return m


func _free_main(m: Node) -> void:
	m._returning_to_menu = true
	m.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


# --- The standard board ---------------------------------------------------
#   P1 (caster): Light Blue set (6, 8, 9) with 2 houses each, St. Charles (11),
#                Reading Railroad (5). Stands on Connecticut Ave (9).
#   P2: Orange set (16, 18, 19) with 1 house each, Kentucky (21), Illinois
#       (24, mortgaged), Pennsylvania RR (15), Electric Co. (12). On Spell Shop (2).
#   P3: Brown set (1, 3), Atlantic (26), Pacific (31), Water Works (28). On Free Parking (20).
#   Everyone $1500; Free Parking pot $300. Everything else unowned.
#   Hands: P1 [spell under test, Divination, Haggling]; P2 [Smite, Migraine]; P3 [Break Bread].
#   P1 gets exactly `level` Temporary Attunement of the spell's color.

const OWNERSHIP: Array = [
	[6, CASTER, 2, false], [8, CASTER, 2, false], [9, CASTER, 2, false], [11, CASTER, 0, false], [5, CASTER, 0, false],
	[16, OPP, 1, false], [18, OPP, 1, false], [19, OPP, 1, false], [21, OPP, 0, false], [24, OPP, 0, true], [15, OPP, 0, false], [12, OPP, 0, false],
	[1, OPP2, 0, false], [3, OPP2, 0, false], [26, OPP2, 0, false], [31, OPP2, 0, false], [28, OPP2, 0, false],
]


func _setup_baseline(m: Node, spell_name: String, level: int) -> void:
	for i in m.board.TOTAL_SPACES:
		var s: Node2D = m.board.spaces[i]
		s.owner_id = -1
		s.house_count = 0
		s.is_mortgaged = false
	m._ongoing.clear()
	m._landmarks.clear()
	m._spell_stack.clear()
	for i in SEATS:
		var p: Node2D = m.players[i]
		p.money = 1500
		p.owned_property_indices.clear()
		p.spell_hand.clear()
		p.temp_attunement = {}
		p.in_jail = false
		p.jail_turns_left = 0
	for row in OWNERSHIP:
		var s: Node2D = m.board.spaces[row[0]]
		s.owner_id = row[1]
		s.house_count = row[2]
		s.is_mortgaged = row[3]
		m.players[row[1]].owned_property_indices.append(row[0])
	for i in SEATS:
		m._sort_owned_properties(m.players[i])
	m.players[CASTER].current_space = 9
	m.players[OPP].current_space = 2
	m.players[OPP2].current_space = 20
	m.players[CASTER].spell_hand.assign([spell_name, "Divination", "Haggling"])
	m.players[OPP].spell_hand.assign(["Smite", "Migraine"])
	m.players[OPP2].spell_hand.assign(["Break Bread"])
	var color: String = str(SpellData.SPELLS[spell_name].get("color", ""))
	if color != "":
		m.players[CASTER].temp_attunement[color] = level
	m.free_parking_amount = 300
	m._update_player_panels()


func _set_context(m: Node, ctx: String, level: int = 1) -> void:
	m._response_window_open = false
	m._response_window_paused_by.fill(false)
	m._roll_in_flight = false
	m._spell_stack.clear()
	m._awaiting_end_turn = false
	m._in_debt = false
	m._trading = false
	m._awaiting_buy_decision = false
	m._roll_teleport_to = -1
	m._die1 = -1
	m._die2 = -1
	m._current_roll = 0
	m.current_player = CASTER
	m.players[CASTER].rolled_doubles_this_turn = false
	match ctx:
		"own_turn":
			pass
		"own_turn_after_doubles":
			m.players[CASTER].rolled_doubles_this_turn = true
		"own_turn_after_roll":
			m._awaiting_end_turn = true
		"opp_turn":
			m.current_player = OPP
		"own_roll":
			_start_roll(m, CASTER, 3, 4)
		"opp_roll":
			m.current_player = OPP
			_start_roll(m, OPP, 3, 4)
		"opp_spell":
			m.current_player = OPP
			m._response_window_open = true
			m._response_window_paused_by[CASTER] = true
			m._spell_stack.append({
				"id": 900, "caster_id": OPP, "spell_name": "T1 Burn Spell", "level": clampi(level, 1, 3),
				"display_name": "T1 Burn Spell (Level %d)" % clampi(level, 1, 3), "resolve": _dummy_resolve,
				"target_marks": [], "target_text": "", "caster_was_paused": false,
			})


func _start_roll(m: Node, roller: int, d1: int, d2: int) -> void:
	m.current_player = roller
	m._die1 = d1
	m._die2 = d2
	m._current_roll = d1 + d2
	m._roll_in_flight = true
	m._response_window_open = true
	m._response_window_paused_by[CASTER] = true


# --- Follow-up helpers (called from tests/spell_scenarios.gd) ---------------

# A real roll through the game's own _perform_roll: response window, move,
# landing, passing effects -- everything a normal roll does.
func roll(m: Node, pid: int, d1: int, d2: int, from_space: int = -1) -> void:
	m._response_window_open = false
	m._response_window_paused_by.fill(false)
	m._roll_in_flight = false
	m._spell_stack.clear()
	m._awaiting_end_turn = false
	m._roll_teleport_to = -1
	m.current_player = pid
	var p: Node2D = m.players[pid]
	if from_space >= 0:
		p.current_space = from_space
		p.position = m.board.get_space_center(from_space) + m.MARKER_OFFSETS[pid]
	await m._perform_roll(d1, d2)


# Start of `pid`'s turn (upkeep: Burn Bright, Parasite, Cramped Cell...).
func start_turn(m: Node, pid: int) -> void:
	m.current_player = pid
	var p: Node2D = m.players[pid]
	var was_ai: bool = p.is_ai
	p.is_ai = false  # so _begin_turn doesn't hand the turn to the bot
	await m._begin_turn()
	p.is_ai = was_ai


# `pid` casts `spell` at `level` on their own turn through the real pipeline
# (_ai_cast_spell -> _finish_cast -> response window -> resolution).
func cast_as(m: Node, pid: int, spell: String, level: int) -> void:
	m.current_player = pid
	var p: Node2D = m.players[pid]
	if not p.spell_hand.has(spell):
		p.spell_hand.append(spell)
	p.temp_attunement[str(SpellData.SPELLS[spell].get("color", ""))] = level
	var ok: bool = await m._ai_cast_spell(p, p.spell_hand.find(spell), level, {}, false)
	observe("%s's cast of %s went onto the stack" % [m.PLAYER_NAMES[pid], spell], ok)


func observe(label: String, value: Variant) -> void:
	_observations.append("%s: %s" % [label, str(value)])


func _dummy_resolve() -> void:
	_dummy_resolved = true


func _apply_scenario(m: Node, scenario: Dictionary, level: int, ctx: String) -> void:
	var setup: Callable = scenario.get("setup", Callable())
	if setup.is_valid():
		setup.call(m, level, ctx, self)


# --- State snapshots / diffs ---------------------------------------------

const PLAYER_SKIP: Array[String] = ["player_id", "player_color", "marker", "_marker_texture", "is_ai", "is_disconnected", "is_placeholder_ai"]


func _snapshot(m: Node) -> Dictionary:
	var s: Dictionary = {}
	for i in SEATS:
		var p: Node2D = m.players[i]
		for prop in p.get_property_list():
			if not (prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE):
				continue
			var n: String = prop["name"]
			if PLAYER_SKIP.has(n):
				continue
			var v: Variant = p.get(n)
			if v is Object or v is Callable:
				continue
			if n == "owned_property_indices":
				var names: Array = []
				for idx in v:
					names.append(m._property_name(idx))
				v = names
			s["P%d.%s" % [i + 1, n]] = _plain(v)
	for i in m.board.TOTAL_SPACES:
		var sp: Node2D = m.board.spaces[i]
		var nm: String = m._property_name(i)
		s["%s.owner" % nm] = "unowned" if sp.owner_id == -1 else "P%d" % (sp.owner_id + 1)
		s["%s.houses" % nm] = sp.house_count
		s["%s.mortgaged" % nm] = sp.is_mortgaged
	s["Free Parking pot"] = m.free_parking_amount
	s["current roll"] = m._current_roll
	s["dice"] = "%d+%d" % [m._die1, m._die2]
	s["roll teleport"] = "none" if m._roll_teleport_to < 0 else m._property_name(m._roll_teleport_to)
	s["roll cancelled"] = m._roll_cancelled
	s["Siren roll"] = m._siren_roll
	if m._roll_in_flight:
		s["roll lands on"] = m._property_name(m._roll_landing(m.players[m.current_player]))
	var ongoing: Array = []
	for e in m._ongoing:
		ongoing.append(_effect_text(m, e))
	s["ongoing effects"] = ongoing
	var lms: Array = []
	for e in m._landmarks:
		lms.append(_effect_text(m, e))
	s["landmarks"] = lms
	var stack: Array = []
	for e in m._spell_stack:
		stack.append("%s by P%d" % [e.get("display_name", e.get("spell_name", "?")), int(e.get("caster_id", -1)) + 1])
	s["spell stack"] = stack
	s["spell deck size"] = m._spell_deck.size()
	s["in debt"] = m._in_debt
	s["debt"] = "P%d owes $%d" % [m._debt_player_id + 1, m._debt_amount] if m._in_debt else "none"
	s["current player"] = "P%d" % (m.current_player + 1)
	return s


func _effect_text(m: Node, e: Dictionary) -> String:
	var parts: Array = []
	for k in e.keys():
		if k in ["id"]:
			continue
		var v: Variant = e[k]
		if k == "space" or k == "destination":
			v = m._property_name(int(v))
		elif k in ["owner", "caster", "target", "caster_id", "target_id", "rotation_player", "original_owner"]:
			v = "P%d" % (int(v) + 1) if int(v) >= 0 else str(v)
		parts.append("%s=%s" % [k, str(_plain(v))])
	return "{" + ", ".join(parts) + "}"


func _plain(v: Variant) -> Variant:
	if v is Array:
		var out: Array = []
		for x in v:
			out.append(_plain(x))
		return out
	if v is Dictionary:
		var out: Dictionary = {}
		for k in v:
			out[str(k)] = _plain(v[k])
		return out
	if v is int or v is float or v is bool or v is String:
		return v
	return str(v)


func _diff(a: Dictionary, b: Dictionary) -> Array:
	var out: Array = []
	for k in b.keys():
		if not a.has(k):
			out.append("%s: (new) %s" % [k, _fmt(b[k])])
		elif str(a[k]) != str(b[k]):
			out.append("%s: %s -> %s" % [k, _fmt(a[k]), _fmt(b[k])])
	for k in a.keys():
		if not b.has(k):
			out.append("%s: %s -> (gone)" % [k, _fmt(a[k])])
	return out


func _fmt(v: Variant) -> String:
	if v is Array and v.is_empty():
		return "[]"
	if v is Dictionary and v.is_empty():
		return "{}"
	return str(v)


func _log_lines(m: Node, start: int) -> Array:
	var raw: String = m._log_buffer.substr(start)
	var re: RegEx = RegEx.create_from_string("\\[[^\\]]*\\]")
	var out: Array = []
	for line in re.sub(raw, "", true).split("\n"):
		var t: String = line.strip_edges()
		if t != "":
			out.append(t)
	return out


func _where_card_went(before: Dictionary, after: Dictionary, spell_name: String) -> String:
	if after.get("P1.spell_hand", []).count(spell_name) > before.get("P1.spell_hand", []).count(spell_name):
		return "back in the caster's hand"
	var pend: Variant = after.get("P1.pending_return_spells", {})
	if pend is Dictionary and pend.has(spell_name):
		return "set aside to return to the caster's hand"
	if int(after["deck copies"]) > int(before["deck copies"]):
		return "shuffled back into the deck"
	return "stays in play (not in deck or hand)"


# --- Reports --------------------------------------------------------------

func _write_reports(results: Array, elapsed_ms: int) -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var jf: FileAccess = FileAccess.open(_out_dir.path_join("spell_report.json"), FileAccess.WRITE)
	jf.store_string(JSON.stringify(results, "  "))
	jf.close()
	var md: PackedStringArray = []
	md.append("# Magopoly spell test report\n")
	md.append("%d spell levels tested in %.1fs. Board, hands and situations: see tests/spell_tests.gd.\n" % [results.size(), elapsed_ms / 1000.0])
	var problems: Array = []
	for r in results:
		if str(r["status"]) != "resolved":
			problems.append("- **%s L%d**: %s" % [r["spell"], r["level"], r["status"]])
	md.append("## Cases that didn't resolve cleanly\n")
	md.append("\n".join(problems) if not problems.is_empty() else "None.")
	md.append("")
	var last: String = ""
	for r in results:
		if r["spell"] != last:
			last = r["spell"]
			md.append("\n---\n\n## %s  (%s%s)\n" % [last, r["color"], ", " + r["kind"] if r["kind"] != "" else ""])
		md.append("### Level %d\n" % r["level"])
		md.append("**Card:** %s\n" % r["description"])
		var flags: String = (" + " + ", ".join(r["flags"])) if not r["flags"].is_empty() else ""
		md.append("**Declared timing:** %s%s\n" % [", ".join(r["declared_timings"]), flags])
		if r["scenario_note"] != "":
			md.append("**Test setup:** %s\n" % r["scenario_note"])
		md.append("| Situation | Castable? |\n|---|---|")
		for ctx in CONTEXTS:
			var c: Dictionary = r["matrix"][ctx]
			var cell: String = ("yes (free)" if c.get("free", false) else "yes") if c["castable"] else ("no (timing)" if not c["timing"] else "no: " + c["block"])
			md.append("| %s | %s |" % [CONTEXT_LABELS[ctx], cell])
		md.append("")
		if r.has("run_context"):
			md.append("**Cast in:** %s\n" % CONTEXT_LABELS[r["run_context"]])
		md.append("**Status:** %s\n" % r["status"])
		if r.has("prompts"):
			md.append("**Targeting prompts:**")
			if r["prompts"].is_empty():
				md.append("- (none -- no choices)")
			for p in r["prompts"]:
				md.append("- P%d asked [%s] \"%s\"\n  - options: %s\n  - test chose: %s" % [p["seat"] + 1, p["kind"], p["text"], ", ".join(p["options"]), p["answer"]])
			md.append("")
		if r.has("resolve_prompts") and not r["resolve_prompts"].is_empty():
			md.append("**Prompts while resolving:**")
			for p in r["resolve_prompts"]:
				md.append("- P%d asked [%s] \"%s\"\n  - options: %s\n  - test chose: %s" % [p["seat"] + 1, p["kind"], p["text"], ", ".join(p["options"]), p["answer"]])
			md.append("")
		if r.has("toast") and str(r["toast"]) != "":
			md.append("**Message shown:** %s\n" % r["toast"])
		if r.has("changes"):
			md.append("**What changed:**")
			var ch: Array = r["changes"]
			if ch.is_empty():
				md.append("- (nothing)")
			for c in ch:
				md.append("- " + str(c))
			md.append("")
		if r.has("card_went"):
			md.append("**Card afterwards:** %s\n" % r["card_went"])
		if str(r.get("dummy_spell", "")) != "":
			md.append("**Opponent's T1 Burn Spell (same level) on the stack:** %s\n" % r["dummy_spell"])
		if r.has("log") and not r["log"].is_empty():
			md.append("**Game log:**")
			for l in r["log"]:
				md.append("> " + str(l) + "  ")
			md.append("")
		if r.has("followup_changes"):
			md.append("**Follow-up:** %s\n" % r.get("followup_note", ""))
			for p in r.get("followup_prompts", []):
				md.append("- P%d asked [%s] \"%s\" -> %s" % [p["seat"] + 1, p["kind"], p["text"], p["answer"]])
			for c in r.get("followup_checks", []):
				md.append("- check: " + str(c))
			var fch: Array = r["followup_changes"]
			if fch.is_empty():
				md.append("- (nothing changed)")
			for c in fch:
				md.append("- " + str(c))
			for l in r.get("followup_log", []):
				md.append("> " + str(l) + "  ")
			for e in r.get("followup_errors", []):
				md.append("- ERROR `%s`" % str(e))
			md.append("")
		if r.has("errors") and not r["errors"].is_empty():
			md.append("**Errors:**")
			for e in r["errors"]:
				md.append("- `%s`" % str(e))
			md.append("")
	var mf: FileAccess = FileAccess.open(_out_dir.path_join("spell_report.md"), FileAccess.WRITE)
	mf.store_string("\n".join(md))
	mf.close()
	print("Wrote %s" % _out_dir.path_join("spell_report.md"))
