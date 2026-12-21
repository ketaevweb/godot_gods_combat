class_name Combatant
extends Node3D
## Участник боя: данные, AP-экономика, приём урона.
## Визуал — в слоте `visual`: в демо капсула, в проде — сцена модели.

enum Team { PLAYER, ENEMY }
enum Row { FRONT, BACK }

signal hp_changed(hp: int, max_hp: int)
signal ap_changed(ap: int, max_ap: int)
signal defending_changed(active: bool)
signal row_changed(row: Row)
signal died(combatant: Combatant)

@export var display_name: String = "Боец"
@export var team: Team = Team.PLAYER
@export var row: Row = Row.FRONT
@export var max_hp: int = 50
@export var speed: int = 10
@export var actions: Array[ActionData] = []
## Слот визуала: капсула (демо) или сцена модели (прод).
@export var visual: Node3D

var hp: int = 0
var current_ap: int = 0
var is_defending: bool = false
var rules: BattleRules
## Маркер активного бойца (создаёт фабрика, только в демо-визуале).
var marker: Label3D


func _ready() -> void:
	died.connect(_on_died)


## Вызывается BattleManager.start_battle (правила гарантированно заданы).
## Между боями (GameFlow) боец «оживает»: HP/AP сбрасываются, затухание
## визуала от прошлой смерти снимается.
func initialize(p_rules: BattleRules) -> void:
	rules = p_rules
	hp = max_hp
	current_ap = clampi(rules.start_ap, 0, rules.max_ap)
	is_defending = false
	set_visual_faded(false)
	hp_changed.emit(hp, max_hp)
	ap_changed.emit(current_ap, rules.max_ap)
	defending_changed.emit(false)


func is_alive() -> bool:
	return hp > 0


func can_afford(action: ActionData) -> bool:
	if action.type == ActionData.Type.DEFEND and current_ap <= 0:
		return rules.defend_can_be_used_at_zero_ap
	return current_ap >= action.ap_cost


func spend_ap(cost: int) -> bool:
	if current_ap < cost:
		return false
	current_ap -= cost
	ap_changed.emit(current_ap, rules.max_ap)
	return true


## Только AP; флаг защиты ставит execute_defend (одно место ответственности).
func restore_ap_on_defend() -> void:
	current_ap = mini(current_ap + rules.defend_ap_gain, rules.max_ap)
	ap_changed.emit(current_ap, rules.max_ap)


func execute_defend() -> void:
	restore_ap_on_defend()
	is_defending = true
	defending_changed.emit(true)


## Сброс в начале СВОЕГО следующего хода: защита действует весь круг врагов.
func reset_defend_flag() -> void:
	if is_defending:
		is_defending = false
		defending_changed.emit(false)


func take_damage(raw: int) -> int:
	var dmg := raw
	if is_defending:
		dmg = maxi(int(round(dmg * rules.defend_damage_multiplier)), 0)
	var before := hp
	hp = maxi(hp - dmg, 0)
	hp_changed.emit(hp, max_hp)
	if hp == 0:
		died.emit(self)
	# Возвращаем фактически снятые HP: при 5 HP и 20 урона журнал боя
	# должен показать «-5», а не «-20» (без «оверкилла»).
	return before - hp


func heal(amount: int) -> int:
	var healed := mini(amount, max_hp - hp)
	hp += healed
	hp_changed.emit(hp, max_hp)
	return healed


func switch_row() -> void:
	row = Row.BACK if row == Row.FRONT else Row.FRONT
	row_changed.emit(row)


func set_active(active: bool) -> void:
	if marker != null:
		marker.visible = active


## Затухание визуала при смерти (и снятие при новом бою). visual — это не
## только капсула: в проде это корень сцены модели (Node3D с
## MeshInstance3D-детьми), поэтому применяем рекурсивный обход.
func set_visual_faded(faded: bool) -> void:
	if visual == null:
		return
	var t := 0.7 if faded else 0.0
	if visual is GeometryInstance3D:
		(visual as GeometryInstance3D).transparency = t
	else:
		for n in visual.find_children("*", "GeometryInstance3D", true, false):
			(n as GeometryInstance3D).transparency = t


func _on_died(_combatant: Combatant) -> void:
	set_active(false)
	set_visual_faded(true)
