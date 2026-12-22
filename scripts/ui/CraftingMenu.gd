class_name CraftingMenu
extends PanelContainer

signal crafting_completed
signal menu_closed

@onready var player_level_label: Label = $MarginContainer/VBoxContainer/PlayerInfo/PlayerLevel
@onready var player_exp_label: Label = $MarginContainer/VBoxContainer/PlayerInfo/PlayerExp
@onready var recipes_scroll: ScrollContainer = $MarginContainer/VBoxContainer/Recipes/ScrollContainer
@onready var crafting_button: Button = $MarginContainer/VBoxContainer/CraftPanel/CraftButton
@onready var materials_needed_label: Label = $MarginContainer/VBoxContainer/CraftPanel/MaterialsNeeded
@onready var success_rate_label: Label = $MarginContainer/VBoxContainer/CraftPanel/SuccessRate
@onready var close_button: Button = $MarginContainer/VBoxContainer/CloseButton
@onready var recipes_list: VBoxContainer = $MarginContainer/VBoxContainer/Recipes/ScrollContainer/RecipeList

## Слоты-рецепты — сцена: иерархия $MarginContainer/HBoxContainer/...
## существует только у инстанса .tscn (RecipeSlotUI.new() без детей — null).
const RECIPE_SLOT_SCENE := preload("res://scenes/RecipeSlotUI.tscn")

var crafting_system: CraftingSystem
## Инвентарь партии (Inventory-узел GameFlow): материалы списываются и
## результат добавляется напрямую в узел — dict-копия и потеря метаданных
## исключены, weight-limit работает естественно.
var inventory: Inventory = null
var selected_recipe: String = ""
var recipe_data: CraftingSystem.RecipeData = null

func _ready():
    hide()
    if crafting_system == null:
        crafting_system = CraftingSystem.new()
        add_child(crafting_system)
    
    # Настройка сигналов
    close_button.pressed.connect(_on_close_pressed)
    crafting_button.pressed.connect(_on_craft_pressed)
    
    # Загружаем рецепты
    _load_recipes()

func open_crafting(inv: Inventory):
    self.inventory = inv
    
    # Обновляем информацию о игроке
    var summary = crafting_system.get_crafting_summary()
    player_level_label.text = "Уровень крафта: %d" % summary.level
    player_exp_label.text = "Опыт: %d/%d" % [summary.exp, summary.exp_to_next]
    
    # Загружаем рецепты
    _load_recipes()
    
    show()
    
    # Анимация появления
    var tween = create_tween()
    tween.tween_property(self, "modulate", Color.WHITE, 0.3).set_ease(Tween.EASE_OUT)

func _load_recipes():
    # Очищаем старые элементы
    for child in recipes_list.get_children():
        if child is RecipeSlotUI:
            child.queue_free()
    
    # Загружаем доступные рецепты
    var available_recipes = crafting_system.get_available_recipes()
    for recipe_id in available_recipes:
        var slot: RecipeSlotUI = RECIPE_SLOT_SCENE.instantiate() as RecipeSlotUI
        slot.recipe_data = crafting_system.recipes[recipe_id]
        slot.recipe_selected.connect(_on_recipe_selected)
        recipes_list.add_child(slot)

func _on_recipe_selected(recipe_id: String):
    selected_recipe = recipe_id
    recipe_data = crafting_system.recipes[recipe_id]
    
    # Обновляем информацию о крафте
    _update_craft_info()

func _update_craft_info():
    if not recipe_data:
        return
    
    # Проверяем, можно ли крафтить (количества — из Inventory-узла)
    var can_craft_result = crafting_system.can_craft(selected_recipe, _inventory_quantities())
    
    if can_craft_result.success:
        # Показываем необходимые материалы
        var materials_text = "Необходимо:\n"
        for material_id in recipe_data.materials:
            var required = recipe_data.materials[material_id]
            var available = inventory.count(material_id) if inventory != null else 0
            materials_text += "• %s: %d/%d\n" % [material_id, available, required]
        
        materials_needed_label.text = materials_text
        materials_needed_label.modulate = Color.GREEN
        
        # Показываем вероятность успеха
        var success_rate = crafting_system.calculate_success_rate(recipe_data)
        success_rate_label.text = "Вероятность успеха: %.1f%%" % (success_rate * 100)
        success_rate_label.modulate = Color.GREEN if success_rate > 0.7 else Color.YELLOW if success_rate > 0.4 else Color.RED
        
        # Активируем кнопку крафта
        crafting_button.text = "Создать (%.1f сек)" % recipe_data.crafting_time
        crafting_button.disabled = false
    else:
        materials_needed_label.text = "Нельзя создать:\n" + can_craft_result.reason
        materials_needed_label.modulate = Color.RED
        success_rate_label.text = ""
        crafting_button.disabled = true

## Количества предметов из Inventory-узла — для can_craft/craft_item.
func _inventory_quantities() -> Dictionary:
    return inventory.get_item_quantities() if inventory != null else {}

func _on_craft_pressed():
    if not selected_recipe:
        return
    if inventory == null:
        return
    
    # Проверяем, можно ли крафтить
    var can_craft_result = crafting_system.can_craft(selected_recipe, _inventory_quantities())
    if not can_craft_result.success:
        return
    
    # Начинаем процесс крафта
    crafting_button.disabled = true
    crafting_button.text = "Крафтится..."
    
    # Показываем прогресс
    var progress_bar = ProgressBar.new()
    progress_bar.value = 0
    progress_bar.max_value = 100
    progress_bar.position = Vector2(50, 200)
    add_child(progress_bar)
    
    # Анимация прогресса
    var tween = create_tween()
    tween.tween_method(
        func(progress): progress_bar.value = progress,
        0, 100, recipe_data.crafting_time
    ).set_ease(Tween.EASE_IN_OUT)
    
    # По завершении крафта
    await get_tree().create_timer(recipe_data.crafting_time).timeout
    
    # Удаляем прогресс бар
    progress_bar.queue_free()
    
    # Выполняем крафт (снимок количеств; система не мутирует узел сама)
    var result = crafting_system.craft_item(selected_recipe, _inventory_quantities())
    
    if result.success:
        # Списываем материалы и кладём результат прямо в Inventory-узел
        for material_id in recipe_data.materials:
            inventory.remove_item(material_id, int(recipe_data.materials[material_id]))
        _update_inventory(result.result)
        
        # Показываем результат
        _show_craft_result(result)
        
        # Обновляем информацию о крафте
        _update_craft_info()
        
        # Эмитируем сигнал
        emit_signal("crafting_completed")
    else:
        _show_craft_result(result)
    
    # Возвращаем кнопку в нормальное состояние
    crafting_button.disabled = false
    crafting_button.text = "Создать (%.1f сек)" % recipe_data.crafting_time

func _update_inventory(result_item: Dictionary):
    # Результат крафта — прямо в Inventory-узел: метаданные из
    # CraftingSystem.RESULT_ITEMS (незнакомый id — дефолты add_item).
    var item_id = result_item.get("id", "")
    var quantity = int(result_item.get("quantity", 1))
    if item_id == "" or inventory == null:
        return
    
    var info: Dictionary = crafting_system.get_result_item_info(item_id)
    if info.is_empty():
        inventory.add_item(item_id, quantity)
    else:
        inventory.add_item(item_id, quantity, String(info["name"]),
            int(info["type"]), int(info["rarity"]), int(info["weight"]), int(info["value"]))
    
    # Обновляем UI
    _load_recipes()
    _update_craft_info()

func _show_craft_result(result: Dictionary):
    var result_label = Label.new()
    var quality_text = {
        0: "обычное",
        1: "качественное", 
        2: "мастерское"
    }.get(result.result.quality, "неизвестное")
    
    result_label.text = "Создано: %dx %s (%s)" % [
        result.result.quantity,
        result.result.id,
        quality_text
    ]
    result_label.modulate = Color.GREEN if result.success else Color.RED
    result_label.position = Vector2(50, 150)
    
    add_child(result_label)
    
    # Анимация появления и исчезновения
    var tween = create_tween()
    tween.tween_property(result_label, "modulate", Color.TRANSPARENT, 2.0).set_delay(1.5)
    tween.tween_callback(result_label.queue_free)

func _on_close_pressed():
    var tween = create_tween()
    tween.tween_property(self, "modulate", Color.TRANSPARENT, 0.3).set_ease(Tween.EASE_IN)
    tween.tween_callback(_close_menu)

func _close_menu():
    hide()
    emit_signal("menu_closed")