extends RefCounted

const Catalog := preload("res://scripts/vehicles/vehicle_catalog.gd")
const LIMIT := 10
const MAX_NAME_LENGTH := 24
const MAX_CHECKPOINTS := 4

var path: String
var _tables: Dictionary = {}


func _init(file_path: String) -> void:
	path = file_path
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return
	for section in config.get_sections():
		var saved: Variant = config.get_value(section, "results", [])
		var rows: Array[Dictionary] = []
		if saved is Array:
			for row in saved:
				if _valid(row):
					row.car = Catalog.record_vehicle_name(row.car)
					rows.insert(_rank(rows, row), row)
		rows.resize(mini(rows.size(), LIMIT))
		_tables[section] = rows


static func clean_name(value: String) -> String:
	var cleaned := ""
	for character in value:
		if character.unicode_at(0) >= 32 and character.unicode_at(0) != 127:
			cleaned += character
	return cleaned.strip_edges().left(MAX_NAME_LENGTH).strip_edges()


func results(stage_id: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if _tables.has(stage_id):
		rows.assign(_tables[stage_id])
	return rows


func submit(stage_id: String, result: Dictionary) -> int:
	# Append behind equal existing scores, keeping their established order.
	var rows := results(stage_id)
	var rank := _rank(rows, result)
	if rank >= LIMIT:
		return -1
	var row := result.duplicate()
	row.car = Catalog.record_vehicle_name(row.car)
	rows.insert(rank, row)
	rows.resize(mini(rows.size(), LIMIT))
	_tables[stage_id] = rows
	_save()
	return rank


func _save() -> void:
	var config := ConfigFile.new()
	for stage_id in _tables:
		config.set_value(stage_id, "results", _tables[stage_id])
	var temporary_path := "%s.%d.tmp" % [path, OS.get_process_id()]
	var status := config.save(temporary_path)
	if status == OK:
		status = DirAccess.rename_absolute(temporary_path, path)
	if status != OK:
		if FileAccess.file_exists(temporary_path):
			DirAccess.remove_absolute(temporary_path)
		push_warning("Could not save arcade results: " + error_string(status))


static func _rank(rows: Array[Dictionary], result: Dictionary) -> int:
	for index in rows.size():
		if _better(result, rows[index]):
			return index
	return rows.size()


static func _better(a: Dictionary, b: Dictionary) -> bool:
	if a.distance != b.distance:
		return a.distance > b.distance
	if a.checkpoints != b.checkpoints:
		return a.checkpoints > b.checkpoints
	return a.remaining_ms > b.remaining_ms


static func _valid(row: Variant) -> bool:
	return row is Dictionary \
		and row.get("name") is String and row.get("car") is String and row.get("date") is String \
		and row.get("distance") is int and row.distance >= 0 \
		and row.get("checkpoints") is int and row.checkpoints >= 0 and row.checkpoints <= MAX_CHECKPOINTS \
		and row.get("remaining_ms") is int and row.remaining_ms >= 0
