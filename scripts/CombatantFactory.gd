class_name CombatantFactory
## Создание бойцов + демо-визуал. Высота меток вычисляется из AABB визуала:
## модель выше капсулы (1.7 м) — метки автоматически поднимаются, не пересекая
## геометрию.


const PLAYER_COLOR := Color(0.35, 0.55, 0.95)
const ENEMY_COLOR := Color(0.9, 0.35, 0.3)
const LABEL_OFFSET := 0.3
const MARKER_OFFSET := 0.45
const DEFAULT_HEIGHT := 1.7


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
		_attach_demo_visual(c)
	return c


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
## (Node3D с GeometryInstance3D-детьми). Обход рекурсивный, position.y
## накапливается по уровням (поворот/масштаб не учитываются — при
## нестандартной ориентации задайте высоту явно).
static func _visual_top(c: Combatant) -> float:
	if c.visual == null:
		return DEFAULT_HEIGHT
	return _top_in_parent(c.visual)


## Максимальная Y-координата геометрии узла в системе координат его родителя.
static func _top_in_parent(node: Node3D) -> float:
	var top := 0.0
	if node is VisualInstance3D:
		var aabb: AABB = (node as VisualInstance3D).get_aabb()
		top = aabb.end.y
	for child in node.get_children():
		if child is Node3D:
			var child_top := _top_in_parent(child)
			top = maxf(top, child_top)
	return node.position.y + top
