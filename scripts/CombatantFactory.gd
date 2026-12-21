class_name CombatantFactory
## Создание бойцов + визуал. Высота меток вычисляется из AABB визуала:
## модель выше капсулы (1.7 м) — метки автоматически поднимаются, не пересекая
## геометрию. Бойцам с известными именами ставится модель KayKit (CC0),
## незнакомым — демо-капсула (фолбэк).


const PLAYER_COLOR := Color(0.35, 0.55, 0.95)
const ENEMY_COLOR := Color(0.9, 0.35, 0.3)
const LABEL_OFFSET := 0.3
const MARKER_OFFSET := 0.45
const DEFAULT_HEIGHT := 1.7

## Анимационные паки KayKit — тот же риг Rig_Medium, что у персонажей
## (23/23 костей совпадают): General — Idle/Death/Hit, MovementBasic —
## Walk/Run. Библиотека общая: один загруженный набор на всех бойцов.
const RIG_GENERAL := preload("res://assets/models/animations/Rig_Medium_General.glb")
const RIG_MOVEMENT := preload("res://assets/models/animations/Rig_Medium_MovementBasic.glb")

static var _anim_libs: Dictionary = {}

## Модели KayKit Adventurers 2.0 (CC0). Ключ — базовое имя бойца (суффиксы
## «-1»/«-2» отрезаются: «Гоблин-2» → «Гоблин»). Origin моделей — в ногах
## (низ AABB на y≈0), поэтому модель ставится без смещения. Добавьте своего
## бойца, дописав строку сюда; незнакомое имя — фолбэк на капсулу.
const MODEL_SCENES := {
	"Воин": preload("res://assets/models/Knight.glb"),
	"Варвар": preload("res://assets/models/Barbarian.glb"),
	"Маг": preload("res://assets/models/Mage.glb"),
	"Лучник": preload("res://assets/models/Ranger.glb"),
	"Гоблин": preload("res://assets/models/Rogue.glb"),
	"Разбойник": preload("res://assets/models/Rogue_Hooded.glb"),
	"Шаман": preload("res://assets/models/Mage.glb"),
	"Бугай": preload("res://assets/models/Barbarian.glb"),
}


static func create(display_name: String, team: Combatant.Team, row: Combatant.Row,
		max_hp: int, speed: int, actions: Array[ActionData], with_visual: bool = true) -> Combatant:
	var c := Combatant.new()
	c.display_name = display_name
	c.team = team
	c.row = row
	c.max_hp = max_hp
	c.base_max_hp = max_hp  # база до бонуса выносливости (Combatant.initialize)
	c.speed = speed
	c.actions = actions
	if team == Combatant.Team.PLAYER:
		# Прогресс персонажа (опыт/уровни/очки — GameFlow._grant_rewards).
		# В демо создаётся на каждого нового игрока; перенос между боями —
		# будущий шаг (GameFlow сможет подставлять сохранённый Resource).
		c.progression = CharacterProgression.new()
	if with_visual:
		_attach_model_visual(c)
	return c


## Модель по имени бойца, фолбэк — демо-капсула. Метки навешиваются в обоих
## случаях: без _attach_labels у Combatant останется null-маркер и set_active
## молча не сработает.
static func _attach_model_visual(c: Combatant) -> void:
	var scene: PackedScene = MODEL_SCENES.get(_model_key(c.display_name))
	if scene == null:
		_attach_demo_visual(c)
		return
	var model := scene.instantiate() as Node3D
	model.position = Vector3.ZERO
	c.add_child(model)
	c.visual = model
	_attach_animator(c, model)
	_attach_labels(c)


## Базовое имя: «Гоблин-2» → «Гоблин» (цифровой суффикс отрезается).
static func _model_key(display_name: String) -> String:
	var key := display_name
	var idx := key.rfind("-")
	if idx > 0 and key.substr(idx + 1).is_valid_int():
		key = key.substr(0, idx)
	return key.strip_edges()


## Клипы рига привязываются к скелету модели напрямую: узлы персонажа
## называются так же, как в анимационных паках (Rig_Medium/Skeleton3D),
## поэтому треки «Rig_Medium/Skeleton3D:кость» резолвятся от корня модели
## (root_node = "..") без перезаписи путей.
static func _attach_animator(c: Combatant, model: Node3D) -> void:
	var libs := _get_animation_libs()
	if libs.is_empty() or not model.has_node("Rig_Medium/Skeleton3D"):
		return
	var player := AnimationPlayer.new()
	model.add_child(player)
	player.root_node = ".."
	for lib_name in libs:
		player.add_animation_library(lib_name, libs[lib_name])
	c.animator = player
	# Экспортная поза моделей — T-pose; Idle сразу ставит боевую стойку.
	c.anim_idle()


## Библиотеки клипов (извлекаются один раз на процесс). Цикличность
## выставляется здесь же — это общий ресурс, мутировать его в play нельзя.
static func _get_animation_libs() -> Dictionary:
	if _anim_libs.is_empty():
		var general := _extract_library(RIG_GENERAL)
		var move := _extract_library(RIG_MOVEMENT)
		if general == null or move == null:
			return {}
		_anim_libs["general"] = general
		_anim_libs["move"] = move
		for clip in ["Idle_A", "Idle_B", "Walking_A", "Walking_B", "Walking_C",
				"Running_A", "Running_B"]:
			for lib_name in _anim_libs:
				var lib: AnimationLibrary = _anim_libs[lib_name]
				if lib.has_animation(clip):
					(lib.get_animation(clip) as Animation).loop_mode = Animation.LOOP_LINEAR
	return _anim_libs


static func _extract_library(rig_scene: PackedScene) -> AnimationLibrary:
	var inst := rig_scene.instantiate()
	var players := inst.find_children("*", "AnimationPlayer", true, false)
	var lib: AnimationLibrary = null
	if not players.is_empty():
		lib = (players[0] as AnimationPlayer).get_animation_library("")
	# Риг-инстанс обязан освобождаться и в успешном пути: иначе его узлы
	# (манекен-меши, скелет) живут в ObjectDB до конца процесса и тянут
	# за собой «Leaked instance dependency» при выходе.
	inst.free()
	return lib


static func _attach_demo_visual(c: Combatant) -> void:
	var color := PLAYER_COLOR if c.team == Combatant.Team.PLAYER else ENEMY_COLOR
	var capsule := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.4
	mesh.height = DEFAULT_HEIGHT
	capsule.mesh = mesh
	capsule.position = Vector3(0, DEFAULT_HEIGHT / 2.0, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	# Задний ряд темнее — формация читается визуально.
	if c.row == Combatant.Row.BACK:
		mat.albedo_color = color.darkened(0.35)
	capsule.material_override = mat
	c.add_child(capsule)
	c.visual = capsule
	_attach_labels(c)


static func _attach_labels(c: Combatant) -> void:
	var color := PLAYER_COLOR if c.team == Combatant.Team.PLAYER else ENEMY_COLOR
	var top := _visual_top(c)
	var name_y := top + LABEL_OFFSET
	var marker_y := name_y + MARKER_OFFSET

	var label := Label3D.new()
	label.text = c.display_name
	label.font_size = 40
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = color
	label.outline_size = 8
	label.position = Vector3(0, name_y, 0)
	c.add_child(label)

	var marker := Label3D.new()
	marker.text = ">> ХОД"
	marker.font_size = 44
	marker.pixel_size = 0.01
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.modulate = Color(1.0, 0.9, 0.3)
	marker.outline_size = 8
	marker.position = Vector3(0, marker_y, 0)
	marker.visible = false
	c.add_child(marker)
	c.marker = marker


## Верхняя точка AABB визуала в системе координат Combatant. visual — слот
## модели: в демо капсула (MeshInstance3D), в проде корень сцены модели
## (Node3D с GeometryInstance3D-детьми). Работает до входа в дерево: полный
## обход с композицией локальных трансформов (повороты/масштаб детей честно
## применяются — в отличие от суммы position.y).
static func _visual_top(c: Combatant) -> float:
	if c.visual == null:
		return DEFAULT_HEIGHT
	var top := _top_in_parent(c.visual, Transform3D.IDENTITY)
	# Пустой Node3D без геометрии (заглушка до подгрузки ассета): -1e9
	# утащил бы метки под землю — возвращаем дефолт капсулы.
	if top < -1e8:
		return DEFAULT_HEIGHT
	return top


## Максимальная Y-координата геометрии узла (в системе координат корня
## визуала): AABB узла и всех детей, прогнанные через цепочку локальных
## трансформов.
static func _top_in_parent(node: Node3D, xform: Transform3D) -> float:
	var local := xform * node.transform
	var top := -1e9
	if node is VisualInstance3D:
		var aabb: AABB = (node as VisualInstance3D).get_aabb()
		for i in 8:
			var corner := aabb.get_endpoint(i)
			top = maxf(top, (local * corner).y)
	for child in node.get_children():
		if child is Node3D:
			top = maxf(top, _top_in_parent(child, local))
	return top
