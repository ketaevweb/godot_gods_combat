class_name TradingSystem
extends Node

# Система ценности предметов
enum ItemRarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }
enum ItemType { WEAPON, ARMOR, POTION, MATERIAL, CONSUMABLE }

var item_values: Dictionary = {}  # item_id -> base_value
var market_demand: Dictionary = {}  # item_id -> demand_multiplier
var npc_inventories: Dictionary = {}  # npc_id -> Array[ItemData]

class ItemData:
    var id: String
    var name: String
    var type: ItemType
    var rarity: ItemRarity
    var base_value: int
    var quantity: int
    var enchant_level: int = 0
    
    func _init(p_id: String, p_name: String, p_type: ItemType, p_rarity: ItemRarity, p_value: int, p_quantity: int = 1):
        id = p_id
        name = p_name
        type = p_type
        rarity = p_rarity
        base_value = p_value
        quantity = p_quantity

func _ready():
    _initialize_item_values()
    _initialize_market_demand()
    _initialize_npc_inventories()

func _initialize_item_values():
    # Базовые значения предметов
    item_values = {
        "goblin_ear": { "base": 5, "type": ItemType.MATERIAL },
        "brute_skin": { "base": 15, "type": ItemType.MATERIAL },
        "shaman_amulet": { "base": 25, "type": ItemType.CONSUMABLE },
        "heal_potion": { "base": 20, "type": ItemType.POTION },
        "mana_potion": { "base": 25, "type": ItemType.POTION },
        "iron_sword": { "base": 100, "type": ItemType.WEAPON },
        "leather_armor": { "base": 80, "type": ItemType.ARMOR },
        "magic_scroll": { "base": 50, "type": ItemType.CONSUMABLE }
    }

func _initialize_market_demand():
    # Спрос на предметы в разных локациях
    market_demand = {
        "heal_potion": 1.5,  # Высокий спрос на зелья
        "mana_potion": 1.3,
        "iron_sword": 1.2,
        "leather_armor": 1.1,
        "goblin_ear": 0.8,  # Низкий спрос на материалы
        "brute_skin": 0.7
    }

func _initialize_npc_inventories():
    # Инвентари NPC торговцев
    npc_inventories = {
        "general_store": [
            ItemData.new("heal_potion", "Зелье лечения", ItemType.POTION, ItemRarity.COMMON, 20, 10),
            ItemData.new("iron_sword", "Железный меч", ItemType.WEAPON, ItemRarity.UNCOMMON, 100, 3),
            ItemData.new("leather_armor", "Кожаная броня", ItemType.ARMOR, ItemRarity.UNCOMMON, 80, 2)
        ],
        "alchemist": [
            ItemData.new("heal_potion", "Зелье лечения", ItemType.POTION, ItemRarity.COMMON, 20, 15),
            ItemData.new("mana_potion", "Зелье маны", ItemType.POTION, ItemRarity.UNCOMMON, 25, 8),
            ItemData.new("magic_scroll", "Магический свиток", ItemType.CONSUMABLE, ItemRarity.RARE, 50, 5)
        ],
        "blacksmith": [
            ItemData.new("iron_sword", "Железный меч", ItemType.WEAPON, ItemRarity.UNCOMMON, 100, 5),
            ItemData.new("steel_sword", "Стальной меч", ItemType.WEAPON, ItemRarity.RARE, 200, 2),
            ItemData.new("chainmail", "Кольчуга", ItemType.ARMOR, ItemRarity.RARE, 150, 3)
        ]
    }

func get_item_value(item_id: String, quantity: int = 1) -> int:
    if item_id not in item_values:
        return 0
    
    var base_value = item_values[item_id].base
    var demand_multiplier = market_demand.get(item_id, 1.0)
    var rarity_bonus = _get_rarity_bonus(item_id)
    
    return int(base_value * demand_multiplier * rarity_bonus * quantity)

func _get_rarity_bonus(item_id: String) -> float:
    # Бонусы за редкость (на основе item_values)
    if item_id in ["magic_scroll", "shaman_amulet"]:
        return 1.5  # Редкие предметы
    elif item_id in ["steel_sword", "chainmail"]:
        return 2.0  # Эпические предметы
    return 1.0  # Обычные предметы

func calculate_npc_offer(npc_id: String, item_id: String, quantity: int) -> Dictionary:
    var npc_data = npc_inventories.get(npc_id, [])
    var item_value = get_item_value(item_id, quantity)
    
    # Торговцы дают 60-80% от рыночной цены
    var offer_multiplier = randf_range(0.6, 0.8)
    var gold_offer = int(item_value * offer_multiplier)
    
    return {
        "gold": gold_offer,
        "items": _get_trade_items(npc_id, gold_offer),
        "success": true
    }

func _get_trade_items(npc_id: String, gold_amount: int) -> Array[String]:
    var items = []
    var npc_data = npc_inventories.get(npc_id, [])
    
    # Предлагаем предметы на сумму до 50% от предложенных золотых
    var budget = gold_amount * 0.5
    
    for item_data in npc_data:
        if item_data.base_value <= budget and randf() < 0.3:  # 30% шанс предложить предмет
            items.append(item_data.id)
            budget -= item_data.base_value
    
    return items

func trade_with_npc(npc_id: String, item_id: String, quantity: int, player_gold: int) -> bool:
    var npc_data = npc_inventories.get(npc_id, [])
    
    # Проверяем, есть ли у NPC место для торговли
    if not _has_trading_capacity(npc_id):
        return false
    
    # Рассчитываем предложение
    var offer = calculate_npc_offer(npc_id, item_id, quantity)
    
    # Проверяем, может ли игрок позволить себе сделку
    if player_gold < offer.gold:
        return false
    
    # Обновляем инвентари
    _update_inventories(npc_id, item_id, quantity, offer)
    
    return true

func _has_trading_capacity(npc_id: String) -> bool:
    var npc_data = npc_inventories.get(npc_id, [])
    var max_items = 20  # Максимальное количество предметов у NPC
    
    var current_items = 0
    for item_data in npc_data:
        current_items += item_data.quantity
    
    return current_items < max_items

func _update_inventories(npc_id: String, item_id: String, quantity: int, offer: Dictionary):
    # Обновляем инвентарь NPC
    var npc_data = npc_inventories.get(npc_id, [])
    
    # Удаляем проданный предмет
    for item_data in npc_data:
        if item_data.id == item_id:
            item_data.quantity -= quantity
            if item_data.quantity <= 0:
                npc_data.erase(item_data)
            break
    
    # Добавляем предметы от игрока
    for traded_item_id in offer.items:
        var found = false
        for item_data in npc_data:
            if item_data.id == traded_item_id:
                item_data.quantity += 1
                found = true
                break
        if not found:
            var new_item = ItemData.new(traded_item_id, "Торговый предмет", ItemType.MATERIAL, ItemRarity.COMMON, 10, 1)
            npc_data.append(new_item)

func get_npc_speech(npc_id: String, player_reputation: int) -> String:
    var speeches = {
        "general_store": [
            "Добро пожаловать в мой магазин! Чем могу помочь?",
            "У меня есть все необходимое для путешественника.",
            "Цены fair, качество - отличное!"
        ],
        "alchemist": [
            "Ах, алхимия... наука тайн и трансформации.",
            "Мои зелья могут спасти жизнь в самый критический момент.",
            "Готовы испытать магию алхимии?"
        ],
        "blacksmith": [
            "Кузнец - это не просто профессия, это призвание!",
            "Мое оружие и броня прошли испытание огнем и сталью.",
            "Хотите стать легендой? Начните с хорошего оружия."
        ]
    }
    
    var npc_speeches = speeches.get(npc_id, [])
    if npc_speeches.is_empty():
        return "Добро пожаловать!"
    
    # Добавляем репутацию в речь
    var reputation_bonus = ""
    if player_reputation > 50:
        reputation_bonus = " Я знаю тебя, добрый друг!"
    elif player_reputation < -50:
        reputation_bonus = " Тебе здесь не рады!"
    
    return npc_speeches[randi() % npc_speeches.size()] + reputation_bonus

func get_npc_name(npc_id: String) -> String:
    var names = {
        "general_store": "Торговец",
        "alchemist": "Алхимик",
        "blacksmith": "Кузнец"
    }
    return names.get(npc_id, "Неизвестный торговец")

func get_npc_inventory(npc_id: String) -> Array:
    return npc_inventories.get(npc_id, [])

func execute_trade(npc_id: String, player_item_id: String, player_quantity: int, player_inventory: Dictionary) -> bool:
    # Простая реализация обмена
    if player_item_id not in player_inventory:
        return false
    
    if player_inventory[player_item_id] < player_quantity:
        return false
    
    # Удаляем предмет у игрока
    player_inventory[player_item_id] -= player_quantity
    if player_inventory[player_item_id] == 0:
        player_inventory.erase(player_item_id)
    
    # Добавляем золото (упрощенно)
    var gold_gained = get_item_value(player_item_id, player_quantity)
    if "gold" not in player_inventory:
        player_inventory["gold"] = 0
    player_inventory["gold"] += gold_gained
    
    # Добавляем случайный предмет от NPC
    var npc_items = get_npc_inventory(npc_id)
    if not npc_items.is_empty():
        var random_item = npc_items[randi() % npc_items.size()]
        if random_item.id in player_inventory:
            player_inventory[random_item.id] += 1
        else:
            player_inventory[random_item.id] = 1
    
    return true