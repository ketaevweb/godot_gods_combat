class_name BattleArena
extends Node3D
## Арена боя: связка менеджера, ИИ и UI. Все калибруемые константы — в
## resources/rules/default_rules.tres. debug_mode включает отладочную панель
## калибровки (инспектор этого узла). auto_start = false — когда ареной
## управляет GameFlow (сцена World): арена ждёт внешних врагов через
## begin_battle() и не стартует бой сама.

@export var debug_mode: bool = false
@export var auto_start: bool = true

const RULES_PATH := "res://resources/rules/default_rules.tres"

## Облёт камеры — часть заставки перехода (GameFlow). Конечная поза
## совпадает с боевой в _setup_scene: после заставки кадр не «прыгает».
const SWEEP_DURATION := 1.2
const SWEEP_START := Vector3(-11.0, 9.0, 13.0)
const SWEEP_END := Vector3(0.0, 11.0, 15.0)

var bm: BattleManager
var formation: Formation
var players: Array[Combatant] = []
var enemies: Array[Combatant] = []
var battle_camera: Camera3D
var _ui: BattleUI

## Публичный доступ к UI для GameFlow (панель наград, сигнал закрытия).
var ui: BattleUI:
	get:
		return _ui


func _ready() -> void:
	bm = $BattleManager as BattleManager
	formation = $Formation as Formation
	_ui = $UI as BattleUI
	battle_camera = $BattleCamera as Camera3D
	bm.rules = load(RULES_PATH) as BattleRules
	_setup_scene()
	_spawn_players()
	if auto_start:
		_spawn_enemies()
	_ui.setup(bm, players, enemies, self, debug_mode, auto_start)
	($EnemyAI as EnemyAI).setup(bm)
	if auto_start:
		bm.start_battle(players, enemies, formation)


func _setup_scene() -> void:
	$Floor.position.y = -0.2
	var sun := $Sun as DirectionalLight3D
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.shadow_enabled = true
	var cam := $BattleCamera as Camera3D
	cam.global_position = Vector3(0, 11, 15)
	cam.look_at(Vector3(0, 1, 0))


func _spawn_players() -> void:
	players.clear()
	players.append(_make_player("Воин", "warrior", Combatant.Row.FRONT, 62, 8))
	players.append(_make_player("Варвар", "warrior", Combatant.Row.FRONT, 55, 6))
	players.append(_make_player("Маг", "mage", Combatant.Row.BACK, 30, 12))
	players.append(_make_player("Лучник", "archer", Combatant.Row.BACK, 35, 11))
	for c in players:
		add_child(c)


## Игрок партии: базовый набор класса (SkillBook) и прогрессия с классом.
## Умения уровней добавляются в actions при победах
## (GameFlow._grant_rewards) и за квесты (_on_quest_completed).
func _make_player(display: String, class_id: String, row: Combatant.Row,
		hp: int, speed: int) -> Combatant:
	var c := CombatantFactory.create(display, Combatant.Team.PLAYER, row,
			hp, speed, SkillBook.base_actions(class_id))
	c.progression.character_class = class_id
	return c


func _spawn_enemies() -> void:
	enemies.clear()
	enemies.append(CombatantFactory.create("Гоблин-1", Combatant.Team.ENEMY, Combatant.Row.FRONT, 24, 7, ActionLibrary.goblin_set()))
	enemies.append(CombatantFactory.create("Гоблин-2", Combatant.Team.ENEMY, Combatant.Row.FRONT, 24, 5, ActionLibrary.goblin_set()))
	enemies.append(CombatantFactory.create("Разбойник", Combatant.Team.ENEMY, Combatant.Row.FRONT, 40, 9, ActionLibrary.warrior_set()))
	enemies.append(CombatantFactory.create("Шаман", Combatant.Team.ENEMY, Combatant.Row.BACK, 28, 10, ActionLibrary.mage_set()))
	for c in enemies:
		add_child(c)


## Внешний запуск боя (GameFlow): враги собраны по каталогу снаружи.
## defer_first_turn = true — только подготовка (первый ход запустит GameFlow
## после заставки через bm.begin_first_turn()); false (дефолт) — полный
## старт, как раньше (отдельно запущенная BattleArena.tscn).
func begin_battle(external_enemies: Array[Combatant], defer_first_turn: bool = false) -> void:
	for c in enemies:
		c.queue_free()
	enemies.clear()
	for c in external_enemies:
		add_child(c)
		enemies.append(c)
	_ui.rebuild_panels(players, enemies)
	if defer_first_turn:
		bm.prepare_battle(players, enemies, formation)
	else:
		bm.start_battle(players, enemies, formation)


## Облёт камеры над подготовленной ареной — часть заставки перехода
## (порядок у GameFlow: fade_in → begin_battle(defer) → sweep → fade_out
## → begin_first_turn). В headless мгновенно ставит финальную позицию:
## логика тестов не зависит от анимации.
func play_camera_sweep() -> void:
	if battle_camera == null:
		return
	_set_camera_sweep_pos(SWEEP_START)
	if DisplayServer.get_name() == "headless":
		_set_camera_sweep_pos(SWEEP_END)
		return
	var t := create_tween()
	t.tween_method(_set_camera_sweep_pos, SWEEP_START, SWEEP_END, SWEEP_DURATION) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await t.finished


func _set_camera_sweep_pos(p: Vector3) -> void:
	if battle_camera == null:
		return
	battle_camera.global_position = p
	battle_camera.look_at(Vector3(0, 1, 0))


## Включение/выключение арены при смене режима (GameFlow). UI скрывается
## отдельно: CanvasLayer не скрывается через visible родителя-Node3D.
func set_battle_active(active: bool) -> void:
	visible = active
	process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	if _ui != null:
		_ui.set_ui_visible(active)


func restart_battle() -> void:
	# В интеграции с GameFlow рестарта нет: циклом владеет GameFlow.
	if not auto_start:
		return
	for c in players:
		c.queue_free()
	for c in enemies:
		c.queue_free()
	_spawn_players()
	_spawn_enemies()
	_ui.rebuild_panels(players, enemies)
	bm.start_battle(players, enemies, formation)
