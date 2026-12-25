class_name SpellData
extends RefCounted

# Spell name -> {"color": String (one of board.gd's COLOR_GROUP_COLORS keys
# -- this is what Attunement is tracked against), "icon": String (res:// path
# to the card image), "levels": {level:int -> {"description": String,
# "timings": Array[String] (which of "turn"/"roll_response"/"spell_response"
# this level can be *cast* at -- defaults to ["turn"] if omitted; burning
# for Attunement ignores this entirely, see _burn_spell_for_attunement() in
# main.gd), "exclude_current_player": bool (this level can't be cast by
# whoever's turn/roll it currently is -- e.g. you can't decrease your own
# roll), "requires_current_player": bool (the opposite -- this level can
# ONLY be cast by whoever's turn/roll it currently is, e.g. you can only
# boost your own roll, not an opponent's), "requires_not_yet_rolled": bool
# (only for a "turn" timing -- this level can't be cast once the current
# player has already rolled this turn, e.g. Hasty Exit's Level 1 is
# explicitly "before rolling"), "requires_rolls_left": bool (the current
# player can't cast it once their last roll this turn has resolved -- no
# doubles left to roll -- at any timing; Pilgrimage, Go For the Kill) -- see
# _level_timing_allowed()),
# ...whatever other fields that spell's cast handler in main.gd needs}}}.
const SPELLS: Dictionary = {
	"T1 Burn Spell": {
		"color": "red",
		"icon": "res://Magopoly Assets/Cards/T1 Burn Spell.png",
		"levels": {
			1: {"description": "An opponent pays you $100.", "amount": 100},
			2: {"description": "An opponent pays you $200.", "amount": 200},
			3: {"description": "An opponent pays you $300.", "amount": 300},
		},
	},
	"T3 Escape Spell": {
		"color": "red",
		"icon": "res://Magopoly Assets/Cards/T3 Escape Spell.png",
		"levels": {
			# roll_response only -- modifying the *current* roll only makes
			# sense while it's actually in flight; "turn" timing would let
			# this be cast after it's already resolved into a move, wasting
			# the card with zero effect.
			1: {"description": "Increase your roll by 1.", "roll_bonus": 1, "timings": ["roll_response"], "requires_current_player": true},
			2: {"description": "Increase your roll by 2.", "roll_bonus": 2, "timings": ["roll_response"], "requires_current_player": true},
			3: {"description": "Increase your roll by 3.", "roll_bonus": 3, "timings": ["roll_response"], "requires_current_player": true},
		},
	},
	"T2 Response Spell": {
		"color": "red",
		"icon": "res://Magopoly Assets/Cards/T2 Response Spell.png",
		"levels": {
			1: {"description": "Counter a spell being cast.", "timings": ["spell_response"]},
			2: {"description": "Decrease an opponent's roll by 1.", "roll_penalty": 1, "timings": ["roll_response"], "exclude_current_player": true},
		},
	},
	"Counterfeit Currency": {
		"color": "brown",
		"icon": "res://Magopoly Assets/Cards/1 1 Counterfeit Currency.png",
		"levels": {
			1: {"description": "The next time you would pay money to an opponent this turn, decrease the amount by $200.", "reduction": 200, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "The next time you would pay money to an opponent this turn, decrease the amount by $400.", "reduction": 400, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Snatch Purse": {
		"color": "brown",
		"icon": "res://Magopoly Assets/Cards/1 2 Snatch Purse.png",
		"levels": {
			1: {"description": "Take 1 random spell from an opponent's hand.", "count": 1, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Take 2 random spells from an opponent's hand.", "count": 2, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Hasty Exit": {
		"color": "brown",
		"icon": "res://Magopoly Assets/Cards/1 3 Hasty Exit.png",
		"levels": {
			1: {"description": "Before Rolling: Increase your next roll this turn by 10.", "roll_bonus": 10, "timings": ["turn"], "requires_current_player": true, "requires_not_yet_rolled": true},
			2: {"description": "Increase your current roll by 10.", "roll_bonus": 10, "timings": ["roll_response"], "requires_current_player": true},
		},
	},
	"Price Gouging": {
		"color": "brown",
		"icon": "res://Magopoly Assets/Cards/1 4 Price Gouging.png",
		"levels": {
			1: {"description": "When an opponent lands on your property this turn, they pay you as if it had 1 additional house.", "bonus_houses": 1, "timings": ["roll_response"], "exclude_current_player": true},
			2: {"description": "When an opponent lands on your property this turn, they pay you as if it had 2 additional houses.", "bonus_houses": 2, "timings": ["roll_response"], "exclude_current_player": true},
		},
	},
	"Divination": {
		"color": "sky_blue",
		"icon": "res://Magopoly Assets/Cards/2 1 Divination.png",
		"levels": {
			1: {"description": "Draw 1 spell card.", "draw_count": 1, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Draw 2 spell cards.", "draw_count": 2, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Draw 3 spell cards.", "draw_count": 3, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Migraine": {
		"color": "sky_blue",
		"icon": "res://Magopoly Assets/Cards/2 2 Migraine.png",
		"levels": {
			1: {"description": "Choose an opponent. For each spell in their hand as you cast this spell, they pay you $20.", "pay_per_card": 20, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Choose an opponent. For each spell in their hand as you cast this spell, they pay you $40.", "pay_per_card": 40, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Choose an opponent. For each spell in their hand as you cast this spell, they pay you $60.", "pay_per_card": 60, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Counterbalance": {
		"color": "sky_blue",
		"icon": "res://Magopoly Assets/Cards/2 3 Counterbalance.png",
		"levels": {
			1: {"description": "Counter a spell being cast at Level 1.", "timings": ["spell_response"]},
			2: {"description": "Counter a spell being cast at Level 2.", "timings": ["spell_response"]},
			3: {"description": "Counter a spell being cast at Level 3.", "timings": ["spell_response"]},
		},
	},
	"Impossible Architecture": {
		"color": "sky_blue",
		"icon": "res://Magopoly Assets/Cards/2 4 Impossible Architecture.png",
		"levels": {
			1: {"description": "Choose a property you own. Even if you don't own the entire color set, build 1 house at half price.", "houses": 1, "half_price": true},
			2: {"description": "Choose a property you own. Even if you don't own the entire color set, build 2 houses at half price.", "houses": 2, "half_price": true},
			3: {"description": "Choose a property you own. Even if you don't own the entire color set, build 3 houses at half price.", "houses": 3, "half_price": true},
		},
	},
	"Promised Land": {
		"color": "pink",
		"icon": "res://Magopoly Assets/Cards/3 1 Promised Land.png",
		"levels": {
			1: {"description": "You may buy a random unowned property."},
			2: {"description": "Choose a side of the board. You may buy a random unowned property from that side of the board."},
			3: {"description": "Choose an unowned property. You may buy it."},
		},
	},
	"Break Bread": {
		"color": "pink",
		"icon": "res://Magopoly Assets/Cards/3 2 Break Bread.png",
		"levels": {
			1: {"description": "You and a random opponent each gain $150.", "amount": 150, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "You and a random opponent each gain $300.", "amount": 300, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "You and a random opponent each gain $400.", "amount": 400, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Smite": {
		"color": "pink",
		"icon": "res://Magopoly Assets/Cards/3 3 Smite.png",
		"levels": {
			1: {"description": "The opponent who currently has the most money pays you $100.", "amount": 100, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "The opponent who currently has the most money pays you $200.", "amount": 200, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "The opponent who currently has the most money pays you $300.", "amount": 300, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Divine Protection": {
		"color": "pink",
		"icon": "res://Magopoly Assets/Cards/3 4 Divine Protection.png",
		"levels": {
			1: {"description": "If you would land on an opponent's property, subtract 1 from your roll.", "roll_penalty": 1, "timings": ["roll_response"], "requires_current_player": true},
			2: {"description": "If you would land on an opponent's property, subtract 2 from your roll.", "roll_penalty": 2, "timings": ["roll_response"], "requires_current_player": true},
			3: {"description": "Subtract 1 or 2 from your roll.", "timings": ["roll_response"], "requires_current_player": true},
		},
	},
	"Art of the Deal": {
		"color": "orange",
		"icon": "res://Magopoly Assets/Cards/4 1 Art of the Deal.png",
		"levels": {
			1: {"description": "As an additional cost, give an opponent a spell from your hand. That opponent pays you $200.", "amount": 200, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "As an additional cost, give an opponent a spell from your hand. That opponent pays you $300.", "amount": 300, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "As an additional cost, give an opponent a spell from your hand. That opponent pays you $400.", "amount": 400, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	# "Cancel your roll, advance to X" per the chat description that
	# superseded the card art -- see _prepare_escape_plan() /
	# _escape_plan_condition() / _spell_extra_validation().
	"Escape Plan": {
		"color": "orange",
		"icon": "res://Magopoly Assets/Cards/4 2 Escape Plan.png",
		"levels": {
			1: {"description": "Instead of stopping where you'd land, teleport ahead to the nearest property owned by an opponent, excluding the color set you would have landed on. (You don't pass anything on the way.)", "timings": ["roll_response"], "requires_current_player": true},
			2: {"description": "Instead of stopping where you'd land, teleport ahead to the nearest property you own. (You don't pass anything on the way.)", "timings": ["roll_response"], "requires_current_player": true},
			3: {"description": "Instead of stopping where you'd land, teleport ahead to the nearest unowned property. (You don't pass anything on the way.)", "timings": ["roll_response"], "requires_current_player": true},
		},
	},
	"Offer You Can't Refuse": {
		"color": "orange",
		"icon": "res://Magopoly Assets/Cards/4 3 Offer You Cant Refuse.png",
		"levels": {
			1: {"description": "Take a property without houses from an opponent. In return, give them two of your properties.", "give_count": 2},
			2: {"description": "Take a property without houses from an opponent. In return, give them one of your properties of greater or equal value.", "give_count": 1, "min_value": true},
			3: {"description": "Take a property without houses from an opponent. In return, give them one of your properties.", "give_count": 1},
		},
	},
	"Haggling": {
		"color": "orange",
		"icon": "res://Magopoly Assets/Cards/4 4 Haggling.png",
		"levels": {
			1: {"description": "When you buy your next property or house this turn, reduce the amount you would pay by 50%.", "discount_percent": 50, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "When you buy your next property or house this turn, reduce the amount you would pay by 100%.", "discount_percent": 100, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "When you buy your next property or house this turn, it's free. The bank also pays you money equal to its price.", "discount_percent": 100, "bank_bonus": true, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Burn to the Ground": {
		"color": "red",
		"icon": "res://Magopoly Assets/Cards/5 1 Burn to the Ground.png",
		"levels": {
			1: {"description": "Choose a property. Destroy 1 house on that property.", "houses": 1, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Choose a property. Destroy 2 houses on that property.", "houses": 2, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Choose a property. Destroy 3 houses on that property.", "houses": 3, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Line of Fire": {
		"color": "red",
		"icon": "res://Magopoly Assets/Cards/5 2 Line of Fire.png",
		"levels": {
			1: {"description": "Choose a side of the board. For each property on that side owned by an opponent, its owner pays you $20.", "amount": 20, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Choose a side of the board. For each property on that side owned by an opponent, its owner pays you $40.", "amount": 40, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Choose a side of the board. For each property on that side owned by an opponent, its owner pays you $60.", "amount": 60, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Unstable Portal": {
		"color": "red",
		"icon": "res://Magopoly Assets/Cards/5 3 Unstable Portal.png",
		"levels": {
			1: {"description": "Multiply your next roll this turn by 3.", "multiplier": 3, "timings": ["turn"], "requires_current_player": true, "requires_not_yet_rolled": true},
			2: {"description": "Multiply your next roll this turn by 7.", "multiplier": 7, "timings": ["turn"], "requires_current_player": true, "requires_not_yet_rolled": true},
			3: {"description": "Multiply your next roll this turn by 10.", "multiplier": 10, "timings": ["turn"], "requires_current_player": true, "requires_not_yet_rolled": true},
		},
	},
	"Threaten": {
		"color": "red",
		"icon": "res://Magopoly Assets/Cards/5 4 Threaten.png",
		"levels": {
			1: {"description": "Choose an opponent's property without houses. They must either give you that property or pay you $200.", "amount": 200, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Choose an opponent's property without houses. They must either give you that property or pay you $300.", "amount": 300, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Choose an opponent's property without houses. They must either give you that property or pay you $400.", "amount": 400, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Royal Aid": {
		"color": "yellow",
		"icon": "res://Magopoly Assets/Cards/6 1 Royal Aid.png",
		"levels": {
			1: {"description": "Unmortgage a property for free.", "count": 1, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Unmortgage 2 properties for free.", "count": 2, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Unmortgage 3 properties for free.", "count": 3, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	# The card art gives 1/5, 1/3, 1/2 -- used here since it's the more
	# consistent, deliberately-rendered source (the chat text's "20%/40%/50%"
	# had a level-numbering typo in the same message, so 1/3 for Level 2 is
	# treated as the intended value over "40%").
	"Taxes": {
		"color": "yellow",
		"icon": "res://Magopoly Assets/Cards/6 2 Taxes.png",
		"levels": {
			1: {"description": "An opponent pays you 1/5 of their money.", "divisor": 5, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "An opponent pays you 1/3 of their money.", "divisor": 3, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "An opponent pays you 1/2 of their money.", "divisor": 2, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Far-Reaching Empire": {
		"color": "yellow",
		"icon": "res://Magopoly Assets/Cards/6 3 Far-Reaching Empire.png",
		"levels": {
			1: {"description": "For each different color among properties you own, an opponent pays you $30.", "amount": 30, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "For each different color among properties you own, an opponent pays you $50.", "amount": 50, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "For each different color among properties you own, an opponent pays you $70.", "amount": 70, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	# Reworked: the caster BUYS an opponent's property at its listed price
	# (never from the bank). The colour-count gate is EXACT and reversed from
	# the old version -- the closer the buy gets to completing your own
	# monopoly, the higher the level you need: own 0 of that colour -> L1,
	# exactly 1 -> L2, exactly 2 -> L3. `owned_in_group` is that exact count.
	"Annexation": {
		"color": "yellow",
		"icon": "res://Magopoly Assets/Cards/6 4 Annexation.png",
		"levels": {
			1: {"description": "Choose an opponent's property without houses. Buy it at its price, if you own no properties of its color.", "owned_in_group": 0},
			2: {"description": "Choose an opponent's property without houses. Buy it at its price, if you own exactly 1 property of its color.", "owned_in_group": 1},
			3: {"description": "Choose an opponent's property without houses. Buy it at its price, if you own exactly 2 properties of its color.", "owned_in_group": 2},
		},
	},
	"Adrenaline": {
		"color": "green",
		"icon": "res://Magopoly Assets/Cards/7 1 Adrenaline.png",
		"levels": {
			# roll_response only -- see T3 Escape Spell's identical note:
			# modifying the *current* roll only makes sense while it's still
			# in flight. "turn" timing would let this be cast after the roll
			# already resolved into a move, wasting the card with zero
			# effect (the exact bug this was fixed for).
			1: {"description": "Increase your roll by 1.", "roll_bonus": 1, "timings": ["roll_response"], "requires_current_player": true},
			2: {"description": "Increase your roll by 2.", "roll_bonus": 2, "timings": ["roll_response"], "requires_current_player": true},
			3: {"description": "Increase your roll by 3.", "roll_bonus": 3, "timings": ["roll_response"], "requires_current_player": true},
		},
	},
	"Overflowing Bounty": {
		"color": "green",
		"icon": "res://Magopoly Assets/Cards/7 2 Overflowing Bounty.png",
		"levels": {
			1: {"description": "Gain 1 Temporary Attunement to each color.", "amount": 1, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Gain 2 Temporary Attunement to each color.", "amount": 2, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Gain 3 Temporary Attunement to each color.", "amount": 3, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Sinkhole": {
		"color": "green",
		"icon": "res://Magopoly Assets/Cards/7 3 Sinkhole.png",
		"levels": {
			1: {"description": "Choose an opponent. They and all other opponents on the same space pay you $100.", "amount": 100, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Choose an opponent. They and all other opponents on the same space pay you $200.", "amount": 200, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Choose an opponent. They and all other opponents on the same space pay you $300.", "amount": 300, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Reclaimed by Nature": {
		"color": "green",
		"icon": "res://Magopoly Assets/Cards/7 4 Reclaimed By Nature.png",
		"levels": {
			1: {"description": "Return a mortgaged property to the bank.", "count": 1, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Return 2 mortgaged properties to the bank.", "count": 2, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Return 3 mortgaged properties to the bank.", "count": 3, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	# After resolving, the card is shuffled into the deck like any other spell
	# -- then specifically pulled back out into the caster's hand at the end
	# of the turn it was cast on. See _queue_spell_return_to_hand() in main.gd.
	"Sanity Grinding": {
		"color": "ocean_blue",
		"icon": "res://Magopoly Assets/Cards/8 1 Sanity Grinding.png",
		"levels": {
			1: {"description": "An opponent pays you $10. Return this spell to your hand at the end of your turn.", "amount": 10},
			2: {"description": "An opponent pays you $20. Return this spell to your hand at the end of your turn.", "amount": 20},
		},
	},
	"Spell Mastery": {
		"color": "ocean_blue",
		"icon": "res://Magopoly Assets/Cards/8 2 Spell Mastery.png",
		"levels": {
			1: {"description": "Counter a spell.", "timings": ["spell_response"]},
			2: {"description": "Counter a spell. Then add it to your hand rather than discarding it.", "timings": ["spell_response"]},
		},
	},
	"Tax Haven": {
		"color": "ocean_blue",
		"icon": "res://Magopoly Assets/Cards/8 3 Tax Haven.png",
		"levels": {
			1: {"description": "Gain Luxury Tax as a property. You don't pay when landing on it; opponents who land on it pay you instead of Free Parking. It can be traded, but not mortgaged."},
			2: {"description": "Gain Income Tax as a property. You don't pay when landing on it; opponents who land on it pay you instead of Free Parking. It can be traded, but not mortgaged."},
		},
	},
	"Step Forward": {
		"color": "ocean_blue",
		"icon": "res://Magopoly Assets/Cards/8 4 Step Forward.png",
		"levels": {
			1: {"description": "Increase your next roll this turn by 1. Return this spell to your hand at the end of your turn.", "roll_bonus": 1, "timings": ["turn"], "requires_current_player": true},
			2: {"description": "Increase your next roll this turn by 2. Return this spell to your hand at the end of your turn.", "roll_bonus": 2, "timings": ["turn"], "requires_current_player": true},
		},
	},
	# The card art shows a single flat (non-leveled) effect instead of this
	# 3-level structure -- confirmed with the user, who chose the chat
	# version. Level 0 is deliberately always castable regardless of Utility
	# Attunement: the "attunement >= level" gate is trivially satisfied by
	# level 0 against any non-negative attunement, so no special-casing is
	# needed for that part -- see BURN_FOR_ATTUNEMENT_INDEX in main.gd for
	# the one place Level 0's existence *did* require a change (it used to
	# double as the "Burn for Attunement" sentinel).
	"Manastone": {
		"color": "utility",
		"icon": "res://Magopoly Assets/Cards/10 1 Manastone.png",
		"levels": {
			0: {"description": "Gain 1 Temporary Attunement to a color of your choice.", "amount": 1, "timings": ["turn", "roll_response", "spell_response"]},
			1: {"description": "Gain 2 Temporary Attunement to a color of your choice.", "amount": 2, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Gain 3 Temporary Attunement to a color of your choice.", "amount": 3, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	# "Black" isn't a real board color group, so Attunement to it can only
	# ever come from burning black spells for it -- there's no property type
	# that grants it naturally. Level 2's card art says "Cancel your roll.
	# Advance to the nearest railroad" (a teleport); confirmed with the user,
	# who chose the chat's "increase your roll" version instead, matching
	# Escape Plan's mechanic.
	"The Cult of Terminus": {
		"color": "black",
		"icon": "res://Magopoly Assets/Cards/9 1 The Cult of Terminus.png",
		"levels": {
			1: {"description": "An opponent pays you $100.", "amount": 100, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "An opponent pays you $200.", "amount": 200, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "An opponent pays you $300.", "amount": 300, "timings": ["turn", "roll_response", "spell_response"]},
			4: {"description": "If you own all 4 railroads, gain Terminus.", "timings": ["turn", "roll_response", "spell_response"]},
		},
	},

	# --- Expansion A: Free Parking ---------------------------------------
	# "Slow" on a card's type line = turn timing only (the default when
	# "timings" is omitted); every other card is Instant-speed unless it
	# modifies a roll.
	"Misplaced Payment": {
		"color": "brown",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB A 1 Misplaced Payment.png",
		"levels": {
			1: {"description": "The next time you would pay an opponent this turn: pay that money to Free Parking instead.", "percent": 100, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "The next time you would pay an opponent this turn: pay half that money to Free Parking instead.", "percent": 50, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Steal From the Future": {
		"color": "sky_blue",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB A 2 Steal From the Future.png",
		"levels": {
			1: {"description": "Take $100 from Free Parking.", "amount": 100, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Take $200 from Free Parking.", "amount": 200, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Take $300 from Free Parking.", "amount": 300, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Gemstone Mine": {
		"color": "pink",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB A 3 Gemstone Mine.png",
		"levels": {
			1: {"description": "Gain $100 and add $100 to Free Parking.", "amount": 100, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Gain $200 and add $200 to Free Parking.", "amount": 200, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Gain $300 and add $300 to Free Parking.", "amount": 300, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	# Slow. "Value" = the property's printed price.
	"Market Manipulation": {
		"color": "orange",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB A 4 Market Manipulation.png",
		"levels": {
			1: {"description": "Take a property without houses from an opponent. Play this only if Free Parking holds at least 3 times the value of that property.", "multiple": 3},
			2: {"description": "Take a property without houses from an opponent. Play this only if Free Parking holds at least 2 times the value of that property.", "multiple": 2},
			3: {"description": "Take a property without houses from an opponent. Play this only if Free Parking holds at least the value of that property.", "multiple": 1},
		},
	},
	"Rocket Boost": {
		"color": "red",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB A 5 Rocket Boost.png",
		"levels": {
			1: {"description": "As an additional cost, pay $100 to Free Parking. Increase your roll by 4.", "roll_bonus": 4, "extra_cost": 100, "timings": ["roll_response"], "requires_current_player": true},
			2: {"description": "As an additional cost, pay $100 to Free Parking. Increase your roll by 5.", "roll_bonus": 5, "extra_cost": 100, "timings": ["roll_response"], "requires_current_player": true},
			3: {"description": "As an additional cost, pay $100 to Free Parking. Increase your roll by 6.", "roll_bonus": 6, "extra_cost": 100, "timings": ["roll_response"], "requires_current_player": true},
		},
	},
	# The level gates which kind of space the roll must currently be heading
	# for -- see _kings_escape_tunnel_condition_met() in main.gd.
	"King's Escape Tunnel": {
		"color": "yellow",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB A 6 Kings Escape Tunnel.png",
		"levels": {
			1: {"description": "Instead of stopping where you'd land, teleport to Free Parking (passing nothing on the way). Play this only if you would land on an unowned property.", "timings": ["roll_response"], "requires_current_player": true},
			2: {"description": "Instead of stopping where you'd land, teleport to Free Parking (passing nothing on the way). Play this only if you would land on a property you own.", "timings": ["roll_response"], "requires_current_player": true},
			3: {"description": "Instead of stopping where you'd land, teleport to Free Parking (passing nothing on the way). Play this only if you would land on a property owned by an opponent.", "timings": ["roll_response"], "requires_current_player": true},
		},
	},
	# Slow.
	"Unclaimed Wilderness": {
		"color": "green",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB A 7 Unclaimed Wilderness.png",
		"levels": {
			1: {"description": "Reveal 1 random unowned property. You may buy any properties revealed this way. All money spent this way goes to Free Parking.", "count": 1, "requires_current_player": true},
			2: {"description": "Reveal 2 random unowned properties. You may buy any properties revealed this way. All money spent this way goes to Free Parking.", "count": 2, "requires_current_player": true},
			3: {"description": "Reveal 3 random unowned properties. You may buy any properties revealed this way. All money spent this way goes to Free Parking.", "count": 3, "requires_current_player": true},
		},
	},
	# Slow.
	"Spiteful Destruction": {
		"color": "ocean_blue",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB A 8 Spiteful Destruction.png",
		"levels": {
			1: {"description": "As an additional cost, pay $100 to Free Parking. An opponent pays $300 to Free Parking.", "amount": 300, "extra_cost": 100},
			2: {"description": "As an additional cost, pay $100 to Free Parking. An opponent pays $500 to Free Parking.", "amount": 500, "extra_cost": 100},
		},
	},

	# --- Expansion B: Jail -------------------------------------------------
	"Bribe the Guards": {
		"color": "brown",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB B 1 Bribe the Guards.png",
		"levels": {
			1: {"description": "Remove a player from jail.", "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Send a player to jail. If this happens in the middle of their roll, cancel the roll.", "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	# Slow. "jail_turns" sets the length of the sentence; the payment is
	# charged at the start of each of the jailed player's own turns -- see
	# _charge_cramped_cell() in main.gd.
	"Cramped Cell": {
		"color": "sky_blue",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB B 2 Cramped Cell.png",
		"levels": {
			1: {"description": "Send a player to jail for 2 turns. For as long as they are in jail, at the start of their turn, they pay you $50.", "jail_turns": 2, "amount": 50},
			2: {"description": "Send a player to jail for 4 turns. For as long as they are in jail, at the start of their turn, they pay you $50.", "jail_turns": 4, "amount": 50},
			3: {"description": "Send a player to jail for 8 turns. For as long as they are in jail, at the start of their turn, they pay you $50.", "jail_turns": 8, "amount": 50},
		},
	},
	"Penance": {
		"color": "pink",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB B 3 Penance.png",
		"levels": {
			1: {"description": "All opponents in jail pay you $100.", "amount": 100, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "All opponents in jail pay you $200.", "amount": 200, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "All opponents in jail pay you $300.", "amount": 300, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	# "free_cast": castable at any level regardless of Attunement when the
	# condition on the card holds -- see _spell_free_cast_allowed() in main.gd.
	"Deny Rights": {
		"color": "orange",
		"icon": "res://Magopoly Assets/Cards/AB B 4 Deny Rights.png",
		"free_cast": true,
		"levels": {
			1: {"description": "Counter a spell being cast at Level 1. Free if it targets a spell cast by a player in jail.", "timings": ["spell_response"]},
			2: {"description": "Counter a spell being cast at Level 2. Free if it targets a spell cast by a player in jail.", "timings": ["spell_response"]},
			3: {"description": "Counter a spell being cast at Level 3. Free if it targets a spell cast by a player in jail.", "timings": ["spell_response"]},
		},
	},
	# Slow.
	"Bomb Shelter": {
		"color": "red",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB B 5 Bomb Shelter.png",
		"levels": {
			1: {"description": "All players not currently in jail (including you) pay $100 to Free Parking.", "amount": 100},
			2: {"description": "All players not currently in jail (including you) pay $200 to Free Parking.", "amount": 200},
			3: {"description": "All players not currently in jail (including you) pay $300 to Free Parking.", "amount": 300},
		},
	},
	"Escape Into Custody": {
		"color": "yellow",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB B 6 Escape Into Custody.png",
		"free_cast": true,
		"levels": {
			1: {"description": "Subtract 1 from your roll. Free if it would cause you to land on Go To Jail.", "roll_penalty": 1, "timings": ["roll_response"], "requires_current_player": true},
			2: {"description": "Subtract 2 from your roll. Free if it would cause you to land on Go To Jail.", "roll_penalty": 2, "timings": ["roll_response"], "requires_current_player": true},
			3: {"description": "Subtract 3 from your roll. Free if it would cause you to land on Go To Jail.", "roll_penalty": 3, "timings": ["roll_response"], "requires_current_player": true},
		},
	},
	"Knockout Punch": {
		"color": "green",
		"icon": "res://Magopoly Assets/Magopoly Expansions/AB B 7 Knockout Punch.png",
		"levels": {
			1: {"description": "An opponent pays you $100. Send that opponent to jail. If this happens in the middle of their roll, cancel the roll.", "amount": 100, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "An opponent pays you $200. Send that opponent to jail. If this happens in the middle of their roll, cancel the roll.", "amount": 200, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "An opponent pays you $300. Send that opponent to jail. If this happens in the middle of their roll, cancel the roll.", "amount": 300, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	# Slow, and only before rolling. The money is gained on resolution; the
	# roll redirect is applied to the caster's next roll this turn (even from
	# Jail, where it only moves them on doubles) -- see _perform_roll().
	"Siren's Song": {
		"color": "ocean_blue",
		"icon": "res://Magopoly Assets/Cards/AB B 8 Sirens Song.png",
		"levels": {
			1: {"description": "Before rolling: when you roll this turn, after you move, teleport to the space that would cost you the most money (passing nothing on the way). If you pass Go this way, you don't collect $200 or a spell card. Gain $300.", "amount": 300, "requires_current_player": true, "requires_not_yet_rolled": true},
			2: {"description": "Before rolling: when you roll this turn, after you move, teleport to the space that would cost you the most money (passing nothing on the way). If you pass Go this way, you don't collect $200 or a spell card. Gain $500.", "amount": 500, "requires_current_player": true, "requires_not_yet_rolled": true},
		},
	},

	# --- Expansion: Loaded Dice (B) ---------------------------------------
	# "Doubles" follow the dice as they currently stand: changing the dice
	# can make or break doubles (see _dice_are_doubles() in main.gd).
	"Dodge": {
		"color": "brown",
		"icon": "res://Magopoly Assets/Magopoly Expansions/B 1 1 Dodge.png",
		"levels": {
			1: {"description": "After you roll: reroll both dice.", "timings": ["roll_response"], "requires_current_player": true},
			2: {"description": "After you roll: reroll one die. Then you may reroll the other die.", "timings": ["roll_response"], "requires_current_player": true},
		},
	},
	"Master Plan": {
		"color": "sky_blue",
		"icon": "res://Magopoly Assets/Magopoly Expansions/B 2 1 Master Plan.png",
		"levels": {
			1: {"description": "The next time you roll this turn: set one die to the result of your choice, then roll the other.", "requires_current_player": true, "requires_not_yet_rolled": true},
			2: {"description": "The next time you roll this turn: roll one die, then set the other to the result of your choice.", "requires_current_player": true, "requires_not_yet_rolled": true},
			3: {"description": "The next time you roll this turn: set both dice to the results of your choice.", "requires_current_player": true, "requires_not_yet_rolled": true},
		},
	},
	"Pilgrimage": {
		"color": "pink",
		"icon": "res://Magopoly Assets/Magopoly Expansions/B 3 1 Pilgrimage.png",
		"levels": {
			1: {"description": "Choose 1 unowned property. When you pass it while moving this turn, you may buy it.", "count": 1, "requires_current_player": true, "requires_rolls_left": true},
			2: {"description": "Choose 2 unowned properties with different colors. When you pass them while moving this turn, you may buy them.", "count": 2, "distinct_colors": true, "requires_current_player": true, "requires_rolls_left": true},
			3: {"description": "Choose 2 unowned properties. When you pass them while moving this turn, you may buy them.", "count": 2, "requires_current_player": true, "requires_rolls_left": true},
		},
	},
	"Seize the Opportunity": {
		"color": "orange",
		"icon": "res://Magopoly Assets/Magopoly Expansions/B 4 1 Seize the Opportunity.png",
		"levels": {
			1: {"description": "Choose an opponent who just rolled the dice. They pay you the lower die value x 30.", "timings": ["roll_response"]},
			2: {"description": "Choose an opponent who just rolled the dice. They pay you the higher die value x 30.", "timings": ["roll_response"]},
			3: {"description": "Choose an opponent who just rolled the dice. They pay you the combined dice value x 30.", "timings": ["roll_response"]},
		},
	},
	"Critical Hit": {
		"color": "red",
		"icon": "res://Magopoly Assets/Magopoly Expansions/B 5 1 Critical Hit.png",
		"levels": {
			1: {"description": "An opponent pays you $100 (+$100 if you rolled doubles this turn).", "amount": 100, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "An opponent pays you $200 (+$100 if you rolled doubles this turn).", "amount": 200, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "An opponent pays you $300 (+$100 if you rolled doubles this turn).", "amount": 300, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Veto": {
		"color": "yellow",
		"icon": "res://Magopoly Assets/Magopoly Expansions/B 6 1 Veto.png",
		"levels": {
			1: {"description": "After you roll: both dice become 0.", "timings": ["roll_response"], "requires_current_player": true},
			2: {"description": "After you roll: the lower die becomes 0.", "timings": ["roll_response"], "requires_current_player": true},
			3: {"description": "After you roll: the higher die becomes 0.", "timings": ["roll_response"], "requires_current_player": true},
		},
	},
	"Go For the Kill": {
		"color": "green",
		"icon": "res://Magopoly Assets/Magopoly Expansions/B 7 1 Go For the Kill.png",
		"levels": {
			1: {"description": "Whenever you pass other players while moving this turn, each player you pass pays you $100.", "amount": 100, "timings": ["turn", "roll_response", "spell_response"], "requires_current_player": true, "requires_rolls_left": true},
			2: {"description": "Whenever you pass other players while moving this turn, each player you pass pays you $200.", "amount": 200, "timings": ["turn", "roll_response", "spell_response"], "requires_current_player": true, "requires_rolls_left": true},
			3: {"description": "Whenever you pass other players while moving this turn, each player you pass pays you $300.", "amount": 300, "timings": ["turn", "roll_response", "spell_response"], "requires_current_player": true, "requires_rolls_left": true},
		},
	},
	"Fated Ending": {
		"color": "ocean_blue",
		"icon": "res://Magopoly Assets/Magopoly Expansions/B 8 1 Fated Ending.png",
		"levels": {
			1: {"description": "Choose an opponent. On their next turn, they roll 2 dice and a random one lands on 0."},
			2: {"description": "Choose an opponent. On their next turn, instead of rolling normally, they roll 2 dice, then you choose one of them to set to 0."},
		},
	},

	# --- Expansion: Lingering Magic (C) -- Ongoing --------------------------
	# "kind": "ongoing" -- the card stays in play (out of the deck) until its
	# effect ends. "rotations" counts passes over Go by the affected player
	# (the caster for self-effects, the target otherwise). See
	# the Ongoing section of main.gd.
	"Word of Binding": {
		"color": "brown",
		"icon": "res://Magopoly Assets/Magopoly Expansions/C 1 1 Word of Binding.png",
		"kind": "ongoing",
		"levels": {
			1: {"description": "Name a property. The next time you land on it, you don't pay any money. Then discard this card."},
			2: {"description": "Name a color. The next time you land on any property of that color, you don't pay any money. Then discard this card."},
		},
	},
	"Natural Magician": {
		"color": "sky_blue",
		"icon": "res://Magopoly Assets/Magopoly Expansions/C 2 1 Natural Magician.png",
		"kind": "ongoing",
		"levels": {
			1: {"description": "You have +1 Attunement to all colors. Opponents can't target you or your properties when casting spells. Lasts 1 rotation.", "rotations": 1, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "You have +1 Attunement to all colors. Opponents can't target you or your properties when casting spells. Lasts 2 rotations.", "rotations": 2, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "You have +1 Attunement to all colors. Opponents can't target you or your properties when casting spells. Lasts 3 rotations.", "rotations": 3, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Shielded From Harm": {
		"color": "pink",
		"icon": "res://Magopoly Assets/Magopoly Expansions/C 3 1 Shielded From Harm.png",
		"kind": "ongoing",
		"levels": {
			1: {"description": "Reduce all money you would pay to other players by $300. Lasts 1 rotation.", "rotations": 1, "amount": 300},
			2: {"description": "Reduce all money you would pay to other players by $300. Lasts 2 rotations.", "rotations": 2, "amount": 300},
			3: {"description": "Reduce all money you would pay to other players by $300. Lasts 3 rotations.", "rotations": 3, "amount": 300},
		},
	},
	"Fragile Goods": {
		"color": "orange",
		"icon": "res://Magopoly Assets/Magopoly Expansions/C 4 1 Fragile Goods.png",
		"kind": "ongoing",
		"levels": {
			1: {"description": "Whenever you pass Go, draw 1 spell card. Discard this when you lose money for any reason (including buying properties/houses or trading).", "count": 1, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Whenever you pass Go, draw 2 spell cards. Discard this when you lose money for any reason (including buying properties/houses or trading).", "count": 2, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Whenever you pass Go, draw 3 spell cards. Discard this when you lose money for any reason (including buying properties/houses or trading).", "count": 3, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Burn Bright": {
		"color": "red",
		"icon": "res://Magopoly Assets/Magopoly Expansions/C 5 1 Burn Bright .png",
		"kind": "ongoing",
		"levels": {
			1: {"description": "Gain $500. At the start of your turn, pay $20 to the bank. Lasts 5 rotations.", "amount": 500, "upkeep": 20, "rotations": 5, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Gain $500. At the start of your turn, pay $20 to the bank. Lasts 4 rotations.", "amount": 500, "upkeep": 20, "rotations": 4, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Gain $500. At the start of your turn, pay $20 to the bank. Lasts 3 rotations.", "amount": 500, "upkeep": 20, "rotations": 3, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	"Anti-Magic Law": {
		"color": "yellow",
		"icon": "res://Magopoly Assets/Magopoly Expansions/C 6 1 Anti-Magic Law.png",
		"kind": "ongoing",
		"levels": {
			1: {"description": "Choose an opponent. Whenever they cast a spell, counter it. Triggers 1 time.", "triggers": 1},
			2: {"description": "Choose an opponent. Whenever they cast a spell, counter it. Triggers 2 times.", "triggers": 2},
			3: {"description": "Choose an opponent. Whenever they cast a spell, counter it. Triggers 3 times.", "triggers": 3},
		},
	},
	# Charged at the start of each of the target's turns; its rotations count
	# the target's passes over Go.
	"Parasite": {
		"color": "green",
		"icon": "res://Magopoly Assets/Magopoly Expansions/C 7 1 Parasite.png",
		"kind": "ongoing",
		"levels": {
			1: {"description": "Choose an opponent. At the start of their turn, they pay you $20. Lasts 2 rotations.", "amount": 20, "rotations": 2, "timings": ["turn", "roll_response", "spell_response"]},
			2: {"description": "Choose an opponent. At the start of their turn, they pay you $20. Lasts 3 rotations.", "amount": 20, "rotations": 3, "timings": ["turn", "roll_response", "spell_response"]},
			3: {"description": "Choose an opponent. At the start of their turn, they pay you $20. Lasts 4 rotations.", "amount": 20, "rotations": 4, "timings": ["turn", "roll_response", "spell_response"]},
		},
	},
	# Slow. Its rotations count the target's passes over Go.
	"Lethargy": {
		"color": "ocean_blue",
		"icon": "res://Magopoly Assets/Magopoly Expansions/C 8 1 Lethargy.png",
		"kind": "ongoing",
		"levels": {
			1: {"description": "Choose an opponent. They get -1 to their rolls. Lasts 5 rotations.", "roll_penalty": 1, "rotations": 5},
			2: {"description": "Choose an opponent. They get -2 to their rolls. Lasts 5 rotations.", "roll_penalty": 2, "rotations": 5},
		},
	},

	# --- Expansion: Landmarks (D) --------------------------------------------
	# "kind": "landmark" -- always Slow (turn timing only). Placed on a
	# property space when it resolves and
	# stays there (out of the deck) until discarded. Buried Treasure, which
	# Treasure Map creates, is a token rather than a card -- see main.gd.
	"Landmine": {
		"color": "red",
		"icon": "res://Magopoly Assets/Magopoly Expansions/D 5 1 Landmine.png",
		"kind": "landmark",
		"levels": {
			1: {"description": "When an opponent lands on this property, discard this card and they pay you $200.", "amount": 200},
			2: {"description": "When an opponent lands on this property, discard this card and they pay you $400.", "amount": 400},
			3: {"description": "When an opponent lands on this property, discard this card and they pay you $600.", "amount": 600},
		},
	},
	# Played on an opponent's property; "that opponent" (the owner when it's
	# played, data "victim") landing there discards it.
	"Power Sink": {
		"color": "brown",
		"icon": "res://Magopoly Assets/Magopoly Expansions/D 1 1 Power Sink.png",
		"kind": "landmark",
		"levels": {
			1: {"description": "Play on a property owned by an opponent. When that opponent lands on this property, discard this card. This property's owner has -3 Attunement to this property's color.", "penalty": 3, "amount": 0},
			2: {"description": "Play on a property owned by an opponent. When that opponent lands on this property, discard this card. This property's owner has -3 Attunement to this property's color. You have +3 Attunement to this property's color.", "penalty": 3, "amount": 3},
		},
	},
	"Outland Settlements": {
		"color": "pink",
		"icon": "res://Magopoly Assets/Magopoly Expansions/D 3 1 Outland Settlements.png",
		"kind": "landmark",
		"levels": {
			1: {"description": "During your turn, you may buy houses on this property as though you owned the color set. When you do, move this landmark to the property you own with the fewest houses. Triggers 3 times.", "triggers": 3},
			2: {"description": "During your turn, you may buy houses on this property as though you owned the color set. When you do, move this landmark to the property you own with the fewest houses. Triggers 6 times.", "triggers": 6},
			3: {"description": "During your turn, you may buy houses on this property as though you owned the color set. When you do, move this landmark to the property you own with the fewest houses. Triggers 10 times.", "triggers": 10},
		},
	},
	"Treasure Map": {
		"color": "orange",
		"icon": "res://Magopoly Assets/Cards/D 4 1 Treasure Map.png",
		"levels": {
			1: {"description": "Create 1 Buried Treasure landmark on a random space. (When you land on it, discard it and gain $300.)", "count": 1},
			2: {"description": "Create 2 Buried Treasure landmarks on random spaces. (When you land on one, discard it and gain $300.)", "count": 2},
			3: {"description": "Create 3 Buried Treasure landmarks on random spaces. (When you land on one, discard it and gain $300.)", "count": 3},
		},
	},
	"Contested Battlefield": {
		"color": "sky_blue",
		"icon": "res://Magopoly Assets/Magopoly Expansions/D 2 1 Contested Battlefield.png",
		"kind": "landmark",
		"levels": {
			1: {"description": "Play this on a property without houses owned by an opponent. When played, gain that property. When this card is discarded, return it to its original owner. Discard this card after opponents land on this property 1 time.", "triggers": 1},
			2: {"description": "Play this on a property without houses owned by an opponent. When played, gain that property. When this card is discarded, return it to its original owner. Discard this card after opponents land on this property 2 times.", "triggers": 2},
			3: {"description": "Play this on a property without houses owned by an opponent. When played, gain that property. When this card is discarded, return it to its original owner. Discard this card after opponents land on this property 3 times.", "triggers": 3},
		},
	},
	"Toll Road": {
		"color": "yellow",
		"icon": "res://Magopoly Assets/Magopoly Expansions/D 6 1 Toll Road.png",
		"kind": "landmark",
		"levels": {
			1: {"description": "When an opponent passes this property, they pay you $20. Triggers 10 times.", "amount": 20, "triggers": 10},
			2: {"description": "When an opponent passes this property, they pay you $20. Triggers 20 times.", "amount": 20, "triggers": 20},
			3: {"description": "When an opponent passes this property, they pay you $20. Triggers 30 times.", "amount": 20, "triggers": 30},
		},
	},
	"Ensnaring Roots": {
		"color": "green",
		"icon": "res://Magopoly Assets/Cards/D 7 1 Ensnaring Roots.png",
		"kind": "landmark",
		"levels": {
			1: {"description": "When an opponent passes this property, discard this and subtract their remaining movement by 2 (to a minimum of 0).", "roll_penalty": 2},
			2: {"description": "When an opponent passes this property, discard this and subtract their remaining movement by 4 (to a minimum of 0).", "roll_penalty": 4},
			3: {"description": "When an opponent passes this property, discard this and subtract their remaining movement by 6 (to a minimum of 0).", "roll_penalty": 6},
		},
	},
	"Stabilized Portal": {
		"color": "ocean_blue",
		"icon": "res://Magopoly Assets/Magopoly Expansions/D 8 1 Stabilized Portal.png",
		"kind": "landmark",
		"levels": {
			1: {"description": "When played, name a property. When an opponent would land on this property, increase their roll so that they land on the named property instead. Triggers once.", "triggers": 1},
			2: {"description": "When played, name a property. When an opponent would land on this property, increase their roll so that they land on the named property instead. Triggers three times.", "triggers": 3},
		},
	},
}
