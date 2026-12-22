class_name ItemSlotUI
extends PanelContainer

signal item_selected(item_id: String)

@onready var icon_texture: TextureRect = $MarginContainer/HBoxContainer/Icon
@onready var name_label: Label = $MarginContainer/HBoxContainer/Name
@onready var quantity_label: Label = $MarginContainer/HBoxContainer/Quantity
@onready var price_label: Label = $MarginContainer/HBoxContainer/Price

var item_id: String
## Отображаемое имя (из Inventory.ItemData при работе через Inventory-узел);
## пусто — берётся из встроенного каталога _get_item_data по item_id.
var item_name: String = ""
var quantity: int
var is_player_item: bool = true
var item_value: int = 0

func _init(p_item_id: String = "", p_quantity: int = 1, p_is_player_item: bool = true):
    item_id = p_item_id
    quantity = p_quantity
    is_player_item = p_is_player_item
    
    # Настройка стиля
    add_theme_stylebox_override("panel", load("res://ui/themes/item_slot.tres"))
    
    # Настройка сигналов
    mouse_entered.connect(_on_mouse_entered)
    mouse_exited.connect(_on_mouse_exited)
    gui_input.connect(_on_gui_input)

func _ready():
    # Загружаем информацию о предмете после входа в дерево
    _load_item_info()

func _load_item_info():
    # Каталог по id (тип/базовая ценность); имя — явное item_name из
    # Inventory.ItemData, если задано, иначе из каталога.
    var item_data := _get_item_data(item_id)
    var display_name := item_name
    if display_name == "":
        display_name = String(item_data.get("name", item_id))
    name_label.text = display_name
    
    if quantity > 1:
        quantity_label.text = "x%d" % quantity
    else:
        quantity_label.text = ""
    
    # Устанавливаем иконку
    if item_data.icon:
        icon_texture.texture = load(item_data.icon)
    else:
        icon_texture.texture = null
    
    # Рассчитываем стоимость
    item_value = _calculate_item_value(item_data)
    if item_value > 0:
        price_label.text = "%d" % item_value
    else:
        price_label.text = ""

func _get_item_data(item_id: String) -> Dictionary:
    # Базовые данные о предметах
    var items = {
        "goblin_ear": {"name": "Ухо гоблина", "icon": null, "type": "material"},
        "brute_skin": {"name": "Кожа бугая", "icon": null, "type": "material"},
        "shaman_amulet": {"name": "Амулет шамана", "icon": null, "type": "consumable"},
        "heal_potion": {"name": "Зелье лечения", "icon": null, "type": "potion"},
        "mana_potion": {"name": "Зелье маны", "icon": null, "type": "potion"},
        "iron_sword": {"name": "Железный меч", "icon": null, "type": "weapon"},
        "leather_armor": {"name": "Кожаная броня", "icon": null, "type": "armor"},
        "iron_arrow": {"name": "Железная стрела", "icon": null, "type": "ammunition"}
    }
    
    return items.get(item_id, {"name": "Неизвестный предмет", "icon": null, "type": "unknown"})

func _calculate_item_value(item_data: Dictionary) -> int:
    # Базовые значения
    var base_values = {
        "material": 5,
        "consumable": 10,
        "potion": 15,
        "weapon": 50,
        "armor": 40,
        "ammunition": 8
    }
    
    return base_values.get(item_data.type, 5)

func _on_mouse_entered():
    # Эффект при наведении
    add_theme_stylebox_override("panel", load("res://ui/themes/item_slot_hover.tres"))

func _on_mouse_exited():
    # Возвращаем обычный стиль
    add_theme_stylebox_override("panel", load("res://ui/themes/item_slot.tres"))

func _on_gui_input(event: InputEvent):
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        # Выбираем предмет
        emit_signal("item_selected", item_id)
        
        # Визуальная обратная связь
        var tween = create_tween()
        tween.tween_property(self, "modulate", Color.WHITE, 0.1).set_ease(Tween.EASE_OUT)
        tween.tween_property(self, "modulate", Color.WHITE, 0.1).set_ease(Tween.EASE_IN)