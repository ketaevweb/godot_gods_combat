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
    
    # Автозагрузка прогресса при старте мира (в headless — no-op: тесты
    # обязаны видеть чистый мир, а не чужой сейв из user://).
    save_system.try_load()
    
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
    
    # save_system уже ребёнок GameIntegration (см. _initialize_systems):
    # он в дереве, таймеры и сигналы работают. Дополнительный
    # game_flow.add_child(save_system) падал бы с «already has a parent».
    
    # Подключаем сигналы сохранений. Сигналы завершения сделки
    # (trade_completed / crafting_completed) эмитят МЕНЮ — они подключаются
    # при создании меню в _open_trading_menu/_open_crafting_menu.
    # У TradingSystem/CraftingSystem таких сигналов нет: подключение к
    # несуществующему сигналу уронило бы _ready при живом GameFlow.
    save_system.save_completed.connect(_on_save_completed)
    save_system.load_completed.connect(_on_load_completed)

func _add_trading_posts(game_flow: GameFlow):
    # Добавляем торговые точки в мир исследования
    var trading_posts = [
        {"id": "general_store", "position": Vector3(-10, 0, -10), "name": "Общий магазин"},
        {"id": "alchemist", "position": Vector3(10, 0, -10), "name": "Алхимическая лавка"},
        # (0, 0, 13): пост не накрывает спавн игрока (0, 0.9, 8) — иначе
        # Area3D открывает меню при загрузке мира, и панель перехватывает
        # клики игрока (клик-движение ломается).
        {"id": "blacksmith", "position": Vector3(0, 0, 13), "name": "Кузница"}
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
        # Квест-хук: разговор с NPC (пост торговли) двигает цели «talk».
        var flow := get_tree().get_first_node_in_group("game_flow") as GameFlow
        if flow != null and flow.quest_log != null:
            flow.quest_log.on_event("talk", npc_id, 1)
        # Отдаём меню сам Inventory-узел: мутации идут напрямую в него.
        var inv := get_player_inventory_node()
        if inv != null:
            _open_trading_menu(npc_id, inv, inv.gold)

func _on_crafting_station_entered(body: Node, station_id: String):
    if body.is_in_group("player"):
        var inv := get_player_inventory_node()
        if inv != null:
            _open_crafting_menu(inv)

func _open_trading_menu(npc_id: String, inv: Inventory, gold: int):
    # Создаем или обновляем торговое меню
    if not trading_menu:
        trading_menu = load("res://scenes/TradingMenu.tscn").instantiate() as TradingMenu
        add_child(trading_menu)
        trading_menu.trading_system = trading_system  # Инъекция системы
        trading_menu.trade_completed.connect(_on_trade_completed)
    
    trading_menu.open_trade(npc_id, inv, gold)

func _open_crafting_menu(inv: Inventory):
    # Создаем или обновляем меню крафтинга
    if not crafting_menu:
        crafting_menu = load("res://scenes/CraftingMenu.tscn").instantiate() as CraftingMenu
        add_child(crafting_menu)
        crafting_menu.crafting_system = crafting_system  # Инъекция системы
        crafting_menu.crafting_completed.connect(_on_crafting_completed)
    
    crafting_menu.open_crafting(inv)

func get_player_inventory_node() -> Inventory:
    # Inventory-узел GameFlow — источник правды для меню и сохранений.
    var game_flow := get_tree().get_first_node_in_group("game_flow")
    if game_flow == null or not game_flow.has_node("Inventory"):
        return null
    return game_flow.get_node("Inventory") as Inventory

func get_player_inventory() -> Dictionary:
    # Снимок-только-чтение {id: количество, "gold": int} — для отладки и
    # тестов. Меню этот dict НЕ получают (работают с Inventory-узлом).
    var inv := get_player_inventory_node()
    if inv == null:
        return {}
    var result := {}
    for id in inv.items:
        result[id] = inv.items[id].quantity        # int, не ItemData
    result["gold"] = inv.gold
    return result

func get_player_gold() -> int:
    # Получаем золото игрока
    var inventory = get_player_inventory()
    return inventory.get("gold", 0)

func _on_action_pressed(action_name: String):
    var inv := get_player_inventory_node()
    if inv == null:
        return
    if action_name == "open_trading":
        # Открываем торговое меню
        _open_trading_menu("general_store", inv, inv.gold)
    elif action_name == "open_crafting":
        # Открываем меню крафтинга
        _open_crafting_menu(inv)

func _on_trade_completed():
    # Торговля завершена: меню мутировало Inventory-узел напрямую, поэтому
    # никакая «обратная синхронизация» не нужна — остаётся автосохранение.
    print("Торговля успешно завершена!")
    save_system.save_game()

func _on_crafting_completed():
    # Крафт завершен: результат уже в Inventory-узле — автосохраняем.
    print("Предмет успешно создан!")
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