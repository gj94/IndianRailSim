extends RefCounted
## A prepared day's saved states on disk (docs/small-day.md): service starts and
## five-minute times, in either of two forms. The first is Godot's compressed file
## (FileAccess.open_compressed + store_var), as the day-making tools write it: packed in
## 4 KB pieces, so what repeats from one train to the next is stored again each time. The
## second is packed whole, less than half the size:
##   "TGSTATE1", the unpacked size (64-bit), then one Zstandard frame of var_to_bytes(state).
## tools/pack-day.mjs turns a day of the first form into the second. Players' saves are not
## in either form (persistence/save_store.gd).
const MAGIC := "TGSTATE1"
const MAX_BYTES := preload("res://persistence/save_store.gd").MAX_BYTES

## {ok, reason, data}. The caller has checked the file's checksum.
static func read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return _error("The state could not be opened.")
	if file.get_buffer(MAGIC.length()) != MAGIC.to_ascii_buffer():
		file.close()
		file = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		if file == null or file.get_length() > MAX_BYTES: return _error("The state could not be read.")
		var plain = file.get_var(false)
		file.close()
		return _checked(plain)
	var size := file.get_64()
	if size <= 0 or size > MAX_BYTES: return _error("The state is too large.")
	var bytes := file.get_buffer(file.get_length() - file.get_position())
	file.close()
	# Assigned over itself, so the packed bytes are let go before the state is built.
	bytes = bytes.decompress(size, FileAccess.COMPRESSION_ZSTD)
	if bytes.size() != size: return _error("The state is damaged.")
	return _checked(bytes_to_var(bytes)) # objects are never decoded

## Trains whose service is over and which nothing starts again (sim/service_lifecycle.gd,
## sim/boundary_services.gd): in depot storage, or gone beyond the map.
const FINISHED := ["stored", "exited"]

## `state` with its finished trains' passenger records cut to what is still read of them.
## Dropped: who sits in which seat, and the door-by-door events of the last call; by the
## evening they are most of a state. Kept: every total (aboard, boarded, alighted: the
## progress card), the coaches' list, and the rest of the record (call, phase, doors, side).
## Seats are read only of a train that is running: by its doors (sim/passenger_service.gd),
## the drawn riders and faces, the coach list and walking through a coach. An empty list
## counts as "no seats" there. Not for a train that has ended but is still on its way to
## the depot: it is drawn. `state` itself is not changed.
static func reduce(state: Dictionary) -> Dictionary:
	var result := state.duplicate()
	result.trains = state.trains.map(func(t): return _without_seats(t) if t.lifecycle in FINISHED and not t.passengers.is_empty() else t)
	return result

static func _without_seats(train: Dictionary) -> Dictionary:
	var result := train.duplicate()
	var p: Dictionary = train.passengers.duplicate()
	p.events = []
	if p.has("left"): p.left = []
	p.cars = p.cars.map(func(c):
		var car: Dictionary = c.duplicate()
		car.seats = []; car.ids = []
		return car)
	result.passengers = p
	return result

static func pack(state: Dictionary) -> PackedByteArray:
	var bytes := var_to_bytes(state)
	var result := MAGIC.to_ascii_buffer()
	result.resize(MAGIC.length() + 8)
	result.encode_s64(MAGIC.length(), bytes.size())
	result.append_array(bytes.compress(FileAccess.COMPRESSION_ZSTD))
	return result

static func write(path: String, state: Dictionary) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	file.store_buffer(pack(state))
	var result := file.get_error()
	file.close()
	return result

static func _checked(data) -> Dictionary:
	return {ok = true, reason = "", data = data} if data is Dictionary else _error("The state is damaged.")

static func _error(reason: String) -> Dictionary:
	return {ok = false, reason = reason, data = {}}
