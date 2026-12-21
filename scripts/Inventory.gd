class_name Inventory
extends Node
## Общий инвентарь партии: item_id → количество. Пополняется лутом побед
## (GameFlow._grant_rewards); UI панели наград показывает полученное.
## Экран инвентаря и торговля — будущий шаг (в оригинале шкуры волков
## продаются кожевеннику).

var items: Dictionary = {}


func add_item(item_id: String, amount: int = 1) -> void:
	items[item_id] = int(items.get(item_id, 0)) + amount


func add_items(loot: Array[Dictionary]) -> void:
	for entry in loot:
		add_item(String(entry["item"]), int(entry["amount"]))


func count(item_id: String) -> int:
	return int(items.get(item_id, 0))
