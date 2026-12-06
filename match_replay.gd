extends RefCounted

const KEYS = ["up","down","left","right","attack","jump","dash","skill","super","assist","assist_alt","assist_sword"]
const RULES_VERSION = 12
const PATH = "user://last_replay_v5.json"
const LEGACY_PATH = "user://last_replay.json"
const MAX_FRAMES = 60 * 60 * 30
const MAX_BYTES = MAX_FRAMES * 10
const INPUT_MASK = 0xFFF

var frames: Array = []
var step := 0
var cursor := 0
var previous := [0, 0]
var next_step := 0

static func mask(keys: Dictionary) -> int:
	var result := 0
	for i in KEYS.size():
		if keys.get(KEYS[i], false):result |= 1 << i
	return result

static func keys(bits: int) -> Dictionary:
	var result := {}
	for i in KEYS.size():
		if bits & (1 << i):result[KEYS[i]] = true
	return result

func reset(next_frames: Array = []):
	frames = next_frames
	step = 0
	cursor = 0
	previous = [0, 0]
	next_step = int(frames[0][0]) if not frames.is_empty() else -1

func record(held: Array, taps: Array):
	var down := [mask(held[0]), mask(held[1])]
	var pressed := [mask(taps[0]), mask(taps[1])]
	if down != previous or pressed != [0, 0]:
		frames.append([step - cursor, down[0], pressed[0], down[1], pressed[1]])
		previous = down
		cursor = step
	step += 1

func consume() -> Array:
	var pressed := [0, 0]
	if step == next_step:
		var event = frames[cursor]
		previous = [int(event[1]), int(event[3])]
		pressed = [int(event[2]), int(event[4])]
		cursor += 1
		next_step = next_step + int(frames[cursor][0]) if cursor < frames.size() else -1
	step += 1
	return [[keys(previous[0]), keys(previous[1])], [keys(pressed[0]), keys(pressed[1])]]

func packet(config: Array) -> Array:
	var bytes := PackedByteArray()
	for event in frames:
		var delta := int(event[0])
		while delta >= 128:
			bytes.append((delta & 127) | 128)
			delta >>= 7
		bytes.append(delta)
		for i in range(1, 5):
			var bits := int(event[i])
			bytes.append(bits & 255)
			bytes.append(bits >> 8)
	return [config, step, Marshalls.raw_to_base64(bytes.compress(FileAccess.COMPRESSION_DEFLATE)) if not bytes.is_empty() else ""]

static func numeric(value: Variant) -> bool:
	return value is int or value is float

static func decode(packet_data: Array) -> Variant:
	if packet_data.size() != 3 or not packet_data[0] is Array or not numeric(packet_data[1]) or not packet_data[2] is String:return null
	var limit := int(packet_data[1])
	if limit < 1 or limit > MAX_FRAMES or packet_data[2].length() > MAX_BYTES:return null
	var bytes := PackedByteArray()
	if not packet_data[2].is_empty():
		bytes = Marshalls.base64_to_raw(packet_data[2]).decompress_dynamic(MAX_BYTES, FileAccess.COMPRESSION_DEFLATE)
		if bytes.is_empty():return null
	var offset := 0
	var total := 0
	var events := []
	while offset < bytes.size():
		var delta := 0
		var shift := 0
		while true:
			if offset >= bytes.size() or shift > 21:return null
			var byte := int(bytes[offset])
			offset += 1
			delta |= (byte & 127) << shift
			if byte < 128:break
			shift += 7
		if offset + 8 > bytes.size() or (delta == 0 and not events.is_empty()):return null
		total += delta
		if total >= limit:return null
		var event := [delta]
		for i in 4:
			var bits := int(bytes[offset]) | (int(bytes[offset+1]) << 8)
			if bits > INPUT_MASK:return null
			event.append(bits)
			offset += 2
		events.append(event)
	return events

static func save(data: Dictionary) -> bool:
	var file := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	if file == null:return false
	file.store_string(JSON.stringify(data))
	var status := file.get_error()
	file.close()
	if status != OK:return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(PATH + ".tmp"), ProjectSettings.globalize_path(PATH)) == OK

static func load_last() -> Dictionary:
	var path := PATH if FileAccess.file_exists(PATH) else LEGACY_PATH
	if not FileAccess.file_exists(path):return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:return {}
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary or not numeric(data.get("seed")) or not numeric(data.get("stage")):return {}
	for key in ["chosen","supports","frames"]:
		if not data.get(key) is Array:return {}
	var crew = data.chosen
	var assists = data.supports
	if crew.size() != 2 or assists.size() != 2:return {}
	for side in 2:
		if not numeric(crew[side]) or not numeric(assists[side]):return {}
		if int(crew[side]) not in [0,1] or int(assists[side]) not in [0,1,2]:return {}
	var stage := int(data.get("stage",-1))
	var cfg = data.frames[0] if data.frames.size() == 3 else []
	if stage not in [0,1] or not cfg is Array or cfg.size() != 7 or not cfg.all(func(value):return numeric(value)):return {}
	if int(cfg[0]) != 1:return {}
	if int(cfg[1]) < 50 or int(cfg[1]) > 200 or int(cfg[2]) < 1 or int(cfg[2]) > 180 or int(cfg[3]) < 0 or int(cfg[3]) > 300:return {}
	if int(cfg[4]) not in [1,2] or int(cfg[5]) not in [0,1] or int(cfg[6]) not in [0,1,2,3,4,5]:return {}
	var rules = data.get("rules_version",2)
	if not numeric(rules) or float(rules)!=int(rules) or int(rules)<2:return {}
	if decode(data.frames) == null:return {}
	data["rules_version"]=int(rules)
	return data
