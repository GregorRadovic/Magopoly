extends AiSpells

# Stands in for the Computer-player strategy during spell tests. Every prompt
# a spell raises (main.gd routes them here once the asked seat is_ai) is
# RECORDED -- that's how the tests see what a spell lets you target -- and
# then answered from a scripted queue, falling back to "take the first
# option offered" so each spell runs its most ordinary path.

# Each recorded prompt: {"seat", "kind", "text", "options": [String], "answer": String}.
var prompts: Array = []
# kind -> Array of answers to use, in order, before falling back to defaults
# (same value formats as AiSpells plans: int index / space, bool, or a
# String matched against an entry's name).
var scripted: Dictionary = {}
# Follow-up events (a roll, a turn start): decline buys / shop offers unless
# the scenario scripted otherwise, so only the effect under test shows up.
var decline_by_default: bool = false
# Safety valve for multi-pick spells: past this many prompts in one case,
# every prompt is cancelled / skipped / declined.
const MAX_PROMPTS: int = 24


func _init(m) -> void:
	super(m)


func reset() -> void:
	prompts = []
	scripted = {}
	decline_by_default = false


# Test runs never let the bots pause and react on their own.
func consider_reactions() -> void:
	pass


func answer(q: Dictionary) -> Variant:
	var kind: String = q.get("kind", "")
	var rec: Dictionary = {
		"seat": int(q.get("seat", -1)),
		"kind": kind,
		"text": str(q.get("text", "")),
		"options": _option_names(q),
	}
	var value: Variant = _choose(q)
	rec["answer"] = _describe_answer(q, value)
	prompts.append(rec)
	return value


func _choose(q: Dictionary) -> Variant:
	var kind: String = q.get("kind", "")
	if prompts.size() >= MAX_PROMPTS:
		return _cancel_value(q)
	var queue: Array = scripted.get(kind, [])
	while not queue.is_empty():
		var v = queue.pop_front()
		if typeof(v) == TYPE_STRING and v == "<cancel>":
			return _cancel_value(q)
		if typeof(v) == TYPE_STRING and kind == "board":
			for sp in q.get("spaces", []):
				if main._property_name(int(sp)).to_lower() == str(v).to_lower():
					return int(sp)
			continue
		if _answer_valid(q, v):
			return _answer_value(q, v)
	if decline_by_default and kind in ["confirm", "card", "pick", "board"]:
		return _cancel_value(q)
	match kind:
		"confirm":
			return true
		"pick", "card":
			var skip: int = int(q.get("skip_index", -2))
			for e in q.get("entries", []):
				var idx: int = int(e.get("index", -1))
				if idx != skip and idx >= 0:
					return idx
			return _cancel_value(q)
		"board":
			var spaces: Array = q.get("spaces", [])
			return int(spaces[0]) if not spaces.is_empty() else -1
		"die":
			var only: int = int(q.get("only", 0))
			return only if only != 0 else 1
		"face":
			return 6
	return -1


func _cancel_value(q: Dictionary) -> Variant:
	match q.get("kind", ""):
		"confirm":
			return false
		"card":
			return int(q.get("skip_index", -2)) if not q.get("mandatory", false) else int(q.get("entries", [{}])[0].get("index", -1))
		"pick":
			if q.get("mandatory", false) and not q.get("entries", []).is_empty():
				return int(q["entries"][0].get("index", -1))
			return -1
		"board":
			if not q.get("cancellable", true) and not q.get("spaces", []).is_empty():
				return int(q["spaces"][0])
			return -1
		"die":
			return 0 if q.get("cancellable", false) else 1
		"face":
			return 6
	return -1


func _option_names(q: Dictionary) -> Array:
	var out: Array = []
	match q.get("kind", ""):
		"pick", "card":
			for e in q.get("entries", []):
				out.append(str(e.get("name", e.get("spell_name", "#%s" % str(e.get("index", "?"))))))
		"board":
			for s in q.get("spaces", []):
				out.append(main._property_name(int(s)))
		"die":
			var only: int = int(q.get("only", 0))
			out = ["die %d" % only] if only != 0 else ["die 1", "die 2"]
			if q.get("cancellable", false):
				out.append("(cancel)")
		"face":
			out = ["1", "2", "3", "4", "5", "6"]
		"confirm":
			out = ["yes", "no"]
	return out


func _describe_answer(q: Dictionary, value: Variant) -> String:
	match q.get("kind", ""):
		"confirm":
			return "yes" if bool(value) else "no"
		"pick", "card":
			for e in q.get("entries", []):
				if int(e.get("index", -999)) == int(value):
					return str(e.get("name", e.get("spell_name", "#%d" % int(value))))
			return "(cancel/skip)"
		"board":
			return main._property_name(int(value)) if int(value) >= 0 else "(cancel)"
		"die":
			return "die %d" % int(value) if int(value) != 0 else "(cancel)"
		"face":
			return str(value)
	return str(value)
