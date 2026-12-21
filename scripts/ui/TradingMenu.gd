class_name TradingMenu
extends PanelContainer

signal trade_completed
signal menu_closed

@onready var npc_name_label: Label = $MarginContainer/VBoxContainer/NPCInfo/NPCName
@onready var npc_speech_label: Label = $MarginContainer/VBoxContainer/NPCInfo/NPCSpeech
@onready var player_inventory_scroll: ScrollContainer = $MarginContainer/VBoxContainer/PlayerInventory/ScrollContainer
@onready var npc_inventory_scroll: ScrollContainer = $MarginContainer/VBoxContainer/NPCInventory/ScrollContainer
@onready var player_gold_label: Label = $MarginContainer/VBoxContainer/PlayerInfo/PlayerGold
@onready var trade_button: Button = $MarginContainer/VBoxContainer/TradePanel/TradeButton
@onready var close_button: Button = $MarginContainer/VBoxContainer/CloseButton

var trading_system: TradingSystem
var npc_id: String = ""
var player_inventory: Dictionary = {}
var selected_player_item: String = ""
var selected_npc_item: String = ""
var trade_offer: Dictionary = {}

func _ready():
    hide()
    if trading_system == null:
        trading_system = TradingSystem.new()
        add_child(trading_system)
    
    # Настройка сигналов
    close_button.pressed.connect(_on_close_pressed)
    trade_button.pressed.connect(_on_trade_pressed)
    
    # Анимации
    modulate = Color.TRANSPARENT
    var tween = create_tween()
    tween.tween_property(self, "modulate", Color.WHITE, 0.3).set_ease(Tween.EASE_OUT)

func open_trade(npc_id: String, player_inventory: Dictionary, player_gold: int):
    self.npc_id = npc_id
    self.player_inventory = player_inventory
    
    # Обновляем UI
    npc_name_label.text = trading_system.get_npc_name(npc_id)
    npc_speech_label.text = trading_system.get_npc_speech(npc_id, 0)  # Временно без репутации
    player_gold_label.text = "Золото: %d" % player_gold
    
    # Загружаем инвентари
    _load_player_inventory()
    _load_npc_inventory()
    
    show()
    
    # Анимация появления
    var tween = create_tween()
    tween.tween_property(self, "modulate", Color.WHITE, 0.3).set_ease(Tween.EASE_OUT)

func _load_player_inventory():
    # Очищаем старые элементы
    for child in player_inventory_scroll.get_children():
        if child is ItemSlotUI:
            child.queue_free()
    
    # Загружаем предметы игрока
    for item_id in player_inventory:
        var quantity = player_inventory[item_id]
        var slot = ItemSlotUI.new(item_id, quantity, true)
        slot.item_selected.connect(_on_player_item_selected)
        player_inventory_scroll.add_child(slot)

func _load_npc_inventory():
    # Очищаем старые элементы
    for child in npc_inventory_scroll.get_children():
        if child is ItemSlotUI:
            child.queue_free()
    
    # Загружаем предметы NPC
    var npc_items = trading_system.get_npc_inventory(npc_id)
    for item_data in npc_items:
        var slot = ItemSlotUI.new(item_data.id, item_data.quantity, false)
        slot.item_selected.connect(_on_npc_item_selected)
        npc_inventory_scroll.add_child(slot)

func _on_player_item_selected(item_id: String):
    selected_player_item = item_id
    _update_trade_offer()

func _on_npc_item_selected(item_id: String):
    selected_npc_item = item_id
    _update_trade_offer()

func _update_trade_offer():
    if selected_player_item and selected_npc_item:
        var player_item_value = trading_system.get_item_value(selected_player_item, player_inventory[selected_player_item])
        var npc_offer = trading_system.calculate_npc_offer(npc_id, selected_player_item, 1)
        
        trade_offer = {
            "player_item": selected_player_item,
            "npc_item": selected_npc_item,
            "player_value": player_item_value,
            "npc_value": npc_offer.gold,
            "fair": abs(player_item_value - npc_offer.gold) < player_item_value * 0.2
        }
        
        trade_button.text = "Обменять (%d за %d)" % [trade_offer.npc_value, trade_offer.player_value]
        trade_button.disabled = false
    else:
        trade_button.text = "Выберите предметы для обмена"
        trade_button.disabled = true

func _on_trade_pressed():
    if selected_player_item and selected_npc_item:
        var success = trading_system.execute_trade(npc_id, selected_player_item, 1, player_inventory)
        
        if success:
            # Обновляем инвентари
            _load_player_inventory()
            _load_npc_inventory()
            
            # Показываем сообщение об успехе
            _show_trade_message("Обмен успешен!")
            
            # Эмитируем сигнал
            emit_signal("trade_completed")
        else:
            _show_trade_message("Не удалось выполнить обмен")

func _show_trade_message(message: String):
    var message_label = Label.new()
    message_label.text = message
    message_label.modulate = Color.GREEN if "успешен" in message else Color.RED
    message_label.position = Vector2(50, 50)
    
    add_child(message_label)
    
    # Анимация появления и исчезновения
    var tween = create_tween()
    tween.tween_property(message_label, "modulate", Color.TRANSPARENT, 2.0).set_delay(1.0)
    tween.tween_callback(message_label.queue_free)

func _on_close_pressed():
    var tween = create_tween()
    tween.tween_property(self, "modulate", Color.TRANSPARENT, 0.3).set_ease(Tween.EASE_IN)
    tween.tween_callback(_close_menu)

func _close_menu():
    hide()
    emit_signal("menu_closed")