extends RefCounted

const Spec := preload("res://scripts/vehicles/vehicle_spec.gd")
# IDs are persisted by the replay system. Keep existing IDs stable when adding cars.
const SPECS := [
	preload("res://assets/vehicles/specs/northline_r04.tres"),
	preload("res://assets/vehicles/specs/northline_coupe.tres"),
	preload("res://assets/vehicles/specs/northline_s03.tres"),
	preload("res://assets/vehicles/specs/northline_h05.tres"),
]
# Older record files store display text rather than a vehicle ID. Keep the
# historical aliases as hashes so former branding is absent from the game.
const LEGACY_NAME_IDS := {
	"76efbfee6f491958ba9186e0a30ce0bf064f50a0e232f72197cffd9f5a63993a": 0,
	"54f42f9fc46a0bf9b4db33adfeb635bf15931e10aca3b5b9d4fee7f3f031f78a": 0,
	"4179d96486cceed48facbbc079f94bf9b7f38d05ba74045368acb5242434c3bc": 0,
	"6531346e42c0fd063475bf79c67e43f06cd0f3ff22ce58dad4eea145bf90df8b": 0,
	"563d34217054f5df2956d35053a2f651d9d83a03de47d8dbf528cd50aa835b98": 3,
	"dc5a8bec44f624458d09b09413abe6049cb3f7df3c8c2dd8d2d65f89ed991235": 3,
	"661f57f5bb6d610a31e0e691dccc27d174c7b5225a9a9bebf3f97092c2e7266c": 3,
	"75f983e5aabfdb85303cb41570bb098e017edb56c8e1d02c5342f0760f3e15f4": 5,
	"209835feebccac83e433e8fcd739d10d7b2ed5a944e8afa54712d437b8924a95": 5,
	"4fc4b90d0151bb1af3a64ce852ccbc45974d1c92e91763216b2a33ee39ad4ab8": 5,
}


static func record_vehicle_name(value: String) -> String:
	var key := value.strip_edges().to_lower()
	var id := int(LEGACY_NAME_IDS.get(key.sha256_text(), -1))
	for spec: Spec in SPECS:
		if spec.id == id or spec.display_name.to_lower() == key:
			return spec.display_name
	return ""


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
