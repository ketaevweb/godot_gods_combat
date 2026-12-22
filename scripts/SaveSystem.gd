class_name SaveSystem
extends Node
## Сохранение/загрузка прогресса. Собирает живое состояние мира из GameFlow:
## прогрессию каждого игрока-бойца (CharacterProgression), инвентарь партии
## с ПОЛНЫМИ метаданными предметов (Inventory.ItemData), золото, позицию
## игрока и состояние патрулей (кто жив и где стоит; отсутствующее в сейве
## имя = отряд зачищен и не восстанавливается). Формат — JSON из примитивов:
## Resource- и inner-class-объекты сериализуются вручную в dict/Array.

signal save_completed
signal load_completed

const SAVE_VERSION := 2

var autosave_enabled: bool = true
var autosave_interval: int = 300  # 5 минут в секундах
var autosave_timer: Timer

func _ready():
    # Инициализация автосохранения
    autosave_timer = Timer.new()
    autosave_timer.wait_time = autosave_interval
    autosave_timer.timeout.connect(_on_autosave_timeout)
    add_child(autosave_timer)
    
    if autosave_enabled:
        autosave_timer.start()

func _on_autosave_timeout():
    if autosave_enabled:
        save_game("autosave")

## Автозагрузка на старте мира: если сейв есть — восстановить прогресс.
## Вызывается из GameIntegration._ready. В headless (тесты) мир обязан быть
## чистым: чужой сейв из user:// подменил бы инвентарь/позицию и сделал бы
## прогоны недетерминированными, поэтому там try_load — no-op.
func try_load(slot_name: String = "quick") -> bool:
    if DisplayServer.get_name() == "headless":
        return false
    if not FileAccess.file_exists(_slot_path(slot_name)):
        return false
    print("Найдено сохранение (слот «%s») — восстанавливаем прогресс" % slot_name)
    return load_game(slot_name)

func save_game(slot_name: String = "quick") -> bool:
    var save_data = _collect_save_data()
    
    var save_file = FileAccess.open(_slot_path(slot_name), FileAccess.WRITE)
    
    if not save_file:
        push_error("Не удалось открыть файл для сохранения: %s" % _slot_path(slot_name))
        return false
    
    save_file.store_string(JSON.stringify(save_data))
    save_file.close()
    
    emit_signal("save_completed")
    return true

func load_game(slot_name: String = "quick") -> bool:
    var save_file = FileAccess.open(_slot_path(slot_name), FileAccess.READ)
    
    if not save_file:
        push_error("Файл сохранения не найден: %s" % _slot_path(slot_name))
        return false
    
    var save_data_string = save_file.get_as_text()
    save_file.close()
    
    var save_data = JSON.parse_string(save_data_string)
    
    if not save_data or not (save_data is Dictionary):
        push_error("Ошибка парсинга файла сохранения")
        return false
    
    _apply_save_data(save_data)
    emit_signal("load_completed")
    return true

func create_backup(slot_name: String) -> bool:
    # Создаем бэкап перед сохранением
    var backup_path = "user://save_%s.backup" % slot_name
    var save_path = _slot_path(slot_name)
    
    if not FileAccess.file_exists(save_path):
        return false
    
    var save_file = FileAccess.open(save_path, FileAccess.READ)
    var backup_file = FileAccess.open(backup_path, FileAccess.WRITE)
    
    if not save_file or not backup_file:
        return false
    
    backup_file.store_string(save_file.get_as_text())
    save_file.close()
    backup_file.close()
    
    return true


# ---------------------------------------------------------------- #
# Сбор состояния мира
# ---------------------------------------------------------------- #

func _slot_path(slot_name: String) -> String:
    return "user://save_%s.save" % slot_name

func _find_game_flow() -> GameFlow:
    if get_tree() == null:
        return null
    return get_tree().get_first_node_in_group("game_flow") as GameFlow

## Партия — бойцы арены (те же объекты переживают бои, прогрессия на них).
func _get_player_combatants(flow: GameFlow) -> Array[Combatant]:
    var result: Array[Combatant] = []
    if flow.battle_arena != null:
        for c in flow.battle_arena.players:
            result.append(c)
    return result

func _collect_save_data() -> Dictionary:
    var save_data = {
        "version": SAVE_VERSION,
        "timestamp": Time.get_datetime_string_from_system(),
        "players": [],
        "inventory": {"items": {}, "gold": 0},
        "player_position": [],
        "patrols": {"alive": {}},
        "quests": {},
        "world_state": {},
    }
    
    var flow := _find_game_flow()
    if flow == null:
        # Нет GameFlow (unit-тесты систем) — сохраняем каркас без состояния.
        return save_data
    
    # 1. Игроки: прогрессия (level, experience, attributes, attribute_points).
    for c in _get_player_combatants(flow):
        var rec := {"name": c.display_name}
        if c.progression != null:
            rec["progression"] = {
                "level": c.progression.level,
                "experience": c.progression.experience,
                "experience_to_next": c.progression.experience_to_next,
                "attribute_points": c.progression.attribute_points,
                "attributes": c.progression.attributes.duplicate(),
                "character_class": c.progression.character_class,
                "unlocked_skills": c.progression.unlocked_skills.duplicate(),
            }
        # Экипировка: слоты с полными записями предметов (JSON-примитивы).
        rec["equipment"] = c.equipment.slots.duplicate(true)
        save_data["players"].append(rec)
    
    # 2. Инвентарь партии с полными метаданными каждого предмета.
    if flow.inventory != null:
        for item_id in flow.inventory.items:
            var it = flow.inventory.items[item_id]
            save_data["inventory"]["items"][item_id] = {
                "name": it.name,
                "type": int(it.type),
                "rarity": int(it.rarity),
                "quantity": it.quantity,
                "weight": it.weight,
                "value": it.value,
                "enchant_level": it.enchant_level,
                "quality_bonus": it.quality_bonus,
            }
        save_data["inventory"]["gold"] = flow.inventory.gold
    
    # 3. Позиция игрока (мировые координаты).
    if flow.player != null and is_instance_valid(flow.player):
        var gp := flow.player.global_position
        save_data["player_position"] = [gp.x, gp.y, gp.z]
    
    # 4. Патрули: живые с их позициями. Патрули, зачищенные победой
    #    (queue_free в GameFlow._on_battle_ended), в дереве отсутствуют —
    #    их имена НЕ попадают в сейв, и при загрузке свежий отряд удаляется.
    var container := flow.exploration_mode.get_node_or_null("PatrolEnemies") if flow.exploration_mode != null else null
    if container != null:
        for child in container.get_children():
            var patrol := child as PatrolEnemy
            if patrol != null and is_instance_valid(patrol):
                var pp := patrol.global_position
                save_data["patrols"]["alive"][String(patrol.name)] = [pp.x, pp.y, pp.z]

    # 5. Квесты: выполненные id и активные с прогрессом целей.
    if flow.quest_log != null:
        save_data["quests"] = flow.quest_log.to_dict()

    return save_data


# ---------------------------------------------------------------- #
# Восстановление состояния в живой мир
# ---------------------------------------------------------------- #

func _apply_save_data(save_data: Dictionary):
    var flow := _find_game_flow()
    if flow == null:
        push_warning("SaveSystem: GameFlow не найден — применять данные некуда")
        return
    # Восстановление возможно только вне боя/перехода: арена и патрули
    # должны быть в базовом состоянии.
    if flow.state != GameFlow.State.EXPLORATION:
        push_warning("SaveSystem: загрузка возможна только в режиме исследования")
        return
    
    _apply_players(flow, save_data.get("players", []))
    _apply_inventory(flow, save_data.get("inventory", {}))
    _apply_player_position(flow, save_data.get("player_position", []))
    _apply_patrols(flow, save_data.get("patrols", {}))
    _apply_quests(flow, save_data.get("quests", {}))

func _apply_players(flow: GameFlow, saved_players: Array) -> void:
    var players := _get_player_combatants(flow)
    for i in mini(players.size(), saved_players.size()):
        var rec: Dictionary = saved_players[i]
        if not rec.has("progression"):
            continue
        var combatant := players[i]
        var prog := combatant.progression
        if prog == null:
            prog = CharacterProgression.new()
            combatant.progression = prog
        var sp: Dictionary = rec["progression"]
        prog.level = int(sp.get("level", 1))
        prog.experience = int(sp.get("experience", 0))
        prog.experience_to_next = int(sp.get("experience_to_next", 100))
        prog.attribute_points = int(sp.get("attribute_points", 0))
        var attrs: Dictionary = sp.get("attributes", {})
        for attr in attrs:
            if prog.attributes.has(attr):
                prog.attributes[attr] = int(attrs[attr])
        # Класс и изученные умения: умения открываются уровнями (SkillBook),
        # сейв возвращает их без повторной разблокировки.
        prog.character_class = String(sp.get("character_class", prog.character_class))
        var saved_skills: Array = sp.get("unlocked_skills", [])
        prog.unlocked_skills.clear()
        for sid in saved_skills:
            prog.unlocked_skills.append(String(sid))
        # Max HP зависит от выносливости — пересчитать после восстановления.
        combatant.apply_attribute_bonuses()
        # Экипировка: слоты поверх пустых (свежий мир никого не экипирует).
        var eq: Dictionary = rec.get("equipment", {})
        for slot in eq:
            combatant.equipment.set_slot(String(slot), eq[slot])

func _apply_inventory(flow: GameFlow, saved_inv: Dictionary) -> void:
    if flow.inventory == null:
        return
    var inv := flow.inventory
    var saved_items: Dictionary = saved_inv.get("items", {})
    inv.clear_inventory()
    for item_id in saved_items:
        var rec: Dictionary = saved_items[item_id]
        inv.add_item(
            item_id,
            int(rec.get("quantity", 1)),
            String(rec.get("name", item_id)),
            int(rec.get("type", Inventory.ItemType.MATERIAL)),
            int(rec.get("rarity", Inventory.ItemRarity.COMMON)),
            int(rec.get("weight", 1)),
            int(rec.get("value", 10)),
        )
    inv.gold = int(saved_inv.get("gold", 0))

func _apply_player_position(flow: GameFlow, pos: Array) -> void:
    if pos.size() != 3 or flow.player == null or not is_instance_valid(flow.player):
        return
    flow.player.global_position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))

func _apply_quests(flow: GameFlow, data: Dictionary) -> void:
    if flow.quest_log == null or data.is_empty():
        return
    flow.quest_log.restore_from_dict(data)

func _apply_patrols(flow: GameFlow, patrols: Dictionary) -> void:
    if flow.exploration_mode == null:
        return
    var container := flow.exploration_mode.get_node_or_null("PatrolEnemies")
    if container == null:
        return
    var alive: Dictionary = patrols.get("alive", {})
    for child in container.get_children():
        if not (child is PatrolEnemy) or not is_instance_valid(child):
            continue
        var pname := String(child.name)
        if alive.has(pname):
            var pos: Array = alive[pname]
            if pos.size() == 3:
                child.global_position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
        else:
            # Имя отсутствует в сейве — отряд был зачищен победой: убрать.
            child.queue_free()
