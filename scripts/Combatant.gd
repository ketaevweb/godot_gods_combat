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
## Плеер клипов модели KayKit (создаёт фабрика; у капсулы-фолбэка null).
var animator: AnimationPlayer = null
## Позиционный плеер боевых эффектов (создаётся лениво в play_sfx,
## только вне headless — дерево бойца в тестах не меняется).
var sfx_player: AudioStreamPlayer3D = null
## Прогресс персонажа (Resource): опыт/уровни/очки характеристик.
## Только у игроков (ставит CombatantFactory); у врагов null.
var progression: CharacterProgression = null
## Экипировка (weapon/armor/accessory). Пустая у всех бойцов по умолчанию:
## бонусы 0 — поведение существующих тестов не меняется. Заполняется
## через equip_from_info/unequip_slot (экран персонажей).
var equipment: Equipment = Equipment.new()
## Базовый max HP до бонуса выносливости (ставит CombatantFactory; фолбэк —
## _ready для бойцов, созданных без фабрики).
var base_max_hp: int = 0


## Надеть предмет (dict из Inventory.get_item_info) в слот weapon/armor.
func equip_from_info(info: Dictionary, slot: String) -> void:
	equipment.set_slot(slot, info)


## Снять предмет слота; возвращает его запись (пустой dict — слот был пуст).
func unequip_slot(slot: String) -> Dictionary:
	return equipment.unequip_slot(slot)


## Добавить изученные умения в набор действий. Без дублей по display_name
## (id у ActionData нет — имена в библиотеке уникальны). Возвращает число
## реально добавленных. Вызывают GameFlow._grant_rewards и _on_quest_completed.
func apply_unlocked_skills(skills: Array) -> int:
	var added := 0
	for skill in skills:
		if not (skill is ActionData):
			continue
		var known := false
		for a in actions:
			if a != null and a.display_name == skill.display_name:
				known = true
				break
		if not known:
			actions.append(skill)
			added += 1
	return added


func _ready() -> void:
		died.connect(_on_died)
		if base_max_hp <= 0:
				base_max_hp = max_hp


## Вызывается BattleManager.start_battle (правила гарантированно заданы).
## Между боями (GameFlow) боец «оживает»: HP/AP сбрасываются, затухание
## визуала от прошлой смерти снимается. Прогрессия не трогается: опыт/уровни
## переживают бои в той же сцене (BattleArena._spawn_players — один раз).
func initialize(p_rules: BattleRules) -> void:
		rules = p_rules
		# Бонус выносливости: +5 max HP за очко выше 5 (дефолт 5 → +0).
		if progression != null and base_max_hp > 0:
				var vit := int(progression.attributes.get("vitality", 5))
				max_hp = base_max_hp + (vit - 5) * 5
		hp = max_hp
		current_ap = clampi(rules.start_ap, 0, rules.max_ap)
		is_defending = false
		set_visual_faded(false)
		# Поза смерти от прошлого боя сбрасывается Idle-клипом.
		anim_idle()
		hp_changed.emit(hp, max_hp)
		ap_changed.emit(current_ap, rules.max_ap)
		defending_changed.emit(false)


## Пересчёт max HP после траты очка выносливости (экран персонажей).
## HP только клампится вниз: вверх лечит новый бой через initialize().
func apply_attribute_bonuses() -> void:
		if progression == null or base_max_hp <= 0:
				return
		var vit := int(progression.attributes.get("vitality", 5))
		max_hp = base_max_hp + (vit - 5) * 5
		hp = mini(hp, max_hp)
		hp_changed.emit(hp, max_hp)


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
		# Броня: плоское снижение входящего урона (value/10); без брони — 0.
		# Пол 1: полностью «отменить» урон броня не может.
		dmg = maxi(dmg - equipment.armor_damage_reduction(), 1)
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


## Точка удара: не центр цели, а distance перед ней, со стороны атакующего
## («длина руки») — боец подбегает к противнику, а не «влезает» в него.
func get_melee_strike_point(target: Combatant, distance: float = 1.0) -> Vector3:
		var dir := global_position - target.global_position
		dir.y = 0.0
		if dir.length() < 0.01:
				dir = Vector3.FORWARD
		return target.global_position + dir.normalized() * distance


func play_clip(clip: String) -> void:
		if animator != null and animator.has_animation(clip):
				animator.play(clip)


## Позиционный звук события боя (AudioStreamPlayer3D: затухание по расстоянию,
## направленность). Headless — молчим тем же корректным замером, что и
## анимации: OS.has_feature("headless") ложен при `--headless`, истина только
## у headless-сборки движка (подробности — BattleManager). Плеер один на
## бойца: наложившиеся события (удар, следом смерть) перебивают друг друга —
## для демо приемлемо, полифония = пул плееров.
func play_sfx(stream: AudioStream, volume_db: float = 0.0) -> void:
		if stream == null:
				return
		if DisplayServer.get_name() == "headless":
				return
		if sfx_player == null:
				sfx_player = AudioStreamPlayer3D.new()
				sfx_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
				sfx_player.max_distance = 30.0
				sfx_player.unit_size = 6.0
				add_child(sfx_player)
		sfx_player.stream = stream
		sfx_player.volume_db = volume_db
		sfx_player.play()


## Семантика клипов KayKit (риг Rig_Medium, общий для всех моделей):
## idle — стойка, walk/run — фазы возврата/подхода, die — падение при смерти.
func anim_idle() -> void:
		play_clip("general/Idle_A")


func anim_walk() -> void:
		play_clip("move/Walking_A")


func anim_run() -> void:
		play_clip("move/Running_A")


func anim_die() -> void:
		play_clip("general/Death_A")


## Победа в бою: клип Victory/Cheer, если есть в анимационном паке (в General
## KayKit его нет — там Idle/Death/Hit), иначе подпрыгивание твином.
## Вызывает GameFlow после начисления наград; в headless твин безопасен.
func anim_victory() -> void:
		if animator != null:
				for clip in ["general/Victory", "general/Cheer", "general/Cheer_A"]:
						if animator.has_animation(clip):
								animator.play(clip)
								return
		if visual != null:
				var t := create_tween()
				t.tween_property(visual, "position:y", visual.position.y + 0.3, 0.2) \
						.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				t.tween_property(visual, "position:y", visual.position.y, 0.25) \
						.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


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
		anim_die()
		# Падение звучит у самого павшего; в headless play_sfx — no-op.
		play_sfx(SfxLibrary.DEATH_FALL, SfxLibrary.DB_DEATH_FALL)
