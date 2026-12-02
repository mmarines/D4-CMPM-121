class_name Session
extends RefCounted

const INGREDIENTS: Array[String] = [
	"salmon",
	"tuna",
	"tamago",
	"ebi",
]

const EMPTY_CELL := Vector2i(-1, -1)

const NORMAL_TICK_SECONDS := 0.1
const WASABI_TICK_SECONDS := 0.2

const POWERUP_SPAWN_INTERVAL := 30.0
const WASABI_DURATION := 5.0

var board: Board
var dragon: Dragon

var food := EMPTY_CELL
var food_type := "salmon"

var powerup := EMPTY_CELL
var powerup_type := ""

var powerup_spawn_timer := 0.0
var wasabi_remaining := 0.0

var score := 0
var rng := RandomNumberGenerator.new()
var started := false
var running := true


func _init(grid_size: Vector2i) -> void:
	board = Board.bordered(grid_size)
	dragon = Dragon.new(grid_size)
	rng.seed = 12345

	spawn_food()


func tick() -> void:
	if not started or not running:
		return

	var candidate := dragon.next_head()
	var eating := candidate == food

	# Wall collision
	if board.is_solid(candidate):
		running = false
		return

	# Body collision
	var tail_is_leaving: bool = candidate == dragon.body.back() and not eating

	if candidate in dragon.body and not tail_is_leaving:
		running = false
		return

	# Move and grow with the correct ingredient
	dragon.tick(eating, food_type)

	# Regular sushi collection
	if eating:
		score += 1
		spawn_food()

	# Power-up collection
	if candidate == powerup:
		collect_powerup()


func get_free_cells() -> Array[Vector2i]:
	var free_cells: Array[Vector2i] = []

	for cell in board.tiles:
		if board.is_solid(cell):
			continue

		if cell in dragon.body:
			continue

		if cell == food or cell == powerup:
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


func spawn_powerup() -> void:
	# Only one power-up can exist on the board at a time.
	if powerup != EMPTY_CELL:
		return

	var free_cells := get_free_cells()

	if free_cells.is_empty():
		return

	powerup = free_cells[rng.randi_range(0, free_cells.size() - 1)]

	powerup_type = "wasabi"


func collect_powerup() -> void:
	match powerup_type:
		"wasabi":
			wasabi_remaining = WASABI_DURATION

	powerup = EMPTY_CELL
	powerup_type = ""


func update_time(delta: float) -> void:
	if not started or not running:
		return

	# Countdown for active Wasabi effect
	wasabi_remaining = maxf(0.0, wasabi_remaining - delta)

	# Spawn a power-up every 30 seconds
	powerup_spawn_timer += delta

	if powerup_spawn_timer >= POWERUP_SPAWN_INTERVAL:
		powerup_spawn_timer = fmod(powerup_spawn_timer, POWERUP_SPAWN_INTERVAL)
		spawn_powerup()


func is_wasabi_active() -> bool:
	return wasabi_remaining > 0.0


func get_tick_seconds() -> float:
	if is_wasabi_active():
		return WASABI_TICK_SECONDS

	return NORMAL_TICK_SECONDS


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

	powerup = EMPTY_CELL
	powerup_type = ""

	wasabi_remaining = 0.0
	powerup_spawn_timer = 0.0

	score = 0
	started = false
	running = true

	rng.seed = 12345

	spawn_food()
