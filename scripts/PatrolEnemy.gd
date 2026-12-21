class_name PatrolEnemy
extends Node3D
## Патрулирующий враг мира исследования: ходит по маршруту через
## NavigationAgent3D, замечает игрока в aggro_radius и сообщает GameFlow
## (сигналом aggro) — тот начинает бой и собирает подкрепления. Визуал —
## модель KayKit по visual_name (фолбэк — капсула), на земле — два
## полупрозрачных диска: aggro_radius (красный) и reinforcement_radius
## (жёлтый) — игрок видит зоны и решает, как развести патрули.
##
## Патруль идёт к patrol_points[0], затем по кругу (мировые координаты).
## При агрессии замирает (Idle-клип). alert_to_battle() — прогноз
## подкрепления: путь по навмешу до места боя и ETA в раундах; состояние
## патруля не меняет. Якорь агента «в ногах» — origin моделей KayKit в ногах
## (тот же приём, что у игрока: NavigationAgent3D — Node, позицию берёт у
## родителя-Node3D).

signal aggro(player: Node3D, initiator: PatrolEnemy)

## Идентификаторы врагов enemy_catalog, вступающих в бой с этим отрядом.
@export var enemy_group: PackedStringArray = PackedStringArray(["goblin"])
## Имя визуала (ключ CombatantFactory.MODEL_SCENES); незнакомое — капсула.
@export var visual_name: String = "Гоблин"
## Маршрут в мировых координатах; движение по XZ, y — уровень пола.
@export var patrol_points: PackedVector3Array = PackedVector3Array()
@export var patrol_speed: float = 1.5
@export var aggro_radius: float = 6.0
@export var reinforcement_radius: float = 11.0
## После reset_aggro (поражение) агрессия выключена на это время: игрок,
## стоящий в радиусе, не запускает бой заново каждым кадром.
@export var aggro_cooldown_after_reset: float = 1.0
## Подкрепление: путь по навмешу длиннее — патруль не приходит (тупики,
## обход препятствий, далёкий угол мира).
@export var max_reinforcement_path: float = 25.0
## ETA подкрепления: 1 раунд за каждые 4 м пути (0.25 раунда/м).
@export var reinforcement_rounds_per_meter: float = 0.25
## Подкрепление никогда не приходит в раунде 1 — окно для быстрой победы.
@export var min_reinforcement_round: int = 2

var _agent: NavigationAgent3D
var _player: Node3D
var _patrol_index: int = 0
var _aggro_triggered: bool = false
var _aggro_cooldown: float = 0.0
var _visual: Node3D
var _animator: AnimationPlayer


func _ready() -> void:
	_build_anchor_and_agent()
	_build_visual()
	_build_circles()
	_build_label()
	_player = get_tree().get_first_node_in_group("player")
	_start_patrol()


func _build_anchor_and_agent() -> void:
	# Origin патруля — в ногах (KayKit), якорь агента совпадает с полом;
	# навмеш лежит на полу с смещением ~0.2 (cell_height 0.1), desired
	# distance 0.4 покрывает его — waypoint переключается.
	var anchor := Node3D.new()
	anchor.name = "NavAgentAnchor"
	anchor.position = Vector3.ZERO
	add_child(anchor)
	_agent = NavigationAgent3D.new()
	_agent.name = "NavigationAgent3D"
	_agent.path_desired_distance = 0.4
	_agent.target_desired_distance = 0.4
	anchor.add_child(_agent)


func _build_visual() -> void:
	var scene: PackedScene = CombatantFactory.MODEL_SCENES.get(visual_name)
	if scene != null:
		_visual = scene.instantiate() as Node3D
	else:
		_visual = _make_capsule()
	add_child(_visual)
	_attach_animator()


func _make_capsule() -> Node3D:
	var c := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.4
	mesh.height = 1.7
	c.mesh = mesh
	c.position = Vector3(0, 0.85, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = CombatantFactory.ENEMY_COLOR
	c.material_override = mat
	return c


## Аниматор ставится по той же схеме, что у фабрики бойцов: узлы моделей
## называются Rig_Medium/Skeleton3D, треки резолвятся от корня модели
## (root_node = ".."). Общие библиотеки — CombatantFactory._get_animation_libs.
func _attach_animator() -> void:
	if _visual == null or not _visual.has_node("Rig_Medium/Skeleton3D"):
		return
	var libs := CombatantFactory._get_animation_libs()
	if libs.is_empty():
		return
	_animator = AnimationPlayer.new()
	_visual.add_child(_animator)
	_animator.root_node = ".."
	for lib_name in libs:
		_animator.add_animation_library(lib_name, libs[lib_name])


func _build_circles() -> void:
	add_child(_make_disk(aggro_radius, Color(0.9, 0.25, 0.2, 0.25)))
	add_child(_make_disk(reinforcement_radius, Color(0.9, 0.8, 0.2, 0.12)))


func _make_disk(radius: float, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.02
	mesh.mesh = cyl
	mesh.position = Vector3(0, 0.02, 0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cyl.material = mat
	return mesh


func _build_label() -> void:
	var label := Label3D.new()
	if enemy_group.size() == 1:
		label.text = visual_name
	else:
		label.text = "%s ×%d" % [visual_name, enemy_group.size()]
	label.font_size = 32
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(1.0, 0.7, 0.6)
	label.outline_size = 8
	label.position = Vector3(0, 2.8, 0)
	add_child(label)


func _start_patrol() -> void:
	if patrol_points.is_empty():
		return
	_patrol_index = 0
	_agent.target_position = patrol_points[0]
	_anim("move/Walking_A")


func _physics_process(delta: float) -> void:
	if _aggro_cooldown > 0.0:
		_aggro_cooldown -= delta
		_patrol_step(delta)
		return
	if _aggro_triggered:
		return
	# Ссылка из _ready не вечна: мир мог перегрузиться или игрок пересоздаться.
	# Пока прежняя цель недействительна, обновляем — иначе aggro молчит.
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	if _player != null and is_instance_valid(_player) \
			and global_position.distance_to(_player.global_position) <= aggro_radius:
		mark_aggro()
		aggro.emit(_player, self)
		return
	_patrol_step(delta)


func _patrol_step(delta: float) -> void:
	if patrol_points.is_empty():
		return
	if _agent.is_navigation_finished():
		_patrol_index = (_patrol_index + 1) % patrol_points.size()
		_agent.target_position = patrol_points[_patrol_index]
		return
	var next := _agent.get_next_path_position()
	var dir := next - global_position
	dir.y = 0.0  # XZ-движение: y держим на полу
	if dir.length() > 0.01:
		global_position += dir.normalized() * patrol_speed * delta
		# Модели KayKit смотрят в +Z: разворачиваем корпус по движению.
		global_rotation.y = atan2(dir.x, dir.z)


## Может ли патруль прийти на помощь: path-check по навмешу + ETA в раундах.
## XZ-фильтр (reinforcement_radius) отсеивает далёких ещё в GameFlow; здесь
## проверяем, что путь реально существует и не длиннее лимита (обход
## препятствий, тупики, недостижимый угол). Состояние не меняет.
func alert_to_battle(battle_location: Vector3) -> Dictionary:
	var map := get_world_3d().navigation_map
	if not map.is_valid():
		return {"will_respond": false, "eta_rounds": 0, "path_length": 0.0}
	var path := NavigationServer3D.map_get_path(map, global_position, battle_location, true)
	if path.is_empty():
		return {"will_respond": false, "eta_rounds": 0, "path_length": 0.0}
	var path_length := 0.0
	for i in range(1, path.size()):
		path_length += path[i - 1].distance_to(path[i])
	if path_length > max_reinforcement_path:
		return {"will_respond": false, "eta_rounds": 0, "path_length": path_length}
	var eta := maxi(min_reinforcement_round,
			int(ceil(path_length * reinforcement_rounds_per_meter)))
	return {"will_respond": true, "eta_rounds": eta, "path_length": path_length}


func mark_aggro() -> void:
	if _aggro_triggered:
		return
	_aggro_triggered = true
	_anim("general/Idle_A")


func is_aggro_triggered() -> bool:
	return _aggro_triggered


## Возврат к патрулированию (поражение игрока): флаг сброшен, агрессия
## ненадолго выключена — стоящий в радиусе игрок не перезапускает бой сразу.
func reset_aggro() -> void:
	_aggro_triggered = false
	_aggro_cooldown = aggro_cooldown_after_reset
	_anim("move/Walking_A")


func _anim(clip: String) -> void:
	if _animator != null and _animator.has_animation(clip):
		_animator.play(clip)
