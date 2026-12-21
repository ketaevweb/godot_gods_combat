class_name GameIntegration
extends Node

# Основной интеграционный скрипт для добавления новых систем в проект

var trading_system: TradingSystem
var crafting_system: CraftingSystem
var save_system: SaveSystem

var trading_menu: TradingMenu
var crafting_menu: CraftingMenu

func _ready():
    # Инициализируем все новые системы
    _initialize_systems()
    
    # Интегрируем с существующими системами
    _integrate_with_game_flow()
    
    # Настраиваем управление
    _setup_controls()
    
    print("Все системы успешно интегрированы!")

func _initialize_systems():
    # Инициализируем торговую систему
    trading_system = TradingSystem.new()
    add_child(trading_system)
    
    # Инициализируем систему крафтинга
    crafting_system = CraftingSystem.new()
    add_child(crafting_system)
    
    # Инициализируем систему сохранений
    save_system = SaveSystem.new()
    add_child(save_system)

func _integrate_with_game_flow():
    # Находим GameFlow в сцене
    var game_flow = get_tree().get_first_node_in_group("game_flow")
    if not game_flow:
        push_warning("GameFlow не найден — торговые посты и станции не добавлены (ожидаемо в unit-тестах)")
        return
    
    # Добавляем торговые точки в мир
    _add_trading_posts(game_flow)
    
    # Добавляем точки крафтинга
    _add_crafting_stations(game_flow)
    
    # Интегрируем систему сохранений
    game_flow.add_child(save_system)
    
    # Подключаем сигналы
    trading_system.trade_completed.connect(_on_trade_completed)
    crafting_system.crafting_completed.connect(_on_crafting_completed)
    save_system.save_completed.connect(_on_save_completed)
    save_system.load_completed.connect(_on_load_completed)

func _add_trading_posts(game_flow: GameFlow):
    # Добавляем торговые точки в мир исследования
    var trading_posts = [
        {"id": "general_store", "position": Vector3(-10, 0, -10), "name": "Общий магазин"},
        {"id": "alchemist", "position": Vector3(10, 0, -10), "name": "Алхимическая лавка"},
        {"id": "blacksmith", "position": Vector3(0, 0, 10), "name": "Кузница"}
    ]
    
    for post_data in trading_posts:
        var trading_post = Node3D.new()
        trading_post.name = post_data.name
        trading_post.position = post_data.position
        
        # Добавляем коллайдер для взаимодействия
        var area = Area3D.new()
        area.name = "InteractionArea"
        
        var collision_shape = CollisionShape3D.new()
        var sphere_shape = SphereShape3D.new()
        sphere_shape.radius = 2.0
        collision_shape.shape = sphere_shape
        
        area.add_child(collision_shape)
        trading_post.add_child(area)
        
        # Подключаем сигнал взаимодействия
        area.body_entered.connect(_on_trading_post_entered.bind(post_data.id))
        
        game_flow.get_node("../ExplorationMode").add_child(trading_post)

func _add_crafting_stations(game_flow: GameFlow):
    # Добавляем станции крафтинга
    var crafting_stations = [
        {"id": "basic_crafting", "position": Vector3(-5, 0, 5), "name": "Базовая мастерская"},
        {"id": "advanced_crafting", "position": Vector3(5, 0, 5), "name": "Продвинутая мастерская"}
    ]
    
    for station_data in crafting_stations:
        var crafting_station = Node3D.new()
        crafting_station.name = station_data.name
        crafting_station.position = station_data.position
        
        # Добавляем коллайдер для взаимодействия
        var area = Area3D.new()
        area.name = "InteractionArea"
        
        var collision_shape = CollisionShape3D.new()
        var sphere_shape = SphereShape3D.new()
        sphere_shape.radius = 2.0
        collision_shape.shape = sphere_shape
        
        area.add_child(collision_shape)
        crafting_station.add_child(area)
        
        # Подключаем сигнал взаимодействия
        area.body_entered.connect(_on_crafting_station_entered.bind(station_data.id))
        
        game_flow.get_node("../ExplorationMode").add_child(crafting_station)

func _setup_controls():
    # Настраиваем клавиши для новых функций
    var input_map = InputMap
    
    # Добавляем клавишу для открытия торгового меню
    if not input_map.has_action("open_trading"):
        var trading_event = InputEventKey.new()
        trading_event.keycode = KEY_T
        input_map.add_action("open_trading")
        input_map.action_add_event("open_trading", trading_event)
    
    # Добавляем клавишу для открытия меню крафтинга
    if not input_map.has_action("open_crafting"):
        var crafting_event = InputEventKey.new()
        crafting_event.keycode = KEY_R  # KEY_C занято CharacterScreen
        input_map.add_action("open_crafting")
        input_map.action_add_event("open_crafting", crafting_event)

func _on_trading_post_entered(body: Node, npc_id: String):
    if body.is_in_group("player"):
        # Получаем инвентарь игрока
        var player_inventory = get_player_inventory()
        var player_gold = get_player_gold()
        
        # Открываем торговое меню
        _open_trading_menu(npc_id, player_inventory, player_gold)

func _on_crafting_station_entered(body: Node, station_id: String):
    if body.is_in_group("player"):
        # Получаем инвентарь игрока
        var player_inventory = get_player_inventory()
        
        # Открываем меню крафтинга
        _open_crafting_menu(player_inventory)

func _open_trading_menu(npc_id: String, inventory: Dictionary, gold: int):
    # Создаем или обновляем торговое меню
    if not trading_menu:
        trading_menu = load("res://scenes/TradingMenu.tscn").instantiate()
        add_child(trading_menu)
        trading_menu.trading_system = trading_system  # Инъекция системы
    
    trading_menu.open_trade(npc_id, inventory, gold)

func _open_crafting_menu(inventory: Dictionary):
    # Создаем или обновляем меню крафтинга
    if not crafting_menu:
        crafting_menu = load("res://scenes/CraftingMenu.tscn").instantiate()
        add_child(crafting_menu)
        crafting_menu.crafting_system = crafting_system  # Инъекция системы
    
    crafting_menu.open_crafting(inventory)

func get_player_inventory() -> Dictionary:
    # Получаем инвентарь игрока из существующей системы
    var game_flow = get_tree().get_first_node_in_group("game_flow")
    if game_flow and game_flow.has_node("Inventory"):
        var inventory_node = game_flow.get_node("Inventory")
        var result := {}
        for id in inventory_node.items:
            result[id] = inventory_node.items[id].quantity        # int, не ItemData
        result["gold"] = inventory_node.gold
        return result
    return {}

func get_player_gold() -> int:
    # Получаем золото игрока
    var inventory = get_player_inventory()
    return inventory.get("gold", 0)

func _on_action_pressed(action_name: String):
    if action_name == "open_trading":
        # Открываем торговое меню
        _open_trading_menu("general_store", get_player_inventory(), get_player_gold())
    elif action_name == "open_crafting":
        # Открываем меню крафтинга
        _open_crafting_menu(get_player_inventory())

func _on_trade_completed():
    # Торговля завершена
    print("Торговля успешно завершена!")
    
    # Сохраняем игру
    save_system.save_game()

func _on_crafting_completed():
    # Крафтинг завершен
    print("Предмет успешно создан!")
    
    # Сохраняем игру
    save_system.save_game()

func _on_save_completed():
    # Сохранение завершено
    print("Игра успешно сохранена!")

func _on_load_completed():
    # Загрузка завершена
    print("Игра успешно загружена!")

# Функции для тестирования новых систем
func test_trading_system():
    var test_inventory = {
        "goblin_ear": 5,
        "brute_skin": 3,
        "gold": 100
    }
    
    trading_system.execute_trade("general_store", "goblin_ear", 2, test_inventory)
    print("Тест торговли завершен")

func test_crafting_system():
    var test_inventory = {
        "herb": 10,
        "water": 5,
        "iron_ingot": 5
    }
    
    var result = crafting_system.test_crafting("basic_potion", test_inventory)
    print("Тест крафтинга завершен:", result)

func test_save_system():
    save_system.save_game()
    print("Тест сохранения завершен")

func _sync_to_inventory() -> void:
    # Синхронизировать изменения из player_inventory обратно в Inventory узел
    var game_flow = get_tree().get_first_node_in_group("game_flow")
    if game_flow and game_flow.has_node("Inventory"):
        var inv = game_flow.get_node("Inventory")
        inv.clear_inventory()
        for id in get_player_inventory():
            if id != "gold":
                inv.add_item(id, get_player_inventory()[id])
        inv.gold = get_player_gold()

func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("open_trading"):
        _on_action_pressed("open_trading")
        get_viewport().set_input_as_handled()
    elif event.is_action_pressed("open_crafting"):
        _on_action_pressed("open_crafting")
        get_viewport().set_input_as_handled()
    elif event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_F5:
            save_system.save_game()
            get_viewport().set_input_as_handled()
        elif event.keycode == KEY_F9:
            save_system.load_game()
            get_viewport().set_input_as_handled()