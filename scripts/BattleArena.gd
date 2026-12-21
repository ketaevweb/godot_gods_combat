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

var bm: BattleManager
var formation: Formation
var players: Array[Combatant] = []
var enemies: Array[Combatant] = []
var battle_camera: Camera3D
var _ui: BattleUI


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
	players.append(CombatantFactory.create("Воин", Combatant.Team.PLAYER, Combatant.Row.FRONT, 62, 8, ActionLibrary.warrior_set()))
	players.append(CombatantFactory.create("Варвар", Combatant.Team.PLAYER, Combatant.Row.FRONT, 55, 6, ActionLibrary.warrior_set()))
	players.append(CombatantFactory.create("Маг", Combatant.Team.PLAYER, Combatant.Row.BACK, 30, 12, ActionLibrary.mage_set()))
	players.append(CombatantFactory.create("Лучник", Combatant.Team.PLAYER, Combatant.Row.BACK, 35, 11, ActionLibrary.archer_set()))
	for c in players:
		add_child(c)


func _spawn_enemies() -> void:
	enemies.clear()
	enemies.append(CombatantFactory.create("Гоблин-1", Combatant.Team.ENEMY, Combatant.Row.FRONT, 24, 7, ActionLibrary.goblin_set()))
	enemies.append(CombatantFactory.create("Гоблин-2", Combatant.Team.ENEMY, Combatant.Row.FRONT, 24, 5, ActionLibrary.goblin_set()))
	enemies.append(CombatantFactory.create("Разбойник", Combatant.Team.ENEMY, Combatant.Row.FRONT, 40, 9, ActionLibrary.warrior_set()))
	enemies.append(CombatantFactory.create("Шаман", Combatant.Team.ENEMY, Combatant.Row.BACK, 28, 10, ActionLibrary.mage_set()))
	for c in enemies:
		add_child(c)


## Внешний запуск боя (GameFlow): враги собраны по каталогу снаружи.
func begin_battle(external_enemies: Array[Combatant]) -> void:
	for c in enemies:
		c.queue_free()
	enemies.clear()
	for c in external_enemies:
		add_child(c)
		enemies.append(c)
	_ui.rebuild_panels(players, enemies)
	bm.start_battle(players, enemies, formation)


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
