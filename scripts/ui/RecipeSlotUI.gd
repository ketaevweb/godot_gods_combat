class_name RecipeSlotUI
extends PanelContainer

signal recipe_selected(recipe_id: String)

@onready var icon_texture: TextureRect = $MarginContainer/HBoxContainer/Icon
@onready var name_label: Label = $MarginContainer/HBoxContainer/Name
@onready var level_label: Label = $MarginContainer/HBoxContainer/Level
@onready var materials_label: Label = $MarginContainer/HBoxContainer/Materials
@onready var success_rate_label: Label = $MarginContainer/HBoxContainer/SuccessRate

var recipe_data: CraftingSystem.RecipeData

func _init(p_recipe_data: CraftingSystem.RecipeData = null):
    recipe_data = p_recipe_data
    
    # Настройка стиля
    add_theme_stylebox_override("panel", load("res://ui/themes/recipe_slot.tres"))
    
    # Настройка сигналов
    mouse_entered.connect(_on_mouse_entered)
    mouse_exited.connect(_on_mouse_exited)
    gui_input.connect(_on_gui_input)

func _ready():
    # Загружаем информацию о рецепте после входа в дерево
    _load_recipe_info()

func _load_recipe_info():
    # Сцена инстанцируется без рецепта и заполняется полем до add_child:
    # без рецепта рисовать нечего (и нечем — recipe_data.name упал бы).
    if recipe_data == null:
        return
    name_label.text = recipe_data.name
    level_label.text = "Ур. %d" % recipe_data.required_level
    
    # Показываем материалы
    var materials_text = ""
    for material_id in recipe_data.materials:
        var quantity = recipe_data.materials[material_id]
        materials_text += "%s x%d\n" % [material_id, quantity]
    materials_label.text = materials_text
    
    # Показываем базовую вероятность успеха
    success_rate_label.text = "%.0f%%" % (recipe_data.base_success_rate * 100)

func _on_mouse_entered():
    # Эффект при наведении
    add_theme_stylebox_override("panel", load("res://ui/themes/recipe_slot_hover.tres"))
    
    # Показываем дополнительную информацию
    var tooltip = _create_tooltip()
    add_child(tooltip)

func _on_mouse_exited():
    # Возвращаем обычный стиль
    add_theme_stylebox_override("panel", load("res://ui/themes/recipe_slot.tres"))
    
    # Удаляем tooltip
    for child in get_children():
        if child is Label and child.name == "tooltip":
            child.queue_free()

func _on_gui_input(event: InputEvent):
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        # Выбираем рецепт
        emit_signal("recipe_selected", recipe_data.id)
        
        # Визуальная обратная связь
        var tween = create_tween()
        tween.tween_property(self, "modulate", Color.WHITE, 0.1).set_ease(Tween.EASE_OUT)
        tween.tween_property(self, "modulate", Color.WHITE, 0.1).set_ease(Tween.EASE_IN)

func _create_tooltip() -> Label:
    var tooltip = Label.new()
    tooltip.name = "tooltip"
    tooltip.text = "Время создания: %.1f сек\nБазовая успешность: %.1f%%" % [
        recipe_data.crafting_time,
        recipe_data.base_success_rate * 100
    ]
    tooltip.modulate = Color.BLACK
    tooltip.add_theme_color_override("font_color", Color.WHITE)
    tooltip.position = Vector2(0, -50)
    tooltip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    
    return tooltip