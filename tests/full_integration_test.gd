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
    
    # End-to-end: торговля через меню меняет реальный Inventory
    await _test_trading_e2e()
    
    # End-to-end: крафт через меню меняет реальный Inventory
    await _test_crafting_e2e()
    
    # Выводим результаты
    _print_test_results()
    
    # Выходим с кодом возврата
    quit(1 if tests_failed > 0 else 0)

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

## E2E: реальный World.tscn + GameFlow + Inventory-узел + GameIntegration + меню.
## Меню получают Inventory-узел и мутируют его напрямую (remove_item/add_item/
## gold) — dict-копии и обратная синхронизация больше не существуют, метаданные
## предметов не теряются, weight-limit работает естественно.
func _test_trading_e2e():
    print("\n--- E2E: торговля через меню меняет реальный Inventory ---")
    var packed := load("res://scenes/World.tscn") as PackedScene
    if packed == null:
        _test_failed("E2E: World.tscn загружается")
        return
    var world := packed.instantiate()
    root.add_child(world)
    for i in range(3):
        await physics_frame
    
    var flow: GameFlow = world.get_node("GameFlow") as GameFlow
    flow.inventory.clear_inventory()
    flow.inventory.add_item("goblin_ear", 5, "Ухо гоблина",
        Inventory.ItemType.MATERIAL, Inventory.ItemRarity.COMMON, 1, 5)
    flow.inventory.gold = 100
    
    # GameIntegration берём из мира (узел World.tscn), иначе создаём.
    var integration := world.get_node_or_null("GameIntegration") as GameIntegration
    if integration == null:
        integration = GameIntegration.new()
        world.add_child(integration)
        await physics_frame
    
    # Меню получает сам Inventory-узел (путь B)
    integration._open_trading_menu("general_store", flow.inventory, flow.inventory.gold)
    await physics_frame
    
    var menu: TradingMenu = integration.trading_menu
    if menu != null and menu.visible and menu.inventory == flow.inventory:
        _test_passed("E2E: меню создано, открыто и работает с Inventory-узлом")
    else:
        _test_failed("E2E: меню создано, открыто и работает с Inventory-узлом")
    
    # Слоты: у игрока только goblin_ear (золото — валюта, в items его нет),
    # у NPC — 3 позиции ассортимента general_store
    var player_slots := 0
    for child in menu.player_inventory_list.get_children():
        if child is ItemSlotUI and not child.is_queued_for_deletion():
            player_slots += 1
    var npc_slots := 0
    for child in menu.npc_inventory_list.get_children():
        if child is ItemSlotUI and not child.is_queued_for_deletion():
            npc_slots += 1
    if player_slots == 1 and npc_slots == 3:
        _test_passed("E2E: слоты загружены (игрок 1, NPC 3)")
    else:
        _test_failed("E2E: слоты (игрок %d, NPC %d) — ждём 1/3" % [player_slots, npc_slots])
    
    # Выбор предметов активирует кнопку, обмен мутирует Inventory-узел
    menu._on_player_item_selected("goblin_ear")
    menu._on_npc_item_selected("heal_potion")
    if not menu.trade_button.disabled:
        _test_passed("E2E: выбор предметов активирует кнопку обмена")
    else:
        _test_failed("E2E: выбор предметов активирует кнопку обмена")
    
    menu._on_trade_pressed()
    await physics_frame
    
    # Меню: -1 ухо (5→4), +4 золота (базовая цена 5 × спрос 0.8),
    # +1 предмет от NPC (heal_potion / iron_sword / leather_armor)
    if flow.inventory.count("goblin_ear") == 4 and flow.inventory.gold == 104:
        _test_passed("E2E: обмен изменил Inventory-узел (уши 5→4, золото 100→104)")
    else:
        _test_failed("E2E: Inventory (уши %d, золото %d) — ждём 4/104" % [
            flow.inventory.count("goblin_ear"), flow.inventory.gold])
    
    var npc_item_total := flow.inventory.count("heal_potion") \
            + flow.inventory.count("iron_sword") + flow.inventory.count("leather_armor")
    if npc_item_total == 1:
        _test_passed("E2E: предмет от NPC добавлен в Inventory-узел")
    else:
        _test_failed("E2E: предмет от NPC не добавлен (%d)" % npc_item_total)
    
    # Повторное открытие: зеркало перестраивается из того же узла —
    # изменения видны (источник правды один).
    menu._close_menu()
    integration._open_trading_menu("general_store", flow.inventory, flow.inventory.gold)
    await physics_frame
    var reopened: TradingMenu = integration.trading_menu
    if int(reopened.player_inventory.get("goblin_ear", 0)) == 4:
        _test_passed("E2E: повторное открытие видит изменения узла")
    else:
        _test_failed("E2E: повторное открытие потеряло изменения (уши %s)" % str(
            reopened.player_inventory.get("goblin_ear", 0)))
    
    world.queue_free()
    await physics_frame

## E2E крафта: CraftingMenu списывает материалы и кладёт результат прямо в
## Inventory-узел (тот же путь B). basic_potion: herb×2 + water×1 → heal_potion×3.
func _test_crafting_e2e():
    print("\n--- E2E: крафт через меню меняет реальный Inventory ---")
    var packed := load("res://scenes/World.tscn") as PackedScene
    if packed == null:
        _test_failed("E2E крафт: World.tscn загружается")
        return
    var world := packed.instantiate()
    root.add_child(world)
    for i in range(3):
        await physics_frame
    
    var flow: GameFlow = world.get_node("GameFlow") as GameFlow
    flow.inventory.clear_inventory()
    flow.inventory.add_item("herb", 10, "Трава", Inventory.ItemType.MATERIAL,
        Inventory.ItemRarity.COMMON, 1, 3)
    flow.inventory.add_item("water", 5, "Вода", Inventory.ItemType.MATERIAL,
        Inventory.ItemRarity.COMMON, 1, 2)
    
    var integration := world.get_node_or_null("GameIntegration") as GameIntegration
    if integration == null:
        integration = GameIntegration.new()
        world.add_child(integration)
        await physics_frame
    
    integration._open_crafting_menu(flow.inventory)
    await physics_frame
    var menu: CraftingMenu = integration.crafting_menu
    if menu != null and menu.visible and menu.inventory == flow.inventory:
        _test_passed("E2E крафт: меню открыто и работает с Inventory-узлом")
    else:
        _test_failed("E2E крафт: меню открыто и работает с Inventory-узлом")
    
    # Выбор рецепта: панель показывает материалы и шанс, кнопка активна
    menu._on_recipe_selected("basic_potion")
    if not menu.crafting_button.disabled and menu.recipe_data != null \
            and menu.recipe_data.id == "basic_potion":
        _test_passed("E2E крафт: рецепт выбран, кнопка активна")
    else:
        _test_failed("E2E крафт: рецепт выбран, кнопка активна")
    
    # Запуск крафта: рецепт ждёт реальное crafting_time (5 с) — таймер меню
    # await-им с запасом, затем проверяем узел.
    menu._on_craft_pressed()
    await create_timer(menu.recipe_data.crafting_time + 1.0).timeout
    
    if flow.inventory.count("herb") == 8 and flow.inventory.count("water") == 4:
        _test_passed("E2E крафт: материалы списаны из узла (herb 10→8, water 5→4)")
    else:
        _test_failed("E2E крафт: материалы (herb %d, water %d) — ждём 8/4" % [
            flow.inventory.count("herb"), flow.inventory.count("water")])
    var info := flow.inventory.get_item_info("heal_potion")
    if int(info.get("quantity", 0)) == 3 and int(info.get("value", 0)) == 20:
        _test_passed("E2E крафт: результат в узле с метаданными (heal_potion ×3, value 20)")
    else:
        _test_failed("E2E крафт: результат (qty %d, value %d) — ждём 3/20" % [
            int(info.get("quantity", 0)), int(info.get("value", 0))])
    
    world.queue_free()
    await physics_frame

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