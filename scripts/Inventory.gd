class_name Inventory
extends Node
## Расширенный инвентарь партии с поддержкой разных типов предметов,
## качественных уровней и систем торговли/крафтинга.

enum ItemRarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }
enum ItemType { WEAPON, ARMOR, POTION, MATERIAL, CONSUMABLE, QUEST }

var items: Dictionary = {}  # item_id -> ItemData
var gold: int = 0
var max_weight: int = 1000
var current_weight: int = 0

class ItemData:
	var id: String
	var name: String
	var type: ItemType
	var rarity: ItemRarity
	var quantity: int
	var weight: int
	var value: int
	var enchant_level: int = 0
	var quality_bonus: float = 1.0
	
	func _init(p_id: String, p_name: String, p_type: ItemType, p_rarity: ItemRarity, p_quantity: int = 1, p_weight: int = 1, p_value: int = 10):
		id = p_id
		name = p_name
		type = p_type
		rarity = p_rarity
		quantity = p_quantity
		weight = p_weight
		value = p_value
	
	func get_total_weight() -> int:
		return weight * quantity
	
	func get_total_value() -> int:
		return int(value * quality_bonus * quantity)

func _ready():
	# Инициализация базового инвентаря
	_initialize_base_items()

func _initialize_base_items():
	# Начальные предметы игрока
	add_item("heal_potion", 3, "Зелье лечения", ItemType.POTION, ItemRarity.COMMON, 1, 20)
	add_item("iron_sword", 1, "Железный меч", ItemType.WEAPON, ItemRarity.UNCOMMON, 5, 100)
	add_item("leather_armor", 1, "Кожаная броня", ItemType.ARMOR, ItemRarity.UNCOMMON, 10, 80)

func add_item(item_id: String, amount: int = 1, name: String = "", item_type: ItemType = ItemType.MATERIAL, rarity: ItemRarity = ItemRarity.COMMON, weight: int = 1, value: int = 10) -> bool:
	# Проверка веса
	var new_weight = current_weight + (weight * amount)
	if new_weight > max_weight:
		print("Предмет слишком тяжелый! Не хватает места в инвентаре.")
		return false
	
	# Если предмет уже существует, увеличиваем количество
	if item_id in items:
		items[item_id].quantity += amount
		current_weight += weight * amount
	else:
		# Создаем новый предмет
		var item_data = ItemData.new(item_id, name if name != "" else item_id, item_type, rarity, amount, weight, value)
		items[item_id] = item_data
		current_weight += weight * amount
	
	return true

func add_items(loot: Array[Dictionary]) -> void:
	for entry in loot:
		var item_id = String(entry["item"])
		var amount = int(entry["amount"])
		var name = entry.get("name", item_id)
		var item_type = entry.get("type", ItemType.MATERIAL)
		var rarity = entry.get("rarity", ItemRarity.COMMON)
		var weight = entry.get("weight", 1)
		var value = entry.get("value", 10)
		
		add_item(item_id, amount, name, item_type, rarity, weight, value)

func remove_item(item_id: String, amount: int = 1) -> bool:
	if item_id not in items:
		return false
	
	if items[item_id].quantity <= amount:
		# Удаляем предмет полностью
		current_weight -= items[item_id].get_total_weight()
		items.erase(item_id)
	else:
		# Уменьшаем количество
		items[item_id].quantity -= amount
		current_weight -= items[item_id].weight * amount
	
	return true

func count(item_id: String) -> int:
	return int(items.get(item_id, ItemData.new("", "", ItemType.MATERIAL, ItemRarity.COMMON, 0)).quantity)

func get_items_by_type(item_type: ItemType) -> Array[String]:
	var result = []
	for item_id in items:
		if items[item_id].type == item_type:
			result.append(item_id)
	return result

func get_items_by_rarity(rarity: ItemRarity) -> Array[String]:
	var result = []
	for item_id in items:
		if items[item_id].rarity == rarity:
			result.append(item_id)
	return result

func get_total_weight() -> int:
	return current_weight

func get_total_value() -> int:
	var total = 0
	for item_data in items.values():
		total += item_data.get_total_value()
	return total

func has_item(item_id: String, min_quantity: int = 1) -> bool:
	return count(item_id) >= min_quantity

func can_craft(recipe_id: String, crafting_system: CraftingSystem) -> Dictionary:
	# Проверка, можно ли создать предмет по рецепту
	var check_result = crafting_system.can_craft(recipe_id, get_item_quantities())
	return check_result

func get_item_quantities() -> Dictionary:
	# Возвращает словарь с количествами предметов для крафтинга
	var quantities = {}
	for item_id in items:
		quantities[item_id] = items[item_id].quantity
	return quantities

func get_sorted_items(sort_by: String = "name", ascending: bool = true) -> Array:
	# Сортировка предметов
	var sorted_items = items.values()
	
	match sort_by:
		"name":
			sorted_items.sort_custom(func(a, b): return a.name < b.name if ascending else a.name > b.name)
		"rarity":
			sorted_items.sort_custom(func(a, b): return a.rarity < b.rarity if ascending else a.rarity > b.rarity)
		"value":
			sorted_items.sort_custom(func(a, b): return a.get_total_value() < b.get_total_value() if ascending else a.get_total_value() > b.get_total_value())
		"quantity":
			sorted_items.sort_custom(func(a, b): return a.quantity < b.quantity if ascending else a.quantity > b.quantity)
	
	return sorted_items

func get_item_info(item_id: String) -> Dictionary:
	if item_id in items:
		var item_data = items[item_id]
		return {
			"id": item_data.id,
			"name": item_data.name,
			"type": item_data.type,
			"rarity": item_data.rarity,
			"quantity": item_data.quantity,
			"weight": item_data.weight,
			"value": item_data.value,
			"enchant_level": item_data.enchant_level,
			"quality_bonus": item_data.quality_bonus,
			"total_weight": item_data.get_total_weight(),
			"total_value": item_data.get_total_value()
		}
	return {}

func clear_inventory():
	items.clear()
	gold = 0
	current_weight = 0

func transfer_to_inventory(other_inventory: Inventory, item_id: String, amount: int = 1) -> bool:
	# Перенос предметов между инвентарями
	if not has_item(item_id, amount):
		return false
	
	var item_data = items[item_id]
	var weight_per_item = item_data.weight
	
	# Проверяем, поместится ли предмет в другой инвентарь
	if other_inventory.current_weight + (weight_per_item * amount) > other_inventory.max_weight:
		return false
	
	# Переносим предметы
	remove_item(item_id, amount)
	other_inventory.add_item(item_id, amount, item_data.name, item_data.type, item_data.rarity, weight_per_item, item_data.value)
	
	return true

# Функции для торговли
func sell_item(item_id: String, amount: int, trading_system: TradingSystem) -> int:
	if not has_item(item_id, amount):
		return 0
	
	var item_value = trading_system.get_item_value(item_id, amount)
	remove_item(item_id, amount)
	gold += item_value
	
	return item_value

func buy_item(item_id: String, amount: int, price: int, trading_system: TradingSystem) -> bool:
	if gold < price:
		return false
	
	var item_data = trading_system.get_item_data(item_id)
	if not item_data:
		return false
	
	if add_item(item_id, amount, item_data.name, item_data.type, item_data.rarity, item_data.weight, item_data.value):
		gold -= price
		return true
	
	return false
