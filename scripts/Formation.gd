class_name Formation
extends Node3D
## Расстановка команд: передний ряд ближе к противнику, задний — дальше.
## Хранит занятость слотов, проверяет и выполняет смену ряда.

const SLOTS_PER_ROW := 4

@export var slot_spacing := 2.2   ## расстояние между соседями в ряду
@export var row_depth := 3.0     ## отступ заднего ряда от переднего
@export var team_gap := 9.0      ## расстояние между фронтами команд

var _occupants: Dictionary = {}   # Vector3i(team, row, slot) -> Combatant
var _move_tweens: Dictionary = {} # Combatant -> Tween переезда в другой ряд


func clear() -> void:
	for c in _move_tweens:
		var t: Tween = _move_tweens[c]
		if t != null and t.is_valid():
			t.kill()
	_move_tweens.clear()
	_occupants.clear()


## Ставит бойца в первый свободный слот его ряда. false — ряд заполнен.
func register(c: Combatant) -> bool:
	for slot in SLOTS_PER_ROW:
		var key := _key(c.team, c.row, slot)
		if not _occupants.has(key):
			_occupants[key] = c
			c.global_position = get_slot_position(c.team, c.row, slot)
			# Модели KayKit смотрят в +Z (проверено по костям стоп: toes-foot
			# в +Z): игроки (x<0) разворачиваются лицом к врагам (+X),
			# враги — к игрокам (-X).
			c.rotation.y = PI / 2.0 if c.team == Combatant.Team.PLAYER else -PI / 2.0
			return true
	return false


func remove(c: Combatant) -> void:
	if _move_tweens.has(c):
		var t: Tween = _move_tweens[c]
		if t != null and t.is_valid():
			t.kill()
		_move_tweens.erase(c)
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
	# Твин у каждого бойца свой: повторная смена ряда перезапускает только его
	# анимацию, а переезд ДРУГОГО бойца не прерывается (актуально для режима
	# нескольких действий за тур, где смены идут подряд).
	if _move_tweens.has(c):
		var old: Tween = _move_tweens[c]
		if old != null and old.is_valid():
			old.kill()
	_move_tweens[c] = create_tween()
	(_move_tweens[c] as Tween).tween_property(c, "global_position", get_slot_position(c.team, new_row, slot), 0.4) \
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
