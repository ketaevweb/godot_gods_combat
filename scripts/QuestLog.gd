class_name QuestLog
extends Node
## Журнал квестов партии (владеет GameFlow): каталог демо-квестов, приём,
## события мира (kill/collect/talk), сигналы для UI и наград. Награды
## начисляет GameFlow._on_quest_completed (у журнала нет инвентаря/прогрессий).

signal quest_completed(quest: Quest)
signal quest_updated(quest: Quest)

## Каталог квестов демо-мира. start_active — квест уже принят на старте:
## без UI принятия квеста цель должна быть видна сразу. Числа наград —
## предположения, калибруются здесь же.
const CATALOG := [
	{
		"id": "sw_watch", "title": "Очистить юго-западный дозор",
		"description": "Два гоблина держат юго-западный маршрут. Разведай дозор и зачисти его.",
		"start_active": true,
		"objectives": [
			{"type": "kill", "target": "goblin", "count": 2, "label": "Гоблины"},
		],
		"reward_xp": 100, "reward_gold": 50, "reward_items": [],
	},
	{
		"id": "trophy_ears", "title": "Трофеи для торговца",
		"description": "Уши гоблинов — ходовой товар. Собери 3 трофея с побед.",
		"start_active": true,
		"objectives": [
			{"type": "collect", "target": "goblin_ear", "count": 3, "label": "Уши гоблина"},
		],
		"reward_xp": 30, "reward_gold": 20, "reward_items": [],
	},
	{
		"id": "smith_greeting", "title": "Знакомство с кузнецом",
		"description": "Кузнец у восточной лавки ищет поставщиков трофеев. Поговори с ним (клавиша T у поста торговли).",
		"start_active": true,
		"objectives": [
			{"type": "talk", "target": "blacksmith", "count": 1, "label": "Кузнец"},
		],
		"reward_xp": 15, "reward_gold": 10, "reward_items": [],
	},
]

## id → Quest (каталог построен в _ready).
var quests: Dictionary = {}


func _ready() -> void:
	for def in CATALOG:
		var q := Quest.new()
		q.id = String(def["id"])
		q.title = String(def["title"])
		q.description = String(def["description"])
		for obj in def.get("objectives", []):
			q.objectives.append({
				"type": String(obj.get("type", "")),
				"target": String(obj.get("target", "")),
				"count": int(obj.get("count", 1)),
				"progress": 0,
				"label": String(obj.get("label", "")),
			})
		q.reward_xp = int(def.get("reward_xp", 0))
		q.reward_gold = int(def.get("reward_gold", 0))
		for it in def.get("reward_items", []):
			q.reward_items.append({
				"item": String(it.get("item", "")),
				"amount": int(it.get("amount", 1)),
				"name": String(it.get("name", "")),
			})
		quests[q.id] = q
		if bool(def.get("start_active", false)):
			q.activate()


func get_quest(id: String) -> Quest:
	return quests.get(id, null) as Quest


func accept_quest(id: String) -> bool:
	var q := get_quest(id)
	if q == null or q.state != Quest.State.LOCKED:
		return false
	q.activate()
	quest_updated.emit(q)
	return true


## Событие мира: двигает цели активных квестов (kill/collect/talk).
## Возвращает только что завершённые квесты — награды начисляет владелец.
func on_event(event_type: String, target: String, amount: int) -> Array[Quest]:
	var completed: Array[Quest] = []
	if target == "" or amount <= 0:
		return completed
	for q in quests.values():
		if q.state != Quest.State.ACTIVE:
			continue
		var moved := false
		for obj in q.objectives:
			if String(obj.get("type", "")) != event_type:
				continue
			if String(obj.get("target", "")) != target:
				continue
			var before := int(obj.get("progress", 0))
			obj["progress"] = mini(before + amount, int(obj.get("count", 1)))
			if int(obj["progress"]) != before:
				moved = true
		if not moved:
			continue
		if q.is_all_objectives_done():
			q.state = Quest.State.COMPLETED
			completed.append(q)
			quest_completed.emit(q)
		else:
			quest_updated.emit(q)
	return completed


## Сериализация журнала для сейва: выполненные id + активные с прогрессом.
func to_dict() -> Dictionary:
	var completed := []
	var active := []
	for q in quests.values():
		match q.state:
			Quest.State.COMPLETED:
				completed.append(q.id)
			Quest.State.ACTIVE:
				active.append(q.to_dict())
	return {"completed": completed, "active": active}


## Восстановление из сейва поверх свежего каталога.
func restore_from_dict(data: Dictionary) -> void:
	for qid in data.get("completed", []):
		var q := get_quest(String(qid))
		if q != null:
			q.state = Quest.State.COMPLETED
	for entry in data.get("active", []):
		var q := get_quest(String(entry.get("id", "")))
		if q == null or q.state == Quest.State.COMPLETED:
			continue
		q.activate()
		var objs: Array = entry.get("objectives", [])
		for i in mini(objs.size(), q.objectives.size()):
			q.objectives[i]["progress"] = int(objs[i].get("progress", 0))


## Тестам: снять все квесты, чтобы награды квестов не примешивались к точной
## арифметике XP в проверках прогрессии (smoke_test).
func reset_for_tests() -> void:
	for q in quests.values():
		q.state = Quest.State.LOCKED
		for obj in q.objectives:
			obj["progress"] = 0
