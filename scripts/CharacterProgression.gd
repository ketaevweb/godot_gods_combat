class_name CharacterProgression
extends Resource
## Прогресс персонажа игрока: уровень, опыт, свободные очки характеристик.
## Атрибутов пять, как в оригинале (Ausdauer/Wendigkeit/Stärke/Intelligenz/
## Glück — выносливость, ловкость, сила, интеллект, удача). Влияние
## атрибутов на бой (урон, HP, AP) — будущий шаг: прогрессия копится и
## распределяется, но в формулы боя пока не входит.

const POINTS_PER_LEVEL := 5  # 5 очков за уровень (демо-документация оригинала)

@export var level: int = 1
@export var experience: int = 0
## Порог первого уровня 100 и рост порога ×1.5 — ПРЕДПОЛОЖЕНИЕ
## (в источниках только факт «опыт → уровень → очки»), калибруется.
@export var experience_to_next: int = 100
@export var attribute_points: int = 0
## Класс персонажа — ключ SkillBook: определяет базовый набор действий
## и то, какие умения открываются уровнями (устанавливает _spawn_players).
@export var character_class: String = "warrior"
## Изученные умения (ключи SkillBook.SKILLS); наполняется в add_experience,
## восстанавливается сейвом.
@export var unlocked_skills: Array[String] = []
@export var attributes: Dictionary = {
	"vitality": 5,      # Ausdauer — выносливость
	"dexterity": 5,     # Wendigkeit — ловкость
	"strength": 5,      # Stärke — сила
	"intelligence": 5,  # Intelligenz — интеллект
	"luck": 5,          # Glück — удача
}


## Начисляет опыт (сумма за всех побеждённых врагов). Возвращает итог:
## был ли повышение уровня и сколько очков добавлено — UI панели наград, —
## и список новых умений (ActionData), открывшихся достигнутым уровнем
## (SkillBook.unlock_for_level); боец применяет их через
## Combatant.apply_unlocked_skills.
func add_experience(amount: int) -> Dictionary:
	var result := {"leveled_up": false, "levels_gained": 0, "points_gained": 0}
	experience += amount
	while experience >= experience_to_next:
		experience -= experience_to_next
		level += 1
		attribute_points += POINTS_PER_LEVEL
		experience_to_next = int(experience_to_next * 1.5)
		result["leveled_up"] = true
		result["levels_gained"] += 1
		result["points_gained"] += POINTS_PER_LEVEL
	# Умения уровня: проверка после роста уровня (и при restore из сейва).
	result["skills_unlocked"] = SkillBook.unlock_for_level(self)
	return result


## Тратит одно свободное очко на атрибут (экран распределения — будущий шаг).
func spend_point(attr: String) -> bool:
	if attribute_points <= 0 or not attributes.has(attr):
		return false
	attributes[attr] = int(attributes[attr]) + 1
	attribute_points -= 1
	return true
