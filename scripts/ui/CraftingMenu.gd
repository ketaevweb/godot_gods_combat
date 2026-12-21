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

var crafting_system: CraftingSystem
var player_inventory: Dictionary = {}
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

func open_crafting(player_inventory: Dictionary):
    self.player_inventory = player_inventory
    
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
    for child in recipes_scroll.get_children():
        if child is RecipeSlotUI:
            child.queue_free()
    
    # Загружаем доступные рецепты
    var available_recipes = crafting_system.get_available_recipes()
    for recipe_id in available_recipes:
        var recipe = crafting_system.recipes[recipe_id]
        var slot = RecipeSlotUI.new(recipe)
        slot.recipe_selected.connect(_on_recipe_selected)
        recipes_scroll.add_child(slot)

func _on_recipe_selected(recipe_id: String):
    selected_recipe = recipe_id
    recipe_data = crafting_system.recipes[recipe_id]
    
    # Обновляем информацию о крафте
    _update_craft_info()

func _update_craft_info():
    if not recipe_data:
        return
    
    # Проверяем, можно ли крафтить
    var can_craft_result = crafting_system.can_craft(selected_recipe, player_inventory)
    
    if can_craft_result.success:
        # Показываем необходимые материалы
        var materials_text = "Необходимо:\n"
        for material_id in recipe_data.materials:
            var required = recipe_data.materials[material_id]
            var available = player_inventory.get(material_id, 0)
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

func _on_craft_pressed():
    if not selected_recipe:
        return
    
    # Проверяем, можно ли крафтить
    var can_craft_result = crafting_system.can_craft(selected_recipe, player_inventory)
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
    
    # Выполняем крафт
    var result = crafting_system.craft_item(selected_recipe, player_inventory)
    
    if result.success:
        # Обновляем инвентарь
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
    # Добавляем созданный предмет в инвентарь
    var item_id = result_item.id
    var quantity = result_item.quantity
    
    if item_id in player_inventory:
        player_inventory[item_id] += quantity
    else:
        player_inventory[item_id] = quantity
    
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