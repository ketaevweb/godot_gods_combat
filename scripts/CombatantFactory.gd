class_name CombatantFactory
## Создание бойцов: данные Combatant + демо-визуал (капсула, метка, маркер хода).
## Для продакшена подмените _attach_demo_visual на инстанцирование сцены модели —
## слот Combatant.visual останется тем же.


const PLAYER_COLOR := Color(0.35, 0.55, 0.95)
const ENEMY_COLOR := Color(0.9, 0.35, 0.3)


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
	mesh.height = 1.7
	capsule.mesh = mesh
	capsule.position = Vector3(0, 0.85, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	# Задний ряд темнее — формация читается визуально.
	if c.row == Combatant.Row.BACK:
		mat.albedo_color = color.darkened(0.35)
	capsule.material_override = mat
	c.add_child(capsule)
	c.visual = capsule

	var label := Label3D.new()
	label.text = c.display_name
	label.font_size = 40
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = color
	label.outline_size = 8
	label.position = Vector3(0, 2.0, 0)
	c.add_child(label)

	var marker := Label3D.new()
	marker.text = ">> ХОД"
	marker.font_size = 44
	marker.pixel_size = 0.01
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.modulate = Color(1.0, 0.9, 0.3)
	marker.outline_size = 8
	marker.position = Vector3(0, 2.45, 0)
	marker.visible = false
	c.add_child(marker)
	c.marker = marker
