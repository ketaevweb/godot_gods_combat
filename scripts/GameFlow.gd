class_name GameFlow
extends Node
## Переключатель состояний «исследование → бой → возврат», как в оригинале:
## мир исследуется от первого лица, враг-патруль замечает игрока в радиусе
## агрессии — игра переключается в пошаговый бой от третьего лица. GameFlow
## единолично владеет сменой режимов и камерой; PatrolEnemy только сообщает
## о замеченном игроке, BattleArena не знает, откуда пришёл бой.
## ВАЖНО: узел GameFlow должен быть последним ребёнком World (после
## ExplorationMode и BattleArena), чтобы его _ready видел их готовыми.

enum State { EXPLORATION, BATTLE, TRANSITION }

## Пути к узлам мира, относительно GameFlow (он — последний ребёнок World,
## поэтому арена и исследование к моменту _ready уже готовы).
@export var exploration_mode_path: NodePath = ^"../ExplorationMode"
@export var player_path: NodePath = ^"../ExplorationMode/Player"
@export var battle_arena_path: NodePath = ^"../BattleArena"
@export var patrol_enemies_path: NodePath = ^"../ExplorationMode/PatrolEnemies"

## Русские названия лута для панели наград (ключ — item_id).
const LOOT_NAMES := {
	"goblin_ear": "Ухо гоблина",
	"brute_hide": "Шкура бугая",
	"shaman_charm": "Амулет шамана",
}

## Каталог врагов: id → параметры для CombatantFactory + награды (xp, лут).
## Механика «победы дают опыт / с врагов снимают шкуры» подтверждена
## источниками; ЧИСЛА (xp, шансы) — предположения, калибруются здесь.
@export var enemy_catalog: Dictionary = {
	"goblin": {
		"name": "Гоблин", "hp": 24, "speed": 7, "set": "goblin", "row": "front",
		"xp": 25,
		"loot": [{"item": "goblin_ear", "chance": 0.7, "amount": 1}],
	},
	"brute": {
		"name": "Бугай", "hp": 40, "speed": 9, "set": "warrior", "row": "front",
		"xp": 60,
		"loot": [{"item": "brute_hide", "chance": 0.8, "amount": 1}],
	},
	"shaman": {
		"name": "Шаман", "hp": 28, "speed": 10, "set": "mage", "row": "back",
		"xp": 45,
		"loot": [{"item": "shaman_charm", "chance": 0.5, "amount": 1}],
	},
}

## Пауза после победы, чтобы увидеть баннер (сек).
@export var victory_banner_delay: float = 1.2

var state: State = State.EXPLORATION

var exploration_mode: Node3D
var player: PlayerExploration
var battle_arena: BattleArena
## Общий инвентарь партии: item_id → количество (пополняется лутом побед).
var inventory: Inventory
## Журнал квестов партии: события kill/collect/talk двигают цели, награды
## начисляет _on_quest_completed (опыт с умениями, золото, предметы).
var quest_log: QuestLog
## Экран персонажей/инвентаря (клавиша C, только в исследовании).
var _character_screen: CharacterScreen = null

## Патрули мира (подключаются к aggro в _ready).
var _patrol_enemies: Array[PatrolEnemy] = []
## Патрули — участники ТЕКУЩЕГО боя (инициатор + прибывшие подкрепления):
## при победе удаляются из мира, при поражении сбрасывают агрессию.
var _active_patrols: Array[PatrolEnemy] = []
## Отложенные подкрепления: {"patrol", "eta_round", "combatants"}. Бойцы
## создаются в момент агрессии, но вступают в бой в свой ETA-раунд
## (add_combatants_late); ранняя победа отменяет прибытие.
var _pending_reinforcements: Array[Dictionary] = []


func _ready() -> void:
	# Добавляем себя в группу для доступа из других скриптов
	add_to_group("game_flow")
	
	# NodePath-экспорты разрешаем вручную: это документированный механизм,
	# надёжный и при ручной сборке .tscn (без редактора).
	exploration_mode = get_node(exploration_mode_path) as Node3D
	player = get_node(player_path) as PlayerExploration
	battle_arena = get_node(battle_arena_path) as BattleArena
	_setup_patrol_enemies()
	inventory = Inventory.new()
	inventory.name = "Inventory"
	add_child(inventory)
	quest_log = QuestLog.new()
	quest_log.name = "QuestLog"
	add_child(quest_log)
	quest_log.quest_completed.connect(_on_quest_completed)
	_character_screen = CharacterScreen.new()
	add_child(_character_screen)
	player.character_screen_requested.connect(_on_character_screen_requested)
	battle_arena.set_battle_active(false)
	battle_arena.bm.battle_ended.connect(_on_battle_ended)
	player.camera.current = true
	# Курсорный режим принадлежит игроку (по умолчанию — клик-движение,
	# Esc переключает): PlayerExploration применил его в своём _ready.


## Подключение патрулей мира. Контейнер PatrolEnemies строит ExplorationScene
## процедурно (ExplorationMode/PatrolEnemies); статичные BattleTrigger-зоны
## из World.tscn удалены на старте — PatrolEnemy заменяет их (BattleTrigger.gd
## остаётся в проекте как задел для будущих «засад»).
func _setup_patrol_enemies() -> void:
	var container := get_node_or_null(patrol_enemies_path)
	if container == null:
		return
	for child in container.get_children():
		if child is PatrolEnemy:
			child.aggro.connect(_on_patrol_aggro)
			_patrol_enemies.append(child)


## Клавиша C: экран персонажей/инвентаря. Только в исследовании — в бою
## и во время перехода запрос молча отклоняется.
func _on_character_screen_requested() -> void:
	if state != State.EXPLORATION:
		return
	_character_screen.toggle(battle_arena.players, inventory, quest_log)


## Агрессия патруля: инициатор собирает соседей в reinforcement_radius —
## радиус считается ОТ ИНИЦИАТОРА («кто первый заметил, тот и приводит»,
## как в оригинале), не от игрока. Но сосед вступает в бой не мгновенно:
## каждый проходит path-check (alert_to_battle) и становится отложенным
## подкреплением со своим ETA в раундах — быстрое добивание инициатора
## отменяет его прибытие.
func _on_patrol_aggro(_player: Node3D, initiator: PatrolEnemy) -> void:
	if state != State.EXPLORATION:
		# Проигравший «гонку» в одном кадре патруль (два заметили игрока
		# одновременно) остался бы замороженным: mark_aggro уже поставлен,
		# а бой запустит другой — отпускаем его обратно в патруль.
		initiator.reset_aggro()
		return
	state = State.TRANSITION
	_active_patrols.clear()
	_pending_reinforcements.clear()
	initiator.mark_aggro()
	_active_patrols.append(initiator)
	var battle_loc := initiator.global_position
	for e in _patrol_enemies:
		if e == initiator or not is_instance_valid(e) or e.is_aggro_triggered():
			continue
		if initiator.global_position.distance_to(e.global_position) > initiator.reinforcement_radius:
			continue
		var resp: Dictionary = e.alert_to_battle(battle_loc)
		if not bool(resp["will_respond"]):
			continue
		_pending_reinforcements.append({
			"patrol": e,
			"eta_round": int(resp["eta_rounds"]),
			"combatants": _make_combatants_for(e),
		})
	# Сбор группы синхронный (позиции патрулей ещё стабильны), а переключение
	# режимов откладываем на конец кадра — единая семантика перехода.
	_begin_battle_with_initiator.call_deferred()


## Сборка бойцов отряда по каталогу. Дубликаты получают суффикс
## («Гоблин-2»): различимы в UI и журнале; модель подбирается по базовому
## имени (CombatantFactory._model_key отрезает суффикс).
func _make_combatants_for(patrol: PatrolEnemy) -> Array[Combatant]:
	var list: Array[Combatant] = []
	var n := patrol.enemy_group.size()
	for i in n:
		var id := String(patrol.enemy_group[i])
		var cfg: Dictionary = enemy_catalog.get(id, enemy_catalog["goblin"])
		var row := Combatant.Row.BACK if String(cfg["row"]) == "back" else Combatant.Row.FRONT
		var display := String(cfg["name"])
		if n > 1:
			display = "%s-%d" % [display, i + 1]
		list.append(CombatantFactory.create(display, Combatant.Team.ENEMY, row,
			int(cfg["hp"]), int(cfg["speed"]), _actions_for_set(String(cfg["set"]))))
	return list


func _begin_battle_with_initiator() -> void:
	if _active_patrols.is_empty():
		state = State.EXPLORATION
		return
	exploration_mode.process_mode = Node.PROCESS_MODE_DISABLED
	exploration_mode.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var enemy_combatants := _make_combatants_for(_active_patrols[0])

	# 1. Заставка: затемнение + эмблема (под ним ещё видно исследование).
	var transition := BattleTransition.new()
	add_child(transition)
	await transition.fade_in()
	if not is_instance_valid(self):
		return

	# 2. Пока экран чёрный: показываем арену, расставляем бойцов БЕЗ первого
	#    хода, переключаем камеру и облетаем арену — зритель не видит
	#    «прыжка» камеры и мгновенной расстановки.
	battle_arena.set_battle_active(true)
	if not battle_arena.bm.round_started.is_connected(_on_battle_round):
		battle_arena.bm.round_started.connect(_on_battle_round)
	battle_arena.begin_battle(enemy_combatants, true)
	battle_arena.battle_camera.current = true
	await battle_arena.play_camera_sweep()
	if not is_instance_valid(self):
		return

	# 3. Экран открывается: арена с бойцами в слотах, камера в финальной позе.
	await transition.fade_out()
	if is_instance_valid(transition):
		transition.queue_free()

	# 4. Первый ход — только теперь. round_started(1) эмитится при
	#    state == TRANSITION, поэтому _on_battle_round его отсеет:
	#    подкрепление не может «прибыть» в раунд 1 (min_reinforcement_round).
	battle_arena.bm.begin_first_turn()
	state = State.BATTLE


## Прибытие отложенных подкреплений: eta_round <= текущий раунд.
func _on_battle_round(round_number: int) -> void:
	if state != State.BATTLE:
		return
	var arrived: Array[Dictionary] = []
	for pending in _pending_reinforcements:
		if int(pending["eta_round"]) <= round_number:
			arrived.append(pending)
	for pending in arrived:
		var combatants: Array[Combatant] = pending["combatants"]
		# Бойцы создавались вне дерева: сначала сцена арены (нужны глобальные
		# трансформы — formation.register ставит global_position), потом бой.
		for c in combatants:
			battle_arena.add_child(c)
			battle_arena.enemies.append(c)
		battle_arena.bm.add_combatants_late(combatants)
		_active_patrols.append(pending["patrol"])
		_pending_reinforcements.erase(pending)


## Бойцы отложенного подкрепления, не успевшие вступить в бой, — узлы вне
## дерева (созданы при агрессии, в сцену не добавлялись). Освобождаем явно:
## ни reload_current_scene, ни арена их не уберут.
func _discard_pending() -> void:
	for pending in _pending_reinforcements:
		for c in pending["combatants"]:
			if is_instance_valid(c) and not c.is_inside_tree():
				c.queue_free()
	_pending_reinforcements.clear()


func _on_battle_ended(player_won: bool) -> void:
	if state != State.BATTLE:
		return
	state = State.TRANSITION
	if not player_won:
		if get_tree().current_scene != null:
			_discard_pending()
			get_tree().reload_current_scene()
		else:
			# headless / нет current_scene: не оставляем мир в TRANSITION.
			for p in _active_patrols:
				if is_instance_valid(p):
					p.reset_aggro()
			for pending in _pending_reinforcements:
				if is_instance_valid(pending["patrol"]):
					pending["patrol"].reset_aggro()
			_active_patrols.clear()
			_discard_pending()
			state = State.EXPLORATION
			_return_to_exploration()
		return
	# Даём увидеть баннер победы, затем награды и возврат в исследование.
	await get_tree().create_timer(victory_banner_delay).timeout
	if not is_instance_valid(self):
		return
	_grant_rewards()
	# Панель наград держит арену открытой до «Продолжить». Headless-прогон
	# панель строит, но не кликает: сигнал не ждём, тесты не зависнут.
	if DisplayServer.get_name() != "headless":
		await battle_arena.ui.rewards_closed
		if not is_instance_valid(self):
			return
	# Победа: побеждённые патрули уходят из мира (территория зачищена).
	for p in _active_patrols:
		if is_instance_valid(p):
			p.queue_free()
	_active_patrols.clear()
	_discard_pending()
	_return_to_exploration()


## Награды победы: опыт, уровни, очки характеристик, лут, анимация победы.
## Опыт и лут — из enemy_catalog по побеждённым врагам; опыт получают все
## живые игроки; лут — в общий инвентарь партии.
func _grant_rewards() -> void:
	var total_xp := 0
	var loot: Array[Dictionary] = []
	for c in battle_arena.bm.combatants:
		if c.team != Combatant.Team.ENEMY or c.is_alive():
			continue
		var cfg := _catalog_entry_for(c.display_name)
		total_xp += int(cfg.get("xp", 0))
		for drop in cfg.get("loot", []):
			if randf() < float(drop["chance"]):
				loot.append({
					"item": String(drop["item"]),
					"amount": int(drop["amount"]),
					"name": String(LOOT_NAMES.get(drop["item"], drop["item"])),
				})
	var level_results: Array[Dictionary] = []
	for c in battle_arena.bm.combatants:
		if c.team == Combatant.Team.PLAYER and c.is_alive() and c.progression != null:
			level_results.append({
				"combatant": c,
				"result": c.progression.add_experience(total_xp),
			})
	inventory.add_items(loot)
	# Умения: новый уровень мог открыть действия класса — сразу в actions.
	for entry in level_results:
		var new_skills: Array = entry["result"].get("skills_unlocked", [])
		if not new_skills.is_empty():
			(entry["combatant"] as Combatant).apply_unlocked_skills(new_skills)
	# Квесты: убийства и лут двигают цели активных квестов.
	for c in battle_arena.bm.combatants:
		if c.team != Combatant.Team.ENEMY or c.is_alive():
			continue
		quest_log.on_event("kill", _catalog_id_for(c.display_name), 1)
	for drop in loot:
		quest_log.on_event("collect", String(drop["item"]), int(drop["amount"]))
	# Живые игроки доигрывают победу (клип Victory или подпрыгивание).
	for c in battle_arena.bm.combatants:
		if c.team == Combatant.Team.PLAYER and c.is_alive():
			c.anim_victory()
	battle_arena.ui.show_rewards(total_xp, loot, level_results)


## «Гоблин-2» → «Гоблин»: поиск записи каталога по базовому имени.
func _catalog_entry_for(display_name: String) -> Dictionary:
	var key := display_name
	var idx := key.rfind("-")
	if idx > 0 and key.substr(idx + 1).is_valid_int():
		key = key.substr(0, idx)
	for id in enemy_catalog:
		if String(enemy_catalog[id]["name"]) == key:
			return enemy_catalog[id]
	return {}


## «Гоблин-2» → «goblin»: id каталога по базовому имени (для целей квестов).
func _catalog_id_for(display_name: String) -> String:
	var key := display_name
	var idx := key.rfind("-")
	if idx > 0 and key.substr(idx + 1).is_valid_int():
		key = key.substr(0, idx)
	for id in enemy_catalog:
		if String(enemy_catalog[id]["name"]) == key:
			return String(id)
	return ""


## Награды квеста: опыт всем игрокам с прогрессией (умения применяются
## сразу), золото и предметы — в инвентарь партии.
func _on_quest_completed(quest: Quest) -> void:
	print("Квест выполнен: %s" % quest.title)
	if quest.reward_xp > 0:
		for c in battle_arena.players:
			if c.progression == null:
				continue
			var res := c.progression.add_experience(quest.reward_xp)
			var new_skills: Array = res.get("skills_unlocked", [])
			if not new_skills.is_empty():
				c.apply_unlocked_skills(new_skills)
	if quest.reward_gold > 0:
		inventory.gold += quest.reward_gold
	for item in quest.reward_items:
		var item_id := String(item.get("item", ""))
		if item_id == "":
			continue
		inventory.add_item(item_id, int(item.get("amount", 1)),
			String(item.get("name", LOOT_NAMES.get(item_id, item_id))))


func _return_to_exploration() -> void:
	battle_arena.set_battle_active(false)
	exploration_mode.show()
	exploration_mode.process_mode = Node.PROCESS_MODE_INHERIT
	player.camera.current = true
	# Восстанавливаем курсорный режим игрока (клик-движение или FPS).
	player.apply_mouse_mode()
	state = State.EXPLORATION


func _actions_for_set(set_name: String) -> Array[ActionData]:
	match set_name:
		"warrior":
			return ActionLibrary.warrior_set()
		"mage":
			return ActionLibrary.mage_set()
		"goblin":
			return ActionLibrary.goblin_set()
		_:
			return ActionLibrary.goblin_set()
