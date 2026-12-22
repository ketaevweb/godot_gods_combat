extends SceneTree
## Headless-проверка ядра боя и демо-сцены (без редактора и UI-кликов).
## Запуск из каталога проекта:
##   godot --headless --path . --import
##   godot --headless --path . --script res://tests/smoke_test.gd
## Ожидается: все строки [PASS], код возврата 0.

var failures: int = 0

var _order: Array[String] = []
var _turns: int = 0
var _turn_limit: int = 6
var _dead_seen: bool = false
var _auto_attack: bool = false
var _bm: BattleManager
var _battle_result: Variant = null


func _initialize() -> void:
		# На момент _initialize() root ещё не вошёл в дерево: Node3D, добавленные
		# сейчас, не получили бы _ready и глобальных трансформов. Ждём первый кадр.
		await process_frame
		print("\n=== SMOKE TEST: боевая система ===")
		_test_resources()
		_test_ap_economy()
		_test_defend_multiplier()
		_test_turn_order_and_dead_skip()
		_test_melee_validation()
		_test_ai_lowest_hp_and_forced_defend()
		_test_ai_no_reachable_targets()
		_test_formation_switch()
		_test_battle_end()
		_test_overkill_damage()
		_test_ally_heal()
		_test_multi_action_mode()
		_test_ai_closes_turn_idempotently()
		await _test_formation_tween_independent()
		await _test_arena_scene()
		await _test_world_flow()
		await _test_click_move()
		await _test_model_visual()
		_test_label_height_from_aabb()
		await _test_world_defeat()
		await _test_click_input_path()
		await _test_melee_choreography()
		await _test_projectile_flight()
		_test_instant_headless_path()
		await _test_kaykit_clips()
		await _test_patrol_enemy_moves_and_stops()
		await _test_patrol_reinforcement()
		await _test_patrol_alert_response()
		await _test_patrol_delayed_reinforcement()
		await _test_patrol_early_victory()
		await _test_battle_transition()
		await _test_rewards_progression()
		await _test_rewards_loot_and_level_up()
		_test_attribute_effects()
		await _test_character_screen()
		await _test_progression_persists_across_battles()
		await _test_save_load_roundtrip()
		_test_equipment_effects()
		_test_skills_unlock()
		await _test_quest_log()
		# Прокрутка кадров: queue_free последних тестов должен отработать
		# до выхода, иначе рендер-сервер рапортует об утечках при выходе.
		for i in range(5):
				await physics_frame
		print("\nИтог: провалов — %d" % failures)
		quit(1 if failures > 0 else 0)


## Свежий мир в чистом дереве. Обязателен ОДИН кадр между мирами: если
## грузить новый мир в кадре queue_free предыдущего, патрули нового мира в
## _ready кэшируют ЧУЖОГО игрока (get_first_node_in_group возвращает первого
## в группе — из прежнего мира). После его освобождения aggro молчит
## (is_instance_valid == false), а до освобождения чужой игрок может стоять
## в радиусе патруля — бой стартует без теста (диагностика: diag-прогон).
func _load_world() -> Node:
		await physics_frame
		var packed := load("res://scenes/World.tscn") as PackedScene
		var world := packed.instantiate()
		root.add_child(world)
		for i in range(3):
				await physics_frame
		return world


func check(cond: bool, msg: String) -> void:
		if cond:
				print("  [PASS] " + msg)
		else:
				failures += 1
				print("  [FAIL] " + msg)


func _make_bm(rules: BattleRules) -> BattleManager:
		_bm = BattleManager.new()
		_bm.rules = rules
		root.add_child(_bm)
		return _bm


func _make_c(c_name: String, team: Combatant.Team, row: Combatant.Row,
				hp: int, speed: int, actions: Array[ActionData]) -> Combatant:
		var c := CombatantFactory.create(c_name, team, row, hp, speed, actions, false)
		root.add_child(c)
		return c


func _new_formation() -> Formation:
		var f := Formation.new()
		root.add_child(f)
		return f


## --- Утилита-«драйвер»: автоматически выполняет действия за бойцов. ---
func _drive_turn(c: Combatant) -> void:
		_order.append(c.display_name)
		if not c.is_alive():
				_dead_seen = true
				return
		if _turns >= _turn_limit:
				return
		_turns += 1
		if _auto_attack:
				for action in c.actions:
						if not _bm.can_perform(c, action):
								continue
						if action.needs_target():
								var targets := _bm.get_valid_targets(c, action)
								if targets.is_empty():
										continue
								var target := targets[0]
								for t in targets:
										if t.hp < target.hp:
												target = t
								_bm.perform_action(c, action, target)
								return
						_bm.perform_action(c, action, c)
						return
		else:
				_bm.perform_action(c, ActionLibrary.DEFEND, c)


## --- 1. Ресурсы .tres загружаются и соответствуют задуманному балансу. ---
func _test_resources() -> void:
		print("\n-- Ресурсы (.tres) --")
		var meteor := load("res://resources/actions/meteor.tres") as ActionData
		check(meteor != null and meteor.ap_cost == 7 and meteor.range_type == ActionData.RangeType.RANGED,
				"meteor.tres: 7 AP, дальний тип")
		var defend := load("res://resources/actions/defend.tres") as ActionData
		check(defend != null and defend.ap_cost == 0 and defend.type == ActionData.Type.DEFEND,
				"defend.tres: 0 AP, защита")
		var rules := load("res://resources/rules/default_rules.tres") as BattleRules
		check(rules != null and rules.start_ap == 4 and rules.defend_ap_gain == 3 and rules.max_ap == 10,
				"default_rules.tres: старт 4 / +3 за защиту / кап 10")
		check(ActionLibrary.POWER_STRIKE.power == 14, "ActionLibrary: POWER_STRIKE 14 силы")


## --- 2. AP-экономика: старт, накопление, кап, «dry turn». ---
func _test_ap_economy() -> void:
		print("\n-- AP-экономика --")
		var rules := BattleRules.new()
		var mage := _make_c("Маг-тест", Combatant.Team.PLAYER, Combatant.Row.BACK, 30, 12, ActionLibrary.mage_set())
		mage.initialize(rules)
		check(mage.current_ap == 4, "старт боя: 4 AP")
		check(not mage.can_afford(ActionLibrary.METEOR), "метеор (7 AP) недоступен при старте")
		mage.execute_defend()
		check(mage.current_ap == 7, "защита: 4 + 3 = 7")
		check(mage.can_afford(ActionLibrary.METEOR), "после одной защиты метеор доступен")
		mage.spend_ap(ActionLibrary.METEOR.ap_cost)
		check(mage.current_ap == 0, "каст метеора при 7 AP: остаток 0")
		mage.execute_defend()
		mage.execute_defend()
		check(mage.current_ap == 6 and not mage.can_afford(ActionLibrary.METEOR),
				"каст с 7 AP (остаток 0): двух защит МАЛО (6 < 7) — нужно три")
		mage.execute_defend()
		check(mage.current_ap == 9 and mage.can_afford(ActionLibrary.METEOR),
				"третья защита: 9 AP — метеор доступен")
		var cap := _make_c("Капа", Combatant.Team.PLAYER, Combatant.Row.BACK, 30, 12, ActionLibrary.mage_set())
		cap.initialize(rules)
		cap.execute_defend()
		cap.execute_defend()
		check(cap.current_ap == 10, "кап AP: 4 + 3 + 3 = 10 (не 11)")
		cap.spend_ap(ActionLibrary.METEOR.ap_cost)
		cap.execute_defend()
		cap.execute_defend()
		check(cap.current_ap == 9 and cap.can_afford(ActionLibrary.METEOR),
				"каст с капа 10 (остаток 3): двух защит достаточно (3 + 3 + 3 = 9)")


## --- 3. Защита уменьшает урон; сброс в начале своего хода. ---
func _test_defend_multiplier() -> void:
		print("\n-- Защита и урон --")
		var rules := BattleRules.new()
		var tank := _make_c("Танк", Combatant.Team.PLAYER, Combatant.Row.FRONT, 50, 5, ActionLibrary.warrior_set())
		tank.initialize(rules)
		var dmg := tank.take_damage(10)
		check(dmg == 10 and tank.hp == 40, "без защиты урон полный")
		tank.execute_defend()
		dmg = tank.take_damage(10)
		check(dmg == 5 and tank.hp == 35, "в защите урон ×0.5")
		tank.reset_defend_flag()
		dmg = tank.take_damage(10)
		check(dmg == 10 and tank.hp == 25, "сброс защиты: урон снова полный")


## --- 4. Порядок ходов по скорости; мёртвые не ходят. ---
func _test_turn_order_and_dead_skip() -> void:
		print("\n-- Порядок ходов и пропуск мёртвых --")
		var bm := _make_bm(BattleRules.new())
		var fast := _make_c("Быстрый", Combatant.Team.PLAYER, Combatant.Row.FRONT, 40, 12, ActionLibrary.warrior_set())
		var mid := _make_c("Средний", Combatant.Team.ENEMY, Combatant.Row.FRONT, 40, 8, ActionLibrary.goblin_set())
		var slow := _make_c("Медленный", Combatant.Team.ENEMY, Combatant.Row.FRONT, 40, 5, ActionLibrary.goblin_set())
		_order.clear()
		_turns = 0
		_turn_limit = 6
		_dead_seen = false
		_auto_attack = false
		bm.turn_started.connect(_drive_turn)
		var players: Array[Combatant] = [fast]
		var enemies: Array[Combatant] = [mid, slow]
		bm.start_battle(players, enemies, _new_formation())
		check(_order[0] == "Быстрый" and _order[1] == "Средний" and _order[2] == "Медленный",
				"порядок по скорости: 12 → 8 → 5")
		mid.hp = 0
		_order.clear()
		_turns = 0
		bm.end_turn()
		check(not _order.has("Средний"), "мёртвый боец не получает ход")
		check(not _dead_seen, "turn_started не приходит мёртвым")
		bm.turn_started.disconnect(_drive_turn)


## --- 5. Формация: ближний бой только по/из переднего ряда. ---
func _test_melee_validation() -> void:
		print("\n-- Формация и ближний бой --")
		var bm := _make_bm(BattleRules.new())
		var formation := _new_formation()
		var warrior := _make_c("Воин", Combatant.Team.PLAYER, Combatant.Row.FRONT, 50, 10, ActionLibrary.warrior_set())
		var mage := _make_c("Маг", Combatant.Team.PLAYER, Combatant.Row.BACK, 30, 12, ActionLibrary.mage_set())
		var goblin := _make_c("Гоблин", Combatant.Team.ENEMY, Combatant.Row.FRONT, 24, 7, ActionLibrary.goblin_set())
		var shaman := _make_c("Шаман", Combatant.Team.ENEMY, Combatant.Row.BACK, 28, 9, ActionLibrary.mage_set())
		var players: Array[Combatant] = [warrior, mage]
		var enemies: Array[Combatant] = [goblin, shaman]
		bm.start_battle(players, enemies, formation)
		var melee_targets := bm.get_valid_targets(warrior, ActionLibrary.BASIC_ATTACK)
		check(melee_targets.size() == 1 and melee_targets[0] == goblin,
				"ближний бой: виден только передний ряд врага")
		var ranged_targets := bm.get_valid_targets(mage, ActionLibrary.FIREBALL)
		check(ranged_targets.size() == 2, "дальний бой: видны оба ряда")
		warrior.row = Combatant.Row.BACK
		check(bm.get_valid_targets(warrior, ActionLibrary.BASIC_ATTACK).is_empty(),
				"ближний бой ИЗ заднего ряда невозможен")
		warrior.row = Combatant.Row.FRONT
		goblin.hp = 0
		melee_targets = bm.get_valid_targets(warrior, ActionLibrary.BASIC_ATTACK)
		check(melee_targets.size() == 1 and melee_targets[0] == shaman,
				"передний ряд пал — задний достижим ближним боем")


## --- 6. ИИ: слабейшая цель; при 0 AP — вынужденная защита. ---
func _test_ai_lowest_hp_and_forced_defend() -> void:
		print("\n-- ИИ: слабейшая цель и вынужденная защита --")
		var bm := _make_bm(BattleRules.new())
		var ai := EnemyAI.new()
		root.add_child(ai)
		ai.setup(bm)
		ai.think_delay = 0.0
		var weak := _make_c("Раненый", Combatant.Team.PLAYER, Combatant.Row.FRONT, 20, 3, ActionLibrary.warrior_set())
		var healthy := _make_c("Здоровый", Combatant.Team.PLAYER, Combatant.Row.FRONT, 60, 2, ActionLibrary.warrior_set())
		var brute := _make_c("Бугай", Combatant.Team.ENEMY, Combatant.Row.FRONT, 40, 9, ActionLibrary.warrior_set())
		var players: Array[Combatant] = [weak, healthy]
		var enemies: Array[Combatant] = [brute]
		bm.start_battle(players, enemies, _new_formation())
		check(weak.hp == 20 - ActionLibrary.POWER_STRIKE.power,
				"ИИ бьёт цель с наименьшим HP сильнейшим доступным действием")
		brute.current_ap = 0
		bm.end_turn()
		bm.end_turn()
		check(brute.is_defending and brute.current_ap == 3,
				"при 0 AP ИИ «вынужденно защищается» (+3 AP)")


## --- 7. ИИ без достижимых целей (задний ряд + только ближний бой). ---
func _test_ai_no_reachable_targets() -> void:
		print("\n-- ИИ: нет достижимых целей --")
		var bm := _make_bm(BattleRules.new())
		var ai := EnemyAI.new()
		root.add_child(ai)
		ai.setup(bm)
		ai.think_delay = 0.0
		var knight := _make_c("Рыцарь", Combatant.Team.PLAYER, Combatant.Row.FRONT, 50, 4, ActionLibrary.warrior_set())
		var imp := _make_c("Бес", Combatant.Team.ENEMY, Combatant.Row.BACK, 20, 8, ActionLibrary.goblin_set())
		var players: Array[Combatant] = [knight]
		var enemies: Array[Combatant] = [imp]
		bm.start_battle(players, enemies, _new_formation())
		check(imp.is_defending, "ИИ в заднем ряду с одним ближним боем защищается")


## --- 8. Смена ряда: свободные слоты и запрет при заполненном ряду. ---
func _test_formation_switch() -> void:
		print("\n-- Смена ряда --")
		var bm := _make_bm(BattleRules.new())
		var formation := _new_formation()
		var squad: Array[Combatant] = []
		for i in range(4):
				squad.append(_make_c("Задний-%d" % (i + 1), Combatant.Team.PLAYER,
						Combatant.Row.BACK, 20, 4 - i, ActionLibrary.goblin_set()))
		var leader := _make_c("Передний", Combatant.Team.PLAYER, Combatant.Row.FRONT, 30, 9, ActionLibrary.warrior_set())
		squad.append(leader)
		var empty: Array[Combatant] = []
		bm.start_battle(squad, empty, formation)
		check(not bm.can_perform(leader, ActionLibrary.SWITCH_POSITION),
				"задний ряд заполнен — смена недоступна")

		var bm2 := _make_bm(BattleRules.new())
		var f2 := _new_formation()
		var a := _make_c("А", Combatant.Team.PLAYER, Combatant.Row.FRONT, 30, 9, ActionLibrary.warrior_set())
		var dummy := _make_c("Манекен", Combatant.Team.ENEMY, Combatant.Row.FRONT, 999, 1, ActionLibrary.goblin_set())
		var players: Array[Combatant] = [a]
		var enemies: Array[Combatant] = [dummy]
		bm2.start_battle(players, enemies, f2)
		check(bm2.can_perform(a, ActionLibrary.SWITCH_POSITION), "задний ряд свободен — смена доступна")
		bm2.perform_action(a, ActionLibrary.SWITCH_POSITION, a)
		check(a.row == Combatant.Row.BACK, "смена ряда: передний → задний")
		check(not bm2.is_battle_over, "бой продолжается после смены ряда")


## --- 9. Конец боя: сигнал победы. ---
func _test_battle_end() -> void:
		print("\n-- Конец боя --")
		var bm := _make_bm(BattleRules.new())
		_battle_result = null
		bm.battle_ended.connect(_on_battle_ended)
		var hero := _make_c("Герой", Combatant.Team.PLAYER, Combatant.Row.FRONT, 99, 10, ActionLibrary.warrior_set())
		var imp := _make_c("Бес", Combatant.Team.ENEMY, Combatant.Row.FRONT, 6, 5, ActionLibrary.goblin_set())
		var players: Array[Combatant] = [hero]
		var enemies: Array[Combatant] = [imp]
		bm.start_battle(players, enemies, _new_formation())
		bm.perform_action(hero, ActionLibrary.BASIC_ATTACK, imp)
		check(not imp.is_alive(), "атака добивает цель")
		check(_battle_result == true, "сигнал battle_ended(true)")
		bm.battle_ended.disconnect(_on_battle_ended)


func _on_battle_ended(player_won: bool) -> void:
		_battle_result = player_won


## --- 10. Демо-сцена целиком: tscn, UI, ИИ, полный цикл хода. ---
func _test_arena_scene() -> void:
		print("\n-- Демо-сцена (UI + ИИ + полный цикл) --")
		var packed := load("res://scenes/BattleArena.tscn") as PackedScene
		check(packed != null, "BattleArena.tscn загружается")
		if packed == null:
				return
		var arena := packed.instantiate()
		root.add_child(arena)
		var bm: BattleManager = arena.bm
		check(bm != null and bm.combatants.size() == 8, "арена: 8 бойцов созданы")
		check(bm.current_combatant != null, "арена: ход начался")
		var acted := 0
		for i in range(6):
				if bm.is_battle_over:
						break
				var c: Combatant = bm.current_combatant
				if c == null or c.team != Combatant.Team.PLAYER:
						await create_timer(0.7).timeout
						continue
				if bm.perform_action(c, ActionLibrary.DEFEND, c):
						acted += 1
				await create_timer(0.7).timeout
		check(acted > 0, "арена: действия игрока выполняются")
		check(not bm.is_battle_over, "арена: бой продолжается")
		arena.queue_free()


## --- 11. Оверкилл: take_damage возвращает фактически снятые HP. ---
func _test_overkill_damage() -> void:
		print("\n-- Оверкилл: фактический урон --")
		var rules := BattleRules.new()
		var fragile := _make_c("Хрупкий", Combatant.Team.PLAYER, Combatant.Row.FRONT, 5, 5, ActionLibrary.goblin_set())
		fragile.initialize(rules)
		var dmg := fragile.take_damage(20)
		check(dmg == 5 and fragile.hp == 0, "при 5 HP и 20 урона теряется ровно 5 HP (не «-20»)")


## --- 12. Лечение союзника: ITEM + ALLY, полный HP исключается из целей. ---
func _test_ally_heal() -> void:
		print("\n-- Лечение союзника (ALLY) --")
		var bm := _make_bm(BattleRules.new())
		var healer := _make_c("Лекарь", Combatant.Team.PLAYER, Combatant.Row.BACK, 30, 12, ActionLibrary.mage_set())
		var tank := _make_c("Танк", Combatant.Team.PLAYER, Combatant.Row.FRONT, 50, 5, ActionLibrary.warrior_set())
		var imp := _make_c("Манекен", Combatant.Team.ENEMY, Combatant.Row.FRONT, 999, 1, ActionLibrary.goblin_set())
		var players: Array[Combatant] = [healer, tank]
		var enemies: Array[Combatant] = [imp]
		bm.start_battle(players, enemies, _new_formation())
		check(ActionLibrary.ALLY_HEAL.needs_target(), "ALLY-предмет требует выбора цели")
		# Все союзники на полном HP — лечить некого: целей нет, кнопка отключена.
		check(bm.get_valid_targets(healer, ActionLibrary.ALLY_HEAL).is_empty(),
				"полный HP исключён из целей лечения")
		check(not bm.can_perform(healer, ActionLibrary.ALLY_HEAL),
				"лечить некого — действие недоступно (can_perform = false)")
		# Раненый союзник появляется в целях, полный — нет.
		tank.hp = 30
		var targets := bm.get_valid_targets(healer, ActionLibrary.ALLY_HEAL)
		check(targets.has(tank) and not targets.has(healer),
				"цели ALLY — только раненые союзники")
		var ok := bm.perform_action(healer, ActionLibrary.ALLY_HEAL, tank)
		check(ok and tank.hp == 30 + ActionLibrary.ALLY_HEAL.power,
				"лечение выбранного союзника применяется")


## --- 13. Режим нескольких действий: ход продолжается, бой заканчивается сразу. ---
func _test_multi_action_mode() -> void:
		print("\n-- Режим нескольких действий за тур --")
		var rules := BattleRules.new()
		rules.one_action_per_turn = false
		var bm := _make_bm(rules)
		_battle_result = null
		bm.battle_ended.connect(_on_battle_ended)
		var hero := _make_c("Герой", Combatant.Team.PLAYER, Combatant.Row.FRONT, 99, 10, ActionLibrary.warrior_set())
		var imp := _make_c("Бес", Combatant.Team.ENEMY, Combatant.Row.FRONT, 20, 5, ActionLibrary.goblin_set())
		var players: Array[Combatant] = [hero]
		var enemies: Array[Combatant] = [imp]
		bm.start_battle(players, enemies, _new_formation())
		check(bm.perform_action(hero, ActionLibrary.BASIC_ATTACK, imp) and bm.current_combatant == hero,
				"действие не завершает ход (current_combatant прежний)")
		check(not bm.is_battle_over, "бой продолжается после первого действия")
		bm.perform_action(hero, ActionLibrary.POWER_STRIKE, imp)
		check(not imp.is_alive() and bm.is_battle_over and _battle_result == true,
				"добивание врага завершает бой сразу, без «Завершить ход»")
		bm.battle_ended.disconnect(_on_battle_ended)


## --- 14. ИИ в мульти-режиме закрывает свой ход; повторное закрытие — no-op. ---
func _test_ai_closes_turn_idempotently() -> void:
		print("\n-- ИИ: закрытие хода в мульти-режиме --")
		var rules := BattleRules.new()
		rules.one_action_per_turn = false
		var bm := _make_bm(rules)
		var ai := EnemyAI.new()
		root.add_child(ai)
		ai.setup(bm)
		ai.think_delay = 0.0
		var hero := _make_c("Герой", Combatant.Team.PLAYER, Combatant.Row.FRONT, 99, 4, ActionLibrary.warrior_set())
		var brute := _make_c("Бугай", Combatant.Team.ENEMY, Combatant.Row.FRONT, 40, 9, ActionLibrary.goblin_set())
		var players: Array[Combatant] = [hero]
		var enemies: Array[Combatant] = [brute]
		bm.start_battle(players, enemies, _new_formation())
		check(bm.current_combatant == hero, "ИИ закрыл свой ход после действия (ход не завис)")
		ai._after_enemy_action(brute)
		check(bm.current_combatant == hero, "повторное закрытие хода не трогает чужой ход")


## --- 15. Смена ряда: твины разных бойцов не мешают друг другу. ---
func _test_formation_tween_independent() -> void:
		print("\n-- Твины смены ряда --")
		var bm := _make_bm(BattleRules.new())
		var formation := _new_formation()
		var a := _make_c("Первый", Combatant.Team.PLAYER, Combatant.Row.FRONT, 30, 9, ActionLibrary.warrior_set())
		var b := _make_c("Второй", Combatant.Team.PLAYER, Combatant.Row.FRONT, 30, 8, ActionLibrary.warrior_set())
		var dummy := _make_c("Манекен", Combatant.Team.ENEMY, Combatant.Row.FRONT, 999, 1, ActionLibrary.goblin_set())
		var players: Array[Combatant] = [a, b]
		var enemies: Array[Combatant] = [dummy]
		bm.start_battle(players, enemies, formation)
		# Обе смены почти одновременно: твин второго не должен убить твин первого
		# (актуально для режима нескольких действий за тур).
		check(formation.switch_row(a), "смена ряда первого бойца началась")
		check(formation.switch_row(b), "смена ряда второго бойца началась")
		await create_timer(0.7).timeout
		var pos_a := formation.get_slot_position(Combatant.Team.PLAYER, Combatant.Row.BACK, 0)
		var pos_b := formation.get_slot_position(Combatant.Team.PLAYER, Combatant.Row.BACK, 1)
		check(a.global_position.distance_to(pos_a) < 0.05,
				"первый боец доехал до нового слота (его твин не прерван)")
		check(b.global_position.distance_to(pos_b) < 0.05,
				"второй боец доехал до своего слота")


## --- 16. Мир: исследование → бой → возврат (GameFlow + патрули). ---
func _test_world_flow() -> void:
		print("\n-- Мир: исследование → бой → возврат (патруль) --")
		var world := await _load_world()
		check(world != null, "World.tscn загружается")
		if world == null:
				return
		var flow: GameFlow = world.get_node("GameFlow")
		var arena: BattleArena = world.get_node("BattleArena")
		var player: PlayerExploration = world.get_node("ExplorationMode/Player")
		var container := world.get_node_or_null("ExplorationMode/PatrolEnemies")
		check(container != null, "контейнер PatrolEnemies создан процедурно")
		if container == null:
				world.queue_free()
				return
		var patrol_c: PatrolEnemy = container.get_node_or_null("PatrolC")
		check(patrol_c != null, "PatrolC (одиночный бугай) существует")
		if patrol_c == null:
				world.queue_free()
				return

		check(flow.state == GameFlow.State.EXPLORATION, "старт: режим исследования")
		check(not arena.visible and arena.bm.combatants.is_empty(), "арена скрыта, бой не запущен")

		# WASD-движение в безопасном углу (вдали от маршрутов патрулей).
		player.global_position = Vector3(0, 0.9, 20)
		await physics_frame
		var start_pos := player.global_position
		Input.action_press("move_forward")
		for i in range(30):
				await physics_frame
		Input.action_release("move_forward")
		check(player.global_position.distance_to(start_pos) > 1.0, "игрок перемещается (WASD)")

		# Вход в aggro-радиус изолированного PatrolC: соседей в радиусе нет,
		# бой только с бугаем (4 игрока + 1 враг).
		player.global_position = patrol_c.global_position + Vector3(0.5, 0.9, 0.5)
		for i in range(30):
				await physics_frame
		check(flow.state == GameFlow.State.BATTLE, "вход в aggro-радиус включает бой")
		check(arena.visible, "арена активна")
		check(arena.bm.combatants.size() == 4 + patrol_c.enemy_group.size(),
				"враги собраны из группы патруля (%d бойцов)" % arena.bm.combatants.size())

		# Повторная агрессия во время боя игнорируется (гейт по состоянию).
		var patrol_a: PatrolEnemy = container.get_node_or_null("PatrolA")
		if patrol_a != null:
				patrol_a.aggro.emit(player, patrol_a)
		check(flow.state == GameFlow.State.BATTLE, "повторный aggro во время боя игнорируется")

		# Победа: убиваем врагов и закрываем ход — награды, патруль удалён.
		for c in arena.bm.combatants:
				if c.team == Combatant.Team.ENEMY:
						c.take_damage(99999)
		arena.bm.end_turn()
		await create_timer(flow.victory_banner_delay + 0.4).timeout
		check(flow.state == GameFlow.State.EXPLORATION, "победа возвращает в исследование")
		check(not arena.visible, "арена скрыта после победы")
		check(not is_instance_valid(patrol_c), "побеждённый патруль удалён из мира")
		world.queue_free()


## --- 17. Клик-движение через NavigationAgent3D. ---
func _test_click_move() -> void:
		print("\n-- Клик-движение (NavigationAgent3D) --")
		var world := await _load_world()
		check(world != null, "World.tscn загружается")
		if world == null:
				return

		var player: PlayerExploration = world.get_node("ExplorationMode/Player")
		check(player.nav_agent != null, "у игрока есть NavigationAgent3D")
		check(player.nav_agent.get_navigation_map().is_valid(), "навигационная карта действительна")

		var start_pos := player.global_position
		var target_pos := start_pos + Vector3(2.5, 0.0, 0.0)
		player.move_to_world(target_pos)
		check(player.has_move_target(), "цель клика установлена")

		for i in range(15):
				await physics_frame
		var moved := player.global_position.distance_to(start_pos)
		check(moved > 0.4, "игрок движется к точке клика (прошёл %.2f м)" % moved)

		# WASD имеет приоритет: нажатие клавиши отменяет цель клика.
		Input.action_press("move_left")
		await physics_frame
		await physics_frame
		Input.action_release("move_left")
		check(not player.has_move_target(), "WASD отменяет клик-движение")

		# Дойти до цели полностью.
		player.global_position = start_pos
		player.velocity = Vector3.ZERO
		await physics_frame
		await physics_frame
		var near_target := start_pos + Vector3(1.5, 0.0, 0.0)
		player.move_to_world(near_target)
		for i in range(60):
				await physics_frame
				if not player.has_move_target():
						break
		var arrival := Vector2(
				player.global_position.x - near_target.x,
				player.global_position.z - near_target.z
		).length()
		check(arrival < 0.7, "игрок дошёл до цели клика по XZ (%.2f)" % arrival)

		world.queue_free()


## --- 18. Высота меток из AABB: высокая модель — метки выше. ---
func _test_label_height_from_aabb() -> void:
		print("\n-- Высота меток по AABB --")
		var c := Combatant.new()
		c.display_name = "Высокий"
		c.team = Combatant.Team.PLAYER
		c.row = Combatant.Row.FRONT
		c.max_hp = 50
		c.speed = 10
		root.add_child(c)

		# Модель-капсула высотой 3.0 (выше стандартной 1.7).
		var tall := MeshInstance3D.new()
		var mesh := CapsuleMesh.new()
		mesh.radius = 0.5
		mesh.height = 3.0
		tall.mesh = mesh
		tall.position = Vector3(0, 1.5, 0)
		c.add_child(tall)
		c.visual = tall

		CombatantFactory._attach_labels(c)

		var name_label: Label3D = null
		var marker: Label3D = null
		for child in c.get_children():
				if child is Label3D:
						if child.text == "Высокий":
								name_label = child
						elif child.text == ">> ХОД":
								marker = child

		check(name_label != null, "метка имени создана")
		check(marker != null, "маркер хода создан")
		if name_label and marker:
				check(name_label.position.y > 3.0,
						"метка имени выше AABB высокой модели (y=%.2f > 3.0)" % name_label.position.y)
				check(marker.position.y > name_label.position.y,
						"маркер хода выше метки имени")

		# Стандартная капсула: метка остаётся на ~2.0, как раньше.
		var c2 := Combatant.new()
		c2.display_name = "Стандарт"
		c2.team = Combatant.Team.PLAYER
		c2.row = Combatant.Row.FRONT
		c2.max_hp = 50
		c2.speed = 10
		root.add_child(c2)
		var std := MeshInstance3D.new()
		var mesh2 := CapsuleMesh.new()
		mesh2.radius = 0.4
		mesh2.height = 1.7
		std.mesh = mesh2
		std.position = Vector3(0, 0.85, 0)
		c2.add_child(std)
		c2.visual = std

		CombatantFactory._attach_labels(c2)
		var label2: Label3D = null
		for child in c2.get_children():
				if child is Label3D and child.text == "Стандарт":
						label2 = child
		check(label2 != null and absf(label2.position.y - 2.0) < 0.1,
				"стандартная капсула: метка на ~2.0 (y=%.2f)" % (label2.position.y if label2 else 0.0))

		c.queue_free()
		c2.queue_free()


## --- 19. Модель вместо капсулы (KayKit): метки из AABB, затухание, фолбэк. ---
func _test_model_visual() -> void:
		print("\n-- Модель вместо капсулы (KayKit) --")
		var rules := load("res://resources/rules/default_rules.tres") as BattleRules

		# Боец с моделью: «Воин» → Knight.glb (Node3D-корень с мешами).
		var c := CombatantFactory.create("Воин", Combatant.Team.PLAYER,
				Combatant.Row.FRONT, 62, 8, ActionLibrary.warrior_set())
		root.add_child(c)
		await physics_frame
		var meshes := c.visual.find_children("*", "MeshInstance3D", true, false)
		check(meshes.size() > 0, "визуал — модель с мешами (%d)" % meshes.size())
		check(c.marker != null, "маркер хода создан у модели")

		# Эталон: верх геометрии по глобальным трансформам (модель в дереве).
		var global_top := -1e9
		for m in meshes:
				var aabb: AABB = (m as MeshInstance3D).get_aabb()
				for i in 8:
						global_top = maxf(global_top, ((m as Node3D).global_transform * aabb.get_endpoint(i)).y)
		var top := CombatantFactory._visual_top(c)
		check(absf(top - global_top) < 0.25,
				"_visual_top сходится с глобальным AABB модели (%.2f ≈ %.2f)" % [top, global_top])

		var name_label: Label3D = null
		for child in c.get_children():
				if child is Label3D and child.text == "Воин":
						name_label = child
		check(name_label != null and absf(name_label.position.y - (top + 0.3)) < 0.01,
				"метка имени на top+0.3 (y=%.2f)" % (name_label.position.y if name_label else 0.0))
		check(top > 2.0, "модель выше капсулы (top=%.2f)" % top)
		check(c.marker.position.y > name_label.position.y, "маркер выше метки имени")

		# Смерть: _on_died не падает на Node3D-корне, затухание — всем мешам.
		c.initialize(rules)
		c.take_damage(99999)
		check(not c.is_alive(), "боец мёртв")
		var faded := true
		for m in meshes:
				if (m as GeometryInstance3D).transparency < 0.5:
						faded = false
		check(faded, "смерть затухает все меши модели")

		# Новый бой: initialize снимает затухание (боец не остаётся «призраком»).
		c.initialize(rules)
		var restored := true
		for m in meshes:
				if (m as GeometryInstance3D).transparency > 0.05:
						restored = false
		check(restored, "initialize снимает затухание между боями")

		# Суффикс номера: «Гоблин-1» маппится на «Гоблин» (модель Rogue).
		var g := CombatantFactory.create("Гоблин-1", Combatant.Team.ENEMY,
				Combatant.Row.FRONT, 24, 7, ActionLibrary.goblin_set())
		root.add_child(g)
		await physics_frame
		check(g.visual.find_children("*", "MeshInstance3D", true, false).size() > 0,
				"суффикс «-1» маппится на базовое имя (Гоблин)")

		# Незнакомое имя — фолбэк на капсулу.
		var f := CombatantFactory.create("Незнакомец", Combatant.Team.ENEMY,
				Combatant.Row.FRONT, 24, 7, ActionLibrary.goblin_set())
		root.add_child(f)
		check(f.visual is MeshInstance3D, "незнакомое имя — фолбэк на капсулу")

		c.queue_free()
		g.queue_free()
		f.queue_free()


## --- 20. Поражение в headless: возврат в EXPLORATION без reload. ---
func _test_world_defeat() -> void:
		print("\n-- Поражение в headless --")
		var world := await _load_world()
		var flow: GameFlow = world.get_node("GameFlow")
		var arena: BattleArena = world.get_node("BattleArena")
		var player: PlayerExploration = world.get_node("ExplorationMode/Player")
		var patrol_c: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolC")

		player.global_position = patrol_c.global_position + Vector3(0.5, 0.9, 0.5)
		for i in range(30):
				await physics_frame
		check(flow.state == GameFlow.State.BATTLE, "вход в aggro-радиус включает бой")
		check(current_scene == null, "headless: current_scene нет (reload недоступен)")

		for c in arena.bm.combatants:
				if c.team == Combatant.Team.PLAYER:
						c.take_damage(99999)
		arena.bm.end_turn()
		for i in range(5):
				await physics_frame
		check(flow.state == GameFlow.State.EXPLORATION,
				"поражение в headless возвращает EXPLORATION (не застревает в TRANSITION)")
		check(not arena.visible, "арена скрыта после поражения")
		check(world.get_node("ExplorationMode").visible, "исследование видно после поражения")
		check(is_instance_valid(patrol_c) and not patrol_c.is_aggro_triggered(),
				"патруль сбросил aggro и остался в мире")
		world.queue_free()


## --- 21. Клик-путь целиком: push_input → рейкаст → притяжка к навмешу. ---
func _test_click_input_path() -> void:
		print("\n-- Клик-путь через push_input --")
		var world := await _load_world()
		var player: PlayerExploration = world.get_node("ExplorationMode/Player")
		var camera: Camera3D = player.camera
		check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "режим клик-движения: курсор виден")

		# Наводим камеру вниз: клик в центр экрана должен попасть в пол перед игроком.
		player.head.rotation.x = deg_to_rad(-50.0)
		await physics_frame
		var vp := player.get_viewport()
		var center := vp.get_visible_rect().size * 0.5
		if center.x < 1.0:
				center = Vector2(576, 324)
		var from := camera.project_ray_origin(center)
		var dir := camera.project_ray_normal(center)
		check(dir.y < -0.1, "камера смотрит вниз (dir.y=%.2f)" % dir.y)

		# Эталон: пересечение луча из центра экрана с полом (y=0).
		var t := (0.0 - from.y) / dir.y
		var expected: Vector3 = from + dir * t

		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		ev.position = center
		vp.push_input(ev)
		check(player.has_move_target(), "push_input дошёл до контроллера, цель установлена")
		if player.has_move_target():
				var d := Vector2(
						player.nav_agent.target_position.x - expected.x,
						player.nav_agent.target_position.z - expected.z
				).length()
				check(d < 1.0, "цель клика совпадает с ожидаемой точкой пола (%.2f)" % d)
		player.cancel_move_target()
		world.queue_free()


## --- 22. Хореография ближнего боя: подход → удар → возврат → конец хода. ---
func _test_melee_choreography() -> void:
		print("\n-- Хореография ближнего боя (animations on) --")
		var rules := load("res://resources/rules/default_rules.tres") as BattleRules
		var bm := BattleManager.new()
		bm.rules = rules
		bm.animations_enabled = true   # headless: форсируем игровой путь
		root.add_child(bm)
		var formation := Formation.new()
		root.add_child(formation)
		var warrior := CombatantFactory.create("Воин", Combatant.Team.PLAYER,
				Combatant.Row.FRONT, 62, 99, ActionLibrary.warrior_set())
		var goblin := CombatantFactory.create("Гоблин", Combatant.Team.ENEMY,
				Combatant.Row.FRONT, 40, 1, ActionLibrary.goblin_set())
		root.add_child(warrior)
		root.add_child(goblin)

		# Лямбды GDScript захватывают локальные переменные ПО ЗНАЧЕНИЮ —
		# статистика через словарь (ссылочный тип).
		var stats := {"count": 0, "effect": -1}
		bm.action_resolved.connect(func(_a, _act, _t, effect):
				stats.count += 1
				stats.effect = effect)

		bm.start_battle([warrior], [goblin], formation)
		check(bm.current_combatant == warrior, "первым ходит самый быстрый")
		check(absf(warrior.rotation.y - PI / 2.0) < 0.01,
				"игрок развёрнут к врагам (+X): rotation.y=%.2f" % warrior.rotation.y)
		check(absf(goblin.rotation.y + PI / 2.0) < 0.01,
				"враг развёрнут к игрокам (-X): rotation.y=%.2f" % goblin.rotation.y)

		var home := warrior.global_position
		var ap_before := warrior.current_ap
		var attack: ActionData = ActionLibrary.BASIC_ATTACK
		check(bm.perform_action(warrior, attack, goblin), "perform_action принят")
		check(bm.is_animating(), "последовательность играет (is_animating)")
		check(warrior.current_ap == ap_before - attack.ap_cost,
				"AP списан сразу: экономика синхронна")
		check(goblin.hp == goblin.max_hp and stats.count == 0,
				"урона ещё нет: HP/журнал обновятся в момент удара")

		# Подход: через несколько кадров боец сместился к цели, но не дошёл.
		for i in range(8):
				await physics_frame
		var dist_home := warrior.global_position.distance_to(home)
		var dist_target := warrior.global_position.distance_to(goblin.global_position)
		check(dist_home > 0.5 and dist_target < home.distance_to(goblin.global_position),
				"боец движется к цели (%.1f м от слота, %.1f м до цели)" % [dist_home, dist_target])
		check(warrior.global_position.distance_to(
						warrior.get_melee_strike_point(goblin)) > 0.1,
				"удар ещё не нанесён: боец не в точке удара")

		# Ждём завершения: урон применён, возврат в слот, ход перешёл.
		var frames := 0
		while (bm.is_animating() or bm.current_combatant == warrior) and frames < 400:
				await physics_frame
				frames += 1
		check(not bm.is_animating(), "последовательность завершена (кадров: %d)" % frames)
		check(goblin.hp < goblin.max_hp,
				"урон применён в момент удара (%d/%d)" % [goblin.hp, goblin.max_hp])
		check(stats.effect > 0, "action_resolved пришёл с эффектом (-%d HP)" % stats.effect)
		check(stats.count == 1, "action_resolved ровно один раз")
		check(warrior.global_position.distance_to(home) < 0.05,
				"боец вернулся в слот (%.3f м)" % warrior.global_position.distance_to(home))
		check(bm.current_combatant == goblin, "ход перешёл после возврата")
		warrior.queue_free()
		goblin.queue_free()
		bm.queue_free()
		formation.queue_free()


## --- 23. Снаряд: замах → полёт → попадание в момент урона. ---
func _test_projectile_flight() -> void:
		print("\n-- Снаряд дальнего боя (animations on) --")
		var rules := load("res://resources/rules/default_rules.tres") as BattleRules
		var bm := BattleManager.new()
		bm.rules = rules
		bm.animations_enabled = true
		root.add_child(bm)
		var formation := Formation.new()
		root.add_child(formation)
		var archer := CombatantFactory.create("Лучник", Combatant.Team.PLAYER,
				Combatant.Row.FRONT, 35, 99, ActionLibrary.archer_set())
		var goblin := CombatantFactory.create("Гоблин", Combatant.Team.ENEMY,
				Combatant.Row.FRONT, 40, 1, ActionLibrary.goblin_set())
		root.add_child(archer)
		root.add_child(goblin)
		bm.start_battle([archer], [goblin], formation)

		var shot: ActionData = ActionLibrary.BASIC_SHOT
		check(bm.perform_action(archer, shot, goblin), "выстрел принят")
		check(bm.is_animating(), "последовательность выстрела играет")

		# Замах: снаряда и урона ещё нет.
		for i in range(4):
				await physics_frame
		check(root.find_children("*", "Projectile", true, false).is_empty()
						and goblin.hp == goblin.max_hp,
				"за время замаха снаряда и урона ещё нет")

		# Полёт: снаряд в дереве и приближается к груди цели.
		for i in range(12):
				await physics_frame
		var projectiles := root.find_children("*", "Projectile", true, false)
		check(projectiles.size() == 1, "снаряд заспавнен и один (%d)" % projectiles.size())
		var aim := goblin.global_position + Vector3(0, 1.0, 0)
		var start_dist := 1e9
		if not projectiles.is_empty():
				start_dist = (projectiles[0] as Projectile).global_position.distance_to(aim)
		for i in range(8):
				await physics_frame
		var flying := root.find_children("*", "Projectile", true, false)
		if not flying.is_empty():
				var d := (flying[0] as Projectile).global_position.distance_to(aim)
				check(d < start_dist, "снаряд летит к цели (%.1f → %.1f м)" % [start_dist, d])
		else:
				check(false, "снаряд исчез раньше попадания")

		# Завершение: урон, снаряд ликвидирован, ход перешёл.
		var frames := 0
		while (bm.is_animating() or bm.current_combatant == archer) and frames < 300:
				await physics_frame
				frames += 1
		check(goblin.hp < goblin.max_hp, "урон применён по прибытии снаряда")
		check(root.find_children("*", "Projectile", true, false).is_empty(),
				"снаряд ликвидирован")
		check(not bm.is_animating() and bm.current_combatant == goblin,
				"ход перешёл после попадания")

		# Самоликвидация: цель пала в полёте — снаряд исчезает без ошибки.
		var dummy := CombatantFactory.create("Незнакомец", Combatant.Team.ENEMY,
				Combatant.Row.FRONT, 10, 1, ActionLibrary.goblin_set())
		root.add_child(dummy)
		var p := Projectile.new()
		p.kind = Projectile.Kind.ARROW
		root.add_child(p)
		p.global_position = Vector3(0, 1, 0)
		p.launch(dummy, dummy.global_position + Vector3(0, 1.0, 0))
		dummy.take_damage(999)
		for i in range(10):
				await physics_frame
		check(not is_instance_valid(p), "снаряд самоликвидируется по мёртвой цели")
		dummy.queue_free()
		archer.queue_free()
		goblin.queue_free()
		bm.queue_free()
		formation.queue_free()


## --- 24. Мгновенный путь в headless: анимации выключены по умолчанию. ---
func _test_instant_headless_path() -> void:
		print("\n-- Мгновенный путь (headless) --")
		var rules := load("res://resources/rules/default_rules.tres") as BattleRules
		var bm := BattleManager.new()
		bm.rules = rules
		root.add_child(bm)
		var formation := Formation.new()
		root.add_child(formation)
		var warrior := CombatantFactory.create("Воин", Combatant.Team.PLAYER,
				Combatant.Row.FRONT, 62, 99, ActionLibrary.warrior_set())
		var goblin := CombatantFactory.create("Гоблин", Combatant.Team.ENEMY,
				Combatant.Row.FRONT, 40, 1, ActionLibrary.goblin_set())
		root.add_child(warrior)
		root.add_child(goblin)
		bm.start_battle([warrior], [goblin], formation)

		check(not bm.animations_enabled, "в headless анимации выключены по умолчанию")
		var attack: ActionData = ActionLibrary.BASIC_ATTACK
		var ok := bm.perform_action(warrior, attack, goblin)
		check(ok and not bm.is_animating() and goblin.hp < goblin.max_hp
						and bm.current_combatant == goblin,
				"perform_action синхронен: урон и конец хода без ожидания")
		warrior.queue_free()
		goblin.queue_free()
		bm.queue_free()
		formation.queue_free()


## --- 25. Клипы KayKit на моделях: ретаргет Rig_Medium реально водит кости. ---
func _test_kaykit_clips() -> void:
		print("\n-- Клипы KayKit (ретаргет Rig_Medium) --")
		var c := CombatantFactory.create("Воин", Combatant.Team.PLAYER,
				Combatant.Row.FRONT, 62, 8, ActionLibrary.warrior_set())
		root.add_child(c)
		check(c.animator != null, "у модели есть AnimationPlayer")
		if c.animator != null:
				check(c.animator.has_animation("general/Idle_A"), "клип Idle_A доступен")
				check(c.animator.has_animation("move/Walking_A"), "клип Walking_A доступен")
				check(c.animator.has_animation("move/Running_A"), "клип Running_A доступен")
				check(c.animator.has_animation("general/Death_A"), "клип Death_A доступен")
				check((c.animator.get_animation("move/Walking_A") as Animation).loop_mode
								== Animation.LOOP_LINEAR, "клипы ходьбы зациклены")
				c.anim_die()
				check(c.animator.current_animation == "general/Death_A",
						"anim_die() запускает Death_A (%s)" % c.animator.current_animation)
				# Ретаргет реально водит кости: поза hips изменилась после кадров.
				var skel := c.visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
				var hips := skel.find_bone("hips")
				var rest := skel.get_bone_pose(hips)
				for i in range(20):
						await physics_frame
				check(skel.get_bone_pose(hips) != rest,
						"клипы реально двигают кости (ретаргет работает)")
		var capsule := CombatantFactory.create("Незнакомец", Combatant.Team.PLAYER,
				Combatant.Row.FRONT, 30, 8, ActionLibrary.goblin_set())
		root.add_child(capsule)
		check(capsule.animator == null, "у капсулы-фолбэка плеера нет (клипы не нужны)")
		c.queue_free()
		capsule.queue_free()


## --- 26. Патруль: движение по маршруту и остановка при агрессии. ---
func _test_patrol_enemy_moves_and_stops() -> void:
		print("\n-- Патруль: движение и остановка на aggro --")
		var world := await _load_world()
		var player: PlayerExploration = world.get_node("ExplorationMode/Player")
		var patrol_a: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolA")
		# Игрок в безопасном углу — не мешает патрулю.
		player.global_position = Vector3(0, 0.9, 20)
		await physics_frame

		var pos_before := patrol_a.global_position
		for i in range(90):
				await physics_frame
		var moved := patrol_a.global_position.distance_to(pos_before)
		check(moved > 0.5, "патруль двигается по маршруту (%.2f м за 1.5 с)" % moved)

		# Агрессия: игрок в радиусе — патруль замирает и просит GameFlow о бое.
		player.global_position = patrol_a.global_position + Vector3(1, 0.9, 0)
		for i in range(3):
				await physics_frame
		check(patrol_a.is_aggro_triggered(), "aggro сработал (флаг установлен)")
		var pos_after := patrol_a.global_position
		for i in range(60):
				await physics_frame
		var drift := patrol_a.global_position.distance_to(pos_after)
		check(drift < 0.1, "после aggro патруль не двигается (дрейф %.2f м)" % drift)
		world.queue_free()


## --- 27. Сбор группы: сосед в reinforcement_radius идёт отложенным
## подкреплением, сосед за радиусом остаётся патрулировать. ---
func _test_patrol_reinforcement() -> void:
		print("\n-- Патруль: сбор группы по reinforcement_radius --")
		var close := await _run_patrol_case(5.0)
		var far := await _run_patrol_case(30.0)
		check(bool(close["started"]) and int(close["combatants"]) == 6,
				"близко: бой с группой A (4 игрока + 2 гоблина), получено %d" % int(close["combatants"]))
		check(int(close["pending"]) == 1,
				"сосед в радиусе — отложенное подкрепление (pending %d)" % int(close["pending"]))
		check(bool(far["started"]) and int(far["combatants"]) == 6,
				"далеко: бой только с группой A (%d бойцов)" % int(far["combatants"]))
		check(int(far["pending"]) == 0,
				"сосед за радиусом — подкрепления нет (pending %d)" % int(far["pending"]))


## Замораживаем A и B, расставляем, отпускаем A: агрессия → сбор группы.
## Возвращает {started, combatants, pending} в момент старта боя.
func _run_patrol_case(separation: float) -> Dictionary:
		var world := await _load_world()
		var flow: GameFlow = world.get_node("GameFlow")
		var arena: BattleArena = world.get_node("BattleArena")
		var player: PlayerExploration = world.get_node("ExplorationMode/Player")
		var patrol_a: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolA")
		var patrol_b: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolB")
		patrol_a.set_physics_process(false)
		patrol_b.set_physics_process(false)
		patrol_a.global_position = Vector3(0, 0, 0)
		patrol_b.global_position = Vector3(separation, 0, 0)
		player.global_position = Vector3(1, 0.9, 0)
		patrol_a.set_physics_process(true)
		for i in range(5):
				await physics_frame
		var result := {
				"started": flow.state == GameFlow.State.BATTLE,
				"combatants": arena.bm.combatants.size(),
				"pending": flow._pending_reinforcements.size(),
		}
		world.queue_free()
		return result


## --- 28. Path-check подкрепления: близкая цель — ответит, далёкая — нет. ---
func _test_patrol_alert_response() -> void:
		print("\n-- Патруль: path-check и ETA --")
		var world := await _load_world()
		var patrol_a: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolA")
		var close_loc := patrol_a.global_position + Vector3(5, 0, 0)
		var resp: Dictionary = patrol_a.alert_to_battle(close_loc)
		check(bool(resp["will_respond"]), "близкая цель (5 м): патруль ответит")
		check(int(resp["eta_rounds"]) >= 2,
				"ETA не меньше min_reinforcement_round (получено %d)" % int(resp["eta_rounds"]))
		check(float(resp["path_length"]) > 4.5 and float(resp["path_length"]) < 6.5,
				"путь ≈ 5 м по навмешу (%.2f м)" % float(resp["path_length"]))
		var far_loc := patrol_a.global_position + Vector3(40, 0, 40)
		var resp_far: Dictionary = patrol_a.alert_to_battle(far_loc)
		check(not bool(resp_far["will_respond"]),
				"далёкая цель: путь > max_reinforcement_path — отказ")
		world.queue_free()


## --- 29. Отложенное подкрепление: раунд 1 — группа A; раунд 2 — B прибыл. ---
func _test_patrol_delayed_reinforcement() -> void:
		print("\n-- Патруль: подкрепление с задержкой --")
		var world := await _load_world()
		var flow: GameFlow = world.get_node("GameFlow")
		var arena: BattleArena = world.get_node("BattleArena")
		var player: PlayerExploration = world.get_node("ExplorationMode/Player")
		var patrol_a: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolA")
		var patrol_b: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolB")
		patrol_a.set_physics_process(false)
		patrol_b.set_physics_process(false)
		patrol_a.global_position = Vector3(0, 0, 0)
		patrol_b.global_position = Vector3(5, 0, 0)   # путь ≈ 5 м → ETA 2 раунда
		player.global_position = Vector3(1, 0.9, 0)
		patrol_a.set_physics_process(true)
		for i in range(5):
				await physics_frame
		check(flow.state == GameFlow.State.BATTLE, "бой начался с группой A")
		var initial := arena.bm.combatants.size()
		check(initial == 6, "раунд 1: 4 игрока + 2 гоблина A (получено %d)" % initial)

		# Крутим ходы до раунда 2: игроки — end_turn, врагов ведёт EnemyAI.
		var guard := 0
		while arena.bm.round_number < 2 and guard < 600 and not arena.bm.is_battle_over:
				guard += 1
				var cc := arena.bm.current_combatant
				if cc != null and cc.team == Combatant.Team.PLAYER:
						arena.bm.end_turn()
				await physics_frame
		check(arena.bm.round_number >= 2 and not arena.bm.is_battle_over,
				"раунд 2 наступил (кадров: %d)" % guard)
		var post := arena.bm.combatants.size()
		check(post == initial + 2,
				"B прибыл в раунд 2 (гоблин + шаман): %d → %d" % [initial, post])
		check(flow._pending_reinforcements.is_empty(), "очередь подкреплений пуста")
		world.queue_free()


## --- 30. Ранняя победа: отложенное подкрепление отменяется, патруль жив. ---
func _test_patrol_early_victory() -> void:
		print("\n-- Патруль: ранняя победа отменяет подкрепление --")
		var world := await _load_world()
		var flow: GameFlow = world.get_node("GameFlow")
		var arena: BattleArena = world.get_node("BattleArena")
		var player: PlayerExploration = world.get_node("ExplorationMode/Player")
		var patrol_a: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolA")
		var patrol_b: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolB")
		patrol_a.set_physics_process(false)
		patrol_b.set_physics_process(false)
		patrol_a.global_position = Vector3(0, 0, 0)
		patrol_b.global_position = Vector3(5, 0, 0)
		player.global_position = Vector3(1, 0.9, 0)
		patrol_a.set_physics_process(true)
		for i in range(5):
				await physics_frame
		check(flow.state == GameFlow.State.BATTLE, "бой начался")
		check(flow._pending_reinforcements.size() == 1, "B — отложенное подкрепление")

		# Добиваем группу A в раунде 1 — бой кончается раньше ETA B (2 раунда).
		for c in arena.bm.combatants:
				if c.team == Combatant.Team.ENEMY:
						c.take_damage(99999)
		arena.bm.end_turn()
		check(arena.bm.is_battle_over, "бой окончен в раунде 1 (B не успел)")
		await create_timer(flow.victory_banner_delay + 0.4).timeout
		check(flow.state == GameFlow.State.EXPLORATION, "возврат в исследование")
		check(not is_instance_valid(patrol_a), "побеждённый PatrolA удалён")
		check(is_instance_valid(patrol_b), "PatrolB жив (не успел вступить в бой)")
		check(is_instance_valid(patrol_b) and not patrol_b.is_aggro_triggered(),
				"PatrolB в обычном состоянии (не aggro)")
		check(flow._pending_reinforcements.is_empty(), "очередь подкреплений очищена")
		world.queue_free()


## --- 31. Заставка перехода: затемнение + эмблема; облёт камеры. ---
func _test_battle_transition() -> void:
		print("\n-- Заставка перехода --")
		var tr := BattleTransition.new()
		root.add_child(tr)
		await process_frame
		check(tr.get_child_count() >= 2, "заставка создала ColorRect и эмблему")
		var rect: ColorRect = null
		for ch in tr.get_children():
				if ch is ColorRect:
						rect = ch
						break
		check(rect != null, "ColorRect найден")
		if rect != null:
				check(rect.anchor_right == 1.0 and rect.anchor_bottom == 1.0,
						"ColorRect растянут на якорях 0..1")
		await tr.fade_in()
		if rect != null:
				check(rect.color.a >= 0.99,
						"после fade_in экран чёрен (alpha=%.2f)" % rect.color.a)
		await tr.fade_out()
		if rect != null:
				check(rect.color.a <= 0.01,
						"после fade_out экран прозрачен (alpha=%.2f)" % rect.color.a)
		tr.queue_free()

		# Облёт: в headless мгновенно ставит финальную позицию камеры.
		var packed := load("res://scenes/BattleArena.tscn") as PackedScene
		# instantiate() возвращает Node: без as BattleArena тип «протекает»
		# как Variant, и := на arena.battle_camera.global_position не выводится
		# (parse error «Cannot infer the type» до запуска любого теста).
		var arena: BattleArena = packed.instantiate() as BattleArena
		arena.auto_start = false
		root.add_child(arena)
		await physics_frame
		await arena.play_camera_sweep()
		var p := arena.battle_camera.global_position
		check(p.distance_to(Vector3(0, 11, 15)) < 0.5,
				"камера после облёта в финальной позе (%.1f, %.1f, %.1f)" % [p.x, p.y, p.z])
		arena.queue_free()


## --- 32. Прогрессия: опыт → уровень → очки характеристик. ---
func _test_rewards_progression() -> void:
		print("\n-- Прогрессия: опыт и уровень --")
		var p := CharacterProgression.new()
		var r := p.add_experience(60)
		check(not bool(r["leveled_up"]) and p.level == 1,
				"60 опыта: порог 100 не достигнут")
		r = p.add_experience(60)
		check(bool(r["leveled_up"]) and p.level == 2,
				"120 опыта: уровень 2")
		check(p.attribute_points == 5 and int(r["points_gained"]) == 5,
				"за уровень +5 очков характеристик")
		check(p.experience == 20, "опыт переносится на следующий порог (20)")
		check(p.spend_point("strength") and int(p.attributes["strength"]) == 6
						and p.attribute_points == 4, "очко тратится на атрибут")
		check(not p.spend_point("нет_такого"), "неизвестный атрибут отклонён")


## --- 33. Награды после боя: опыт, лут в инвентарь, удаление патруля. ---
func _test_rewards_loot_and_level_up() -> void:
		print("\n-- Награды после боя --")
		var world := await _load_world()
		var flow: GameFlow = world.get_node("GameFlow")
		var arena: BattleArena = world.get_node("BattleArena")
		var player: PlayerExploration = world.get_node("ExplorationMode/Player")
		var patrol_c: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolC")
		# Соседей замораживаем: бой детерминированно один на один с бугаем
		# (PatrolB в дереве раньше PatrolC — без заморозки возможна гонка
		# «кто заметил первым», и отряд в бою будет B, а не C).
		world.get_node("ExplorationMode/PatrolEnemies/PatrolA").set_physics_process(false)
		world.get_node("ExplorationMode/PatrolEnemies/PatrolB").set_physics_process(false)
		# Гарантированный лут для детерминизма (шанс бугая 0.8 — ГСЧ):
		# тест проверяет механику начисления, а не случайность.
		flow.enemy_catalog["brute"]["loot"] = [
				{"item": "test_hide", "chance": 1.0, "amount": 2}]
		player.global_position = patrol_c.global_position + Vector3(0.5, 0.9, 0.5)
		for i in range(30):
				await physics_frame
		check(flow.state == GameFlow.State.BATTLE, "бой начался (aggro бугая)")

		for c in arena.bm.combatants:
				if c.team == Combatant.Team.ENEMY:
						c.take_damage(99999)
		arena.bm.end_turn()
		await create_timer(flow.victory_banner_delay + 0.4).timeout
		check(flow.state == GameFlow.State.EXPLORATION, "возврат в исследование")
		var progression_seen := false
		for c in arena.bm.combatants:
				if c.team == Combatant.Team.PLAYER and c.progression != null:
						progression_seen = true
						check(c.progression.experience == 60,
								"%s получил 60 опыта бугая (%d)" % [
										c.display_name, c.progression.experience])
		check(progression_seen, "у игроков есть прогрессия")
		check(flow.inventory.count("test_hide") == 2,
				"лут в инвентаре: test_hide ×2 (%d)" % flow.inventory.count("test_hide"))
		check(not is_instance_valid(patrol_c), "побеждённый патруль удалён")
		world.queue_free()


## --- 34. Эффекты атрибутов: vitality → max HP, кламп HP вниз. ---
func _test_attribute_effects() -> void:
		print("\n-- Эффекты атрибутов --")
		var rules := BattleRules.new()
		var c := CombatantFactory.create("Воин-тест", Combatant.Team.PLAYER,
				Combatant.Row.FRONT, 60, 10, ActionLibrary.warrior_set())
		root.add_child(c)
		c.base_max_hp = 60
		c.max_hp = 60
		c.initialize(rules)
		check(c.max_hp == 60, "дефолтные атрибуты (все 5): max_hp = base (60)")
		c.progression.attributes["vitality"] = 7
		c.apply_attribute_bonuses()
		check(c.max_hp == 70, "vitality 7: +10 max HP → 70 (получено %d)" % c.max_hp)
		c.progression.attributes["strength"] = 8
		check(c.progression.attributes["strength"] == 8, "strength 8 установлен")
		# Хуже дефолта XP-механика не бывает — клампим HP вниз честно.
		c.hp = 70
		c.progression.attributes["vitality"] = 6
		c.apply_attribute_bonuses()
		check(c.max_hp == 65 and c.hp == 65,
                "vitality 7→6: max_hp 70→65, hp клампится вниз (получено %d/%d)"
						% [c.hp, c.max_hp])
		c.queue_free()


## --- 35. Экран персонажей: toggle, трата очков через кнопки, инвентарь. ---
func _test_character_screen() -> void:
		print("\n-- Экран персонажей --")
		var cs := CharacterScreen.new()
		root.add_child(cs)
		await physics_frame
		check(cs._content != null, "CharacterScreen создал контент")
		check(not cs._visible, "по умолчанию скрыт")

		var c := CombatantFactory.create("Тест-боец", Combatant.Team.PLAYER,
				Combatant.Row.FRONT, 50, 10, ActionLibrary.warrior_set())
		root.add_child(c)
		c.base_max_hp = 50
		c.max_hp = 50
		c.hp = 50
		c.progression.attribute_points = 3
		c.progression.attributes["strength"] = 5

		var inv := Inventory.new()
		inv.add_item("test_item", 2)
		var roster: Array[Combatant] = [c]
		cs.toggle(roster, inv)
		check(cs._visible, "toggle открыл экран")
		cs._on_spend(c, "strength")
		check(int(c.progression.attributes["strength"]) == 6
						and c.progression.attribute_points == 2,
				"очко потрачено через экран: сила 5→6, осталось 2")
		# Два очка в выносливость через экран: _on_spend сам зовёт
		# apply_attribute_bonuses — max HP растёт следом (50 → 55 → 60).
		cs._on_spend(c, "vitality")
		cs._on_spend(c, "vitality")
		check(int(c.progression.attributes["vitality"]) == 7 and c.max_hp == 60,
				"vitality 5→7 через экран: max_hp 50→60 (получено %d)" % c.max_hp)
		cs._close()
		check(not cs._visible, "close скрывает экран")
		c.queue_free()
		inv.queue_free()
		cs.queue_free()


## --- 36. Прогрессия переживает второй бой (те же объекты игроков). ---
func _test_progression_persists_across_battles() -> void:
		print("\n-- Прогрессия между боями --")
		var world := await _load_world()
		var flow: GameFlow = world.get_node("GameFlow")
		var arena: BattleArena = world.get_node("BattleArena")
		var player: PlayerExploration = world.get_node("ExplorationMode/Player")
		var patrol_c: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolC")
		var patrol_a: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolA")
		var patrol_b: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolB")
		# Соседей замораживаем (детерминированные бои 1-на-1: A и B в дереве
		# раньше C и могут заметить игрока первыми). A размораживаем перед
		# боем 2 — его aggro идёт из _physics_process.
		patrol_a.set_physics_process(false)
		patrol_b.set_physics_process(false)
		# Без лута: тест про XP, а не про ГСЧ.
		flow.enemy_catalog["brute"]["loot"] = []
		flow.enemy_catalog["goblin"]["loot"] = []
		# И без наград квестов: они дали бы 100+ XP и сломали точную
		# арифметику прогрессии ниже.
		flow.quest_log.reset_for_tests()

		# Бой 1: одиночный бугай (60 XP). Соседи вне reinforcement_radius —
		# бой один на один.
		player.global_position = patrol_c.global_position + Vector3(0.5, 0.9, 0.5)
		for i in range(30):
				await physics_frame
		check(flow.state == GameFlow.State.BATTLE, "бой 1 начался (бугай)")
		for c in arena.bm.combatants:
				if c.team == Combatant.Team.ENEMY:
						c.take_damage(99999)
		arena.bm.end_turn()
		await create_timer(flow.victory_banner_delay + 0.4).timeout

		var tracked: Combatant = null
		for c in arena.bm.combatants:
				if c.team == Combatant.Team.PLAYER and c.progression != null:
						tracked = c
						break
		check(tracked != null, "игрок с прогрессией найден")
		if tracked == null:
				world.queue_free()
				return
		check(tracked.progression.experience == 60,
				"после боя 1: 60 XP (получено %d)" % tracked.progression.experience)

		# Бой 2: два гоблина (25 × 2 = 50 XP) — те же объекты игроков,
		# прогрессия не пересоздаётся. A был заморожен с загрузки: позиция
		# детерминирована, оживляем перед телепортом.
		patrol_a.set_physics_process(true)
		player.global_position = patrol_a.global_position + Vector3(0.5, 0.9, 0.5)
		for i in range(30):
				await physics_frame
		check(flow.state == GameFlow.State.BATTLE, "бой 2 начался (два гоблина)")
		for c in arena.bm.combatants:
				if c.team == Combatant.Team.ENEMY:
						c.take_damage(99999)
		arena.bm.end_turn()
		await create_timer(flow.victory_banner_delay + 0.4).timeout
		check(tracked.progression.level == 2,
				"уровень 2 после 60+50=110 XP (порог 100)")
		check(tracked.progression.experience == 10,
                "остаток опыта после порога: 110−100 = 10 (получено %d)"
						% tracked.progression.experience)
		check(tracked.progression.attribute_points == 5,
				"+5 очков за уровень (получено %d)" % tracked.progression.attribute_points)
		world.queue_free()


## Save/Load: полный раунд-трип. Формируем состояние (инвентарь с метаданными,
## золото, прогрессия, позиция игрока, живой и «зачищенный» патрули),
## сохраняем, СВОБОДИМ мир целиком, грузим свежий и восстанавливаем сейв —
## проверяем, что инвентарь, опыт, позиция и патрули совпали. Ловит регресс
## «сейв пишет заглушку / _apply_save_data ничего не восстанавливает».
func _test_save_load_roundtrip() -> void:
		print("\n-- Save/Load: раунд-трип через свежий мир --")
		var slot := "smoke_roundtrip"
		var save_path := "user://save_%s.save" % slot
		if FileAccess.file_exists(save_path):
				DirAccess.remove_absolute(save_path)

		var world := await _load_world()
		var flow: GameFlow = world.get_node("GameFlow")
		var player: PlayerExploration = world.get_node("ExplorationMode/Player")
		var integration: GameIntegration = world.get_node_or_null("GameIntegration")
		if integration == null:
				integration = GameIntegration.new()
				world.add_child(integration)
				await physics_frame
		var save_system: SaveSystem = integration.save_system

		# Состояние: инвентарь с метаданными + золото
		flow.inventory.clear_inventory()
		flow.inventory.add_item("iron_sword", 1, "Железный меч",
				Inventory.ItemType.WEAPON, Inventory.ItemRarity.UNCOMMON, 5, 100)
		flow.inventory.add_item("goblin_ear", 3, "Ухо гоблина",
				Inventory.ItemType.MATERIAL, Inventory.ItemRarity.COMMON, 1, 5)
		flow.inventory.gold = 250
		# Прогрессия первого игрока с прогрессией
		var tracked: Combatant = null
		for c in flow.battle_arena.players:
				if c.progression != null:
						tracked = c
						break
		check(tracked != null, "save/load: игрок с прогрессией найден")
		if tracked == null:
				world.queue_free()
				return
		tracked.progression.level = 2
		tracked.progression.experience = 40
		tracked.progression.attribute_points = 3
		tracked.progression.attributes["strength"] = 7
		# Позиция игрока — спавн (0, 0.9, 8); патруль C отводим в нестандартную
		# точку; патруль A «зачищаем» (как после победы в GameFlow).
		var player_pos := player.global_position
		var patrol_c: PatrolEnemy = world.get_node("ExplorationMode/PatrolEnemies/PatrolC")
		patrol_c.global_position = Vector3(9, 0, 7)
		world.get_node("ExplorationMode/PatrolEnemies/PatrolA").queue_free()
		await physics_frame

		check(save_system.save_game(slot), "save/load: save_game() записал файл")

		# Свежий мир: старый освобождаем сразу (сейв уже на диске); между
		# мирами обязан пройти кадр (см. _load_world).
		world.free()
		await physics_frame
		var world2 := await _load_world()
		var flow2: GameFlow = world2.get_node("GameFlow")
		var player2: PlayerExploration = world2.get_node("ExplorationMode/Player")
		var integration2: GameIntegration = world2.get_node_or_null("GameIntegration")
		if integration2 == null:
				integration2 = GameIntegration.new()
				world2.add_child(integration2)
				await physics_frame

		check(integration2.save_system.load_game(slot), "save/load: load_game() прочитал файл")

		# queue_free зачищенного патруля отложен до конца кадра, а игрок после
		# телепорта дозревает физикой (в мир2 он падает с высоты спавна):
		# даём миру осесть, только потом проверяем позицию и состав патрулей.
		for i in range(3):
				await physics_frame

		check(flow2.inventory.count("iron_sword") == 1
				and flow2.inventory.count("goblin_ear") == 3,
				"save/load: инвентарь восстановлен (меч + уши)")
		var info := flow2.inventory.get_item_info("iron_sword")
		check(int(info.get("value", 0)) == 100 and int(info.get("weight", 0)) == 5
				and int(info.get("type", -1)) == Inventory.ItemType.WEAPON,
				"save/load: метаданные меча не потеряны (value/weight/type)")
		check(flow2.inventory.gold == 250, "save/load: золото 250")
		var tracked2: Combatant = null
		for c in flow2.battle_arena.players:
				if c.progression != null:
						tracked2 = c
						break
		check(tracked2 != null and tracked2.progression.experience == 40
				and tracked2.progression.level == 2,
				"save/load: опыт/уровень прогрессии восстановлены")
		check(int(tracked2.progression.attributes.get("strength", 5)) == 7,
				"save/load: атрибут «сила» восстановлен")
		check(player2.global_position.distance_to(player_pos) < 0.05,
				"save/load: позиция игрока восстановлена")
		check(world2.get_node_or_null("ExplorationMode/PatrolEnemies/PatrolA") == null,
				"save/load: зачищенный PatrolA не восстановился")
		var pc2: PatrolEnemy = world2.get_node_or_null("ExplorationMode/PatrolEnemies/PatrolC")
		check(pc2 != null and pc2.global_position.distance_to(Vector3(9, 0, 7)) < 0.5,
				"save/load: позиция PatrolC восстановлена")

		# Прибрать за собой: слот не должен влиять на следующие прогоны
		DirAccess.remove_absolute(save_path)
		world2.queue_free()


## Экипировка: оружие даёт плоский бонус урона value/10 в _compute_damage,
## броня — плоское снижение входящего урона value/10 в take_damage; снятие
## возвращает предмет и базовые значения. Пустая экипировка → +0/-0.
func _test_equipment_effects() -> void:
		print("\n-- Экипировка: бонусы в бою --")
		var bm := _make_bm(BattleRules.new())
		var actor := _make_c("Рыцарь", Combatant.Team.PLAYER, Combatant.Row.FRONT,
				50, 10, ActionLibrary.warrior_set())
		var target := _make_c("Цель", Combatant.Team.PLAYER, Combatant.Row.FRONT,
				100, 10, ActionLibrary.goblin_set())

		var attack: ActionData = null
		for a in actor.actions:
				if a.type == ActionData.Type.ATTACK:
						attack = a
						break
		check(attack != null, "экипировка: атакующее действие найдено")
		if attack == null:
				bm.queue_free()
				actor.queue_free()
				target.queue_free()
				return
		target.hp = target.max_hp

		var base := bm._compute_damage(actor, attack)
		check(base == attack.power,
				"экипировка: без экипировки урон = power (%d)" % base)
		check(target.take_damage(20) == 20,
				"экипировка: без брони снимается ровно 20")
		target.hp = target.max_hp

		actor.equip_from_info(
				{"id": "iron_sword", "name": "Железный меч", "value": 100},
				Equipment.SLOT_WEAPON)
		check(bm._compute_damage(actor, attack) == base + 10,
				"экипировка: железный меч (value 100) даёт +10 → урон %d"
						% bm._compute_damage(actor, attack))

		target.equip_from_info(
				{"id": "chainmail", "name": "Кольчуга", "value": 80},
				Equipment.SLOT_ARMOR)
		check(target.take_damage(20) == 12,
				"экипировка: кольчуга (value 80) снижает урон 20 → 12")
		target.hp = target.max_hp

		var prev := target.unequip_slot(Equipment.SLOT_ARMOR)
		check(not prev.is_empty() and String(prev["id"]) == "chainmail",
				"экипировка: снятие возвращает предмет слота")
		check(target.take_damage(20) == 20,
				"экипировка: после снятия брони снова снимается 20")

		bm.queue_free()
		actor.queue_free()
		target.queue_free()


## Умения (спеллбук): база мага без «Метеора», разблокировка уровнем,
## применение к бойцу без дублей, чужой класс не получает чужих умений.
func _test_skills_unlock() -> void:
		print("\n-- Умения (спеллбук) --")
		var mage_prog := CharacterProgression.new()
		mage_prog.character_class = "mage"
		var base := SkillBook.base_actions("mage")
		var has_meteor := false
		var has_fireball := false
		for a in base:
				if a.display_name == "Метеор":
						has_meteor = true
				if a.display_name == "Огненный шар":
						has_fireball = true
		check(has_fireball and not has_meteor,
				"умения: база мага — «Огненный шар» есть, «Метеора» нет")

		var first := SkillBook.unlock_for_level(mage_prog)
		check(first.is_empty() and mage_prog.unlocked_skills.is_empty(),
				"умения: на 1 уровне магу нечего открывать")

		# 300 XP: пороги 100 → 150 → 225 — ровно 3-й уровень.
		var res := mage_prog.add_experience(300)
		var learned_names := []
		for s in res.get("skills_unlocked", []):
				learned_names.append((s as ActionData).display_name)
		check(mage_prog.level == 3 and "meteor" in mage_prog.unlocked_skills
						and learned_names.has("Метеор"),
				"умения: 300 XP → ур. 3, «Метеор» изучен (получено %s)"
						% str(learned_names))
		var nxt := SkillBook.next_locked_skill(mage_prog)
		check(not nxt.is_empty() and String(nxt["id"]) == "chain_lightning"
						and int(nxt["level"]) == 4,
				"умения: следующее для мага — «Цепная молния» (ур. 4)")

		var mage := _make_c("Маг-тест", Combatant.Team.PLAYER, Combatant.Row.BACK,
				30, 12, base)
		check(mage.apply_unlocked_skills(res.get("skills_unlocked", [])) == 1,
				"умения: «Метеор» добавлен в actions бойца")
		check(mage.apply_unlocked_skills(res.get("skills_unlocked", [])) == 0,
				"умения: повторное применение не создаёт дублей")

		var warrior_prog := CharacterProgression.new()
		warrior_prog.character_class = "warrior"
		warrior_prog.add_experience(300)
		check("meteor" not in warrior_prog.unlocked_skills
						and "crushing_strike" in warrior_prog.unlocked_skills,
				"умения: воин открывает своё, чужое «Метеор» не получает")
		mage.queue_free()


## Квесты: каталог с автоприёмом, события kill/collect/talk, завершение
## с сигналом, награда через GameFlow в инвентарь партии.
func _test_quest_log() -> void:
		print("\n-- Квесты (журнал) --")
		var log := QuestLog.new()
		root.add_child(log)
		await physics_frame
		check(log.get_quest("sw_watch") != null
						and log.get_quest("sw_watch").state == Quest.State.ACTIVE,
				"квесты: каталог построен, стартовый квест активен")

		# kill-квест: первый гоблин двигает цель, второй завершает с сигналом.
		var done: Array = []
		log.quest_completed.connect(func(q: Quest): done.append(q.id))
		log.on_event("kill", "goblin", 1)
		check(log.get_quest("sw_watch").progress_text().contains("1/2"),
				"квесты: цель-убийство двинулась (%s)"
						% log.get_quest("sw_watch").progress_text())
		var finished := log.on_event("kill", "goblin", 1)
		check(done.has("sw_watch") and finished.size() == 1
						and log.get_quest("sw_watch").is_completed(),
				"квесты: 2-й гоблин завершает квест с сигналом")
		check(log.on_event("kill", "goblin", 1).is_empty(),
				"квесты: завершённый квест не срабатывает повторно")

		# collect: уши — независимая цель третьего события.
		log.on_event("collect", "goblin_ear", 2)
		check(not log.get_quest("trophy_ears").is_completed(),
				"квесты: 2 из 3 ушей — квест ещё активен")
		log.on_event("collect", "goblin_ear", 1)
		check(log.get_quest("trophy_ears").is_completed(),
				"квесты: 3-е ухо завершает collect-квест")

		# talk: разговор с кузнецом завершает третий квест.
		log.on_event("talk", "blacksmith", 1)
		check(log.get_quest("smith_greeting").is_completed(),
				"квесты: разговор с кузнецом завершает talk-квест")

		# Мир: журнал живёт на GameFlow, награды приходят в инвентарь партии.
		var world := await _load_world()
		var flow: GameFlow = world.get_node("GameFlow")
		check(flow.quest_log != null
						and flow.quest_log.get_quest("sw_watch") != null,
				"квесты: GameFlow владеет журналом с каталогом")
		var gold_before := flow.inventory.gold
		var smith := flow.quest_log.get_quest("smith_greeting")
		flow._on_quest_completed(smith)
		check(flow.inventory.gold == gold_before + smith.reward_gold,
				"квесты: награда золотом пришла в инвентарь (+%d)" % smith.reward_gold)
		log.queue_free()
		world.queue_free()
