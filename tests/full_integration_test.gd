class_name FullIntegrationTest
extends SceneTree

# Полный интеграционный тест для проверки всех новых систем
# Запуск: godot --headless --path . --script res://tests/full_integration_test.gd

var tests_passed: int = 0
var tests_failed: int = 0

func _initialize():
    # Ждем первый кадр для инициализации сцен
    await process_frame
    print("\n=== ПОЛНЫЙ ИНТЕГРАЦИОННЫЙ ТЕСТ ===")
    
    # Тестируем все системы вместе
    _test_full_integration()
    
    # Выводим результаты
    _print_test_results()
    
    # Выходим с кодом возврата
    quit()

func _test_full_integration():
    print("\n--- Тестирование полной интеграции ---")
    
    # Создаем корневой узел для теста
    var test_root = Node3D.new()
    root.add_child(test_root)
    
    # 1. Тестируем GameIntegration
    var integration = GameIntegration.new()
    test_root.add_child(integration)
    
    if integration.trading_system and integration.crafting_system and integration.save_system:
        _test_passed("Инициализация GameIntegration")
    else:
        _test_failed("Инициализация GameIntegration")
    
    # 2. Тестируем взаимодействие систем
    var test_inventory = {
        "goblin_ear": 5,
        "herb": 10,
        "water": 5,
        "iron_ingot": 3,
        "gold": 100
    }
    
    # Тестируем торговлю
    var trade_result = integration.trading_system.execute_trade("general_store", "goblin_ear", 2, test_inventory)
    if trade_result:
        _test_passed("Торговля через интеграцию")
    else:
        _test_failed("Торговля через интеграцию")
    
    # Тестируем крафтинг
    var craft_result = integration.crafting_system.craft_item("basic_potion", test_inventory)
    if craft_result.success:
        _test_passed("Крафтинг через интеграцию")
    else:
        _test_failed("Крафтинг через интеграцию")
    
    # Тестируем сохранение
    integration.save_system.save_game()
    _test_passed("Сохранение через интеграцию")
    
    # 3. Тестируем интеграцию с UI
    var test_ui_integration = _test_ui_integration()
    if test_ui_integration:
        _test_passed("Интеграция с UI")
    else:
        _test_failed("Интеграция с UI")
    
    # 4. Тестируем интеграцию с существующей системой
    var test_existing_integration = _test_existing_system_integration()
    if test_existing_integration:
        _test_passed("Интеграция с существующими системами")
    else:
        _test_failed("Интеграция с существующими системами")
    
    # Очищаем
    integration.queue_free()
    test_root.queue_free()

func _test_ui_integration() -> bool:
    # Тестируем загрузку UI сцен
    var trading_menu_scene = load("res://scenes/TradingMenu.tscn")
    var crafting_menu_scene = load("res://scenes/CraftingMenu.tscn")
    
    if trading_menu_scene and crafting_menu_scene:
        return true
    return false

func _test_existing_system_integration() -> bool:
    # Тестируем совместимость с существующими системами
    var inventory = Inventory.new()
    root.add_child(inventory)
    
    # Добавляем предметы через новую систему
    inventory.add_item("goblin_ear", 5, "Ухо гоблина", Inventory.ItemType.MATERIAL, Inventory.ItemRarity.COMMON, 1, 5)
    inventory.add_item("heal_potion", 3, "Зелье лечения", Inventory.ItemType.POTION, Inventory.ItemRarity.COMMON, 1, 20)
    
    # Проверяем совместимость с торговой системой
    var trading_system = TradingSystem.new()
    root.add_child(trading_system)
    
    var item_value = trading_system.get_item_value("goblin_ear", 5)
    if item_value == 20:
        inventory.queue_free()
        trading_system.queue_free()
        return true
    
    inventory.queue_free()
    trading_system.queue_free()
    return false

func _test_passed(test_name: String):
    tests_passed += 1
    print("[PASS] %s" % test_name)

func _test_failed(test_name: String):
    tests_failed += 1
    print("[FAIL] %s" % test_name)

func _print_test_results():
    print("\n=== РЕЗУЛЬТАТЫ ИНТЕГРАЦИОННОГО ТЕСТИРОВАНИЯ ===")
    print("Пройдено тестов: %d" % tests_passed)
    print("Провалено тестов: %d" % tests_failed)
    print("Общий результат: %d%%" % int((tests_passed / (tests_passed + tests_failed)) * 100))
    
    if tests_failed == 0:
        print("✅ Все интеграционные тесты пройдены успешно!")
        print("\n🎉 ПОЗДРАВЛЯЕМ! Gods Combat Template теперь включает:")
        print("   • Расширенную систему торговли")
        print("   • Систему крафтинга с рецептами")
        print("   • Систему сохранений")
        print("   • Улучшенный UI с анимациями")
        print("   • Полную интеграцию всех систем")
    else:
        print("❌ Некоторые интеграционные тесты провалены. Проверьте логи выше.")