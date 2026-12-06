class_name ComboRhythmController
extends RefCounted
## BVN Fixed-Beat 6-Hit Normal Rhythm Machine (`combo_rhythm_controller.gd`) — Stage 5C Issue A
## Decouples the Input Pre-Buffer from the Earliest Chain Commit Tick:
##   - `buffer_start = maxi(3, hit_frame - 2)`: from here on, pressing `J` only stores `queued_slot`.
##   - `min_commit_hit = clampi(hit_frame + 8, 13, frames - 3)` (contact) /
##     `min_commit_whiff = clampi(hit_frame + 10, 15, frames - 1)` (whiff).
##   - `try_consume_chain` returns `""` until `elapsed` reaches the fixed beat tick, then hands back
##     `砍N+1` exactly once. Mashing `J` at 60Hz or tapping at 4Hz yields the identical cadence:
##     every swing plays full windup + hitstop + link (`15..18` ticks/beat, `>= 84` ticks for 6 hits).
##   - Special / Super / Dash / Jump cancels stay open at `hit_frame + 2` on hit (`special_cancel_open`).
## Shared by all 5 forms (`fy`, `fy2`, `lg`, `lg2`, `lg3`) over `砍1 -> 砍2 -> 砍3 -> 砍4 -> 砍5 -> 砍6`.

const NORMAL_CHAIN := ["砍1", "砍2", "砍3", "砍4", "砍5", "砍6"]
const FORMS := ["fy", "fy2", "lg", "lg2", "lg3"]
const BUFFER_LEAD := 2
const BUFFER_FLOOR := 3
const COMMIT_OFFSET_HIT := 8
const COMMIT_OFFSET_WHIFF := 10
const COMMIT_FLOOR_HIT := 13
const COMMIT_FLOOR_WHIFF := 15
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
	_states[fighter_id] = {
		"slot": slot,
		"slot_index": index,
		"form": str(move_data.get("profile", move_data.get("form", ""))),
		"frames": frames,
		"hit_frame": hit_frame,
		"buffer_start": maxi(BUFFER_FLOOR, hit_frame - BUFFER_LEAD),
		"min_commit_hit": mini(frames, hit_frame + COMMIT_OFFSET_HIT),
		"min_commit_whiff": mini(frames, hit_frame + COMMIT_OFFSET_WHIFF),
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
		return COMMIT_FLOOR_WHIFF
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

func _beat_clamp(value: int, lo: int, hi: int) -> int:
	return maxi(1, hi) if hi < lo else clampi(value, lo, hi)

func _reduce(values: Array, want_min: bool) -> int:
	if values.is_empty():
		return 0
	var out := int(values[0])
	for v in values:
		out = mini(out, int(v)) if want_min else maxi(out, int(v))
	return out
