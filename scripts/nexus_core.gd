extends Node

# Proyecto Nexus: sistemas locales deterministas preparados para futuras IAs externas.
signal world_event(event_name: String, payload: Dictionary)

var game: Node3D
var is_in_void := false
var event_log: Array[Dictionary] = []
var npc_memory: Dictionary = {}
var faction_influence := {"Orden": 0, "Caos": 0}
var player_reputation := 0
var action_count := 0
var base_stage := 0
var void_clock := 0.0
var event_timer := 0.0
var ai_turn := 0
var chaos_budget := 3
var void_blocks: Array[Vector3i] = []
var report_label: Label
var npc_nodes: Array[Node3D] = []
var npc_names := ["Astra", "Morrow"]
var npc_factions := ["Orden", "Caos"]

func initialize(world: Node3D, parent_ui: Control) -> void:
    game = world
    report_label = Label.new()
    report_label.position = Vector2(18, 252)
    report_label.size = Vector2(520, 76)
    report_label.text = "NEXUS: sistemas despiertos."
    parent_ui.add_child(report_label)
    _spawn_npcs()
    _publish("nexus_boot", {"message": "El Nexo ha despertado"})

func _process(delta: float) -> void:
    if game == null:
        return
    event_timer += delta
    if event_timer >= 75.0:
        event_timer = 0.0
        _run_ai_event()
    if is_in_void:
        void_clock += delta
        if void_clock >= 8.0:
            void_clock = 0.0
            _void_cycle()

func _run_ai_event() -> void:
    if chaos_budget <= 0:
        chaos_budget = 3
        _show("El Nexo estabiliza el mundo después de los eventos.")
        _publish("nexus_cooldown", {})
        return
    var director: String = ["Grok", "ChatGPT", "DeepSeek"][ai_turn % 3]
    ai_turn += 1
    chaos_budget -= 1
    var message := ""
    if director == "Grok":
        message = "GROK · Anomalía impredecible detectada. Los bloques del Vacío vibran."
    elif director == "ChatGPT":
        message = "CHATGPT · El cronista registra una nueva página en la historia del mundo."
    else:
        message = "DEEPSEEK · Escaneo completado: la estructura del mundo se está adaptando."
    _show(message)
    _publish("ai_director_event", {"director_style": director, "budget_left": chaos_budget})

func _spawn_npcs() -> void:
    for i in range(2):
        var npc := Node3D.new()
        npc.position = Vector3(-3.0 + float(i) * 6.0, 3.0, -2.0)
        var body := MeshInstance3D.new()
        var mesh := CapsuleMesh.new()
        mesh.radius = 0.38
        mesh.height = 1.5
        body.mesh = mesh
        var mat := StandardMaterial3D.new()
        mat.albedo_color = Color(0.25, 0.72, 0.95) if i == 0 else Color(0.78, 0.28, 0.72)
        mat.emission_enabled = true
        mat.emission = mat.albedo_color * 0.25
        body.material_override = mat
        npc.add_child(body)
        var tag := Label3D.new()
        tag.text = "%s · %s" % [npc_names[i], npc_factions[i]]
        tag.position = Vector3(0, 1.25, 0)
        tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        tag.font_size = 32
        npc.add_child(tag)
        game.add_child(npc)
        npc_nodes.append(npc)
        npc_memory[npc_names[i]] = []

func record_player_action(action: String, details: Dictionary = {}) -> void:
    action_count += 1
    player_reputation += 1 if action in ["build", "help"] else (-1 if action in ["destroy", "attack"] else 0)
    faction_influence["Orden"] += 1 if action == "build" else 0
    faction_influence["Caos"] += 1 if action == "destroy" else 0
    var entry := {"action": action, "details": details, "world_time": Time.get_datetime_string_from_system(), "sequence": action_count}
    for npc_name in npc_memory.keys():
        var memories: Array = npc_memory[npc_name]
        memories.append(entry.duplicate(true))
        while memories.size() > 12:
            memories.pop_front()
        npc_memory[npc_name] = memories
    _publish("player_%s" % action, entry)
    if action_count % 4 == 0:
        _evolve_base()

func _evolve_base() -> void:
    if base_stage >= 3:
        return
    base_stage += 1
    var center := Vector3i(0, 2, -8)
    var radius := 2 + base_stage
    for x in range(-radius, radius + 1):
        for z in range(-radius, radius + 1):
            if abs(x) == radius or abs(z) == radius:
                game.call("_add_block", center + Vector3i(x, 0, z), "Brick" if base_stage >= 2 else "Stone")
    if base_stage >= 2:
        game.call("_add_block", center + Vector3i(0, 1, radius), "Gold")
    _publish("base_evolved", {"stage": base_stage, "reason": "actividad del jugador"})
    _show("La Base Nexus ha evolucionado al nivel %d." % base_stage)

func enter_or_leave_void() -> void:
    if game == null or not is_instance_valid(game.get("player")):
        return
    var player: CharacterBody3D = game.get("player")
    if not is_in_void:
        player.set_meta("nexus_return_position", player.global_position)
        is_in_void = true
        _build_void()
        player.global_position = Vector3(100, 8, 100)
        _show("Has entrado en EL VACÍO CUÁNTICO. La gravedad fluctúa.")
        _publish("void_entered", {})
    else:
        is_in_void = false
        if player.has_meta("nexus_return_position"):
            player.global_position = player.get_meta("nexus_return_position")
        _show("Has regresado al mundo principal.")
        _publish("void_exited", {})

func _build_void() -> void:
    # Plataforma segura y ruinas suspendidas; el área se reutiliza al volver.
    for x in range(94, 107):
        for z in range(94, 107):
            game.call("_add_block", Vector3i(x, 0, z), "Stone")
    for i in range(8):
        var x := 96 + (i * 3) % 10
        var z := 96 + (i * 7) % 10
        var y := 3 + (i % 4) * 2
        game.call("_add_block", Vector3i(x, y, z), "Gold" if i % 3 == 0 else "Glass")
        void_blocks.append(Vector3i(x, y, z))

func _void_cycle() -> void:
    if game == null:
        return
    # Regeneración/desintegración visual controlada de algunos bloques del Vacío.
    if void_blocks.is_empty():
        return
    var p: Vector3i = void_blocks.pop_front()
    game.call("_remove_block", p)
    var next := p + Vector3i(0, 1, 0)
    game.call("_add_block", next, "Glass" if int(Time.get_unix_time_from_system()) % 2 == 0 else "Gold")
    void_blocks.append(next)
    var hour := int(Time.get_datetime_dict_from_system().hour)
    var biome := "Ecos luminosos" if hour >= 6 and hour < 18 else "Sombras fracturadas"
    _show("Vacío Cuántico · %s · gravedad inestable" % biome)
    _publish("void_cycle", {"biome": biome, "hour": hour})

func get_gravity_multiplier() -> float:
    if not is_in_void:
        return 1.0
    return 0.45 if int(Time.get_unix_time_from_system()) % 12 < 6 else 1.65

func talk_to_chronist() -> String:
    var memories: Array = npc_memory.get("Astra", [])
    if memories.is_empty():
        return "Astra: Aún no tengo recuerdos tuyos. Construye o explora y nuestra historia comenzará."
    var last: Dictionary = memories[memories.size() - 1]
    var action := str(last.get("action", "explore"))
    if action == "build":
        return "Astra: Recuerdo que construiste. La Orden cree que estás ayudando a proteger este mundo."
    if action == "destroy":
        return "Astra: Recuerdo la destrucción. No sé si fue necesario… todavía estoy observándote."
    return "Astra: Te recuerdo. Cada decisión deja una huella en el Nexo."

func get_report() -> String:
    var order := int(faction_influence["Orden"])
    var chaos := int(faction_influence["Caos"])
    var leader := "Orden" if order >= chaos else "Caos"
    var memory_count := 0
    for memories in npc_memory.values():
        memory_count += memories.size()
    return "NEXUS | Base %d/3 | Facción influyente: %s | Recuerdos: %d | Eventos: %d" % [base_stage, leader, memory_count, event_log.size()]

func _publish(event_name: String, payload: Dictionary) -> void:
    var event := {"name": event_name, "payload": payload, "time": Time.get_datetime_string_from_system()}
    event_log.append(event)
    while event_log.size() > 80:
        event_log.pop_front()
    world_event.emit(event_name, payload)

func _show(message: String) -> void:
    if is_instance_valid(report_label):
        report_label.text = message
