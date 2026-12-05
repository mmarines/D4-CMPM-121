## Engine adapter: keeps the clock, passes keys to the Session, and draws the sushi snake.
## It never decides rules: those live in core/session.gd.
extends Node3D

const GRID := Vector2i(48, 28)  # a finer grid makes the sushi snake feel more precise
const CAMERA_OFFSET := Vector3(0, 11, 7.5)  # above and behind the head
const DIRECTIONS := {
	"ui_up": Vector2i.UP,
	"ui_down": Vector2i.DOWN,
	"ui_left": Vector2i.LEFT,
	"ui_right": Vector2i.RIGHT,
}

var session := Session.new(GRID)
var meshes := {}  # kit piece name -> Mesh, shared by everything that shows it (Flyweight)
var segments: Array[MeshInstance3D] = []
var food := MeshInstance3D.new()
var camera := Camera3D.new()
var score_label := Label.new()
var game_over_label := Label.new()
var start_label := Label.new()
var hud := CanvasLayer.new()
var powerup_nodes := {}  # power-up type -> MeshInstance3D, one per kind on the board
var wasabi_label := Label.new()
var masago_label := Label.new()
var sticky_rice_label := Label.new()
var _clock := 0.0


func _ready() -> void:
	session.crashed.connect(_on_crashed)
	meshes = Stage.load_kit()
	_build_stage()
	_draw_snake()
	_draw_food()
	add_child(hud)
	score_label.text = "Score: 0"
	score_label.position = Vector2(16, 12)
	score_label.add_theme_font_size_override("font_size", 40)
	score_label.add_theme_color_override("font_color", Color("fff8e7"))
	score_label.add_theme_color_override("font_outline_color", Color("4a2e22"))
	score_label.add_theme_constant_override("outline_size", 3)
	hud.add_child(score_label)

	game_over_label.text = "Sushi Smashed!\nFinal score: 0\nPress Enter to play again"
	game_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_over_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	game_over_label.visible = false
	game_over_label.add_theme_font_size_override("font_size", 48)
	game_over_label.add_theme_color_override("font_color", Color("fff8e7"))
	game_over_label.add_theme_color_override("font_outline_color", Color("4a2e22"))
	game_over_label.add_theme_constant_override("outline_size", 5)
	hud.add_child(game_over_label)
	game_over_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	start_label.text = "Press an arrow key to start!"
	start_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	start_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	start_label.add_theme_font_size_override("font_size", 48)
	start_label.add_theme_color_override("font_color", Color("fff8e7"))
	start_label.add_theme_color_override("font_outline_color", Color("4a2e22"))
	start_label.add_theme_constant_override("outline_size", 5)
	hud.add_child(start_label)
	start_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Wasabi HUD
	wasabi_label.position = Vector2(16, 48)
	wasabi_label.add_theme_font_size_override("font_size", 36)
	wasabi_label.add_theme_color_override("font_color", Color("b8ed76"))
	wasabi_label.add_theme_color_override("font_outline_color", Color("20382b"))
	wasabi_label.add_theme_constant_override("outline_size", 4)
	wasabi_label.visible = false

	hud.add_child(wasabi_label)

	# Masago HUD
	masago_label.position = Vector2(16, 80)
	masago_label.add_theme_font_size_override("font_size", 36)
	masago_label.add_theme_color_override("font_color", Color("f9d76e"))
	masago_label.add_theme_color_override("font_outline_color", Color("4a3e22"))
	masago_label.add_theme_constant_override("outline_size", 4)
	masago_label.visible = false

	hud.add_child(masago_label)

	# Sticky Rice HUD
	sticky_rice_label.position = Vector2(16, 112)
	sticky_rice_label.add_theme_font_size_override("font_size", 36)
	sticky_rice_label.add_theme_color_override("font_color", Color("fff8e7"))
	sticky_rice_label.add_theme_color_override("font_outline_color", Color("4a2e22"))
	sticky_rice_label.add_theme_constant_override("outline_size", 4)
	sticky_rice_label.visible = false

	hud.add_child(sticky_rice_label)

	_draw_powerup()


## Input arrives as events, so even a tap shorter than one frame is never missed.
func _unhandled_input(event: InputEvent) -> void:
	if not session.running:
		if event.is_action_pressed("ui_accept"):
			session.restart()
			_clock = 0.0
			game_over_label.visible = false
			start_label.visible = false
			_draw_snake()
			_draw_food()
			_draw_powerup()
			_update_powerup_hud()
			score_label.text = "Score: 0"
			start_label.visible = true
		return

	for action in DIRECTIONS:
		if event.is_action_pressed(action):
			session.start(DIRECTIONS[action])
			start_label.visible = false


func _process(delta: float) -> void:
	if session.started and session.running:
		# Update spawn timers and power-up duration
		session.update_time(delta)

		# Update movement clock
		_clock += delta

		while session.running:
			var interval := session.get_tick_seconds()

			if _clock < interval:
				break

			_clock -= interval

			session.tick()

			_draw_snake()
			_draw_food()

		score_label.text = "Score: %d" % session.score

	# Update collectible models and HUD
	_draw_powerup()
	_update_powerup_hud()

	# Animate the power-ups
	for node: MeshInstance3D in powerup_nodes.values():
		if node.visible:
			node.rotation.y += delta * 2.0
			node.position.y = 0.12 + sin(Time.get_ticks_msec() * 0.004) * 0.06

	_follow(delta)


func _on_crashed(final_score: int) -> void:
	game_over_label.text = (
		"Sushi Smashed!\nFinal score: %d\nPress Enter to play again" % final_score
	)
	game_over_label.visible = true


## Sky, light, and tiles live in app/stage.gd; the camera follows the head.
func _build_stage() -> void:
	add_child(Stage.new(session.board.tiles, meshes))
	add_child(camera)
	camera.position = _center(session.dragon.body[0]) + CAMERA_OFFSET


## Ease toward the head each frame, so the camera glides while the dragon steps.
func _follow(delta: float) -> void:
	var target := _center(session.dragon.body[0]) + CAMERA_OFFSET
	camera.position = camera.position.lerp(target, 1 - exp(-3 * delta))
	camera.look_at(camera.position - CAMERA_OFFSET)


func _draw_snake() -> void:
	var body := session.dragon.body
	var types := session.dragon.segment_types

	while segments.size() < body.size():
		var segment := MeshInstance3D.new()
		add_child(segment)
		segments.append(segment)

	var placed := Kit.layout(body)

	for i in segments.size():
		var segment := segments[i]

		segment.visible = i < body.size()

		if not segment.visible:
			continue

		var cell := body[i]

		var piece: String = Kit.Piece.keys()[placed[i][0]].to_lower()

		var ingredient: String = types[i]

		var mesh_name := piece

		# Keep the head as salmon.
		# Other segments use their individual ingredient.
		if i > 0 and ingredient != "salmon":
			mesh_name = ingredient + "_" + piece

		# Fall back to the original salmon mesh if needed.
		segment.mesh = meshes.get(mesh_name, meshes.get(piece))

		segment.position = _center(cell)
		segment.rotation.y = placed[i][1] * PI / 2


func _center(cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, 0, cell.y + 0.5)


func _draw_food() -> void:
	if food.get_parent() == null:
		add_child(food)

	food.visible = session.board.tiles.has(session.food)

	if not food.visible:
		return

	var mesh_name := "food"

	if session.food_type != "salmon":
		mesh_name = session.food_type + "_food"

	food.mesh = meshes.get(mesh_name, meshes.get("food"))
	food.position = _center(session.food)


func _draw_powerup() -> void:
	# Wasabi, masago, and sticky rice can all be on the board at once.
	for type: String in session.powerups.positions:
		var node: MeshInstance3D = powerup_nodes.get(type)

		if node == null:
			node = MeshInstance3D.new()
			add_child(node)
			powerup_nodes[type] = node

		var cell: Vector2i = session.powerups.get_position(type)

		node.visible = session.board.tiles.has(cell) and meshes.has(type)

		if not node.visible:
			continue

		node.mesh = meshes[type]
		var center := _center(cell)
		node.position = Vector3(center.x, node.position.y, center.z)


func _update_powerup_hud() -> void:
	wasabi_label.visible = (session.running and session.is_wasabi_active())

	if wasabi_label.visible:
		wasabi_label.text = ("WASABI - Slow Motion: %.1fs" % session.wasabi_remaining)

	masago_label.visible = (session.running and session.is_masago_active())

	if masago_label.visible:
		masago_label.text = ("MASAGO - Double Growth: %.1fs" % session.masago_remaining)

	sticky_rice_label.visible = session.running

	if session.is_sticky_rice_active():
		sticky_rice_label.text = (
			"STICKY RICE - Increased Pickup Range: %.1fs" % session.sticky_rice_remaining
		)
	elif session.powerups.get_position("sticky_rice") != Powerups.EMPTY_CELL:
		sticky_rice_label.text = "Sticky Rice is on the board somewhere!"
	else:
		var eaten: int = session.powerups.sticky_rice_food_count
		var foods_until_sticky_rice: int = Powerups.STICKY_RICE_FOOD_INTERVAL - eaten
		sticky_rice_label.text = "STICKY RICE: %d" % foods_until_sticky_rice
