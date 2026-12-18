extends Node2D

# Original, offline top-down zombie infection prototype.
# Graphics are drawn procedurally; no proprietary game assets are included.

const VIEW := Vector2(960, 540)
const PLAYER_SPEED := 230.0
const CIVILIAN_SPEED := 82.0
const INFECT_DISTANCE := 34.0
const HUD_HEIGHT := 62.0

var player := Vector2(480, 300)
var civilians: Array[Vector2] = []
var horde: Array[Vector2] = []
var horde_targets: Array[Vector2] = []
var move_axis := Vector2.ZERO
var joy_origin := Vector2(108, 428)
var joy_knob := Vector2(108, 428)
var joy_finger := -1
var joy_mouse := false
var infect_cooldown := 0.0
var elapsed := 0.0
var level := 1
var won := false
var rng := RandomNumberGenerator.new()

func _ready() -> void:
    rng.randomize()
    _start_level()

func _start_level() -> void:
    player = Vector2(VIEW.x * 0.5, VIEW.y * 0.53)
    civilians.clear()
    horde.clear()
    horde_targets.clear()
    won = false
    infect_cooldown = 0.0
    var count := mini(14 + (level - 1) * 3, 36)
    for i in range(count):
        var p := Vector2(rng.randf_range(48.0, VIEW.x - 48.0), rng.randf_range(HUD_HEIGHT + 42.0, VIEW.y - 42.0))
        var attempts := 0
        while p.distance_to(player) < 115.0 and attempts < 12:
            p = Vector2(rng.randf_range(48.0, VIEW.x - 48.0), rng.randf_range(HUD_HEIGHT + 42.0, VIEW.y - 42.0))
            attempts += 1
        civilians.append(p)
    _update_horde_targets()

func _process(delta: float) -> void:
    elapsed += delta
    if not won:
        _update_player(delta)
        _update_civilians(delta)
        _update_horde(delta)
        _infect_nearby(delta)
        if civilians.is_empty():
            won = true
    queue_redraw()

func _update_player(delta: float) -> void:
    var keyboard := Vector2.ZERO
    if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
        keyboard.x -= 1.0
    if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
        keyboard.x += 1.0
    if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
        keyboard.y -= 1.0
    if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
        keyboard.y += 1.0
    var axis := move_axis if move_axis.length() > 0.05 else keyboard.normalized()
    player += axis * PLAYER_SPEED * delta
    player.x = clampf(player.x, 24.0, VIEW.x - 24.0)
    player.y = clampf(player.y, HUD_HEIGHT + 20.0, VIEW.y - 24.0)

func _nearest_zombie(from: Vector2) -> Vector2:
    var result := player
    var best := from.distance_squared_to(player)
    for z in horde:
        var d := from.distance_squared_to(z)
        if d < best:
            best = d
            result = z
    return result

func _update_civilians(delta: float) -> void:
    for i in range(civilians.size()):
        var p := civilians[i]
        var threat := _nearest_zombie(p)
        var distance := p.distance_to(threat)
        if distance < 205.0:
            var away := (p - threat).normalized()
            if away == Vector2.ZERO:
                away = Vector2.UP
            p += away * CIVILIAN_SPEED * (1.0 + (0.35 if distance < 95.0 else 0.0)) * delta
        else:
            p += Vector2(sin(elapsed * 0.8 + float(i)) * 8.0, cos(elapsed * 0.7 + float(i) * 1.3) * 8.0) * delta
        p.x = clampf(p.x, 24.0, VIEW.x - 24.0)
        p.y = clampf(p.y, HUD_HEIGHT + 20.0, VIEW.y - 24.0)
        civilians[i] = p

func _update_horde_targets() -> void:
    horde_targets.clear()
    for i in range(horde.size()):
        var angle := float(i) * 2.399
        var ring := 42.0 + 13.0 * sqrt(float(i + 1))
        horde_targets.append(Vector2(cos(angle) * ring, sin(angle) * ring))

func _update_horde(delta: float) -> void:
    for i in range(horde.size()):
        var offset := horde_targets[i] if i < horde_targets.size() else Vector2.ZERO
        var destination := player + offset
        horde[i] = horde[i].lerp(destination, minf(delta * 3.2, 1.0))

func _infect_nearby(delta: float) -> void:
    infect_cooldown = maxf(0.0, infect_cooldown - delta)
    if infect_cooldown > 0.0:
        return
    var best_index := -1
    var best_distance := INF
    for i in range(civilians.size()):
        var d := civilians[i].distance_to(player)
        if d < best_distance and d <= INFECT_DISTANCE:
            best_distance = d
            best_index = i
    if best_index >= 0:
        horde.append(civilians[best_index])
        civilians.remove_at(best_index)
        _update_horde_targets()
        infect_cooldown = 0.34
        return
    for z in horde:
        for i in range(civilians.size()):
            if z.distance_to(civilians[i]) <= INFECT_DISTANCE * 0.9:
                horde.append(civilians[i])
                civilians.remove_at(i)
                _update_horde_targets()
                infect_cooldown = 0.34
                return

func _input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            if won and Rect2(365.0, 320.0, 230.0, 70.0).has_point(event.position):
                level += 1
                _start_level()
            elif event.position.x < 300.0 and joy_finger == -1:
                joy_finger = event.index
                joy_origin = event.position
                _set_joystick(event.position)
        elif event.index == joy_finger:
            joy_finger = -1
            move_axis = Vector2.ZERO
            joy_origin = Vector2(108, 428)
            joy_knob = joy_origin
    elif event is InputEventScreenDrag and event.index == joy_finger:
        _set_joystick(event.position)
    elif event is InputEventMouseButton:
        if event.pressed:
            if won and Rect2(365.0, 320.0, 230.0, 70.0).has_point(event.position):
                level += 1
                _start_level()
            elif event.position.x < 300.0:
                joy_mouse = true
                joy_origin = event.position
                _set_joystick(event.position)
        else:
            joy_mouse = false
            move_axis = Vector2.ZERO
            joy_origin = Vector2(108, 428)
            joy_knob = joy_origin
    elif event is InputEventMouseMotion and joy_mouse:
        _set_joystick(event.position)

func _set_joystick(point: Vector2) -> void:
    var offset := point - joy_origin
    if offset.length() > 54.0:
        offset = offset.normalized() * 54.0
    joy_knob = joy_origin + offset
    move_axis = offset / 54.0

func _draw_person(pos: Vector2, zombie: bool, leader: bool = false) -> void:
    var skin := Color(0.20, 0.91, 0.28) if zombie else Color(0.90, 0.72, 0.56)
    var radius := 11.0 if leader else 8.0
    draw_ellipse_placeholder(pos + Vector2(0, 11), Vector2(radius * 1.25, 4.5), Color(0.03, 0.05, 0.03, 0.28))
    draw_circle(pos + Vector2(0, -5), radius, skin.lightened(0.08))
    draw_rect(Rect2(pos + Vector2(-radius, 1), Vector2(radius * 2.0, radius * 1.7)), skin, true)
    if zombie:
        draw_circle(pos + Vector2(-3, -6), 1.6, Color(0.02, 0.08, 0.02))
        draw_circle(pos + Vector2(3, -6), 1.6, Color(0.02, 0.08, 0.02))
    else:
        draw_line(pos + Vector2(-3, -7), pos + Vector2(3, -7), Color(0.25, 0.13, 0.10), 1.5)

func draw_ellipse_placeholder(center: Vector2, size: Vector2, color: Color) -> void:
    draw_set_transform(center)
    draw_circle(Vector2.ZERO, maxf(size.x, size.y), color)
    draw_set_transform(Vector2.ZERO)

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0.18, 0.25, 0.20))
    for x in range(0, int(VIEW.x), 48):
        for y in range(int(HUD_HEIGHT), int(VIEW.y), 48):
            draw_circle(Vector2(float(x) + 8.0, float(y) + 13.0), 1.5, Color(0.32, 0.40, 0.30, 0.45))
    # Simple park paths and landscaping.
    draw_rect(Rect2(0, 205, VIEW.x, 54), Color(0.28, 0.32, 0.27))
    draw_rect(Rect2(205, HUD_HEIGHT, 52, VIEW.y - HUD_HEIGHT), Color(0.28, 0.32, 0.27))
    for i in range(9):
        var tree := Vector2(55.0 + float(i) * 108.0, 150.0 if i % 2 == 0 else 315.0)
        draw_circle(tree, 17.0, Color(0.10, 0.19, 0.13))
        draw_circle(tree + Vector2(-4, -5), 8.0, Color(0.17, 0.29, 0.18))
    for p in civilians:
        _draw_person(p, false)
    for p in horde:
        _draw_person(p, true)
    _draw_person(player, true, true)

    draw_rect(Rect2(0, 0, VIEW.x, HUD_HEIGHT), Color(0.035, 0.05, 0.04, 0.94))
    draw_string(ThemeDB.fallback_font, Vector2(18, 26), "INFECT THEM ALL", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(0.84, 1.0, 0.84))
    draw_string(ThemeDB.fallback_font, Vector2(18, 49), "LEVEL %d     HORDE %d     SURVIVORS %d" % [level, horde.size() + 1, civilians.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)

    var base := joy_origin if joy_finger != -1 or joy_mouse else Vector2(108, 428)
    var knob := joy_knob if joy_finger != -1 or joy_mouse else base
    draw_circle(base, 60.0, Color(0.01, 0.03, 0.02, 0.42))
    draw_circle(base, 54.0, Color(0.75, 0.92, 0.75, 0.13))
    draw_circle(knob, 23.0, Color(0.84, 0.97, 0.84, 0.72))
    draw_string(ThemeDB.fallback_font, Vector2(22, 520), "DRAG TO MOVE   |   GET CLOSE TO INFECT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.87, 0.95, 0.86, 0.82))

    if won:
        draw_rect(Rect2(240, 150, 480, 250), Color(0.02, 0.04, 0.03, 0.94))
        draw_string(ThemeDB.fallback_font, Vector2(350, 220), "AREA INFECTED!", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.43, 1.0, 0.47))
        draw_string(ThemeDB.fallback_font, Vector2(315, 264), "The horde took over this area.", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
        draw_rect(Rect2(365, 320, 230, 70), Color(0.16, 0.55, 0.23))
        draw_string(ThemeDB.fallback_font, Vector2(415, 363), "NEXT LEVEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
