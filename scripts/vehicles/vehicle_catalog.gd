extends RefCounted

const Spec := preload("res://scripts/vehicles/vehicle_spec.gd")
# IDs are persisted by the replay system. Keep existing IDs stable when adding cars.
const SPECS := [
	preload("res://assets/vehicles/specs/lancia_delta.tres"),
	preload("res://assets/vehicles/specs/northline_coupe.tres"),
	preload("res://assets/vehicles/specs/mitsubara_lancerra.tres"),
	preload("res://assets/vehicles/specs/forde_escora.tres"),
]


static func has_vehicle(id: int) -> bool:
	for spec: Spec in SPECS:
		if spec.id == id:
			return true
	return false


static func create_spec(id: int) -> Spec:
	for spec: Spec in SPECS:
		if spec.id == id:
			return spec.duplicate(true) as Spec
	return null


static func next_vehicle(id: int) -> int:
	for index in SPECS.size():
		if SPECS[index].id == id:
			return SPECS[(index + 1) % SPECS.size()].id
	return SPECS[0].id
