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
	c.speed = speed
	c.actions = actions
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
	_attach_labels(c)


## Базовое имя: «Гоблин-2» → «Гоблин» (цифровой суффикс отрезается).
static func _model_key(display_name: String) -> String:
	var key := display_name
	var idx := key.rfind("-")
	if idx > 0 and key.substr(idx + 1).is_valid_int():
		key = key.substr(0, idx)
	return key.strip_edges()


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
	return _top_in_parent(c.visual, Transform3D.IDENTITY)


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
