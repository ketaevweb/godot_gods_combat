class_name PlayerExploration
extends CharacterBody3D
## Контроллер исследования от первого лица. Два режима движения:
## 1. Клик-движение (по умолчанию, курсор виден) — как в оригинале Gods:
##    клик по земле, персонаж идёт по навмешу, огибая препятствия.
## 2. FPS (курсор захвачен): WASD + мышь.
## Esc переключает режимы. WASD имеет приоритет — нажатие клавиши отменяет
## текущую цель клика. NavigationAgent3D создаётся динамически, .tscn не правится.

@export var move_speed: float = 4.0
@export var mouse_sensitivity: float = 0.002
@export var sprint_multiplier: float = 1.6
@export var click_move_enabled: bool = true
## true — стартовать в режиме FPS (захваченный курсор); по умолчанию — клик.
@export var start_in_fps_mode: bool = false

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _move_target: Vector3 = Vector3.ZERO
var _has_move_target: bool = false
## Курсорный режим принадлежит игроку: GameFlow после боя восстанавливает
## его через apply_mouse_mode(), а не решает за него.
var mouse_captured: bool = false

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
var nav_agent: NavigationAgent3D


func _ready() -> void:
	# Группа «player»: PatrolEnemy находит игрока без жёсткой привязки
	# к пути узла (в headless-тестах current_scene нет — поиск по пути
	# ExplorationMode/Player не работает, группа работает везде).
	add_to_group("player")
	ensure_actions()
	if get_node_or_null("NavAgentAnchor") == null:
		# Агент «в ногах» капсулы (её центр — на 0.9 выше пола): путь строится
		# от точки на полу, а дистанции до waypoint — 3D, и «висящий в воздухе»
		# агент (центр тела) никогда не переключил бы первый waypoint.
		# NavigationAgent3D — это Node (без position): позицию он берёт у
		# родителя, поэтому вешаем его на якорь-Node3D.
		var anchor := Node3D.new()
		anchor.name = "NavAgentAnchor"
		anchor.position = Vector3(0, -0.9, 0)
		add_child(anchor)
		nav_agent = NavigationAgent3D.new()
		nav_agent.name = "NavigationAgent3D"
		nav_agent.path_desired_distance = 0.4
		nav_agent.target_desired_distance = 0.4
		anchor.add_child(nav_agent)
	else:
		nav_agent = $NavAgentAnchor/NavigationAgent3D
	# По умолчанию — клик-движение: курсор виден, клик по земле ведёт игрока.
	mouse_captured = start_in_fps_mode
	apply_mouse_mode()


## Курсорный режим исследования: клик-движение — видимый, FPS — захваченный.
func apply_mouse_mode() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mouse_captured else Input.MOUSE_MODE_VISIBLE


## Регистрация WASD/стрелок/бега в InputMap (идемпотентно).
static func ensure_actions() -> void:
	var defs := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT],
	}
	for action in defs:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in defs[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


## Запрос экрана персонажей/инвентаря (клавиша C). Решение — за GameFlow:
## экран открывается только в исследовании, не в бою.
signal character_screen_requested


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Мышь по X вращает тело (yaw), по Y — голову (pitch, ±89°).
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
	elif event.is_action_pressed("ui_cancel"):
		# Esc — переключение режима (клик-движение ↔ FPS).
		mouse_captured = not mouse_captured
		apply_mouse_mode()
	elif event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_C:
		# C — экран персонажей/инвентаря (откроет GameFlow, если исследование).
		character_screen_requested.emit()
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and click_move_enabled \
			and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		_try_click_move(event.position)


## Публичный API: поставить цель движения (клик и тесты).
func move_to_world(world_pos: Vector3) -> void:
	_move_target = world_pos
	_has_move_target = true
	nav_agent.target_position = world_pos


func has_move_target() -> bool:
	return _has_move_target


func cancel_move_target() -> void:
	_has_move_target = false


func _try_click_move(screen_pos: Vector2) -> void:
	var from := camera.project_ray_origin(screen_pos)
	var to := from + camera.project_ray_normal(screen_pos) * 100.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var world_pos: Vector3 = hit.position
	# Притягиваем точку к навмешу: клик по камню/стволу приведёт игрока
	# в ближайшую достижимую точку, а не внутрь препятствия.
	var map_rid := nav_agent.get_navigation_map()
	if map_rid.is_valid():
		world_pos = NavigationServer3D.map_get_closest_point(map_rid, world_pos)
	move_to_world(world_pos)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction: Vector3

	if input_dir != Vector2.ZERO:
		# WASD имеет приоритет: нажатие клавиши отменяет цель клика.
		if _has_move_target:
			cancel_move_target()
		direction = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	elif _has_move_target and click_move_enabled:
		direction = _nav_direction()
	else:
		direction = Vector3.ZERO

	var speed := move_speed
	if Input.is_action_pressed("sprint"):
		speed *= sprint_multiplier

	if direction != Vector3.ZERO:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	move_and_slide()


func _nav_direction() -> Vector3:
	if not _has_move_target:
		return Vector3.ZERO
	# Прибытие проверяем по XZ: player.y и navmesh.y могут не совпадать
	# (капсула центрирована, пол на y=0), 3D-расстояние тогда не обнулится.
	var to_target := _move_target - global_position
	to_target.y = 0.0
	if to_target.length() < 0.4:
		cancel_move_target()
		return Vector3.ZERO
	var next_pos := nav_agent.get_next_path_position()
	var dir := next_pos - global_position
	dir.y = 0.0
	return dir.normalized() if dir.length() > 0.01 else Vector3.ZERO
