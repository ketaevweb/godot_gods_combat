class_name Formation
extends Node3D
## Расстановка команд: передний ряд ближе к противнику, задний — дальше.
## Хранит занятость слотов, проверяет и выполняет смену ряда.

const SLOTS_PER_ROW := 4

@export var slot_spacing := 2.2   ## расстояние между соседями в ряду
@export var row_depth := 3.0     ## отступ заднего ряда от переднего
@export var team_gap := 9.0      ## расстояние между фронтами команд

var _occupants: Dictionary = {}   # Vector3i(team, row, slot) -> Combatant
var _move_tween: Tween


func clear() -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = null
	_occupants.clear()


## Ставит бойца в первый свободный слот его ряда. false — ряд заполнен.
func register(c: Combatant) -> bool:
	for slot in SLOTS_PER_ROW:
		var key := _key(c.team, c.row, slot)
		if not _occupants.has(key):
			_occupants[key] = c
			c.global_position = get_slot_position(c.team, c.row, slot)
			return true
	return false


func remove(c: Combatant) -> void:
	for key in _occupants.keys():
		if _occupants[key] == c:
			_occupants.erase(key)
			return


func can_switch_row(c: Combatant) -> bool:
	return find_free_slot(c.team, _opposite(c.row)) >= 0


func switch_row(c: Combatant) -> bool:
	var new_row := _opposite(c.row)
	var slot := find_free_slot(c.team, new_row)
	if slot < 0:
		return false
	for key in _occupants.keys():
		if _occupants[key] == c:
			_occupants.erase(key)
			break
	c.switch_row()
	_occupants[_key(c.team, new_row, slot)] = c
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = create_tween()
	_move_tween.tween_property(c, "global_position", get_slot_position(c.team, new_row, slot), 0.4) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	return true


func find_free_slot(team: int, row: int) -> int:
	for slot in SLOTS_PER_ROW:
		if not _occupants.has(_key(team, row, slot)):
			return slot
	return -1


func get_slot_position(team: int, row: int, slot: int) -> Vector3:
	var side := -1.0 if team == Combatant.Team.PLAYER else 1.0
	var depth := row_depth if row == Combatant.Row.BACK else 0.0
	var x := side * (team_gap * 0.5 + depth)
	var z := (slot - (SLOTS_PER_ROW - 1) * 0.5) * slot_spacing
	return global_position + Vector3(x, 0.0, z)


func _opposite(row: int) -> int:
	return Combatant.Row.BACK if row == Combatant.Row.FRONT else Combatant.Row.FRONT


func _key(team: int, row: int, slot: int) -> Vector3i:
	return Vector3i(team, row, slot)
