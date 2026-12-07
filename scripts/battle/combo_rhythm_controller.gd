class_name ComboRhythmController
extends RefCounted
# Buffer a normal input before the fixed contact or whiff commit tick.

const NORMAL_CHAIN := ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6"]
const FORMS := ["fy", "fy2", "lg", "lg2", "lg3"]
const BUFFER_LEAD := 3
const BUFFER_FLOOR := 3
const COMMIT_OFFSET_HIT := 11
const COMMIT_FLOOR_HIT := 21
const WHIFF_DELAY := 5
const NORMAL_BEATS := [21, 23, 25, 27, 30, 36]
const NORMAL_STEPS := [22.0, 26.0, 30.0, 36.0, 44.0, 56.0]
const NORMAL_HIT_FRAMES := [10, 11, 12, 13, 14, 16]
const NORMAL_FRAMES := [30, 32, 34, 36, 40, 48]
const SPECIAL_CANCEL_OFFSET := 2
const DEFAULT_FRAMES := 24
const MAX_HISTORY := 12

var _states: Dictionary = {}

func reset(fighter_id: String = "") -> void:
	if fighter_id == "":
		_states.clear()
	else:
		_states.erase(fighter_id)

func on_normal_start(fighter_id: String, slot: String, move_data: Dictionary, hit_frame: int) -> void:
	var frames := int(move_data.get("frames", DEFAULT_FRAMES))
	var prev: Dictionary = _states.get(fighter_id, {})
	var index := NORMAL_CHAIN.find(slot)
	var chained: bool = index > 0 and str(prev.get("slot", "")) == NORMAL_CHAIN[index - 1] and bool(prev.get("committed", false))
	var intervals: Array = (prev.get("beat_intervals", []) as Array).duplicate() if chained else []
	var total := int(prev.get("combo_ticks", 0)) if chained else 0
	var floor_tick: int = maxi(COMMIT_FLOOR_HIT, hit_frame + COMMIT_OFFSET_HIT)
	var default_beat: int = maxi(floor_tick, int(NORMAL_BEATS[index])) if index >= 0 else floor_tick
	var commit: int = maxi(floor_tick, int(move_data.get("min_chain_commit_tick", default_beat)))
	_states[fighter_id] = {
		"slot": slot,
		"slot_index": index,
		"form": str(move_data.get("profile", move_data.get("form", ""))),
		"frames": frames,
		"hit_frame": hit_frame,
		"buffer_start": maxi(BUFFER_FLOOR, hit_frame - BUFFER_LEAD),
		"min_commit_hit": mini(frames, commit),
		"min_commit_whiff": mini(frames, commit + WHIFF_DELAY),
		"special_cancel_tick": hit_frame + SPECIAL_CANCEL_OFFSET,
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
	if bool(st.committed) or elapsed < int(st.buffer_start) or elapsed > int(st.frames) or int(st.slot_index) >= NORMAL_CHAIN.size() - 1:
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
	if queued == "" or elapsed < commit_tick(fighter_id, contact):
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

func next_normal_slot(slot: String) -> String:
	var index := NORMAL_CHAIN.find(slot)
	return NORMAL_CHAIN[index + 1] if index >= 0 and index < NORMAL_CHAIN.size() - 1 else ""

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
