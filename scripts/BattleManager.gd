class_name BattleManager
extends Node
## Ядро боя: очередь ходов, валидация действий и целей, применение эффектов.

signal turn_started(combatant: Combatant)
signal turn_ended(combatant: Combatant)
signal action_resolved(actor: Combatant, action: ActionData, target: Combatant, effect: int)
signal round_started(round_number: int)
signal battle_ended(player_won: bool)

var rules: BattleRules
var formation: Formation
var combatants: Array[Combatant] = []
var turn_order: Array[Combatant] = []
var current_index: int = 0
var current_combatant: Combatant = null
var round_number: int = 1
var is_battle_over: bool = false

var _seed: Dictionary = {}  # Combatant -> номер в стартовом списке (tie-break скорости)


func start_battle(players: Array[Combatant], enemies: Array[Combatant], p_formation: Formation) -> void:
	formation = p_formation
	combatants.clear()
	combatants.append_array(players)
	combatants.append_array(enemies)
	is_battle_over = false
	round_number = 1
	_seed.clear()
	formation.clear()
	var order := 0
	for c in combatants:
		c.initialize(rules)
		_seed[c] = order
		order += 1
		if not formation.register(c):
			push_warning("Formation: нет свободного слота для %s (%s ряд)" % [
				c.display_name, "передний" if c.row == Combatant.Row.FRONT else "задний"])
	_build_turn_order()
	current_index = 0
	round_started.emit(round_number)
	_begin_turn()


func _build_turn_order() -> void:
	turn_order.clear()
	for c in combatants:
		if c.is_alive():
			turn_order.append(c)
	turn_order.sort_custom(_compare_speed_desc)


func _compare_speed_desc(a, b) -> bool:
	if a.speed != b.speed:
		return a.speed > b.speed
	return _seed.get(a, 0) < _seed.get(b, 0)


func _begin_turn() -> void:
	if is_battle_over or turn_order.is_empty():
		return
	current_combatant = turn_order[current_index]
	current_combatant.reset_defend_flag()
	turn_started.emit(current_combatant)


func end_turn() -> void:
	if is_battle_over or current_combatant == null:
		return
	turn_ended.emit(current_combatant)
	if _check_battle_end():
		return
	if turn_order.is_empty():
		return
	var next := current_index + 1
	if next >= turn_order.size():
		next = 0
		round_number += 1
		round_started.emit(round_number)
		if rules.rebuild_order_each_round:
			_build_turn_order()
	current_index = next
	# Пропуск мёртвых. guard — страховка от неконсистентного состояния
	# (например, расхождения флагов при отладочном вмешательстве).
	var guard := 0
	while turn_order[current_index].hp <= 0 and guard < turn_order.size():
		current_index = (current_index + 1) % turn_order.size()
		guard += 1
	if turn_order[current_index].hp <= 0:
		return  # живых не осталось — не начинаем ход мёртвому
	_begin_turn()


func _check_battle_end() -> bool:
	var players_alive := false
	var enemies_alive := false
	for c in combatants:
		if not c.is_alive():
			continue
		if c.team == Combatant.Team.PLAYER:
			players_alive = true
		else:
			enemies_alive = true
	if players_alive and enemies_alive:
		return false
	# Обоюдная смерть (все мертвы) трактуется как поражение игрока:
	# players_alive == false -> battle_ended(false). Если появятся механики,
	# способные убить обе стороны одним действием (AoE, отражение урона),
	# добавьте здесь явный третий исход «ничья» и обработайте его в UI.
	is_battle_over = true
	battle_ended.emit(players_alive)
	return true


func get_alive_players() -> Array[Combatant]:
	var out: Array[Combatant] = []
	for c in combatants:
		if c.is_alive() and c.team == Combatant.Team.PLAYER:
			out.append(c)
	return out


## Есть ли у команды живой боец в переднем ряду.
func _has_alive_frontliner(team: Combatant.Team) -> bool:
	for c in combatants:
		if c.is_alive() and c.team == team and c.row == Combatant.Row.FRONT:
			return true
	return false


## Правило формации (симметричное): ближний бой из заднего ряда невозможен;
## по заднему ряду нельзя бить, пока в переднем есть живые.
func _is_melee_valid(attacker: Combatant, target: Combatant) -> bool:
	if attacker.row == Combatant.Row.BACK:
		return false
	if target.row == Combatant.Row.BACK and _has_alive_frontliner(target.team):
		return false
	return true


func get_valid_targets(actor: Combatant, action: ActionData) -> Array[Combatant]:
	var out: Array[Combatant] = []
	if action.range_type == ActionData.RangeType.SELF:
		out.append(actor)
		return out
	if action.range_type == ActionData.RangeType.ALLY:
		for c in combatants:
			if not (c.is_alive() and c.team == actor.team):
				continue
			# Лечение полного союзника — трата AP впустую: исключаем его из
			# целей (кнопка гаснет, «пустой» выбор не появляется).
			if action.type == ActionData.Type.ITEM and c.hp >= c.max_hp:
				continue
			out.append(c)
		return out
	for c in combatants:
		if not c.is_alive() or c.team == actor.team:
			continue
		if action.range_type == ActionData.RangeType.MELEE and not _is_melee_valid(actor, c):
			continue
		out.append(c)
	return out


func can_perform(actor: Combatant, action: ActionData) -> bool:
	if not actor.can_afford(action):
		return false
	if action.type == ActionData.Type.MOVE:
		return formation.can_switch_row(actor)
	if action.needs_target():
		return not get_valid_targets(actor, action).is_empty()
	return true


func perform_action(actor: Combatant, action: ActionData, target: Combatant = null) -> bool:
	if is_battle_over or actor == null or actor != current_combatant:
		return false
	if not can_perform(actor, action):
		return false
	if action.needs_target():
		if target == null or not get_valid_targets(actor, action).has(target):
			return false
	if not actor.spend_ap(action.ap_cost):
		return false
	var effect := 0
	var effect_target := actor if target == null else target
	var at := action.type
	if at == ActionData.Type.ATTACK or at == ActionData.Type.SPELL:
		effect = target.take_damage(action.power)
		if not target.is_alive():
			formation.remove(target)
	elif at == ActionData.Type.ITEM:
		effect = effect_target.heal(action.power)
	elif at == ActionData.Type.MOVE:
		formation.switch_row(actor)
	elif at == ActionData.Type.DEFEND:
		actor.execute_defend()
	action_resolved.emit(actor, action, effect_target, effect)
	if rules.one_action_per_turn:
		# end_turn сам проверит конец боя (и эмитит turn_ended).
		end_turn()
	else:
		# В режиме нескольких действий за тур ход не закрывается, поэтому
		# конец боя проверяем здесь — иначе бой не закончится, пока игрок
		# вручную не завершит ход.
		_check_battle_end()
	return true
