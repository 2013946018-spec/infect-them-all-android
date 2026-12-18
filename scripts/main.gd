extends Node2D

# Independent sequel-inspired zombie strategy remake.
# Character sprites: Kenney Top-down Shooter (CC0-1.0), decoded from the bundled asset manifest.
# No proprietary assets from Infect Them All 2 are included.

const VIEW := Vector2(960.0, 540.0)
const WORLD_TOP := 66.0
const PLAYER_BASE_SPEED := 205.0
const MAX_HORDE := 200
const HUD_FONT_SIZE := 17

const ZOMBIE_NAMES := [
    "WALKER", "RUNNER", "BRUTE", "PLAGUE", "SCREAMER", "TANK", "STALKER", "OVERLORD"
]
const ZOMBIE_SKILLS := [
    "INFECTION WAVE", "RAGE RUN", "IRON BODY", "PLAGUE CLOUD",
    "GROUND POUND", "HORDE CALL", "BLOOD SENSE", "REANIMATION"
]
const ZOMBIE_TINTS := [
    Color(0.68, 1.0, 0.72), Color(0.46, 1.0, 0.54), Color(0.70, 0.88, 0.43),
    Color(0.42, 0.91, 0.66), Color(0.75, 0.98, 0.48), Color(0.55, 0.84, 0.47),
    Color(0.56, 1.0, 0.82), Color(0.86, 1.0, 0.58)
]
const ZOMBIE_SPEEDS := [1.0, 1.28, 0.82, 1.0, 1.08, 0.76, 1.2, 1.0]
const ZOMBIE_HEALTH := [100.0, 82.0, 180.0, 108.0, 112.0, 260.0, 92.0, 150.0]

var sprite_textures: Dictionary = {}
var zombie_frames: Dictionary = {}
var state := "menu"
var mode := "campaign"
var level := 1
var selected_zombie := 0
var player_pos := Vector2(480.0, 300.0)
var player_facing := Vector2.UP
var player_hp := 100.0
var player_max_hp := 100.0
var player_speed := PLAYER_BASE_SPEED
var player_attack_cd := 0.0
var skill_cd := 0.0
var skill_active := 0.0
var damage_resist := 0.0
var gold := 115
var combo := 0
var combo_timer := 0.0
var infections := 0
var kills := 0
var elapsed := 0.0
var blitz_left := 60.0
var wave_timer := 0.0
var survival_wave := 0
var stage_bonus := 0
var paused := false
var move_axis := Vector2.ZERO
var joy_origin := Vector2(108.0, 420.0)
var joy_knob := Vector2(108.0, 420.0)
var joy_finger := -1
var joy_mouse := false
var rng := RandomNumberGenerator.new()
var humans: Array[Dictionary] = []
var cops: Array[Dictionary] = []
var horde: Array[Dictionary] = []
var bullets: Array[Dictionary] = []
var particles: Array[Dictionary] = []
var floating_text: Array[Dictionary] = []
var upgrade_speed := 0
var upgrade_health := 0
var upgrade_infection := 0
var last_notice := ""
var notice_timer := 0.0

func _ready() -> void:
    rng.randomize()
    _load_sprites()
    _load_zombie_animation()
    _load_progress()

func _load_sprites() -> void:
    var file := FileAccess.open("res://assets/kenney_characters.json", FileAccess.READ)
    if file == null:
        return
    var manifest: Variant = JSON.parse_string(file.get_as_text())
    if not (manifest is Dictionary):
        return
    var sprites: Dictionary = manifest.get("sprites", {})
    for key in sprites.keys():
        var bytes: PackedByteArray = Marshalls.base64_to_raw(str(sprites[key]))
        var image := Image.new()
        if image.load_png_from_buffer(bytes) == OK:
            sprite_textures[str(key)] = ImageTexture.create_from_image(image)


func _load_zombie_animation() -> void:
    var file := FileAccess.open("res://assets/rileygombart_zombie_animation.json", FileAccess.READ)
    if file == null:
        return
    var manifest: Variant = JSON.parse_string(file.get_as_text())
    if not (manifest is Dictionary):
        return
    var sequences: Dictionary = manifest.get("frames", {})
    for animation_name in ["idle", "move", "attack"]:
        var textures: Array[Texture2D] = []
        var encoded_frames: Array = sequences.get(animation_name, [])
        for encoded in encoded_frames:
            var bytes: PackedByteArray = Marshalls.base64_to_raw(str(encoded))
            var image := Image.new()
            if image.load_png_from_buffer(bytes) == OK:
                textures.append(ImageTexture.create_from_image(image))
        zombie_frames[animation_name] = textures

func _load_progress() -> void:
    var cfg := ConfigFile.new()
    if cfg.load("user://progress.cfg") == OK:
        gold = int(cfg.get_value("progress", "gold", 115))
        upgrade_speed = int(cfg.get_value("progress", "speed", 0))
        upgrade_health = int(cfg.get_value("progress", "health", 0))
        upgrade_infection = int(cfg.get_value("progress", "infection", 0))

func _save_progress() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("progress", "gold", gold)
    cfg.set_value("progress", "speed", upgrade_speed)
    cfg.set_value("progress", "health", upgrade_health)
    cfg.set_value("progress", "infection", upgrade_infection)
    cfg.save("user://progress.cfg")

func _process(delta: float) -> void:
    elapsed += delta
    if state == "game" and not paused:
        _update_game(delta)
    if notice_timer > 0.0:
        notice_timer = maxf(0.0, notice_timer - delta)
    queue_redraw()

func _start_game(new_mode: String) -> void:
    mode = new_mode
    level = 1
    infections = 0
    kills = 0
    state = "game"
    paused = false
    _spawn_stage()

func _spawn_stage() -> void:
    humans.clear()
    cops.clear()
    bullets.clear()
    particles.clear()
    floating_text.clear()
    horde.clear()
    player_pos = Vector2(VIEW.x * 0.5, VIEW.y * 0.55)
    player_facing = Vector2.UP
    player_max_hp = ZOMBIE_HEALTH[selected_zombie] + float(upgrade_health) * 18.0
    player_hp = player_max_hp
    player_speed = PLAYER_BASE_SPEED * ZOMBIE_SPEEDS[selected_zombie] + float(upgrade_speed) * 7.0
    player_attack_cd = 0.0
    skill_cd = 0.0
    skill_active = 0.0
    damage_resist = 0.0
    combo = 0
    combo_timer = 0.0
    blitz_left = 60.0
    wave_timer = 0.0
    survival_wave = 0
    stage_bonus = 0

    var human_count := mini(18 + level * 2, 46)
    var cop_count := mini(4 + int(level / 3), 10)
    if mode == "blitz":
        human_count = 30
        cop_count = 4
    if mode == "survival":
        human_count = 16
        cop_count = 4
    if mode == "tower":
        human_count = mini(12 + level, 38)
        cop_count = mini(5 + int(level / 2), 12)
    for i in range(human_count):
        _spawn_human()
    for i in range(cop_count):
        _spawn_cop(i % 4)
    var boss_stage := (mode == "campaign" and level % 5 == 0) or (mode == "tower" and level % 3 == 0)
    if boss_stage:
        _spawn_cop(4)
        _show_notice("BOSS UNIT DEPLOYED!")

func _spawn_human() -> void:
    var p := _random_world_point()
    var sprites := ["civilian_brown", "civilian_old", "civilian_woman", "civilian_survivor"]
    humans.append({
        "pos": p,
        "sprite": sprites[rng.randi_range(0, sprites.size() - 1)],
        "speed": rng.randf_range(58.0, 86.0),
        "fear": rng.randf_range(0.75, 1.2),
        "phase": rng.randf_range(0.0, TAU)
    })

func _spawn_cop(kind: int) -> void:
    var sprite := "police_blue"
    var hp := 70.0 + float(level) * 2.0
    var speed := 48.0
    var rate := 1.3
    var boss := false
    if kind == 1:
        sprite = "soldier"
        hp *= 1.25
        speed = 42.0
    elif kind == 2:
        sprite = "elite"
        hp *= 1.5
        rate = 1.0
    elif kind == 3:
        sprite = "civilian_old"
        hp *= 0.8
        speed = 60.0
    elif kind >= 4:
        sprite = "robot"
        hp = 680.0 + float(level) * 22.0
        speed = 34.0
        rate = 0.72
        boss = true
    cops.append({
        "pos": _random_world_point(),
        "sprite": sprite,
        "hp": hp,
        "max_hp": hp,
        "speed": speed,
        "fire_cd": rng.randf_range(0.4, 1.5),
        "fire_rate": rate,
        "melee_cd": 0.0,
        "boss": boss,
        "stun": 0.0
    })

func _random_world_point() -> Vector2:
    return Vector2(
        rng.randf_range(42.0, VIEW.x - 42.0),
        rng.randf_range(WORLD_TOP + 44.0, VIEW.y - 48.0)
    )

func _update_game(delta: float) -> void:
    if combo_timer > 0.0:
        combo_timer = maxf(0.0, combo_timer - delta)
        if combo_timer <= 0.0:
            combo = 0
    if skill_cd > 0.0:
        skill_cd = maxf(0.0, skill_cd - delta)
    if skill_active > 0.0:
        skill_active = maxf(0.0, skill_active - delta)
    if damage_resist > 0.0:
        damage_resist = maxf(0.0, damage_resist - delta)
    if notice_timer > 0.0:
        notice_timer = maxf(0.0, notice_timer - delta)

    _update_player(delta)
    _update_civilians(delta)
    _update_horde(delta)
    _update_cops(delta)
    _update_bullets(delta)
    _update_particles(delta)
    _update_floating_text(delta)

    if mode == "blitz":
        blitz_left -= delta
        if blitz_left <= 0.0:
            state = "clear"
            var blitz_bonus := 35 + infections * 3 + kills * 9
            gold += blitz_bonus
            stage_bonus += blitz_bonus
            _save_progress()
            _show_notice("TIME IS UP!")
    elif mode == "survival":
        wave_timer += delta
        if wave_timer >= 8.0:
            wave_timer = 0.0
            survival_wave += 1
            var wave_humans := mini(6 + survival_wave * 2, 30)
            var wave_cops := mini(1 + int(survival_wave / 2), 8)
            for i in range(wave_humans):
                _spawn_human()
            for i in range(wave_cops):
                _spawn_cop(i % 4)
            if survival_wave % 4 == 0:
                _spawn_cop(4)
                _show_notice("BOSS WAVE %d!" % survival_wave)
            else:
                _show_notice("WAVE %d INCOMING!" % survival_wave)
    elif humans.is_empty() and cops.is_empty():
        state = "clear"
        var clear_bonus := 80 + level * 12 + horde.size() * 2
        if mode == "tower":
            clear_bonus += level * 30
            _show_notice("FLOOR CLEARED!")
        else:
            _show_notice("AREA CLEARED!")
        gold += clear_bonus
        stage_bonus += clear_bonus
        _save_progress()

    if player_hp <= 0.0:
        player_hp = 0.0
        state = "gameover"
        _save_progress()

func _input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            _handle_press(event.position, event.index, true)
        else:
            if event.index == joy_finger:
                joy_finger = -1
                move_axis = Vector2.ZERO
                joy_origin = Vector2(108.0, 420.0)
                joy_knob = joy_origin
    elif event is InputEventScreenDrag:
        if event.index == joy_finger:
            _set_joystick(event.position)
    elif event is InputEventMouseButton:
        if event.pressed:
            _handle_press(event.position, -1, false)
        else:
            joy_mouse = false
            move_axis = Vector2.ZERO
            joy_origin = Vector2(108.0, 420.0)
            joy_knob = joy_origin
    elif event is InputEventMouseMotion and joy_mouse:
        _set_joystick(event.position)

func _handle_press(pos: Vector2, finger: int, is_touch: bool) -> void:
    if state in ["menu", "modes", "zombies", "shop", "howto"]:
        _handle_menu_press(pos)
        return
    if state == "clear":
        if Rect2(330, 340, 300, 62).has_point(pos):
            if mode == "campaign" and level >= 100:
                state = "menu"
            else:
                level += 1
                state = "game"
                _spawn_stage()
        elif Rect2(330, 420, 300, 50).has_point(pos):
            state = "menu"
        return
    if state == "gameover":
        if Rect2(330, 340, 300, 62).has_point(pos):
            state = "game"
            _spawn_stage()
        elif Rect2(330, 420, 300, 50).has_point(pos):
            state = "menu"
        return
    if state != "game":
        return
    if paused:
        if Rect2(330, 300, 300, 58).has_point(pos):
            paused = false
        elif Rect2(330, 374, 300, 52).has_point(pos):
            paused = false
            state = "menu"
        return
    if Rect2(885, 8, 62, 54).has_point(pos):
        paused = true
    elif Rect2(810, 400, 130, 120).has_point(pos):
        _use_skill()
    elif pos.x < 360.0 and joy_finger == -1 and not joy_mouse:
        if is_touch:
            joy_finger = finger
        else:
            joy_mouse = true
        joy_origin = pos
        _set_joystick(pos)

func _handle_menu_press(pos: Vector2) -> void:
    if state == "menu":
        if Rect2(280, 190, 400, 54).has_point(pos):
            _start_game("campaign")
        elif Rect2(280, 255, 190, 54).has_point(pos):
            state = "modes"
        elif Rect2(490, 255, 190, 54).has_point(pos):
            state = "zombies"
        elif Rect2(280, 320, 400, 50).has_point(pos):
            state = "shop"
        elif Rect2(280, 382, 400, 44).has_point(pos):
            state = "howto"
    elif state == "modes":
        if Rect2(220, 180, 240, 65).has_point(pos):
            _start_game("campaign")
        elif Rect2(500, 180, 240, 65).has_point(pos):
            _start_game("tower")
        elif Rect2(220, 270, 240, 65).has_point(pos):
            _start_game("survival")
        elif Rect2(500, 270, 240, 65).has_point(pos):
            _start_game("blitz")
        elif Rect2(340, 390, 280, 50).has_point(pos):
            state = "menu"
    elif state == "zombies":
        if Rect2(190, 255, 74, 70).has_point(pos):
            selected_zombie = posmod(selected_zombie - 1, ZOMBIE_NAMES.size())
        elif Rect2(696, 255, 74, 70).has_point(pos):
            selected_zombie = posmod(selected_zombie + 1, ZOMBIE_NAMES.size())
        elif Rect2(320, 365, 320, 58).has_point(pos):
            _start_game("campaign")
        elif Rect2(340, 440, 280, 42).has_point(pos):
            state = "menu"
    elif state == "shop":
        if Rect2(300, 190, 360, 54).has_point(pos) and gold >= 120 + upgrade_speed * 100:
            gold -= 120 + upgrade_speed * 100
            upgrade_speed += 1
        elif Rect2(300, 258, 360, 54).has_point(pos) and gold >= 150 + upgrade_health * 110:
            gold -= 150 + upgrade_health * 110
            upgrade_health += 1
        elif Rect2(300, 326, 360, 54).has_point(pos) and gold >= 180 + upgrade_infection * 120:
            gold -= 180 + upgrade_infection * 120
            upgrade_infection += 1
        elif Rect2(340, 420, 280, 48).has_point(pos):
            state = "menu"
        _save_progress()
    elif state == "howto":
        state = "menu"

func _update_player(delta: float) -> void:
    var keyboard := Vector2.ZERO
    if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
        keyboard.x -= 1.0
    if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
        keyboard.x += 1.0
    if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
        keyboard.y -= 1.0
    if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
        keyboard.y += 1.0
    var axis := move_axis if move_axis.length() > 0.05 else keyboard.normalized()
    if axis.length() > 0.05:
        player_facing = axis.normalized()
    var speed := player_speed
    if skill_active > 0.0 and selected_zombie == 1:
        speed *= 1.75
    player_pos += axis * speed * delta
    player_pos.x = clampf(player_pos.x, 22.0, VIEW.x - 22.0)
    player_pos.y = clampf(player_pos.y, WORLD_TOP + 20.0, VIEW.y - 28.0)

    player_attack_cd = maxf(0.0, player_attack_cd - delta)
    var target_index := _nearest_cop_index(player_pos)
    if target_index >= 0:
        var cop: Dictionary = cops[target_index]
        if player_pos.distance_to(cop["pos"]) < 31.0 and player_attack_cd <= 0.0:
            _damage_cop(target_index, 18.0 + float(upgrade_infection) * 2.0)
            player_attack_cd = 0.55

func _update_civilians(delta: float) -> void:
    var infected_indices: Array[int] = []
    for i in range(humans.size()):
        var u: Dictionary = humans[i]
        var p: Vector2 = u["pos"]
        var threat := _nearest_zombie(p)
        if threat["distance"] <= 27.0 + float(upgrade_infection) * 2.0:
            infected_indices.append(i)
            continue
        var speed: float = u["speed"]
        if threat["distance"] < 190.0:
            var away: Vector2 = (p - threat["pos"]).normalized()
            if away.length() < 0.1:
                away = Vector2.UP
            p += away * speed * float(u["fear"]) * delta
        else:
            p += Vector2(sin(elapsed * 0.9 + float(u["phase"])) * 10.0, cos(elapsed * 0.8 + float(u["phase"])) * 10.0) * delta
        p.x = clampf(p.x, 24.0, VIEW.x - 24.0)
        p.y = clampf(p.y, WORLD_TOP + 22.0, VIEW.y - 28.0)
        u["pos"] = p
        humans[i] = u
    infected_indices.reverse()
    for index in infected_indices:
        if index >= 0 and index < humans.size():
            var pos: Vector2 = humans[index]["pos"]
            _infect_human(index, pos)

func _update_horde(delta: float) -> void:
    for i in range(horde.size()):
        var z: Dictionary = horde[i]
        var p: Vector2 = z["pos"]
        var cop_index := _nearest_cop_index(p)
        var target := Vector2.ZERO
        var target_is_cop := false
        if cop_index >= 0 and p.distance_to(cops[cop_index]["pos"]) < 260.0:
            target = cops[cop_index]["pos"]
            target_is_cop = true
        else:
            var angle := float(i) * 2.399963
            var ring := 34.0 + 9.0 * sqrt(float(i + 1))
            target = player_pos + Vector2(cos(angle), sin(angle)) * ring
        var d := p.distance_to(target)
        if target_is_cop and d < 32.0:
            z["attack_cd"] = maxf(0.0, float(z.get("attack_cd", 0.0)) - delta)
            if float(z["attack_cd"]) <= 0.0 and cop_index >= 0:
                _damage_cop(cop_index, 10.0 + float(selected_zombie) * 1.1)
                z["attack_cd"] = 0.68
        else:
            var chase_speed := 155.0 if target_is_cop else 175.0
            if skill_active > 0.0 and selected_zombie == 6:
                chase_speed *= 1.55
            p += (target - p).normalized() * chase_speed * delta
        z["pos"] = p
        horde[i] = z

func _update_cops(delta: float) -> void:
    var dead_indices: Array[int] = []
    for i in range(cops.size()):
        var c: Dictionary = cops[i]
        var p: Vector2 = c["pos"]
        c["stun"] = maxf(0.0, float(c["stun"]) - delta)
        c["fire_cd"] = maxf(0.0, float(c["fire_cd"]) - delta)
        c["melee_cd"] = maxf(0.0, float(c["melee_cd"]) - delta)
        if float(c["stun"]) <= 0.0:
            var threat := _nearest_zombie(p)
            var d: float = threat["distance"]
            var threat_pos: Vector2 = threat["pos"]
            var dir: Vector2 = (threat_pos - p).normalized()
            if d > 205.0:
                p += dir * float(c["speed"]) * delta
            elif d < 95.0 and not bool(c["boss"]):
                p -= dir * float(c["speed"]) * 0.35 * delta
            if d < 280.0 and float(c["fire_cd"]) <= 0.0:
                _spawn_bullet(p, dir)
                c["fire_cd"] = float(c["fire_rate"]) * rng.randf_range(0.82, 1.22)
        p.x = clampf(p.x, 26.0, VIEW.x - 26.0)
        p.y = clampf(p.y, WORLD_TOP + 25.0, VIEW.y - 28.0)
        c["pos"] = p
        cops[i] = c
        if float(c["hp"]) <= 0.0:
            dead_indices.append(i)
    dead_indices.reverse()
    for index in dead_indices:
        if index < cops.size():
            var pos: Vector2 = cops[index]["pos"]
            cops.remove_at(index)
            kills += 1
            _reward(35 if level < 5 else 45, pos, "POLICE DOWN!")
            _burst(pos, Color(0.75, 0.25, 0.20), 7)

func _spawn_bullet(origin: Vector2, direction: Vector2) -> void:
    bullets.append({
        "pos": origin,
        "dir": direction.normalized(),
        "speed": rng.randf_range(300.0, 370.0),
        "life": 1.5,
        "damage": 8.0 if level < 5 else 11.0
    })

func _update_bullets(delta: float) -> void:
    var remove_indices: Array[int] = []
    for i in range(bullets.size()):
        var b: Dictionary = bullets[i]
        var p: Vector2 = b["pos"]
        p += b["dir"] * float(b["speed"]) * delta
        b["pos"] = p
        b["life"] = float(b["life"]) - delta
        if p.distance_to(player_pos) < 18.0:
            player_hp -= float(b["damage"]) * (0.35 if damage_resist > 0.0 else 1.0)
            _burst(p, Color(1.0, 0.25, 0.2), 3)
            remove_indices.append(i)
        else:
            var hit_index := _nearest_horde_index(p)
            if hit_index >= 0 and p.distance_to(horde[hit_index]["pos"]) < 17.0:
                horde[hit_index]["hp"] = float(horde[hit_index]["hp"]) - float(b["damage"])
                if float(horde[hit_index]["hp"]) <= 0.0:
                    horde.remove_at(hit_index)
                remove_indices.append(i)
            elif float(b["life"]) <= 0.0 or p.x < 0.0 or p.x > VIEW.x or p.y < WORLD_TOP or p.y > VIEW.y:
                remove_indices.append(i)
        bullets[i] = b
    remove_indices.reverse()
    for index in remove_indices:
        if index < bullets.size():
            bullets.remove_at(index)

func _update_particles(delta: float) -> void:
    for i in range(particles.size() - 1, -1, -1):
        var p: Dictionary = particles[i]
        p["pos"] = p["pos"] + p["vel"] * delta
        p["life"] = float(p["life"]) - delta
        p["vel"] = p["vel"] * 0.92
        if float(p["life"]) <= 0.0:
            particles.remove_at(i)
        else:
            particles[i] = p

func _update_floating_text(delta: float) -> void:
    for i in range(floating_text.size() - 1, -1, -1):
        var t: Dictionary = floating_text[i]
        t["pos"] = t["pos"] + Vector2(0.0, -28.0 * delta)
        t["life"] = float(t["life"]) - delta
        if float(t["life"]) <= 0.0:
            floating_text.remove_at(i)
        else:
            floating_text[i] = t

func _nearest_zombie(pos: Vector2) -> Dictionary:
    var nearest_pos := player_pos
    var best := pos.distance_to(player_pos)
    for z in horde:
        var d := pos.distance_to(z["pos"])
        if d < best:
            best = d
            nearest_pos = z["pos"]
    return {"pos": nearest_pos, "distance": best}

func _nearest_cop_index(pos: Vector2) -> int:
    var best_index := -1
    var best := INF
    for i in range(cops.size()):
        var d := pos.distance_squared_to(cops[i]["pos"])
        if d < best:
            best = d
            best_index = i
    return best_index

func _nearest_horde_index(pos: Vector2) -> int:
    var best_index := -1
    var best := INF
    for i in range(horde.size()):
        var d := pos.distance_squared_to(horde[i]["pos"])
        if d < best:
            best = d
            best_index = i
    return best_index

func _infect_human(index: int, pos: Vector2) -> void:
    humans.remove_at(index)
    if horde.size() < MAX_HORDE - 1:
        horde.append({"pos": pos, "hp": 36.0 + float(selected_zombie) * 5.0, "attack_cd": 0.2})
    infections += 1
    _reward(5, pos, "INFECTED!")
    _burst(pos, Color(0.33, 0.95, 0.38), 6)

func _damage_cop(index: int, amount: float) -> void:
    if index < 0 or index >= cops.size():
        return
    cops[index]["hp"] = float(cops[index]["hp"]) - amount
    if float(cops[index]["hp"]) <= 0.0:
        var pos: Vector2 = cops[index]["pos"]
        var boss: bool = bool(cops[index]["boss"])
        cops.remove_at(index)
        kills += 1
        _reward(120 if boss else 35, pos, "BOSS DEFEATED!" if boss else "ELIMINATED!")
        _burst(pos, Color(0.95, 0.42, 0.20), 12 if boss else 6)

func _reward(amount: int, pos: Vector2, label: String) -> void:
    gold += amount
    stage_bonus += amount
    combo += 1
    combo_timer = 3.0
    floating_text.append({"pos": pos, "text": label, "life": 1.1, "color": Color(1.0, 0.92, 0.48)})
    if combo >= 3:
        floating_text.append({"pos": pos + Vector2(0, -20), "text": "COMBO x%d  +%dG" % [combo, amount], "life": 1.4, "color": Color(1.0, 0.8, 0.18)})

func _burst(pos: Vector2, tint: Color, amount: int) -> void:
    for i in range(amount):
        var angle := rng.randf_range(0.0, TAU)
        var speed := rng.randf_range(22.0, 105.0)
        particles.append({
            "pos": pos,
            "vel": Vector2(cos(angle), sin(angle)) * speed,
            "life": rng.randf_range(0.22, 0.6),
            "color": tint,
            "size": rng.randf_range(2.0, 4.0)
        })

func _use_skill() -> void:
    if skill_cd > 0.0:
        _show_notice("SKILL RECHARGING")
        return
    skill_cd = 13.0
    match selected_zombie:
        0:
            _infect_area(155.0)
            _show_notice("INFECTION WAVE!")
        1:
            skill_active = 5.5
            _show_notice("RAGE RUN!")
        2:
            for i in range(cops.size() - 1, -1, -1):
                if cops[i]["pos"].distance_to(player_pos) < 138.0:
                    cops[i]["hp"] = float(cops[i]["hp"]) - 88.0
                    cops[i]["stun"] = 1.4
            _burst(player_pos, Color("#e9ba58"), 32)
            _show_notice("BRUTE SHOCKWAVE!")
        3:
            _infect_area(92.0)
            for i in range(cops.size() - 1, -1, -1):
                if cops[i]["pos"].distance_to(player_pos) < 170.0:
                    cops[i]["hp"] = float(cops[i]["hp"]) - 54.0
            _show_notice("PLAGUE CLOUD!")
        4:
            for i in range(cops.size()):
                if cops[i]["pos"].distance_to(player_pos) < 188.0:
                    cops[i]["stun"] = 3.3
            _show_notice("TERROR SCREAM!")
        5:
            damage_resist = 9.0
            player_hp = minf(player_max_hp, player_hp + 26.0)
            _show_notice("TITAN ARMOR!")
        6:
            skill_active = 6.0
            for z in horde:
                z["hp"] += 28.0
            _show_notice("BLOOD RUSH!")
        7:
            player_hp = minf(player_max_hp, player_hp + 55.0)
            for i in range(7):
                if horde.size() < MAX_HORDE - 1:
                    var a := float(i) * TAU / 7.0
                    horde.append({"pos": player_pos + Vector2(cos(a), sin(a)) * 32.0, "hp": 65.0, "attack_cd": 0.1})
            _show_notice("REANIMATION!")
    _burst(player_pos, ZOMBIE_TINTS[selected_zombie], 24)

func _infect_area(radius: float) -> void:
    var indices: Array[int] = []
    for i in range(humans.size()):
        if humans[i]["pos"].distance_to(player_pos) <= radius and horde.size() + indices.size() < MAX_HORDE - 1:
            indices.append(i)
    indices.reverse()
    for index in indices:
        var pos: Vector2 = humans[index]["pos"]
        _infect_human(index, pos)

func _show_notice(message: String) -> void:
    last_notice = message
    notice_timer = 1.5

func _set_joystick(point: Vector2) -> void:
    var offset := point - joy_origin
    if offset.length() > 58.0:
        offset = offset.normalized() * 58.0
    joy_knob = joy_origin + offset
    move_axis = offset / 58.0

func _draw() -> void:
    if state in ["menu", "modes", "zombies", "shop", "howto"]:
        _draw_menu()
        return
    _draw_background()
    _draw_bullets()
    _draw_units()
    _draw_effects()
    _draw_hud()
    if state == "clear":
        _draw_result_panel(true)
    elif state == "gameover":
        _draw_result_panel(false)
    elif paused:
        _draw_pause_panel()

func _draw_background() -> void:
    var theme := posmod(level - 1, 3)
    if theme == 0:
        draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#454b58"))
        for x in range(0, 960, 48):
            for y in range(68, 540, 48):
                var tile_color := Color("#555b68") if (int(x / 48) + int(y / 48)) % 2 == 0 else Color("#4c5260")
                draw_rect(Rect2(x, y, 47, 47), tile_color)
                draw_line(Vector2(x, y), Vector2(x + 47, y), Color(0.72, 0.76, 0.81, 0.18), 1.0)
        draw_rect(Rect2(0, 66, 960, 16), Color("#272e39"))
        draw_rect(Rect2(0, 496, 960, 44), Color("#303a45"))
        for x in range(28, 960, 105):
            draw_rect(Rect2(x, 73, 8, 7), Color("#c34b4b"))
            draw_circle(Vector2(x + 32, 104), 11, Color("#313b49"))
            draw_circle(Vector2(x + 32, 104), 5, Color("#596878"))
            draw_rect(Rect2(x + 14, 500, 52, 20), Color("#657786"))
            draw_rect(Rect2(x + 18, 504, 44, 12), Color("#374d5a"))
    elif theme == 1:
        draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#657d4f"))
        for x in range(0, 960, 32):
            for y in range(66, 540, 32):
                var shade := 0.02 if (int(x / 32) + int(y / 32)) % 2 == 0 else -0.02
                draw_rect(Rect2(x, y, 32, 32), Color(0.39 + shade, 0.52 + shade, 0.31 + shade))
                if (int(x / 32) * 13 + int(y / 32) * 7) % 5 == 0:
                    draw_circle(Vector2(x + 8, y + 12), 1.4, Color("#9caf68"))
        draw_rect(Rect2(0, 228, 960, 66), Color("#b2a88a"))
        draw_rect(Rect2(0, 238, 960, 46), Color("#c7bd9e"))
        for i in range(12):
            var x := float(i * 88 + 30)
            var y := 140.0 if i % 2 == 0 else 355.0
            draw_circle(Vector2(x + 2, y + 17), 25.0, Color(0.10, 0.16, 0.10, 0.35))
            draw_circle(Vector2(x, y), 24.0, Color("#334e30"))
            draw_circle(Vector2(x - 5, y - 6), 13.0, Color("#557943"))
            draw_circle(Vector2(x + 7, y - 7), 10.0, Color("#68894a"))
        draw_rect(Rect2(0, 512, 960, 28), Color("#315c6a"))
    else:
        draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#55585d"))
        draw_rect(Rect2(0, 66, 960, 474), Color("#4b5056"))
        draw_rect(Rect2(0, 176, 960, 170), Color("#343a40"))
        for y in [168, 346]:
            draw_rect(Rect2(0, y, 960, 8), Color("#a2a4a4"))
            draw_rect(Rect2(0, y + 8, 960, 10), Color("#747a7f"))
        for x in range(20, 960, 115):
            draw_rect(Rect2(x, 250, 58, 6), Color("#d8c78a"))
        for x in range(12, 960, 120):
            draw_rect(Rect2(x, 80, 90, 42), Color("#686e73"))
            draw_rect(Rect2(x + 5, 84, 80, 34), Color("#8c9294"))
            draw_circle(Vector2(x + 20, 143), 7, Color("#20252a"))
            draw_circle(Vector2(x + 75, 143), 7, Color("#20252a"))
        for x in range(25, 960, 60):
            draw_rect(Rect2(x, 520, 28, 4), Color("#e3d5ab"))

func _draw_units() -> void:
    # Draw background actors first, then the moving crowd, then the player.
    for u in humans:
        _draw_sprite(str(u["sprite"]), u["pos"], 32.0, Color.WHITE, Vector2.UP)
    for c in cops:
        var tint := Color("#d8e6ff")
        var scale := 1.0
        if bool(c["boss"]):
            tint = Color("#ff8d62")
            scale = 1.65
        elif c["sprite"] == "soldier":
            tint = Color("#c4d4b8")
        elif c["sprite"] == "elite":
            tint = Color("#e0d9ff")
        _draw_health_marker(c["pos"], float(c["hp"]) / float(c["max_hp"]), bool(c["boss"]))
        _draw_sprite(str(c["sprite"]), c["pos"], 36.0 * scale, tint, player_pos - c["pos"])
    for i in range(horde.size()):
        var z: Dictionary = horde[i]
        var z_pos: Vector2 = z["pos"]
        var z_target := _nearest_cop_index(z_pos)
        var z_action := "move"
        if z_target >= 0 and z_pos.distance_to(cops[z_target]["pos"]) < 42.0:
            z_action = "attack"
        var z_size := 34.0
        if selected_zombie == 2 or selected_zombie == 5:
            z_size = 38.0
        _draw_zombie(z_pos, z_size, ZOMBIE_TINTS[selected_zombie], z_action, player_pos - z_pos, float(i) * 0.19)
    var player_action := "move" if move_axis.length() > 0.05 else "idle"
    if player_attack_cd > 0.18:
        player_action = "attack"
    _draw_zombie(player_pos, 50.0, ZOMBIE_TINTS[selected_zombie], player_action, player_facing)
    if skill_active > 0.0:
        draw_arc(player_pos, 32.0 + sin(elapsed * 12.0) * 3.0, 0.0, TAU, 40, Color(0.6, 1.0, 0.68, 0.55), 3.0)


func _draw_zombie(pos: Vector2, height: float, tint: Color, action: String, facing: Vector2, phase: float = 0.0) -> void:
    var frames: Array = zombie_frames.get(action, [])
    if frames.is_empty():
        frames = zombie_frames.get("idle", [])
    if frames.is_empty():
        _draw_sprite("zombie", pos, height, tint, facing)
        return
    var fps := 8.0
    if action == "move":
        fps = 11.0
    elif action == "attack":
        fps = 12.0
    var frame_index := posmod(int(floor(elapsed * fps + phase * 8.0)), frames.size())
    var tex: Texture2D = frames[frame_index]
    var tex_size := tex.get_size()
    var scale := height / maxf(tex_size.y, 1.0)
    draw_circle(pos + Vector2(1.0, 12.0), height * 0.32, Color(0.01, 0.02, 0.02, 0.32))
    var angle := facing.angle() + PI * 0.5 if facing.length() > 0.1 else 0.0
    draw_set_transform(pos, angle, Vector2(scale, scale))
    draw_texture(tex, -tex_size * 0.5, tint)
    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_sprite(key: String, pos: Vector2, height: float, tint: Color, facing: Vector2) -> void:
    draw_circle(pos + Vector2(1.0, 13.0), height * 0.31, Color(0.02, 0.04, 0.04, 0.28))
    var tex: Texture2D = sprite_textures.get(key)
    if tex == null:
        draw_circle(pos, height * 0.34, tint)
        return
    var tex_size := tex.get_size()
    var scale := height / maxf(tex_size.y, 1.0)
    var angle := facing.angle() + PI * 0.5 if facing.length() > 0.1 else 0.0
    draw_set_transform(pos, angle, Vector2(scale, scale))
    draw_texture(tex, -tex_size * 0.5, tint)
    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_health_marker(pos: Vector2, ratio: float, boss: bool) -> void:
    if not boss:
        return
    draw_rect(Rect2(pos.x - 28, pos.y - 34, 56, 5), Color("#1c2024"))
    draw_rect(Rect2(pos.x - 27, pos.y - 33, 54.0 * clampf(ratio, 0.0, 1.0), 3), Color("#f35c48"))

func _draw_bullets() -> void:
    for b in bullets:
        draw_circle(b["pos"], 3.0, Color("#ffdf9b"))
        draw_circle(b["pos"], 1.2, Color.WHITE)

func _draw_effects() -> void:
    for p in particles:
        var a := clampf(float(p["life"]) * 2.0, 0.0, 1.0)
        var c: Color = p["color"]
        c.a = a
        draw_circle(p["pos"], float(p["size"]), c)
    for t in floating_text:
        var c: Color = t["color"]
        c.a = clampf(float(t["life"]), 0.0, 1.0)
        draw_string(ThemeDB.fallback_font, t["pos"], str(t["text"]), HORIZONTAL_ALIGNMENT_CENTER, -1, 13, c)

func _draw_hud() -> void:
    draw_rect(Rect2(0, 0, VIEW.x, 66), Color(0.035, 0.045, 0.06, 0.96))
    draw_rect(Rect2(18, 13, 210, 16), Color("#20272d"))
    draw_rect(Rect2(20, 15, 206.0 * clampf(player_hp / maxf(player_max_hp, 1.0), 0.0, 1.0), 12), Color("#67d64b"))
    draw_string(ThemeDB.fallback_font, Vector2(20, 48), "HORDE %d  |  INFECTED %d" % [horde.size() + 1, infections], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
    draw_string(ThemeDB.fallback_font, Vector2(520, 30), "%d G" % gold, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#ffe46b"))
    if combo >= 2 and combo_timer > 0.0:
        draw_string(ThemeDB.fallback_font, Vector2(520, 52), "COMBO x%d" % combo, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#ffbd43"))
    var mode_label := mode.to_upper()
    var stage_label := "TIME %.0f" % blitz_left if mode == "blitz" else ("WAVE %d" % survival_wave if mode == "survival" else ("FLOOR %d" % level if mode == "tower" else "STAGE %d" % level))
    draw_string(ThemeDB.fallback_font, Vector2(725, 30), "%s  %s" % [mode_label, stage_label], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#e1e7ee"))
    draw_rect(Rect2(890, 9, 54, 48), Color("#242d38"))
    draw_line(Vector2(907, 22), Vector2(907, 44), Color.WHITE, 4.0)
    draw_line(Vector2(927, 22), Vector2(927, 44), Color.WHITE, 4.0)

    var base := joy_origin if joy_finger != -1 or joy_mouse else Vector2(108, 420)
    var knob := joy_knob if joy_finger != -1 or joy_mouse else base
    draw_circle(base, 62.0, Color(0.01, 0.02, 0.03, 0.38))
    draw_circle(base, 54.0, Color(0.77, 0.91, 0.98, 0.12))
    draw_circle(knob, 23.0, Color(0.89, 0.95, 1.0, 0.72))
    draw_circle(Vector2(870, 455), 57.0, Color("#7e2526"))
    draw_circle(Vector2(870, 455), 48.0, Color("#bd3931"))
    draw_string(ThemeDB.fallback_font, Vector2(840, 451), "SKILL", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
    if skill_cd > 0.0:
        draw_string(ThemeDB.fallback_font, Vector2(850, 482), "%.0f" % skill_cd, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffe5b4"))
    else:
        draw_string(ThemeDB.fallback_font, Vector2(847, 482), "READY", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#fff3a3"))
    if notice_timer > 0.0:
        draw_string(ThemeDB.fallback_font, Vector2(480, 104), last_notice, HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color("#ffe56d"))

func _draw_menu() -> void:
    draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#171d2b"))
    for i in range(14):
        var x := float(i * 86 - 20)
        draw_line(Vector2(x, 0), Vector2(x + 220, 540), Color(0.34, 0.39, 0.49, 0.13), 2.0)
    draw_rect(Rect2(0, 402, 960, 138), Color("#28303a"))
    draw_circle(Vector2(480, 450), 118, Color(0.08, 0.12, 0.13, 0.6))
    _draw_zombie(Vector2(480, 320), 150.0, ZOMBIE_TINTS[selected_zombie], "idle", Vector2.UP)
    draw_string(ThemeDB.fallback_font, Vector2(480, 76), "INFECT THEM ALL", HORIZONTAL_ALIGNMENT_CENTER, -1, 34, Color("#e2f9d6"))
    draw_string(ThemeDB.fallback_font, Vector2(480, 112), "ZOMBIES  |  REANIMATED", HORIZONTAL_ALIGNMENT_CENTER, -1, 15, Color("#b8c8d2"))

    if state == "menu":
        _draw_button(Rect2(280, 190, 400, 54), "PLAY CAMPAIGN")
        _draw_button(Rect2(280, 255, 190, 54), "GAME MODES")
        _draw_button(Rect2(490, 255, 190, 54), "ZOMBIES")
        _draw_button(Rect2(280, 320, 400, 50), "UPGRADE LAB")
        _draw_button(Rect2(280, 382, 400, 44), "HOW TO PLAY")
        draw_string(ThemeDB.fallback_font, Vector2(480, 492), "UNOFFICIAL FAN-MADE ANDROID REMAKE", HORIZONTAL_ALIGNMENT_CENTER, -1, 12, Color("#aeb8c4"))
    elif state == "modes":
        draw_string(ThemeDB.fallback_font, Vector2(480, 155), "CHOOSE YOUR MODE", HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color("#f6d36c"))
        _draw_button(Rect2(220, 180, 240, 65), "MAIN MISSION")
        _draw_button(Rect2(500, 180, 240, 65), "TOWER")
        _draw_button(Rect2(220, 270, 240, 65), "SURVIVAL")
        _draw_button(Rect2(500, 270, 240, 65), "BLITZ")
        _draw_button(Rect2(340, 390, 280, 50), "BACK")
    elif state == "zombies":
        draw_string(ThemeDB.fallback_font, Vector2(480, 165), "SELECT YOUR ZOMBIE", HORIZONTAL_ALIGNMENT_CENTER, -1, 23, Color("#f6d36c"))
        draw_string(ThemeDB.fallback_font, Vector2(480, 235), ZOMBIE_NAMES[selected_zombie], HORIZONTAL_ALIGNMENT_CENTER, -1, 28, Color.WHITE)
        draw_string(ThemeDB.fallback_font, Vector2(480, 355), ZOMBIE_SKILLS[selected_zombie], HORIZONTAL_ALIGNMENT_CENTER, -1, 17, Color("#b5ef96"))
        _draw_button(Rect2(190, 255, 74, 70), "<")
        _draw_button(Rect2(696, 255, 74, 70), ">")
        _draw_button(Rect2(320, 365, 320, 58), "START GAME")
        _draw_button(Rect2(340, 440, 280, 42), "BACK")
    elif state == "shop":
        draw_string(ThemeDB.fallback_font, Vector2(480, 155), "UPGRADE LAB   |   %d G" % gold, HORIZONTAL_ALIGNMENT_CENTER, -1, 23, Color("#f6d36c"))
        _draw_button(Rect2(300, 190, 360, 54), "SPEED LV.%d  |  %d G" % [upgrade_speed, 120 + upgrade_speed * 100])
        _draw_button(Rect2(300, 258, 360, 54), "HEALTH LV.%d  |  %d G" % [upgrade_health, 150 + upgrade_health * 110])
        _draw_button(Rect2(300, 326, 360, 54), "INFECTION LV.%d  |  %d G" % [upgrade_infection, 180 + upgrade_infection * 120])
        _draw_button(Rect2(340, 420, 280, 48), "BACK")
    elif state == "howto":
        draw_string(ThemeDB.fallback_font, Vector2(480, 165), "HOW TO PLAY", HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color("#f6d36c"))
        draw_string(ThemeDB.fallback_font, Vector2(480, 220), "Move with the left virtual stick.", HORIZONTAL_ALIGNMENT_CENTER, -1, 17, Color.WHITE)
        draw_string(ThemeDB.fallback_font, Vector2(480, 252), "Touch humans to infect them and grow your horde.", HORIZONTAL_ALIGNMENT_CENTER, -1, 17, Color.WHITE)
        draw_string(ThemeDB.fallback_font, Vector2(480, 284), "Your zombies attack nearby police automatically.", HORIZONTAL_ALIGNMENT_CENTER, -1, 17, Color.WHITE)
        draw_string(ThemeDB.fallback_font, Vector2(480, 316), "Tap SKILL for your selected zombie's special move.", HORIZONTAL_ALIGNMENT_CENTER, -1, 17, Color.WHITE)
        draw_string(ThemeDB.fallback_font, Vector2(480, 348), "Defeat enemies, collect gold and upgrade your team.", HORIZONTAL_ALIGNMENT_CENTER, -1, 17, Color.WHITE)
        _draw_button(Rect2(340, 400, 280, 50), "BACK")

func _draw_button(rect: Rect2, label: String) -> void:
    draw_rect(rect, Color("#0b0e14"))
    draw_rect(Rect2(rect.position + Vector2(3, 3), rect.size - Vector2(6, 6)), Color("#303b49"))
    draw_rect(Rect2(rect.position + Vector2(5, 5), Vector2(rect.size.x - 10, 3)), Color("#e7bd48"))
    draw_string(ThemeDB.fallback_font, rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.58), label, HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color("#ffe18a"))

func _draw_result_panel(won: bool) -> void:
    draw_rect(Rect2(0, 0, VIEW.x, VIEW.y), Color(0.01, 0.02, 0.03, 0.72))
    draw_rect(Rect2(220, 120, 520, 330), Color("#151d27"))
    draw_rect(Rect2(225, 125, 510, 320), Color("#2d3a42"))
    var title := "FLOOR CLEARED!" if won and mode == "tower" else ("TIME COMPLETE!" if won and mode == "blitz" else ("AREA CLEARED!" if won else "HORDE DESTROYED"))
    draw_string(ThemeDB.fallback_font, Vector2(480, 190), title, HORIZONTAL_ALIGNMENT_CENTER, -1, 31, Color("#f3dc86") if won else Color("#ef7971"))
    draw_string(ThemeDB.fallback_font, Vector2(480, 235), "INFECTED %d     ELIMINATED %d" % [infections, kills], HORIZONTAL_ALIGNMENT_CENTER, -1, 17, Color.WHITE)
    draw_string(ThemeDB.fallback_font, Vector2(480, 270), "STAGE BONUS  +%d G" % stage_bonus, HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color("#f3dc86"))
    var continue_label := "NEXT FLOOR" if won and mode == "tower" else ("PLAY AGAIN" if won and mode == "blitz" else ("CONTINUE" if won else "RETRY"))
    _draw_button(Rect2(330, 340, 300, 62), continue_label)
    _draw_button(Rect2(330, 420, 300, 50), "MAIN MENU")

func _draw_pause_panel() -> void:
    draw_rect(Rect2(0, 0, VIEW.x, VIEW.y), Color(0.01, 0.02, 0.03, 0.72))
    draw_rect(Rect2(270, 190, 420, 250), Color("#151d27"))
    draw_string(ThemeDB.fallback_font, Vector2(480, 255), "PAUSED", HORIZONTAL_ALIGNMENT_CENTER, -1, 32, Color("#f3dc86"))
    _draw_button(Rect2(330, 300, 300, 58), "RESUME")
    _draw_button(Rect2(330, 374, 300, 52), "MAIN MENU")
