class_name EnhancedSystemTest
extends SceneTree

# Тестовый скрипт для проверки всех новых систем
# Запуск: godot --headless --path . --script res://tests/enhanced_system_test.gd

var tests_passed: int = 0
var tests_failed: int = 0

func _initialize():
    # Ждем первый кадр для инициализации сцен
    await process_frame
    print("\n=== ТЕСТЫ РАСШИРЕННЫХ СИСТЕМ ===")
    
    # Тестируем торговую систему
    _test_trading_system()
    
    # Тестируем систему крафтинга
    _test_crafting_system()
    
    # Тестируем инвентарь
    _test_inventory_system()
    
    # Тестируем интеграцию
    _test_integration()
    
    # Выводим результаты
    _print_test_results()
    
    # Выходим с кодом возврата
    quit()

func _test_trading_system():
    print("\n--- Тестирование TradingSystem ---")
    
    var trading_system = TradingSystem.new()
    root.add_child(trading_system)
    
    # Тест 1: Проверка расчета стоимости
    var item_value = trading_system.get_item_value("goblin_ear", 5)
    if item_value == 20:  # 5 * 0.8 * 5
        _test_passed("Расчет стоимости предмета")
    else:
        _test_failed("Расчет стоимости предмета: ожидалось 25, получено %d" % item_value)
    
    # Тест 2: Проверка предложения NPC
    var offer = trading_system.calculate_npc_offer("general_store", "goblin_ear", 1)
    if offer.success and offer.gold > 0:
        _test_passed("Расчет предложения NPC")
    else:
        _test_failed("Расчет предложения NPC")
    
    # Тест 3: Проверка выполнения торговли
    var test_inventory = {"goblin_ear": 5, "gold": 100}
    var trade_result = trading_system.execute_trade("general_store", "goblin_ear", 2, test_inventory)
    if trade_result and test_inventory["gold"] > 100:
        _test_passed("Выполнение торговли")
    else:
        _test_failed("Выполнение торговли")
    
    trading_system.queue_free()

func _test_crafting_system():
    print("\n--- Тестирование CraftingSystem ---")
    
    var crafting_system = CraftingSystem.new()
    root.add_child(crafting_system)
    
    # Тест 1: Проверка возможности крафта
    var test_inventory = {"herb": 5, "water": 3}
    var can_craft_result = crafting_system.can_craft("basic_potion", test_inventory)
    if can_craft_result.success:
        _test_passed("Проверка возможности крафта")
    else:
        _test_failed("Проверка возможности крафта: %s" % can_craft_result.reason)
    
    # Тест 2: Проверка крафта
    var craft_result = crafting_system.craft_item("basic_potion", test_inventory)
    if craft_result.success and craft_result.result:
        _test_passed("Выполнение крафта")
    else:
        _test_failed("Выполнение крафта")
    
    # Тест 3: Проверка уровня мастерства
    var initial_level = crafting_system.player_crafting_level
    var exp_result = crafting_system.add_crafting_exp(200)   # 200 > 150
    if exp_result and crafting_system.player_crafting_level > initial_level:
        _test_passed("Повышение уровня мастерства")
    else:
        _test_failed("Повышение уровня мастерства")
    
    crafting_system.queue_free()

func _test_inventory_system():
    print("\n--- Тестирование Inventory ---")
    
    var inventory = Inventory.new()
    root.add_child(inventory)
    
    # Тест 1: Добавление предмета
    var add_result = inventory.add_item("test_item", 5, "Тестовый предмет", Inventory.ItemType.MATERIAL, Inventory.ItemRarity.COMMON, 1, 10)
    if add_result and inventory.count("test_item") == 5:
        _test_passed("Добавление предмета")
    else:
        _test_failed("Добавление предмета")
    
    # Тест 2: Проверка веса
    var weight_before = inventory.current_weight
    var add_heavy_result = inventory.add_item("heavy_item", 1, "Тяжелый предмет", Inventory.ItemType.MATERIAL, Inventory.ItemRarity.COMMON, 1000, 100)
    if not add_heavy_result and inventory.current_weight == weight_before:
        _test_passed("Проверка веса")
    else:
        _test_failed("Проверка веса")
    
    # Тест 3: Сортировка предметов
    inventory.add_item("rare_item", 1, "Редкий предмет", Inventory.ItemType.WEAPON, Inventory.ItemRarity.RARE, 5, 200)
    inventory.add_item("common_item", 3, "Обычный предмет", Inventory.ItemType.MATERIAL, Inventory.ItemRarity.COMMON, 2, 50)
    
    var sorted_items = inventory.get_sorted_items("value", false)
    if sorted_items.size() >= 3 and sorted_items[0].name == "Редкий предмет":
        _test_passed("Сортировка предметов")
    else:
        _test_failed("Сортировка предметов")
    
    inventory.queue_free()

func _test_integration():
    print("\n--- Тестирование интеграции ---")
    
    # Тест 1: Проверка GameIntegration
    var integration = GameIntegration.new()
    root.add_child(integration)
    
    # Проверяем инициализацию систем
    if integration.trading_system and integration.crafting_system and integration.save_system:
        _test_passed("Инициализация систем")
    else:
        _test_failed("Инициализация систем")
    
    # Тест 2: Проверка управления
    var input_map = InputMap
    if input_map.has_action("open_trading") and input_map.has_action("open_crafting"):
        _test_passed("Настройка управления")
    else:
        _test_failed("Настройка управления")
    
    integration.queue_free()

func _test_passed(test_name: String):
    tests_passed += 1
    print("[PASS] %s" % test_name)

func _test_failed(test_name: String):
    tests_failed += 1
    print("[FAIL] %s" % test_name)

func _print_test_results():
    print("\n=== РЕЗУЛЬТАТЫ ТЕСТИРОВАНИЯ ===")
    print("Пройдено тестов: %d" % tests_passed)
    print("Провалено тестов: %d" % tests_failed)
    print("Общий результат: %d%%" % int((tests_passed / (tests_passed + tests_failed)) * 100))
    
    if tests_failed == 0:
        print("✅ Все тесты пройдены успешно!")
    else:
        print("❌ Некоторые тесты провалены. Проверьте логи выше.")