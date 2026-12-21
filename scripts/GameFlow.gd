class_name GameFlow
extends Node
## Переключатель состояний «исследование → бой → возврат», как в оригинале:
## мир исследуется от первого лица, вход в зону врага включает пошаговый бой.
## GameFlow единолично владеет сменой режимов и камерой; BattleTrigger только
## сообщает о входе, BattleArena не знает, откуда пришёл бой.
## ВАЖНО: узел GameFlow должен быть последним ребёнком World (после
## ExplorationMode и BattleArena), чтобы его _ready видел их готовыми.

enum State { EXPLORATION, BATTLE, TRANSITION }

## Пути к узлам мира, относительно GameFlow (он — последний ребёнок World,
## поэтому арена и исследование к моменту _ready уже готовы).
@export var exploration_mode_path: NodePath = ^"../ExplorationMode"
@export var player_path: NodePath = ^"../ExplorationMode/Player"
@export var battle_arena_path: NodePath = ^"../BattleArena"
@export var battle_trigger_container_path: NodePath = ^"../ExplorationMode/BattleTriggers"

## Каталог врагов: id → параметры для CombatantFactory.
@export var enemy_catalog: Dictionary = {
	"goblin": {"name": "Гоблин", "hp": 24, "speed": 7, "set": "goblin", "row": "front"},
	"brute": {"name": "Бугай", "hp": 40, "speed": 9, "set": "warrior", "row": "front"},
	"shaman": {"name": "Шаман", "hp": 28, "speed": 10, "set": "mage", "row": "back"},
}

## Пауза после победы, чтобы увидеть баннер (сек).
@export var victory_banner_delay: float = 1.2

var state: State = State.EXPLORATION
var _active_trigger: BattleTrigger = null

var exploration_mode: Node3D
var player: PlayerExploration
var battle_arena: BattleArena
var battle_trigger_container: Node3D


func _ready() -> void:
	# NodePath-экспорты разрешаем вручную: это документированный механизм,
	# надёжный и при ручной сборке .tscn (без редактора).
	exploration_mode = get_node(exploration_mode_path) as Node3D
	player = get_node(player_path) as PlayerExploration
	battle_arena = get_node(battle_arena_path) as BattleArena
	battle_trigger_container = get_node(battle_trigger_container_path) as Node3D
	for trigger in battle_trigger_container.get_children():
		if trigger is BattleTrigger:
			trigger.battle_requested.connect(_on_battle_requested)
	battle_arena.set_battle_active(false)
	battle_arena.bm.battle_ended.connect(_on_battle_ended)
	player.camera.current = true
	# Курсорный режим принадлежит игроку (по умолчанию — клик-движение,
	# Esc переключает): PlayerExploration применил его в своём _ready.


func _on_battle_requested(enemy_group: PackedStringArray, trigger: BattleTrigger) -> void:
	# Повторные запросы во время боя/перехода игнорируются.
	if state != State.EXPLORATION:
		return
	state = State.TRANSITION
	_active_trigger = trigger
	# body_entered — физический коллбек: менять process_mode (пауза физики
	# поддерева) прямо в нём нельзя, откладываем переключение на конец кадра.
	_begin_battle.call_deferred(enemy_group)


func _begin_battle(enemy_group: PackedStringArray) -> void:
	# 1. Останавливаем исследование: пауза, скрытие, видимый курсор для UI.
	exploration_mode.process_mode = Node.PROCESS_MODE_DISABLED
	exploration_mode.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# 2. Собираем врагов по каталогу.
	var enemy_combatants: Array[Combatant] = []
	for id in enemy_group:
		var cfg: Dictionary = enemy_catalog.get(id, enemy_catalog["goblin"])
		var row := Combatant.Row.BACK if String(cfg["row"]) == "back" else Combatant.Row.FRONT
		var c := CombatantFactory.create(String(cfg["name"]), Combatant.Team.ENEMY, row,
			int(cfg["hp"]), int(cfg["speed"]), _actions_for_set(String(cfg["set"])))
		enemy_combatants.append(c)

	# 3. Показываем арену и запускаем бой (арена пересоберёт панели UI).
	battle_arena.set_battle_active(true)
	battle_arena.begin_battle(enemy_combatants)
	battle_arena.battle_camera.current = true
	state = State.BATTLE


func _on_battle_ended(player_won: bool) -> void:
	if state != State.BATTLE:
		return
	state = State.TRANSITION
	if not player_won:
		if get_tree().current_scene != null:
			get_tree().reload_current_scene()
		else:
			# headless / нет current_scene: не оставляем мир в TRANSITION
			state = State.EXPLORATION
			_return_to_exploration()
		return
	# Даём увидеть баннер победы, затем возвращаемся в исследование.
	await get_tree().create_timer(victory_banner_delay).timeout
	if not is_instance_valid(self):
		return
	if _active_trigger != null:
		if _active_trigger.one_shot:
			_active_trigger.queue_free()
		_active_trigger = null
	_return_to_exploration()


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
