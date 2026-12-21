class_name EnemyAI
extends Node
## Простой ИИ врагов, как в оригинале: бьёт доступную цель с наименьшим HP,
## а если ни одно действие недоступно — «вынужденная защита» (накопление AP).
## Отдельный узел: слушает сигнал turn_started у BattleManager.

@export var think_delay: float = 0.45  ## пауза для читаемости в демо; 0 = мгновенно

var battle_manager: BattleManager


func setup(p_battle_manager: BattleManager) -> void:
	battle_manager = p_battle_manager
	# Страховка от повторного вызова setup: не подключаем сигнал дважды.
	if not battle_manager.turn_started.is_connected(_on_turn_started):
		battle_manager.turn_started.connect(_on_turn_started)


func _on_turn_started(c: Combatant) -> void:
	if not is_instance_valid(c) or c.team != Combatant.Team.ENEMY or not c.is_alive():
		return
	if think_delay > 0.0:
		await get_tree().create_timer(think_delay).timeout
		# За время паузы боец мог быть освобождён (перезапуск боя).
		if not is_instance_valid(c):
			return
	# Бой мог закончиться или ход перешёл дальше (перезапуск).
	if battle_manager.is_battle_over or battle_manager.current_combatant != c:
		return
	_take_turn(c)


func _take_turn(c: Combatant) -> void:
	var players := battle_manager.get_alive_players()
	if players.is_empty():
		_after_enemy_action(c)
		return
	# Доступные атаки по убыванию силы.
	var affordable: Array[ActionData] = []
	for action in c.actions:
		if (action.type == ActionData.Type.ATTACK or action.type == ActionData.Type.SPELL) \
				and c.can_afford(action):
			affordable.append(action)
	affordable.sort_custom(func(a, b): return a.power > b.power)
	for action in affordable:
		var targets := battle_manager.get_valid_targets(c, action)
		if targets.is_empty():
			continue
		# Среди достижимых — цель с наименьшим HP.
		var target := targets[0]
		for t in targets:
			if t.hp < target.hp:
				target = t
		battle_manager.perform_action(c, action, target)
		_after_enemy_action(c)
		return
	# Ни одно действие недоступно — вынужденная защита (накопление AP).
	for action in c.actions:
		if action.type == ActionData.Type.DEFEND:
			battle_manager.perform_action(c, action, c)
			_after_enemy_action(c)
			return
	# Крайний случай: нет даже защиты — пропускаем ход.
	_after_enemy_action(c)


## Идемпотентное закрытие хода врага. Если perform_action уже закрыл ход
## (one_action_per_turn = true) или бой окончен — ничего не делает; если же
## действие по какой-то причине не применилось и ход «завис» на враге —
## гарантированно вызывает end_turn().
func _after_enemy_action(c: Combatant) -> void:
	if battle_manager.is_battle_over:
		return
	# Хореография (подход/полёт снаряда): ждём её завершения — ход закроет
	# сама последовательность (one_action_per_turn) либо мы (мульти-режим).
	# Мгновенный путь (headless/выключенные анимации) цикл проскакивает.
	while is_instance_valid(c) and battle_manager.is_animating() \
			and not battle_manager.is_battle_over:
		await get_tree().process_frame
	if battle_manager.is_battle_over:
		return
	if is_instance_valid(c) and battle_manager.current_combatant == c:
		battle_manager.end_turn()
