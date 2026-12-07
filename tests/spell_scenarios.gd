extends RefCounted

# Per-spell adjustments to the standard test board (tests/spell_tests.gd),
# for spells that need a particular situation to be castable or meaningful
# (someone in jail, a roll that lands somewhere specific, ...).
#
# Each entry: {"note": what the setup is (shown in the report),
#              "setup": func(m, level, ctx, runner) -- applied after the
#                       standard board + situation, in every situation,
#              "context": force the situation the spell is cast in,
#              "answers": {kind: [answers]} -- scripted prompt answers}.

static func get_scenario(spell_name: String, level: int) -> Dictionary:
	var all: Dictionary = _scenarios()
	var s: Variant = all.get("%s|%d" % [spell_name, level], all.get(spell_name, {}))
	return s if s is Dictionary else {}


# Moves `space` to `pid` (-1 = unowned), fixing both players' lists.
static func give(m, space: int, pid: int, houses: int = 0, mortgaged: bool = false) -> void:
	var sp = m.board.spaces[space]
	if sp.owner_id >= 0:
		m.players[sp.owner_id].owned_property_indices.erase(space)
	sp.owner_id = pid
	sp.house_count = houses
	sp.is_mortgaged = mortgaged
	if pid >= 0:
		m.players[pid].owned_property_indices.append(space)
		m._sort_owned_properties(m.players[pid])


static func jail(m, pid: int) -> void:
	var p = m.players[pid]
	p.current_space = m.JAIL_SPACE_INDEX
	p.in_jail = true
	p.jail_turns_left = m.JAIL_SENTENCE_TURNS


static func _scenarios() -> Dictionary:
	# Standard positions: P1 on Connecticut Ave (9), P2 on Spell Shop (2), P3 on Free Parking (20).
	return {
		# --- Special boards so a spell has something to work on -------------
		"Promised Land|2": {
			"note": "Test picks the Top side (the Bottom side has no unowned property on the standard board).",
			"answers": {"pick": ["Top Side"]},
		},
		"Royal Aid": {
			"note": "P1's St. Charles Place and Reading Railroad are mortgaged, and P1 also owns States Avenue (mortgaged).",
			"setup": func(m, _level, _ctx, _r) -> void:
				give(m, 11, 0, 0, true)
				give(m, 5, 0, 0, true)
				give(m, 13, 0, 0, true),
		},
		"Annexation|3": {
			"note": "P1 also owns Indiana and Illinois Avenue (2 of the 3 reds); P2 keeps Kentucky Avenue (no houses).",
			"setup": func(m, _level, _ctx, _r) -> void:
				give(m, 23, 0)
				give(m, 24, 0),
		},
		"The Cult of Terminus|4": {
			"note": "P1 owns all 4 railroads.",
			"setup": func(m, _level, _ctx, _r) -> void:
				for i in [5, 15, 25, 35]:
					give(m, i, 0),
			"followup_note": "P2 rolls 3+4 from Spell Shop (33) and lands on Terminus (the old GO square).",
			"followup": func(m, r) -> void:
				await r.roll(m, 1, 3, 4, 33),
		},
		"King's Escape Tunnel|1": {
			"note": "P1 stands on Oriental Avenue, so a roll of 7 lands on States Avenue (unowned).",
			"setup": func(m, _level, _ctx, _r) -> void:
				m.players[0].current_space = 6,
		},
		"King's Escape Tunnel|2": {
			"note": "P1 stands on Income Tax, so a roll of 7 lands on St. Charles Place (P1's own).",
			"setup": func(m, _level, _ctx, _r) -> void:
				m.players[0].current_space = 4,
		},
		"Bribe the Guards|1": {
			"note": "P2 is in jail.",
			"setup": func(m, _level, _ctx, _r) -> void:
				jail(m, 1),
		},
		"Bribe the Guards|2": {
			"note": "Test sends P2 to jail, in the middle of P2's roll.",
			"context": "opp_roll",
			"answers": {"pick": ["Player 2"]},
		},
		"Penance": {
			"note": "P2 is in jail.",
			"setup": func(m, _level, _ctx, _r) -> void:
				jail(m, 1),
		},
		"Deny Rights": {
			"note": "P1 has NO Attunement; P2 (who cast the spell on the stack) is in jail, so Deny Rights should be free.",
			"setup": func(m, _level, _ctx, _r) -> void:
				jail(m, 1)
				m.players[0].temp_attunement = {},
		},
		"Escape Into Custody": {
			"note": "P1 has NO Attunement and stands where subtracting this level from a roll of 7 lands exactly on Go To Jail, so it should be free.",
			"setup": func(m, level, _ctx, _r) -> void:
				m.players[0].temp_attunement = {}
				m.players[0].current_space = 23 + level,
		},
		"Critical Hit": {
			"note": "P1 already rolled doubles this turn, so the +$100 bonus should apply.",
			"setup": func(m, _level, _ctx, _r) -> void:
				m.players[0].rolled_doubles_this_turn = true,
		},
		"Cramped Cell": {
			"note": "Test sends P2 to jail (Player 1 could also target themselves).",
			"answers": {"pick": ["Player 2"]},
			"followup_note": "P2's next turn starts (should pay P1 $50 while jailed).",
			"followup": func(m, r) -> void:
				await r.start_turn(m, 1),
		},

		# --- "Your next roll this turn" spells: P1 then actually rolls ----------
		"Hasty Exit|1": {
			"followup_note": "P1 rolls 3+4 from Connecticut Avenue (9).",
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 3, 4, 9),
		},
		"Unstable Portal": {
			"followup_note": "P1 rolls 1+2 from Connecticut Avenue (9).",
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 1, 2, 9),
		},
		"Step Forward": {
			"followup_note": "P1 rolls 3+4 from Connecticut Avenue (9), then their turn ends (spell should come back to hand).",
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 3, 4, 9)
				m._process_pending_spell_returns(m.players[0])
				r.observe("Step Forward back in P1's hand", m.players[0].spell_hand.has("Step Forward")),
		},
		"Sanity Grinding": {
			"followup_note": "P1's turn ends (spell should come back to hand).",
			"followup": func(m, r) -> void:
				m._process_pending_spell_returns(m.players[0])
				r.observe("Sanity Grinding back in P1's hand", m.players[0].spell_hand.has("Sanity Grinding")),
		},
		"Siren's Song": {
			"followup_note": "P1 rolls 3+4 from Connecticut Avenue (9).",
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 3, 4, 9),
		},
		"Master Plan": {
			"followup_note": "P1 rolls 3+4 from Connecticut Avenue (9); test picks 6 for every die it gets to choose.",
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 3, 4, 9),
		},
		"Go For the Kill": {
			"followup_note": "P3 stands on Electric Company (12); P1 rolls 3+4 from Connecticut Avenue (9), passing P3.",
			"followup": func(m, r) -> void:
				m.players[2].current_space = 12
				await r.roll(m, 0, 3, 4, 9),
		},
		"Pilgrimage": {
			"followup_note": "P1 rolls 3+4 from Connecticut Avenue (9), passing States Avenue (13); test says yes to buying.",
			"followup_answers": {"confirm": [true, true]},
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 3, 4, 9),
		},
		"Haggling": {
			"followup_note": "P1 rolls 3+4 from Oriental Avenue (6), lands on States Avenue (unowned, $140) and buys it.",
			"followup_answers": {"confirm": [true]},
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 3, 4, 6),
		},
		"Counterfeit Currency": {
			"followup_note": "P1 rolls 3+4 from Connecticut Avenue (9) and lands on St. James Place (P2, 1 house, rent $70).",
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 3, 4, 9),
		},
		"Misplaced Payment": {
			"followup_note": "P1 rolls 3+4 from Connecticut Avenue (9) and lands on St. James Place (P2, 1 house, rent $70).",
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 3, 4, 9),
		},
		"Shielded From Harm": {
			"followup_note": "P1 rolls 3+4 from Connecticut Avenue (9) and lands on St. James Place (P2, 1 house, rent $70).",
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 3, 4, 9),
		},
		"Fragile Goods": {
			"followup_note": "P1 rolls 3+4 from Magic Forest (36): passes Go, then lands on Baltic Avenue (P3) and pays rent.",
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 3, 4, 36),
		},
		"Word of Binding|1": {
			"answers": {"board": ["Kentucky Avenue"]},
			"followup_note": "Test names Kentucky Avenue (P2's); P1 rolls 3+4 from Virginia Avenue (14) and lands on it.",
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 3, 4, 14),
		},
		"Word of Binding|2": {
			"answers": {"pick": ["Red"]},
			"followup_note": "Test names Red; P1 rolls 3+4 from Virginia Avenue (14) and lands on Kentucky Avenue (P2's).",
			"followup": func(m, r) -> void:
				await r.roll(m, 0, 3, 4, 14),
		},
		"Natural Magician": {
			"followup_note": "Checks targeting and Attunement afterwards, then P2 tries to cast T1 Burn Spell.",
			"followup": func(m, r) -> void:
				r.observe("P2 can target P1", m._can_target_player(m.players[1], 0))
				r.observe("P2 can target P1's Oriental Avenue", m._can_target_property(m.players[1], 6))
				r.observe("P1 Brown Attunement (owns no brown)", m._color_attunement(m.players[0], "brown"))
				await r.cast_as(m, 1, "T1 Burn Spell", 1),
		},
		"Burn Bright": {
			"followup_note": "P1's next turn starts.",
			"followup": func(m, r) -> void:
				await r.start_turn(m, 0),
		},

		# --- Effects on opponents ---------------------------------------------
		"Price Gouging": {
			"followup_note": "P2 rolls 3+4 from Spell Shop (2) and lands on Connecticut Avenue (P1, 2 houses: normal rent $100).",
			"followup": func(m, r) -> void:
				await r.roll(m, 1, 3, 4, 2),
		},
		"Fated Ending": {
			"followup_note": "P2's next roll: 3+4 from Spell Shop (2). (Test picks die 1 when asked.)",
			"followup": func(m, r) -> void:
				await r.roll(m, 1, 3, 4, 2),
		},
		"Anti-Magic Law": {
			"followup_note": "On their turn, P2 casts T1 Burn Spell (Level 1) at P1.",
			"followup_answers": {"pick": ["Player 1"]},
			"followup": func(m, r) -> void:
				await r.cast_as(m, 1, "T1 Burn Spell", 1),
		},
		"Parasite": {
			"followup_note": "P2's next turn starts.",
			"followup": func(m, r) -> void:
				await r.start_turn(m, 1),
		},
		"Lethargy": {
			"followup_note": "P2 rolls 3+4 from Spell Shop (2).",
			"followup": func(m, r) -> void:
				await r.roll(m, 1, 3, 4, 2),
		},

		# --- Landmarks ----------------------------------------------------------
		"Landmine": {
			"followup_note": "Landmine is on Mediterranean Avenue (P3's). P2 rolls 3+4 from North Carolina Avenue (34) and lands on it.",
			"followup": func(m, r) -> void:
				await r.roll(m, 1, 3, 4, 34),
		},
		"Power Sink": {
			"followup_note": "Power Sink is on Mediterranean Avenue (P3's, Brown). Checks Attunement, then P2 rolls 3+4 from North Carolina Avenue (34) and lands on it.",
			"followup": func(m, r) -> void:
				r.observe("P3 Brown Attunement (owns both browns)", m._color_attunement(m.players[2], "brown"))
				r.observe("P1 Brown Attunement (owns no brown)", m._color_attunement(m.players[0], "brown"))
				await r.roll(m, 1, 3, 4, 34)
				r.observe("after landing: P3 Brown Attunement", m._color_attunement(m.players[2], "brown"))
				r.observe("after landing: P1 Brown Attunement", m._color_attunement(m.players[0], "brown")),
		},
		"Outland Settlements": {
			"answers": {"board": ["St. Charles Place"]},
			"followup_note": "Placed on St. Charles Place (P1 owns 1 of 3 pinks). On their turn P1 buys a house there.",
			"followup": func(m, r) -> void:
				m.current_player = 0
				await m._buy_house(11)
				r.observe("St. Charles Place houses", m.board.spaces[11].house_count),
		},
		"Contested Battlefield": {
			"followup_note": "Taken: Mediterranean Avenue. P2 rolls 3+4 from North Carolina Avenue (34) and lands on it.",
			"followup": func(m, r) -> void:
				await r.roll(m, 1, 3, 4, 34),
		},
		"Toll Road": {
			"followup_note": "Toll Road is on Mediterranean Avenue. P2 rolls 3+4 from Magic Forest (36), passing it.",
			"followup": func(m, r) -> void:
				await r.roll(m, 1, 3, 4, 36),
		},
		"Ensnaring Roots": {
			"followup_note": "Roots are on Mediterranean Avenue. P2 rolls 3+4 from Magic Forest (36), passing it (would land on Baltic Avenue).",
			"followup": func(m, r) -> void:
				await r.roll(m, 1, 3, 4, 36),
		},
		"Stabilized Portal": {
			"followup_note": "Portal on Mediterranean Avenue leads to Baltic Avenue. P2 rolls 3+4 from North Carolina Avenue (34), which would land on Mediterranean.",
			"followup": func(m, r) -> void:
				await r.roll(m, 1, 3, 4, 34),
		},
		"Treasure Map": {
			"followup_note": "P1 rolls 3+4 onto the first Buried Treasure.",
			"followup": func(m, r) -> void:
				var target: int = int(m._landmarks[0]["space"])
				await r.roll(m, 0, 3, 4, (target - 7 + 40) % 40),
		},
		"Tax Haven|1": {
			"followup_note": "P2 rolls 3+4 from Pacific Avenue (31) and lands on Luxury Tax.",
			"followup": func(m, r) -> void:
				await r.roll(m, 1, 3, 4, 31),
		},
		"Tax Haven|2": {
			"followup_note": "P2 rolls 3+4 from Park Place (37), passes Go and lands on Income Tax.",
			"followup": func(m, r) -> void:
				await r.roll(m, 1, 3, 4, 37),
		},
	}
