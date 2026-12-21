class_name ActionLibrary
## Загруженные .tres действия и готовые наборы для ростеров.

const BASIC_ATTACK := preload("res://resources/actions/basic_attack.tres")
const POWER_STRIKE := preload("res://resources/actions/power_strike.tres")
const DEATH_WHIRL := preload("res://resources/actions/death_whirl.tres")
const BASIC_SHOT := preload("res://resources/actions/basic_shot.tres")
const FIREBALL := preload("res://resources/actions/fireball.tres")
const METEOR := preload("res://resources/actions/meteor.tres")
const HEAL_POTION := preload("res://resources/actions/heal_potion.tres")
const ALLY_HEAL := preload("res://resources/actions/ally_heal.tres")
const SWITCH_POSITION := preload("res://resources/actions/switch_position.tres")
const DEFEND := preload("res://resources/actions/defend.tres")


static func warrior_set() -> Array[ActionData]:
	return [BASIC_ATTACK, POWER_STRIKE, DEATH_WHIRL, SWITCH_POSITION, DEFEND]


static func mage_set() -> Array[ActionData]:
	return [FIREBALL, METEOR, HEAL_POTION, ALLY_HEAL, SWITCH_POSITION, DEFEND]


static func archer_set() -> Array[ActionData]:
	return [BASIC_SHOT, HEAL_POTION, SWITCH_POSITION, DEFEND]


static func goblin_set() -> Array[ActionData]:
	return [BASIC_ATTACK, DEFEND]
