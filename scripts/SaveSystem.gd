class_name SaveSystem
extends Node

signal save_completed
signal load_completed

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

func save_game(slot_name: String = "quick") -> bool:
    var save_data = _collect_save_data()
    
    var save_path = "user://save_%s.save" % slot_name
    var save_file = FileAccess.open(save_path, FileAccess.WRITE)
    
    if not save_file:
        push_error("Не удалось открыть файл для сохранения: %s" % save_path)
        return false
    
    save_file.store_string(JSON.stringify(save_data))
    save_file.close()
    
    emit_signal("save_completed")
    return true

func load_game(slot_name: String = "quick") -> bool:
    var save_path = "user://save_%s.save" % slot_name
    var save_file = FileAccess.open(save_path, FileAccess.READ)
    
    if not save_file:
        push_error("Файл сохранения не найден: %s" % save_path)
        return false
    
    var save_data_string = save_file.get_as_text()
    save_file.close()
    
    var save_data = JSON.parse_string(save_data_string)
    
    if not save_data:
        push_error("Ошибка парсинга файла сохранения")
        return false
    
    _apply_save_data(save_data)
    emit_signal("load_completed")
    return true

func _collect_save_data() -> Dictionary:
    # Собираем все данные для сохранения
    var save_data = {
        "version": "1.0",
        "timestamp": Time.get_datetime_string_from_system(),
        "player_gold": 0,
        "inventory": {},
        "player_position": Vector3.ZERO,
        "world_state": {},
        "character_progression": {}
    }
    
    # Здесь нужно добавить реальную логику сбора данных
    # Для примера оставляем пустые словари
    
    return save_data

func _apply_save_data(save_data: Dictionary):
    # Применяем сохраненные данные
    # Здесь нужно добавить реальную логику восстановления данных
    # Для примера просто выводим информацию
    print("Загружено сохранение от: %s" % save_data.get("timestamp", "неизвестно"))

func create_backup(slot_name: String) -> bool:
    # Создаем бэкап перед сохранением
    var backup_path = "user://save_%s.backup" % slot_name
    var save_path = "user://save_%s.save" % slot_name
    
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