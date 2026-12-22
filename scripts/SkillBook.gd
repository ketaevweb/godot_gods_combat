class_name SkillBook
## Спеллбук классов (как книга умений в оригинале): базовый набор действий
## выдаётся бойцу при создании, а умения открываются уровнем персонажа.
## Разблокировка — в CharacterProgression.add_experience (возвращает новые
## ActionData), применение к бойцу — Combatant.apply_unlocked_skills; вызывают
## GameFlow._grant_rewards и _on_quest_completed. База МАГА уже без «Метеора»:
## он — умение 3 уровня. Наборы ActionLibrary не тронуты — их используют
## враги-ростеры (шаман с «Метеором» остаётся опасным и на 1 уровне игрока).

const CRUSHING_STRIKE := preload("res://resources/actions/crushing_strike.tres")
const CHAIN_LIGHTNING := preload("res://resources/actions/chain_lightning.tres")
const ARROW_VOLLEY := preload("res://resources/actions/arrow_volley.tres")

## Умения по уровням: id → класс, минимальный уровень персонажа, ActionData.
const SKILLS := {
	"crushing_strike": {"class": "warrior", "level": 2, "action": CRUSHING_STRIKE},
	"meteor": {"class": "mage", "level": 3, "action": ActionLibrary.METEOR},
	"chain_lightning": {"class": "mage", "level": 4, "action": CHAIN_LIGHTNING},
	"arrow_volley": {"class": "archer", "level": 2, "action": ARROW_VOLLEY},
}


## Базовый набор класса. У врагов-ростеров остаются полные наборы
## ActionLibrary; игроку-Магу «Метеор» выдаётся умением 3 уровня.
static func base_actions(class_id: String) -> Array[ActionData]:
	var result: Array[ActionData] = []
	var base: Array = []
	match class_id:
		"warrior":
			base = ActionLibrary.warrior_set()
		"mage":
			base = [ActionLibrary.FIREBALL, ActionLibrary.HEAL_POTION,
					ActionLibrary.ALLY_HEAL, ActionLibrary.SWITCH_POSITION,
					ActionLibrary.DEFEND]
		"archer":
			base = ActionLibrary.archer_set()
		_:
			base = ActionLibrary.goblin_set()
	for a in base:
		if a is ActionData:
			result.append(a)
	return result


## Ближайшее ещё не открытое умение класса (для подсказки в экране персонажей).
## Пустой dict — всё изучено или классу нечего открывать на следующих уровнях.
static func next_locked_skill(progression: CharacterProgression) -> Dictionary:
	var best: Dictionary = {}
	for sid in SKILLS:
		var def: Dictionary = SKILLS[sid]
		if String(def.get("class", "")) != progression.character_class:
			continue
		var lvl := int(def.get("level", 1))
		if lvl <= progression.level:
			continue
		if String(sid) in progression.unlocked_skills:
			continue
		if best.is_empty() or lvl < int(best.get("level", 999)):
			best = {"id": String(sid), "level": lvl, "action": def.get("action")}
	return best


## Открыть все умения класса, доступные текущему уровню: ключи попадают в
## progression.unlocked_skills, возвращается список новых ActionData.
static func unlock_for_level(progression: CharacterProgression) -> Array:
	var learned: Array = []
	for sid in SKILLS:
		var def: Dictionary = SKILLS[sid]
		if String(def.get("class", "")) != progression.character_class:
			continue
		if int(def.get("level", 1)) > progression.level:
			continue
		if String(sid) in progression.unlocked_skills:
			continue
		progression.unlocked_skills.append(String(sid))
		var act: ActionData = def.get("action", null)
		if act != null:
			learned.append(act)
	return learned


## Отображаемое имя умения по id (UI, сейв-логи).
static func skill_display_name(skill_id: String) -> String:
	var def: Dictionary = SKILLS.get(skill_id, {})
	var act: ActionData = def.get("action", null)
	return act.display_name if act != null else skill_id
