extends Node3D

const BLOCK := 1.0
const REACH := 6.0
const SAVE_PATH := "user://world_save.json"
const BLOCK_COLORS := {
    "Grass": Color(0.25, 0.62, 0.20),
    "Dirt": Color(0.43, 0.25, 0.13),
    "Stone": Color(0.48, 0.50, 0.53),
    "Sand": Color(0.82, 0.73, 0.45),
    "Wood": Color(0.42, 0.25, 0.11),
    "Leaves": Color(0.12, 0.43, 0.16),
    "Water": Color(0.16, 0.48, 0.78),
    "Brick": Color(0.62, 0.28, 0.20),
    "Coal": Color(0.20, 0.21, 0.23),
    "Gold": Color(0.82, 0.62, 0.16),
    "Iron": Color(0.66, 0.69, 0.72),
    "Glass": Color(0.62, 0.82, 0.88)
}
var blocks: Dictionary = {}
var block_materials: Dictionary = {}
var selected := "Grass"
var mode := "Survival"
var health := 20
var hunger := 20
var tick := 0.0
var player: CharacterBody3D
var camera: Camera3D
var hud: CanvasLayer
var status_label: Label
var target_marker: MeshInstance3D
var touch_look_active := false
var last_touch := Vector2.ZERO
var graphics_level := "Media"
var remote_players: Dictionary = {}
var network_timer := 0.0
var network_status := "Sin conexión LAN"
var ip_input: LineEdit
var network_label: Label
var cloud_nodes: Array[Node3D] = []
var sun_light: DirectionalLight3D
var world_environment: WorldEnvironment
var day_time := 0.25
var nexus: Node

func _ready() -> void:
    _choose_graphics_automatically()
    _make_world()
    _make_player()
    _make_ui()
    _make_target_marker()
    _refresh_ui()

func _process(delta: float) -> void:
    tick += delta
    _animate_clouds(delta)
    _update_day_night(delta)
    network_timer += delta
    if multiplayer.multiplayer_peer != null and network_timer >= 0.08:
        network_timer = 0.0
        if multiplayer.is_server():
            rpc("net_receive_player", multiplayer.get_unique_id(), player.global_position, player.rotation.y, camera.rotation.x)
        else:
            rpc_id(1, "net_submit_player", player.global_position, player.rotation.y, camera.rotation.x)
    if mode == "Survival" and tick >= 12.0:
        tick = 0.0
        hunger = maxi(0, hunger - 1)
        if hunger == 0:
            health = maxi(0, health - 1)
        _refresh_ui()
    _update_target()

func _physics_process(_delta: float) -> void:
    if not is_instance_valid(player):
        return
    var input_dir := Vector2(
        float(Input.is_action_pressed("move_right")) - float(Input.is_action_pressed("move_left")),
        float(Input.is_action_pressed("move_back")) - float(Input.is_action_pressed("move_forward"))
    )
    var basis := camera.global_transform.basis
    var forward := -basis.z
    var right := basis.x
    var direction := (right * input_dir.x + forward * input_dir.y)
    direction.y = 0
    direction = direction.normalized()
    var speed := 7.0
    player.velocity.x = direction.x * speed
    player.velocity.z = direction.z * speed
    if not player.is_on_floor():
        player.velocity.y -= 22.0 * get_physics_process_delta_time()
    elif Input.is_action_just_pressed("jump"):
        player.velocity.y = 8.0
    if is_instance_valid(nexus):
        player.velocity.y -= 22.0 * (nexus.call("get_gravity_multiplier") - 1.0) * get_physics_process_delta_time()
    player.move_and_slide()


func _choose_graphics_automatically() -> void:
    var screen := DisplayServer.screen_get_size()
    var pixels := screen.x * screen.y
    var threads := OS.get_processor_count()
    var adapter := RenderingServer.get_video_adapter_name().to_lower()
    if OS.has_feature("mobile"):
        if pixels < 1200000 or threads <= 4:
            graphics_level = "Baja"
        elif pixels > 3500000 and threads >= 8 and ("adreno 7" in adapter or "adreno (tm) 7" in adapter or "mali-g7" in adapter or "xclipse" in adapter):
            graphics_level = "Alta"
        else:
            graphics_level = "Media"
    else:
        graphics_level = "Alta" if threads >= 8 else "Media"
    if "rtx" in adapter or "radeon rx 7" in adapter or ("adreno" in adapter and "8" in adapter) or "mali-g9" in adapter:
        graphics_level = "Ultra"
    print("Perfil gráfico automático: ", graphics_level, " / ", adapter)

func _make_cloud_material() -> ShaderMaterial:
    var shader := load("res://assets/clouds.gdshader") as Shader
    var mat := ShaderMaterial.new()
    mat.shader = shader
    mat.set_shader_parameter("cloud_tint", Color(0.96, 0.98, 1.0, 0.94))
    mat.set_shader_parameter("cloud_speed", 0.012 if graphics_level == "Baja" else 0.022)
    return mat

func _animate_clouds(delta: float) -> void:
    for cloud in cloud_nodes:
        if is_instance_valid(cloud):
            cloud.position.x += delta * (0.35 if graphics_level == "Baja" else 0.7)
            if cloud.position.x > 65.0:
                cloud.position.x = -65.0

func _host_lan() -> void:
    var peer := ENetMultiplayerPeer.new()
    var error := peer.create_server(2456, 8)
    if error != OK:
        network_status = "No se pudo crear LAN: %s" % error
        _refresh_network_label()
        return
    multiplayer.multiplayer_peer = peer
    network_status = "Partida LAN creada · Puerto 2456"
    multiplayer.peer_connected.connect(_on_peer_connected)
    multiplayer.peer_disconnected.connect(_on_peer_disconnected)
    _refresh_network_label()

func _join_lan() -> void:
    var address := ip_input.text.strip_edges()
    if address.is_empty():
        network_status = "Escribe la IP del anfitrión"
        _refresh_network_label()
        return
    var peer := ENetMultiplayerPeer.new()
    var error := peer.create_client(address, 2456)
    if error != OK:
        network_status = "No se pudo conectar: %s" % error
        _refresh_network_label()
        return
    multiplayer.multiplayer_peer = peer
    network_status = "Conectando a %s..." % address
    multiplayer.connected_to_server.connect(func():
        network_status = "Conectado a LAN"
        _refresh_network_label()
    )
    multiplayer.connection_failed.connect(func():
        network_status = "Conexión fallida; revisa Wi-Fi e IP"
        _refresh_network_label()
    )
    _refresh_network_label()

func _refresh_network_label() -> void:
    if is_instance_valid(network_label):
        network_label.text = network_status

func _on_peer_connected(peer_id: int) -> void:
    network_status = "Jugador conectado: %d" % peer_id
    _refresh_network_label()

func _on_peer_disconnected(peer_id: int) -> void:
    if remote_players.has(peer_id):
        remote_players[peer_id].queue_free()
        remote_players.erase(peer_id)
    network_status = "Jugador desconectado: %d" % peer_id
    _refresh_network_label()

@rpc("any_peer", "call_remote", "unreliable")
func net_submit_player(pos: Vector3, yaw: float, pitch: float) -> void:
    if not multiplayer.is_server():
        return
    var sender := multiplayer.get_remote_sender_id()
    rpc("net_receive_player", sender, pos, yaw, pitch)

@rpc("authority", "call_remote", "unreliable")
func net_receive_player(peer_id: int, pos: Vector3, yaw: float, pitch: float) -> void:
    if peer_id == multiplayer.get_unique_id():
        return
    if not remote_players.has(peer_id):
        var avatar := MeshInstance3D.new()
        var capsule := CapsuleMesh.new()
        capsule.radius = 0.32
        capsule.height = 1.8
        avatar.mesh = capsule
        var mat := StandardMaterial3D.new()
        mat.albedo_color = Color(0.25, 0.68, 0.95)
        avatar.material_override = mat
        add_child(avatar)
        remote_players[peer_id] = avatar
    var avatar: MeshInstance3D = remote_players[peer_id]
    avatar.position = pos + Vector3(0, 0.9, 0)
    avatar.rotation.y = yaw

func _make_world() -> void:
    # V4: mundo más amplio con colinas, playas, bosques y cuevas sencillas.
    var rng := RandomNumberGenerator.new()
    rng.seed = 20261220
    for x in range(-18, 19):
        for z in range(-18, 19):
            var wave := sin(float(x) * 0.29) * 1.5 + cos(float(z) * 0.25) * 1.35
            var detail := sin(float(x + z) * 0.51) * 0.55
            var h := clampi(int(round(1.8 + wave + detail)), 0, 5)
            var beach: bool = h <= 1 and abs(x) > 11
            for y in range(-4, h):
                # Huecos deterministas en la roca para formar pequeñas cuevas.
                var cave := y < -1 and y > -4 and (sin(float(x) * 0.71 + float(z) * 0.43 + float(y) * 1.7) > 0.88)
                if cave:
                    continue
                var kind := "Stone"
                if y == h - 1:
                    kind = "Sand" if beach else "Grass"
                elif y >= h - 3:
                    kind = "Sand" if beach else "Dirt"
                else:
                    var ore_roll := rng.randf()
                    if y < -2 and ore_roll < 0.035:
                        kind = "Coal"
                    elif y < -2 and ore_roll < 0.047:
                        kind = "Iron"
                    elif y < -3 and ore_roll < 0.052:
                        kind = "Gold"
                _add_block(Vector3i(x, y, z), kind)
            if not beach and rng.randf() < 0.045 and abs(x) > 3 and abs(z) > 3:
                _make_tree(Vector3i(x, h, z))
            # Pozas poco profundas en zonas bajas.
            if h <= 1 and rng.randf() < 0.12:
                _add_block(Vector3i(x, h, z), "Water")

func _make_block_material(kind: String) -> Material:
    var path := "res://assets/%s.png" % kind.to_lower()
    var material := StandardMaterial3D.new()
    material.albedo_color = Color.WHITE
    material.roughness = 0.92
    material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
    if ResourceLoader.exists(path):
        material.albedo_texture = load(path)
    else:
        material.albedo_color = BLOCK_COLORS.get(kind, Color.MAGENTA)
    if kind == "Glass":
        material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        material.roughness = 0.15
    if kind == "Water":
        var water_shader := load("res://assets/water.gdshader") as Shader
        var water_mat := ShaderMaterial.new()
        water_mat.shader = water_shader
        water_mat.set_shader_parameter("water_tint", Color(0.10, 0.42, 0.76, 0.78))
        return water_mat
    if kind == "Leaves" or kind == "Grass":
        var wind_shader := load("res://assets/wind.gdshader") as Shader
        var wind_mat := ShaderMaterial.new()
        wind_mat.shader = wind_shader
        wind_mat.set_shader_parameter("wind_strength", 0.018 if graphics_level in ["Alta", "Ultra"] else 0.006)
        wind_mat.set_shader_parameter("wind_speed", 1.1)
        if ResourceLoader.exists(path):
            wind_mat.set_shader_parameter("albedo_tex", load(path))
        return wind_mat
    return material

func _make_tree(pos: Vector3i) -> void:
    for y in range(3):
        _add_block(pos + Vector3i(0, y, 0), "Wood")
    for x in range(-2, 3):
        for z in range(-2, 3):
            for y in range(2, 5):
                if abs(x) + abs(z) < 4:
                    var p := pos + Vector3i(x, y, z)
                    if not blocks.has(_key(p)):
                        _add_block(p, "Leaves")

func _add_block(pos: Vector3i, kind: String) -> void:
    var k := _key(pos)
    if blocks.has(k):
        return
    blocks[k] = kind
    var mesh := BoxMesh.new()
    mesh.size = Vector3.ONE
    if not block_materials.has(kind):
        block_materials[kind] = _make_block_material(kind)
    mesh.material = block_materials[kind]
    var body := StaticBody3D.new()
    body.position = Vector3(pos) + Vector3.ONE * 0.5
    var visual := MeshInstance3D.new()
    visual.mesh = mesh
    body.add_child(visual)
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3.ONE
    collision.shape = shape
    body.add_child(collision)
    body.set_meta("block_pos", pos)
    body.add_to_group("voxel_blocks")
    add_child(body)

func _remove_block(pos: Vector3i) -> void:
    var k := _key(pos)
    if not blocks.has(k):
        return
    blocks.erase(k)
    for node in get_tree().get_nodes_in_group("voxel_blocks"):
        if node.get_meta("block_pos") == pos:
            node.queue_free()
            break

func _make_player() -> void:
    player = CharacterBody3D.new()
    player.position = Vector3(0, 5, 5)
    var shape_node := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.32
    capsule.height = 1.8
    shape_node.shape = capsule
    player.add_child(shape_node)
    camera = Camera3D.new()
    camera.position = Vector3(0, 0.65, 0)
    camera.current = true
    player.add_child(camera)
    add_child(player)

    sun_light = DirectionalLight3D.new()
    var light := sun_light
    light.rotation_degrees = Vector3(-55, -35, 0)
    light.shadow_enabled = graphics_level != "Baja"
    light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
    light.directional_shadow_max_distance = 55.0 if graphics_level == "Ultra" else (32.0 if graphics_level == "Alta" else 18.0)
    add_child(light)
    world_environment = WorldEnvironment.new()
    var env := world_environment
    var e := Environment.new()
    e.background_mode = Environment.BG_SKY
    e.sky = Sky.new()
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color(0.7, 0.78, 0.9)
    e.ambient_light_energy = 0.8
    e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    e.tonemap_exposure = 1.1
    e.fog_enabled = graphics_level != "Baja"
    e.fog_light_color = Color(0.68, 0.82, 0.94)
    e.fog_density = 0.0012 if graphics_level == "Ultra" else 0.0018
    e.ssr_enabled = graphics_level == "Ultra"
    e.ssr_max_steps = 48 if graphics_level == "Ultra" else 12
    e.ssao_enabled = graphics_level in ["Alta", "Ultra"]
    e.ssao_radius = 1.5 if graphics_level == "Ultra" else 0.8
    e.glow_enabled = graphics_level in ["Alta", "Ultra"]
    env.environment = e
    add_child(env)
    _make_sky_decor()

func _update_day_night(delta: float) -> void:
    # Ciclo completo de 8 minutos, con iluminación y color ambiental graduales.
    day_time = fposmod(day_time + delta / 480.0, 1.0)
    if not is_instance_valid(sun_light) or not is_instance_valid(world_environment):
        return
    var angle := day_time * TAU
    sun_light.rotation_degrees = Vector3(-35.0 - sin(angle) * 48.0, -35.0 + cos(angle) * 360.0, 0.0)
    var daylight := clampf(sin(angle) * 0.5 + 0.5, 0.12, 1.0)
    sun_light.light_energy = 0.18 + daylight * 1.25
    world_environment.environment.ambient_light_energy = 0.25 + daylight * 0.65
    world_environment.environment.fog_light_color = Color(0.22, 0.30, 0.48).lerp(Color(0.68, 0.82, 0.94), daylight)

func _make_sky_decor() -> void:
    var sun := MeshInstance3D.new()
    var sun_mesh := SphereMesh.new()
    sun_mesh.radius = 5.0
    sun_mesh.height = 10.0
    sun.mesh = sun_mesh
    var sun_mat := StandardMaterial3D.new()
    sun_mat.albedo_color = Color(1.0, 0.88, 0.52)
    sun_mat.emission_enabled = true
    sun_mat.emission = Color(1.0, 0.72, 0.30)
    sun_mat.emission_energy_multiplier = 1.4
    sun.material_override = sun_mat
    sun.position = Vector3(-45, 55, -75)
    add_child(sun)
    var cloud_mat := StandardMaterial3D.new()
    cloud_mat.albedo_color = Color(0.96, 0.98, 1.0, 0.92)
    cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    for i in range(12):
        var cloud := MeshInstance3D.new()
        var cloud_mesh := BoxMesh.new()
        cloud_mesh.size = Vector3(7.0 + float(i % 3) * 2.0, 1.1, 4.0)
        cloud.mesh = cloud_mesh
        cloud.material_override = _make_cloud_material()
        cloud.position = Vector3(float((i * 19) % 110) - 55.0, 24.0 + float(i % 4) * 2.0, float((i * 13) % 100) - 50.0)
        cloud_nodes.append(cloud)
        add_child(cloud)

func _make_target_marker() -> void:
    target_marker = MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3.ONE * 1.025
    target_marker.mesh = box
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(1, 1, 1, 0.15)
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    target_marker.material_override = mat
    target_marker.visible = false
    add_child(target_marker)

func _make_ui() -> void:
    hud = CanvasLayer.new()
    add_child(hud)
    var root := Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    hud.add_child(root)

    status_label = Label.new()
    status_label.position = Vector2(18, 14)
    status_label.add_theme_font_size_override("font_size", 22)
    root.add_child(status_label)

    var cross := Label.new()
    cross.text = "+"
    cross.add_theme_font_size_override("font_size", 32)
    cross.set_anchors_preset(Control.PRESET_CENTER)
    cross.position = Vector2(-10, -24)
    root.add_child(cross)

    _add_button(root, "Modo: Survival", Vector2(18, 58), Vector2(150, 48), _toggle_mode)
    _add_button(root, "Guardar", Vector2(178, 58), Vector2(105, 48), _save_world)
    _add_button(root, "Cargar", Vector2(291, 58), Vector2(105, 48), _load_world)

    ip_input = LineEdit.new()
    ip_input.placeholder_text = "IP del anfitrión (ej. 192.168.1.20)"
    ip_input.text = "192.168.1.20"
    ip_input.position = Vector2(18, 116)
    ip_input.size = Vector2(250, 42)
    root.add_child(ip_input)
    _add_button(root, "Crear LAN", Vector2(278, 116), Vector2(112, 42), _host_lan)
    _add_button(root, "Unirse", Vector2(398, 116), Vector2(100, 42), _join_lan)
    network_label = Label.new()
    network_label.position = Vector2(18, 162)
    network_label.text = network_status
    root.add_child(network_label)

    _add_button(root, "Entrar / salir del Vacío", Vector2(18, 202), Vector2(210, 42), _toggle_void)
    _add_button(root, "Informe Nexus", Vector2(238, 202), Vector2(150, 42), _show_nexus_report)
    _add_button(root, "Hablar con Astra", Vector2(398, 202), Vector2(150, 42), _talk_to_npc)
    var nexus_script := load("res://scripts/nexus_core.gd")
    nexus = Node.new()
    nexus.set_script(nexus_script)
    add_child(nexus)
    nexus.call("initialize", self, root)

    var actions := HBoxContainer.new()
    actions.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
    actions.position = Vector2(-300, -105)
    actions.add_theme_constant_override("separation", 12)
    root.add_child(actions)
    for spec in [["Romper", _break_block], ["Poner", _place_block], ["Saltar", _jump]]:
        var b := Button.new()
        b.text = spec[0]
        b.custom_minimum_size = Vector2(88, 58)
        b.pressed.connect(spec[1])
        actions.add_child(b)

    var hotbar := HBoxContainer.new()
    hotbar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
    hotbar.position = Vector2(-230, -78)
    hotbar.add_theme_constant_override("separation", 5)
    root.add_child(hotbar)
    for kind in BLOCK_COLORS.keys():
        var b := Button.new()
        b.text = kind
        b.custom_minimum_size = Vector2(64, 44)
        b.pressed.connect(_select_block.bind(kind))
        hotbar.add_child(b)

    var left := HBoxContainer.new()
    left.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    left.position = Vector2(18, -115)
    left.add_theme_constant_override("separation", 5)
    root.add_child(left)
    for item in [["◀", "move_left"], ["▲", "move_forward"], ["▼", "move_back"], ["▶", "move_right"]]:
        var b := Button.new()
        b.text = item[0]
        b.custom_minimum_size = Vector2(54, 54)
        b.button_down.connect(_press_action.bind(item[1], true))
        b.button_up.connect(_press_action.bind(item[1], false))
        left.add_child(b)

    var hint := Label.new()
    hint.text = "Arrastra el lado derecho para mirar"
    hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    hint.position = Vector2(18, -32)
    root.add_child(hint)

func _add_button(parent: Control, title: String, pos: Vector2, size: Vector2, callback: Callable) -> void:
    var b := Button.new()
    b.text = title
    b.position = pos
    b.size = size
    b.pressed.connect(callback)
    parent.add_child(b)

func _input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.position.x > get_viewport().get_visible_rect().size.x * 0.42:
            touch_look_active = event.pressed
            last_touch = event.position
    elif event is InputEventScreenDrag and touch_look_active:
        var delta: Vector2 = event.position - last_touch
        last_touch = event.position
        player.rotate_y(-delta.x * 0.006)
        camera.rotate_x(-delta.y * 0.006)
        camera.rotation.x = clampf(camera.rotation.x, -1.35, 1.35)
    elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        player.rotate_y(-event.relative.x * 0.004)
        camera.rotate_x(-event.relative.y * 0.004)
        camera.rotation.x = clampf(camera.rotation.x, -1.35, 1.35)

func _press_action(action: String, pressed: bool) -> void:
    if pressed:
        Input.action_press(action)
    else:
        Input.action_release(action)

func _jump() -> void:
    if player.is_on_floor():
        player.velocity.y = 8.0

func _select_block(kind: String) -> void:
    selected = kind
    _refresh_ui()

func _toggle_mode() -> void:
    mode = "Creative" if mode == "Survival" else "Survival"
    if mode == "Creative":
        health = 20
        hunger = 20
    _refresh_ui()

func _ray_hit() -> Dictionary:
    var from := camera.global_position
    var to := from + (-camera.global_transform.basis.z * REACH)
    var query := PhysicsRayQueryParameters3D.create(from, to)
    query.exclude = [player.get_rid()]
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return {}
    var collider: Object = hit.collider
    if not collider.is_in_group("voxel_blocks"):
        return {}
    return hit

func _update_target() -> void:
    var hit := _ray_hit()
    target_marker.visible = not hit.is_empty()
    if not hit.is_empty():
        var pos: Vector3i = hit.collider.get_meta("block_pos")
        target_marker.position = Vector3(pos) + Vector3.ONE * 0.5

func _break_block() -> void:
    var hit := _ray_hit()
    if hit.is_empty():
        return
    var pos: Vector3i = hit.collider.get_meta("block_pos")
    if multiplayer.multiplayer_peer == null or multiplayer.is_server():
        _remove_block(pos)
        if is_instance_valid(nexus):
            nexus.call("record_player_action", "destroy", {"x": pos.x, "y": pos.y, "z": pos.z})
        if multiplayer.multiplayer_peer != null:
            rpc("net_remove_block", pos.x, pos.y, pos.z)
    else:
        rpc_id(1, "net_request_remove_block", pos.x, pos.y, pos.z)

func _place_block() -> void:
    var hit := _ray_hit()
    if hit.is_empty():
        return
    var pos: Vector3i = hit.collider.get_meta("block_pos")
    var normal: Vector3 = hit.normal
    var next_pos := pos + Vector3i(roundi(normal.x), roundi(normal.y), roundi(normal.z))
    if next_pos.distance_to(Vector3i(roundi(player.position.x), roundi(player.position.y), roundi(player.position.z))) < 2:
        return
    if multiplayer.multiplayer_peer == null or multiplayer.is_server():
        _add_block(next_pos, selected)
        if is_instance_valid(nexus):
            nexus.call("record_player_action", "build", {"block": selected})
        if multiplayer.multiplayer_peer != null:
            rpc("net_add_block", next_pos.x, next_pos.y, next_pos.z, selected)
    else:
        rpc_id(1, "net_request_add_block", next_pos.x, next_pos.y, next_pos.z, selected)

@rpc("any_peer", "call_remote", "reliable")
func net_request_add_block(x: int, y: int, z: int, kind: String) -> void:
    if not multiplayer.is_server() or not BLOCK_COLORS.has(kind):
        return
    var pos := Vector3i(x, y, z)
    _add_block(pos, kind)
    rpc("net_add_block", x, y, z, kind)

@rpc("any_peer", "call_remote", "reliable")
func net_request_remove_block(x: int, y: int, z: int) -> void:
    if not multiplayer.is_server():
        return
    _remove_block(Vector3i(x, y, z))
    rpc("net_remove_block", x, y, z)

@rpc("authority", "call_remote", "reliable")
func net_add_block(x: int, y: int, z: int, kind: String) -> void:
    _add_block(Vector3i(x, y, z), kind)

@rpc("authority", "call_remote", "reliable")
func net_remove_block(x: int, y: int, z: int) -> void:
    _remove_block(Vector3i(x, y, z))

func _toggle_void() -> void:
    if is_instance_valid(nexus):
        nexus.call("enter_or_leave_void")

func _show_nexus_report() -> void:
    if is_instance_valid(nexus):
        _refresh_ui(str(nexus.call("get_report")))

func _talk_to_npc() -> void:
    if is_instance_valid(nexus):
        _refresh_ui(str(nexus.call("talk_to_chronist")))

func _save_world() -> void:
    var data := {"mode": mode, "selected": selected, "health": health, "hunger": hunger, "blocks": [], "nexus": {"base_stage": nexus.get("base_stage") if is_instance_valid(nexus) else 0, "faction_influence": nexus.get("faction_influence") if is_instance_valid(nexus) else {"Orden": 0, "Caos": 0}, "player_reputation": nexus.get("player_reputation") if is_instance_valid(nexus) else 0}}
    for k in blocks.keys():
        var p: Vector3i = _parse_key(k)
        data.blocks.append([p.x, p.y, p.z, blocks[k]])
    var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
    if f:
        f.store_string(JSON.stringify(data))
    _refresh_ui("Mundo guardado")

func _load_world() -> void:
    if not FileAccess.file_exists(SAVE_PATH):
        _refresh_ui("No hay partida guardada")
        return
    var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
    var data = JSON.parse_string(f.get_as_text())
    if typeof(data) != TYPE_DICTIONARY:
        _refresh_ui("Archivo de guardado inválido")
        return
    for k in blocks.keys().duplicate():
        _remove_block(_parse_key(k))
    for row in data.get("blocks", []):
        _add_block(Vector3i(int(row[0]), int(row[1]), int(row[2])), str(row[3]))
    mode = str(data.get("mode", "Survival"))
    selected = str(data.get("selected", "Grass"))
    health = int(data.get("health", 20))
    hunger = int(data.get("hunger", 20))
    if is_instance_valid(nexus) and data.has("nexus"):
        var ns: Dictionary = data["nexus"]
        nexus.set("base_stage", int(ns.get("base_stage", 0)))
        nexus.set("faction_influence", ns.get("faction_influence", {"Orden": 0, "Caos": 0}))
        nexus.set("player_reputation", int(ns.get("player_reputation", 0)))
    _refresh_ui("Mundo cargado")

func _refresh_ui(message: String = "") -> void:
    if is_instance_valid(status_label):
        var stats := "Vida %d/20   Hambre %d/20" % [health, hunger] if mode == "Survival" else "Creativo: recursos ilimitados"
        status_label.text = "%s   |   %s   |   Bloque: %s" % [mode, stats, selected]
        if message != "":
            status_label.text += "   |   " + message

func _key(p: Vector3i) -> String:
    return "%d,%d,%d" % [p.x, p.y, p.z]

func _parse_key(k: String) -> Vector3i:
    var a := k.split(",")
    return Vector3i(int(a[0]), int(a[1]), int(a[2]))
