class_name ExplorationScene
extends Node3D
## Демонстрационный мир исследования: пол, свет, небо, декорации.
## Геометрия строится процедурно, чтобы World.tscn содержал только значимые
## узлы (игрок, триггеры, GameFlow, арена) — тот же подход, что и у UI арены.

const FLOOR_SIZE := Vector3(60, 1, 60)


func _ready() -> void:
	_build_environment()
	_build_floor()
	_build_props()


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 1.1
	add_child(sun)


func _build_floor() -> void:
	var body := StaticBody3D.new()
	add_child(body)

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = FLOOR_SIZE
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	body.add_child(shape)

	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = FLOOR_SIZE
	mesh.mesh = box_mesh
	mesh.position = Vector3(0, -0.5, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.38, 0.26)
	box_mesh.material = mat
	body.add_child(mesh)


func _build_props() -> void:
	_add_tree(Vector3(-7, 0, -11), 2.6)
	_add_tree(Vector3(10, 0, -14), 3.0)
	_add_tree(Vector3(14, 0, 6), 2.4)
	_add_rock(Vector3(-12, 0, 7), Vector3(1.2, 0.9, 1.0))
	_add_rock(Vector3(4, 0, 12), Vector3(0.9, 0.6, 0.8))


func _add_tree(base: Vector3, height: float) -> void:
	var body := StaticBody3D.new()
	body.position = base
	add_child(body)

	var trunk_shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.25
	cyl.height = height
	trunk_shape.shape = cyl
	trunk_shape.position = Vector3(0, height / 2.0, 0)
	body.add_child(trunk_shape)

	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.3
	trunk_mesh.height = height
	trunk.mesh = trunk_mesh
	trunk.position = Vector3(0, height / 2.0, 0)
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.36, 0.25, 0.15)
	trunk_mesh.material = bark
	body.add_child(trunk)

	var crown := MeshInstance3D.new()
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = height * 0.45
	crown_mesh.height = height * 0.9
	crown.mesh = crown_mesh
	crown.position = Vector3(0, height + 0.3, 0)
	var leaves := StandardMaterial3D.new()
	leaves.albedo_color = Color(0.2, 0.42, 0.18)
	crown_mesh.material = leaves
	body.add_child(crown)


func _add_rock(base: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = base
	add_child(body)

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = Vector3(0, size.y / 2.0, 0)
	body.add_child(shape)

	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.position = Vector3(0, size.y / 2.0, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.45, 0.48)
	box_mesh.material = mat
	body.add_child(mesh)
