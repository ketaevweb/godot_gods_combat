extends Node3D
## Демо-арена: бой 4 на 4 (по два ряда у каждой стороны), связка менеджера,
## ИИ и UI. Все калибруемые константы — в resources/rules/default_rules.tres.
## debug_mode включает отладочную панель калибровки (инспектор этого узла).

@export var debug_mode: bool = false

const RULES_PATH := "res://resources/rules/default_rules.tres"

var bm: BattleManager
var formation: Formation
var players: Array[Combatant] = []
var enemies: Array[Combatant] = []
var _ui: BattleUI


func _ready() -> void:
	bm = $BattleManager as BattleManager
	formation = $Formation as Formation
	_ui = $UI as BattleUI
	bm.rules = load(RULES_PATH) as BattleRules
	_setup_scene()
	_spawn_combatants()
	_ui.setup(bm, players, enemies, self, debug_mode)
	($EnemyAI as EnemyAI).setup(bm)
	bm.start_battle(players, enemies, formation)


func _setup_scene() -> void:
	$Floor.position.y = -0.2
	var sun := $Sun as DirectionalLight3D
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.shadow_enabled = true
	var cam := $BattleCamera as Camera3D
	cam.global_position = Vector3(0, 11, 15)
	cam.look_at(Vector3(0, 1, 0))


func _spawn_combatants() -> void:
	players.clear()
	enemies.clear()
	players.append(CombatantFactory.create("Воин", Combatant.Team.PLAYER, Combatant.Row.FRONT, 62, 8, ActionLibrary.warrior_set()))
	players.append(CombatantFactory.create("Варвар", Combatant.Team.PLAYER, Combatant.Row.FRONT, 55, 6, ActionLibrary.warrior_set()))
	players.append(CombatantFactory.create("Маг", Combatant.Team.PLAYER, Combatant.Row.BACK, 30, 12, ActionLibrary.mage_set()))
	players.append(CombatantFactory.create("Лучник", Combatant.Team.PLAYER, Combatant.Row.BACK, 35, 11, ActionLibrary.archer_set()))
	enemies.append(CombatantFactory.create("Гоблин-1", Combatant.Team.ENEMY, Combatant.Row.FRONT, 24, 7, ActionLibrary.goblin_set()))
	enemies.append(CombatantFactory.create("Гоблин-2", Combatant.Team.ENEMY, Combatant.Row.FRONT, 24, 5, ActionLibrary.goblin_set()))
	enemies.append(CombatantFactory.create("Разбойник", Combatant.Team.ENEMY, Combatant.Row.FRONT, 40, 9, ActionLibrary.warrior_set()))
	enemies.append(CombatantFactory.create("Шаман", Combatant.Team.ENEMY, Combatant.Row.BACK, 28, 10, ActionLibrary.mage_set()))
	for c in players:
		add_child(c)
	for c in enemies:
		add_child(c)


func restart_battle() -> void:
	for c in players:
		c.queue_free()
	for c in enemies:
		c.queue_free()
	_spawn_combatants()
	_ui.rebuild_panels(players, enemies)
	bm.start_battle(players, enemies, formation)
