class_name Session
extends RefCounted

signal crashed(final_score: int)

const INGREDIENTS: Array[String] = [
	"salmon",
	"tuna",
	"tamago",
	"ebi",
]

const EMPTY_CELL := Vector2i(-1, -1)

var board: Board
var dragon: Dragon
var powerups

var food := EMPTY_CELL
var food_type := "salmon"

var score := 0
var rng := RandomNumberGenerator.new()
var started := false
var running := true

var powerup := EMPTY_CELL  # cell of the first power-up on the board
var powerup_type := ""  # its type ("" if none)
var powerup_spawn_timer := 0.0
var wasabi_remaining := 0.0
var masago_remaining := 0.0
var sticky_rice_remaining := 0.0


func _init(grid_size: Vector2i) -> void:
	board = Board.bordered(grid_size)
	dragon = Dragon.new(grid_size)
	rng.seed = 12345
	powerups = load("res://core/powerups.gd").new(rng)

	spawn_food()


func tick() -> void:
	if not started or not running:
		return

	var candidate := dragon.next_head()
	var eating := candidate == food

	# Sticky Rice 2-tile pickup check
	if powerups.is_sticky_rice_active():
		var distance: int = absi(candidate.x - food.x) + absi(candidate.y - food.y)
		if distance <= 2:
			eating = true

	# Wall collision
	if board.is_solid(candidate):
		running = false
		crashed.emit(score)
		return

	# Body collision
	var tail_is_leaving: bool = (
		candidate == dragon.body.back() and not eating and not dragon.is_growing()
	)

	if candidate in dragon.body and not tail_is_leaving:
		running = false
		crashed.emit(score)
		return

	# Move and grow with the correct ingredient
	dragon.tick(eating, food_type)

	# Regular sushi collection
	if eating:
		if powerups.is_masago_active():
			score += 2
			dragon.queue_growth(food_type)
		else:
			score += 1
		spawn_food()
		powerups.on_food_eaten(board, dragon, food)

	# Power-up collection
	powerups.collect_at(candidate)
	sync_powerup_fields()


func get_free_cells() -> Array[Vector2i]:
	var free_cells: Array[Vector2i] = []

	for cell in board.tiles:
		if board.is_solid(cell):
			continue

		if cell in dragon.body:
			continue

		if cell == food or powerups.is_powerup_position(cell):
			continue

		free_cells.append(cell)

	return free_cells


func spawn_food() -> void:
	food = EMPTY_CELL

	var free_cells := get_free_cells()

	if free_cells.is_empty():
		return

	food = free_cells[rng.randi_range(0, free_cells.size() - 1)]

	food_type = INGREDIENTS[rng.randi_range(0, INGREDIENTS.size() - 1)]


func update_time(delta: float) -> void:
	if not started or not running:
		return

	powerups.update_time(delta, board, dragon, food)
	sync_powerup_fields()


func sync_powerup_fields() -> void:
	powerup = EMPTY_CELL
	powerup_type = ""
	for type in powerups.positions:
		if powerups.positions[type] != EMPTY_CELL:
			powerup = powerups.positions[type]
			powerup_type = type
			break
	wasabi_remaining = powerups.wasabi_remaining
	masago_remaining = powerups.masago_remaining
	sticky_rice_remaining = powerups.sticky_rice_remaining
	powerup_spawn_timer = powerups.elapsed


func is_wasabi_active() -> bool:
	return powerups.is_wasabi_active()


func is_masago_active() -> bool:
	return powerups.is_masago_active()


func is_sticky_rice_active() -> bool:
	return powerups.is_sticky_rice_active()


func get_tick_seconds() -> float:
	return powerups.get_tick_seconds()


func start(direction: Vector2i) -> void:
	if running:
		started = true
		dragon.turn(direction)


func restart() -> void:
	var grid_size := board.size

	board = Board.bordered(grid_size)
	dragon = Dragon.new(grid_size)

	food = EMPTY_CELL
	food_type = "salmon"

	powerups.reset()
	sync_powerup_fields()

	score = 0
	started = false
	running = true

	rng.seed = 12345

	spawn_food()


func clear_powerups_schedule() -> void:
	powerups.clear_schedule()
