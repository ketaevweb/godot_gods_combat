class_name Quest
extends Resource
## Квест: цели (objectives) с прогрессом, награды, состояние. Цели — dict
## {"type": "kill"/"collect"/"talk", "target": id врага/предмета/NPC,
## "count": N, "progress": 0, "label": "..."}; прогресс мутирует
## QuestLog.on_event. Логика завершения — в QuestLog (ему принадлежат
## сигналы и начисление наград через GameFlow).

enum State { LOCKED, ACTIVE, COMPLETED }

@export var id: String = ""
@export var title: String = ""
@export var description: String = ""
@export var objectives: Array[Dictionary] = []
@export var reward_xp: int = 0
@export var reward_gold: int = 0
## {"item": item_id, "amount": N, "name": "..."} — предметы в инвентарь партии.
@export var reward_items: Array[Dictionary] = []
var state: State = State.LOCKED


func activate() -> void:
	if state == State.LOCKED:
		state = State.ACTIVE


func is_completed() -> bool:
	return state == State.COMPLETED


## Все цели набрали нужный прогресс?
func is_all_objectives_done() -> bool:
	if objectives.is_empty():
		return false
	for obj in objectives:
		if int(obj.get("progress", 0)) < int(obj.get("count", 1)):
			return false
	return true


## Текст прогресса для UI: «Гоблины: 1/2, Уши: 3/3».
func progress_text() -> String:
	var parts: Array[String] = []
	for obj in objectives:
		parts.append("%s: %d/%d" % [
			String(obj.get("label", String(obj.get("target", "")))),
			int(obj.get("progress", 0)),
			int(obj.get("count", 1)),
		])
	return ", ".join(parts)


## Сериализация состояния (сейв): id, состояние, прогресс целей по порядку.
func to_dict() -> Dictionary:
	var objs := []
	for obj in objectives:
		objs.append({
			"type": String(obj.get("type", "")),
			"target": String(obj.get("target", "")),
			"count": int(obj.get("count", 1)),
			"progress": int(obj.get("progress", 0)),
		})
	return {"id": id, "state": int(state), "objectives": objs}
