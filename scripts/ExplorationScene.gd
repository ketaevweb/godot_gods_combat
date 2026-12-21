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
        _build_navigation()
        _remove_legacy_triggers()
        _build_patrol_enemies()


## Статичные зоны-триггеры (GoblinCamp / ShamanShrine из World.tscn) заменены
## патрулирующими врагами: узлы сцены освобождаются на старте, .tscn править
## не нужно. Сам BattleTrigger.gd остаётся в проекте как задел для «засад».
func _remove_legacy_triggers() -> void:
        var old := get_node_or_null("BattleTriggers")
        if old != null:
                old.queue_free()


## Три патрульных отряда (маршруты и радиусы — README «Патрули и радиусы
## агрессии»; все числа калибруются в одном месте):
## A — юго-западный дозор (2 гоблина): с B «иногда сходится, иногда нет» —
##     окно для «развести и победить по частям»;
## B — центральный патруль (гоблин + шаман): шаман в заднем ряду;
## C — одиночный бугай на востоке: изолирован, подкреплений не получает
##     (контрольный случай «лёгкой добычи»).
## Точки маршрутов обходят декорации: камень (-12,7) — южнее точки A2,
## дерево (14,6) — севернее точки C2; угол B4 (4,2) убран от спавна игрока
## (0,8) на 7.2 м — вне aggro-радиуса 6 м, бой на старте не срабатывает.
func _build_patrol_enemies() -> void:
        var container := Node3D.new()
        container.name = "PatrolEnemies"
        add_child(container)

        var a := PatrolEnemy.new()
        a.name = "PatrolA"
        a.enemy_group = PackedStringArray(["goblin", "goblin"])
        a.visual_name = "Гоблин"
        a.patrol_points = PackedVector3Array([
                Vector3(-15, 0, -5), Vector3(-10, 0, 3),
                Vector3(-4, 0, -3), Vector3(-10, 0, -8),
        ])
        a.patrol_speed = 1.5
        a.aggro_radius = 6.0
        a.reinforcement_radius = 11.0
        a.position = a.patrol_points[0]
        container.add_child(a)

        var b := PatrolEnemy.new()
        b.name = "PatrolB"
        b.enemy_group = PackedStringArray(["goblin", "shaman"])
        b.visual_name = "Шаман"
        b.patrol_points = PackedVector3Array([
                Vector3(0, 0, -5), Vector3(5, 0, -8),
                Vector3(-3, 0, -10), Vector3(4, 0, 2),
        ])
        b.patrol_speed = 1.5
        b.aggro_radius = 6.0
        b.reinforcement_radius = 11.0
        b.position = b.patrol_points[0]
        container.add_child(b)

        var c := PatrolEnemy.new()
        c.name = "PatrolC"
        c.enemy_group = PackedStringArray(["brute"])
        c.visual_name = "Бугай"
        c.patrol_points = PackedVector3Array([
                Vector3(12, 0, -5), Vector3(15, 0, 2), Vector3(8, 0, 8),
        ])
        c.patrol_speed = 1.0
        c.aggro_radius = 5.0
        c.reinforcement_radius = 8.0
        c.max_reinforcement_path = 15.0  # бугай «ленив», дальше не бегает
        c.position = c.patrol_points[0]
        container.add_child(c)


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
        # Тени в исследовании: модели и декорации «контактируют» с полом
        # (в арене тени уже включены — BattleArena._setup_scene).
        sun.shadow_enabled = true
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


## Навигационная сетка для клик-движения: печётся из StaticBody3D-коллайдеров
## (пол, деревья, камни) — препятствия вырезаются автоматически. Если парсинг
## не дал геометрии (headless-специфика), срабатывает прямоугольный фолбэк
## по размеру пола: клик-движение работает и без обхода препятствий.
func _build_navigation() -> void:
        var region := NavigationRegion3D.new()
        region.name = "NavigationRegion"
        add_child(region)

        var nav_mesh := NavigationMesh.new()
        # cell_height меньше дефолтной (0.25): recast поднимает поверхность
        # сетки на ~2 вертикальные ячейки — при 0.1 сетка ложится на пол
        # (смещение 0.2 меньше waypoint-дистанции агента 0.4). Клетку КАРТЫ
        # переводим в те же 0.1: мисматч карты и сетки даёт rasterization
        # errors на рёбрах. agent_max_climb кратен ячейке — без потери точности.
        NavigationServer3D.map_set_cell_height(get_world_3d().navigation_map, 0.1)
        nav_mesh.cell_height = 0.1
        nav_mesh.agent_radius = 0.5
        nav_mesh.agent_height = 1.8
        nav_mesh.agent_max_climb = 0.2
        nav_mesh.agent_max_slope = 45.0
        nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
        nav_mesh.geometry_collision_mask = 0xFFFFFFFF

        var source := NavigationMeshSourceGeometryData3D.new()
        NavigationServer3D.parse_source_geometry_data(nav_mesh, source, self)
        NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)

        if nav_mesh.get_polygon_count() == 0:
                nav_mesh.clear()
                var half := FLOOR_SIZE.x / 2.0
                nav_mesh.vertices = PackedVector3Array([
                        Vector3(-half, 0, -half),
                        Vector3(half, 0, -half),
                        Vector3(half, 0, half),
                        Vector3(-half, 0, half),
                ])
                nav_mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))

        region.navigation_mesh = nav_mesh
