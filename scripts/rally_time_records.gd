extends RefCounted

const Ghost := preload("res://scripts/rally_ghost.gd")
const Catalog := preload("res://scripts/vehicles/vehicle_catalog.gd")
const LIMIT := 10


static func best_time(record: ConfigFile, section: String) -> float:
	var value: Variant = record.get_value(section, "best_seconds", 0.0)
	return maxf(0.0, float(value)) if _is_number(value) else 0.0


static func results(record: ConfigFile, section: String, seconds: float, replay: Dictionary, gate_count: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var saved: Variant = record.get_value(section, "time_results", [])
	if saved is Array:
		for entry in saved:
			if entry is Dictionary and _is_number(entry.get("time")) and float(entry.time) > 0.0:
				var row := _clean_row(entry, gate_count)
				rows.insert(_rank(rows, row.time), row)
	# Preserve legacy scalar records, including a historic record faster than the
	# first recorded ghost. The absent metadata is deliberately left empty.
	if seconds > 0.0 and not _contains_time(rows, seconds):
		rows.insert(_rank(rows, seconds), _legacy_row(seconds))
	if not replay.is_empty():
		var replay_time: float = replay.seconds
		var found := false
		for row in rows:
			if absf(row.time - replay_time) < 0.001:
				found = true
				if (row.splits as PackedFloat32Array).is_empty():
					row.splits = replay.splits.duplicate()
				if String(row.car).is_empty():
					row.car = Catalog.create_spec(replay.vehicle).display_name
				break
		if not found:
			var row := _legacy_row(replay_time)
			row.car = Catalog.create_spec(replay.vehicle).display_name
			row.splits = replay.splits.duplicate()
			rows.insert(_rank(rows, replay_time), row)
	rows.resize(mini(rows.size(), LIMIT))
	return rows


static func submit(rows: Array[Dictionary], result: Dictionary) -> int:
	var rank := _rank(rows, result.time)
	if rank >= LIMIT:
		return -1
	var row := result.duplicate()
	row.car = Catalog.record_vehicle_name(row.get("car", ""))
	rows.insert(rank, row)
	rows.resize(mini(rows.size(), LIMIT))
	return rank


static func _clean_row(entry: Dictionary, gate_count: int) -> Dictionary:
	var row := _legacy_row(float(entry.time))
	for key in ["name", "car", "date"]:
		if entry.get(key) is String:
			row[key] = entry[key]
	row.car = Catalog.record_vehicle_name(row.car)
	if _is_number(entry.get("penalty")) and entry.penalty >= 0.0:
		row.penalty = float(entry.penalty)
	var splits: Variant = entry.get("splits")
	if splits is PackedFloat32Array and Ghost._valid_splits(splits, row.time, gate_count):
		row.splits = splits.duplicate()
	return row


static func _legacy_row(seconds: float) -> Dictionary:
	return {"name": "", "car": "", "date": "", "time": seconds, "penalty": -1.0, "splits": PackedFloat32Array()}


static func _contains_time(rows: Array[Dictionary], seconds: float) -> bool:
	for row in rows:
		if absf(row.time - seconds) < 0.001:
			return true
	return false


static func _rank(rows: Array[Dictionary], seconds: float) -> int:
	for index in rows.size():
		if seconds < rows[index].time:
			return index
	return rows.size()


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))
