class_name ComboRhythmController
extends RefCounted
# Buffer a normal input before the fixed contact or whiff commit tick.

const NORMAL_CHAIN := ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6"]
const FORMS := ["fy", "fy2", "lg", "lg2", "lg3"]
const BUFFER_LEAD := 10
const COMMIT_OFFSET_HIT := 9
const COMMIT_FLOOR_HIT := 15
const WHIFF_DELAY := 4
const NORMAL_BEATS := [15, 15, 16, 17, 18, 26]
const NORMAL_STEPS := [16.0, 18.0, 20.0, 22.0, 26.0, 36.0]
const NORMAL_HIT_FRAMES := [6, 6, 7, 8, 9, 12]
const NORMAL_FRAMES := [22, 23, 24, 26, 28, 36]
const SPECIAL_CANCEL_OFFSET := 2
const DEFAULT_FRAMES := 24
const MAX_HISTORY := 12

var _states: Dictionary = {}
var _chains: Dictionary = {}

func set_normal_chain(fighter_id: String, chain: Array) -> void:
	if fighter_id == "" or chain.is_empty():
		return
	var normalized: Array = []
	for slot in chain:
		var s := str(slot)
		if s != "":
			normalized.append(s)
	if not normalized.is_empty():
		_chains[fighter_id] = normalized

func get_normal_chain(fighter_id: String = "") -> Array:
	if fighter_id != "" and _chains.has(fighter_id):
		return _chains[fighter_id]
	return NORMAL_CHAIN

func reset(fighter_id: String = "") -> void:
	if fighter_id == "":
		_states.clear()
		_chains.clear()
	else:
		_states.erase(fighter_id)

static func last_spawn_tick(move_data: Dictionary) -> int:
	var last := 0
	for tick in move_data.get("spawn_ticks", []):
		last = maxi(last, int(tick))
	return last

func on_normal_start(fighter_id: String, slot: String, move_data: Dictionary, hit_frame: int, chain_override: Array = []) -> void:
	var frames := int(move_data.get("frames", DEFAULT_FRAMES))
	var prev: Dictionary = _states.get(fighter_id, {})
	var chain: Array = chain_override if not chain_override.is_empty() else (
		move_data.get("normal_chain", []) if move_data.get("normal_chain") is Array and not (move_data.get("normal_chain") as Array).is_empty()
		else get_normal_chain(fighter_id)
	)
	if not chain_override.is_empty():
		set_normal_chain(fighter_id, chain_override)
	var index := chain.find(slot)
	var chained: bool = index > 0 and str(prev.get("slot", "")) == str(chain[index - 1]) and bool(prev.get("committed", false))
	var intervals: Array = (prev.get("beat_intervals", []) as Array).duplicate() if chained else []
	var total := int(prev.get("combo_ticks", 0)) if chained else 0
	var floor_tick: int = maxi(COMMIT_FLOOR_HIT, hit_frame + COMMIT_OFFSET_HIT)
	var default_beat: int = maxi(floor_tick, int(NORMAL_BEATS[index])) if (index >= 0 and index < NORMAL_BEATS.size()) else floor_tick
	var last_spawn := last_spawn_tick(move_data)
	# The landed strike gets a contact frame, and every authored projectile still spawns before a cancel.
	# Keep the authored BVN 117t beat as a hard floor: contact may commit early, but never faster than
	# min_chain_commit_tick, so 60Hz and 4Hz mashing stay on the same authored beat.
	var min_commit := int(move_data.get("min_chain_commit_tick", default_beat))
	var hit_commit := maxi(maxi(hit_frame + 1, last_spawn + 1), min_commit)
	var whiff_commit := maxi(hit_commit, min_commit) + WHIFF_DELAY
	_states[fighter_id] = {
		"slot": slot,
		"slot_index": index,
		"chain": chain.duplicate(),
		"chain_max": chain.size(),
		"form": str(move_data.get("profile", move_data.get("form", ""))),
		"frames": frames,
		"hit_frame": hit_frame,
		"buffer_start": maxi(0, hit_frame - BUFFER_LEAD),
		"min_commit_hit": mini(frames, hit_commit),
		"min_commit_whiff": mini(frames, whiff_commit),
		"special_cancel_tick": maxi(hit_frame + SPECIAL_CANCEL_OFFSET, last_spawn + 1),
		"queued_slot": "",
		"queued_at": -1,
		"buffered_presses": 0,
		"rejected_presses": 0,
		"committed": false,
		"commit_elapsed": -1,
		"contact": false,
		"chain_length": (int(prev.get("chain_length", 0)) + 1) if chained else 1,
		"beat_intervals": intervals,
		"combo_ticks": total,
	}

func buffer_normal_input(fighter_id: String, elapsed: int, next_slot: String) -> bool:
	if not _states.has(fighter_id) or next_slot == "":
		return false
	var st: Dictionary = _states[fighter_id]
	var chain_max: int = int(st.get("chain_max", NORMAL_CHAIN.size()))
	if bool(st.committed) or elapsed < int(st.buffer_start) or elapsed > int(st.frames) or int(st.slot_index) < 0 or int(st.slot_index) >= chain_max - 1:
		st.rejected_presses = int(st.rejected_presses) + 1
		return false
	st.buffered_presses = int(st.buffered_presses) + 1
	if str(st.queued_slot) == "":
		st.queued_slot = next_slot
		st.queued_at = elapsed
	return true

func try_consume_chain(fighter_id: String, elapsed: int, contact: bool) -> String:
	if not _states.has(fighter_id):
		return ""
	var st: Dictionary = _states[fighter_id]
	if contact:
		st.contact = true
	var queued := str(st.queued_slot)
	if queued == "" or elapsed < maxi(int(st.queued_at), commit_tick(fighter_id, contact)):
		return ""
	st.queued_slot = ""
	st.committed = true
	st.commit_elapsed = elapsed
	var intervals: Array = st.beat_intervals
	intervals.append(elapsed)
	while intervals.size() > MAX_HISTORY:
		intervals.pop_front()
	st.combo_ticks = int(st.combo_ticks) + elapsed
	return queued

func commit_tick(fighter_id: String, contact: bool) -> int:
	var st: Dictionary = _states.get(fighter_id, {})
	if st.is_empty():
		return COMMIT_FLOOR_HIT + WHIFF_DELAY
	return int(st.min_commit_hit if (contact or bool(st.contact)) else st.min_commit_whiff)

func special_cancel_open(fighter_id: String, elapsed: int, contact: bool) -> bool:
	var st: Dictionary = _states.get(fighter_id, {})
	return not st.is_empty() and contact and elapsed >= int(st.special_cancel_tick)

func has_queued(fighter_id: String) -> bool:
	return str((_states.get(fighter_id, {}) as Dictionary).get("queued_slot", "")) != ""

## Read-only visual intensity curve [0.0..1.0] across the active normal chain (for VFX/ghost escalation).
func get_combo_intensity(fighter_id: String) -> float:
	var st: Dictionary = _states.get(fighter_id, {})
	if st.is_empty():
		return 0.0
	var chain: Array = get_normal_chain(fighter_id)
	var denom := maxf(1.0, float(chain.size() - 1))
	var base := clampf(float(int(st.get("slot_index", 0))) / denom, 0.0, 1.0)
	var bonus := 0.12 if bool(st.get("contact", false)) else 0.0
	return clampf(base + bonus, 0.0, 1.0)

func next_normal_slot(slot: String, fighter_id: String = "") -> String:
	var chain: Array = get_normal_chain(fighter_id)
	var index := chain.find(slot)
	return str(chain[index + 1]) if index >= 0 and index < chain.size() - 1 else ""

## Called when the current normal ends without chaining (full recovery played, hit, or cancelled).
func on_normal_end(fighter_id: String, elapsed: int) -> void:
	if not _states.has(fighter_id):
		return
	var st: Dictionary = _states[fighter_id]
	if bool(st.committed):
		return
	st.queued_slot = ""
	st.committed = false
	st.commit_elapsed = elapsed
	st.combo_ticks = int(st.combo_ticks) + elapsed
	(st.beat_intervals as Array).append(elapsed)

func get_beat_metrics(fighter_id: String) -> Dictionary:
	var st: Dictionary = _states.get(fighter_id, {})
	if st.is_empty():
		return {"active": false, "slot": "", "queued_slot": "", "queued": false, "beat_intervals": [], "last_beat": 0, "combo_ticks": 0, "chain_length": 0}
	var intervals: Array = st.beat_intervals
	return {
		"active": true,
		"slot": st.slot,
		"slot_index": st.slot_index,
		"form": st.form,
		"frames": st.frames,
		"hit_frame": st.hit_frame,
		"buffer_start": st.buffer_start,
		"min_commit_hit": st.min_commit_hit,
		"min_commit_whiff": st.min_commit_whiff,
		"special_cancel_tick": st.special_cancel_tick,
		"queued_slot": st.queued_slot,
		"queued": str(st.queued_slot) != "",
		"queued_at": st.queued_at,
		"buffered_presses": st.buffered_presses,
		"rejected_presses": st.rejected_presses,
		"contact": st.contact,
		"committed": st.committed,
		"commit_elapsed": st.commit_elapsed,
		"chain_length": st.chain_length,
		"beat_intervals": intervals.duplicate(),
		"last_beat": int(intervals.back()) if not intervals.is_empty() else 0,
		"min_beat": _reduce(intervals, true),
		"max_beat": _reduce(intervals, false),
		"combo_ticks": st.combo_ticks,
	}

func _reduce(values: Array, want_min: bool) -> int:
	if values.is_empty():
		return 0
	var out := int(values[0])
	for v in values:
		out = mini(out, int(v)) if want_min else maxi(out, int(v))
	return out
