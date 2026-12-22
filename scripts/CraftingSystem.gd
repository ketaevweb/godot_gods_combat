class_name CraftingSystem
extends Node

# Система крафтинга с рецептами и вероятностью успеха
enum CraftQuality { NORMAL, FINE, MASTERWORK }
var recipes: Dictionary = {}  # recipe_id -> RecipeData
var player_crafting_level: int = 1
var player_crafting_exp: int = 0
var known_recipes: Array[String] = []

class RecipeData:
    var id: String
    var name: String
    var result_item: String
    var result_quantity: int
    var materials: Dictionary  # material_id -> quantity
    var crafting_time: float
    var base_success_rate: float
    var required_level: int
    var tool_required: String
    
    func _init(p_id: String, p_name: String, p_result: String, p_result_qty: int, p_materials: Dictionary, p_time: float, p_success: float, p_level: int, p_tool: String = ""):
        id = p_id
        name = p_name
        result_item = p_result
        result_quantity = p_result_qty
        materials = p_materials
        crafting_time = p_time
        base_success_rate = p_success
        required_level = p_level
        tool_required = p_tool

func _ready():
    _initialize_recipes()
    # Начинаем с нескольких базовых рецептов
    known_recipes = ["basic_potion", "iron_arrow"]

func _initialize_recipes():
    # Базовые рецепты
    recipes = {
        "basic_potion": RecipeData.new(
            "basic_potion", 
            "Базовое зелье лечения", 
            "heal_potion", 
            3, 
            {"herb": 2, "water": 1}, 
            5.0, 
            0.8, 
            1
        ),
        "iron_arrow": RecipeData.new(
            "iron_arrow", 
            "Железная стрела", 
            "iron_arrow", 
            5, 
            {"iron_ingot": 1, "wood": 1}, 
            3.0, 
            0.9, 
            2
        ),
        "magic_potion": RecipeData.new(
            "magic_potion", 
            "Магическое зелье", 
            "mana_potion", 
            2, 
            {"herb": 3, "crystal": 1, "water": 1}, 
            8.0, 
            0.6, 
            3
        ),
        "steel_ingot": RecipeData.new(
            "steel_ingot", 
            "Стальной слиток", 
            "steel_ingot", 
            1, 
            {"iron_ingot": 2, "coal": 1}, 
            10.0, 
            0.7, 
            4, 
            "forge"
        ),
        "enchant_weapon": RecipeData.new(
            "enchant_weapon", 
            "Зачарование оружия", 
            "enchanted_weapon", 
            1, 
            {"magic_scroll": 1, "weapon": 1, "crystal": 2}, 
            15.0, 
            0.4, 
            5, 
            "workbench"
        )
    }

func can_craft(recipe_id: String, inventory: Dictionary) -> Dictionary:
    var recipe = recipes.get(recipe_id)
    if not recipe:
        return {"success": false, "reason": "Рецепт не найден"}
    
    # Проверка уровня
    if player_crafting_level < recipe.required_level:
        return {"success": false, "reason": "Требуется уровень %d" % recipe.required_level}
    
    # Проверка инструмента
    if recipe.tool_required and not has_required_tool(recipe.tool_required):
        return {"success": false, "reason": "Требуется инструмент: %s" % recipe.tool_required}
    
    # Проверка материалов
    for material_id in recipe.materials:
        var required = recipe.materials[material_id]
        var available = inventory.get(material_id, 0)
        if available < required:
            return {"success": false, "reason": "Недостаточно %s" % material_id}
    
    return {"success": true}

func has_required_tool(tool_name: String) -> bool:
    # Проверка наличия инструмента в инвентаре
    var tools = {"forge": "кузница", "workbench": "верстак", "alchemy_lab": "лаборатория"}
    # Для простоты считаем, что у игрока есть доступ к базовым инструментам
    return true

func craft_item(recipe_id: String, inventory: Dictionary) -> Dictionary:
    var check = can_craft(recipe_id, inventory)
    if not check.success:
        return {"success": false, "result": null, "reason": check.reason}
    
    var recipe = recipes.get(recipe_id)
    
    # Рассчитываем вероятность успеха
    var success_rate = calculate_success_rate(recipe)
    
    # Проверяем, достаточно ли материалов
    for material_id in recipe.materials:
        var required = recipe.materials[material_id]
        inventory[material_id] -= required
    
    # Создаем предмет
    var result_item = {
        "id": recipe.result_item,
        "quantity": recipe.result_quantity,
        "quality": determine_craft_quality(success_rate)
    }
    
    # Добавляем опыт за крафт
    add_crafting_exp(recipe.required_level * 10)
    
    return {
        "success": true,
        "result": result_item,
        "crafting_time": recipe.crafting_time,
        "success_rate": success_rate
    }

func calculate_success_rate(recipe: RecipeData) -> float:
    var base_rate = recipe.base_success_rate
    
    # Бонус от уровня
    var level_bonus = (player_crafting_level - recipe.required_level) * 0.05
    base_rate += level_bonus
    
    # Бонус от мастерства
    var mastery_bonus = get_mastery_bonus(recipe)
    base_rate += mastery_bonus
    
    # Ограничиваем диапазон
    return clamp(base_rate, 0.1, 0.95)

func get_mastery_bonus(recipe: RecipeData) -> float:
    # Бонус за мастерство в конкретном типе крафта
    var crafted_count = get_crafted_count(recipe.id)
    var mastery_bonus = min(crafted_count * 0.02, 0.2)  # Максимум 20% бонуса
    return mastery_bonus

func get_crafted_count(recipe_id: String) -> int:
    # Здесь должна быть статистика crafted items
    # Для простоты возвращаем случайное число
    return randi() % 20

func determine_craft_quality(success_rate: float) -> CraftQuality:
    var roll = randf()
    if roll > success_rate:
        return CraftQuality.NORMAL
    elif roll > success_rate * 0.7:
        return CraftQuality.FINE
    else:
        return CraftQuality.MASTERWORK

func add_crafting_exp(amount: int):
    player_crafting_exp += amount
    
    # Проверка уровня апгрейда
    var required_exp = get_required_exp_for_level(player_crafting_level + 1)
    if player_crafting_exp >= required_exp:
        player_crafting_level += 1
        player_crafting_exp -= required_exp
        return true  # Уровень повышен
    
    return false

func get_required_exp_for_level(level: int) -> int:
    # Требуемый опыт для уровня (показательная прогрессия)
    return int(100 * pow(1.5, level - 1))

func learn_recipe(recipe_id: String) -> bool:
    if recipe_id in recipes and recipe_id not in known_recipes:
        known_recipes.append(recipe_id)
        return true
    return false

func get_available_recipes() -> Array:
    var available = []
    for recipe_id in recipes:
        var recipe = recipes[recipe_id]
        if player_crafting_level >= recipe.required_level:
            available.append(recipe_id)
    return available

func get_crafting_summary() -> Dictionary:
    return {
        "level": player_crafting_level,
        "exp": player_crafting_exp,
        "exp_to_next": get_required_exp_for_level(player_crafting_level + 1),
        "known_recipes": known_recipes.size(),
        "total_recipes": recipes.size()
    }

# Функции для тестирования крафта
## Метаданные результатов крафта для Inventory-узла (CraftingMenu работает
## с узлом напрямую): имя/тип/редкость/вес/ценность по item_id результата.
## Незнакомый id — меню добавит предмет с дефолтами Inventory.add_item.
const RESULT_ITEMS := {
    "heal_potion": {"name": "Зелье лечения", "type": Inventory.ItemType.POTION,
        "rarity": Inventory.ItemRarity.COMMON, "weight": 1, "value": 20},
    "mana_potion": {"name": "Зелье маны", "type": Inventory.ItemType.POTION,
        "rarity": Inventory.ItemRarity.UNCOMMON, "weight": 1, "value": 25},
    "iron_arrow": {"name": "Железная стрела", "type": Inventory.ItemType.CONSUMABLE,
        "rarity": Inventory.ItemRarity.COMMON, "weight": 1, "value": 8},
    "steel_ingot": {"name": "Стальной слиток", "type": Inventory.ItemType.MATERIAL,
        "rarity": Inventory.ItemRarity.UNCOMMON, "weight": 2, "value": 60},
    "enchanted_weapon": {"name": "Зачарованное оружие", "type": Inventory.ItemType.WEAPON,
        "rarity": Inventory.ItemRarity.RARE, "weight": 5, "value": 250},
}

func get_result_item_info(item_id: String) -> Dictionary:
    return RESULT_ITEMS.get(item_id, {})

func test_crafting(recipe_id: String, test_inventory: Dictionary = {}) -> Dictionary:
    # Тестовая функция для отладки крафта
    var inventory = test_inventory.duplicate(true)
    if inventory.is_empty():
        inventory = {
            "herb": 10,
            "water": 5,
            "iron_ingot": 5,
            "wood": 5,
            "crystal": 3
        }
    
    var result = craft_item(recipe_id, inventory)
    return result