## Power-up rules and timed spawn schedules, kept separate from Session movement.
##
## Wasabi and masago spawn on a timer; sticky rice spawns after every
## STICKY_RICE_FOOD_INTERVAL regular pieces of sushi eaten. Session only calls
## update_time(), on_food_eaten() and collect_at(); everything else lives here.
class_name Powerups
extends RefCounted

const EMPTY_CELL := Vector2i(-1, -1)
const NORMAL_TICK_SECONDS := 0.1
const WASABI_TICK_SECONDS := 0.2

const WASABI_DURATION := 5.0
const MASAGO_DURATION := 8.0
const STICKY_RICE_DURATION := 10.0

const WASABI_SPAWN_SECONDS := 30.0
const MASAGO_SPAWN_SECONDS := 40.0
const STICKY_RICE_FOOD_INTERVAL := 7

var wasabi_remaining := 0.0
var masago_remaining := 0.0
var sticky_rice_remaining := 0.0
var elapsed := 0.0
var positions: Dictionary = {}  # type -> cell on the board, or EMPTY_CELL
var spawn_timers: Dictionary = {}  # timed types only: seconds until next spawn
var sticky_rice_food_count := 0
var rng: RandomNumberGenerator


func _init(random: RandomNumberGenerator) -> void:
	rng = random
	reset()


## Advance power-up effects and the timed spawn schedules.
func update_time(delta: float, board: Board, dragon: Dragon, food: Vector2i) -> void:
	# Spawn timers paused during the effect
	var wasabi_was_active := is_wasabi_active()
	var masago_was_active := is_masago_active()

	elapsed += delta
	wasabi_remaining = maxf(0.0, wasabi_remaining - delta)
	masago_remaining = maxf(0.0, masago_remaining - delta)
	sticky_rice_remaining = maxf(0.0, sticky_rice_remaining - delta)

	if not wasabi_was_active:
		_advance_timed_spawn("wasabi", WASABI_SPAWN_SECONDS, delta, board, dragon, food)
	if not masago_was_active:
		_advance_timed_spawn("masago", MASAGO_SPAWN_SECONDS, delta, board, dragon, food)


# The timer only runs while the power-up is not sitting on the board, so it
# can't pile up or respawn the instant it's collected.
func _advance_timed_spawn(
	type: String, interval: float, delta: float, board: Board, dragon: Dragon, food: Vector2i
) -> void:
	if positions[type] != EMPTY_CELL:
		return

	spawn_timers[type] = maxf(0.0, spawn_timers[type] - delta)
	if spawn_timers[type] <= 0.0 and spawn(type, board, dragon, food):
		spawn_timers[type] = interval


## Place a power-up on a random free cell. Returns false if none is available.
func spawn(type: String, board: Board, dragon: Dragon, food: Vector2i) -> bool:
	if positions.get(type, EMPTY_CELL) != EMPTY_CELL:
		return false

	var free_cells: Array[Vector2i] = []
	for cell in board.tiles:
		if board.is_solid(cell):
			continue
		if cell in dragon.body or cell == food:
			continue
		if is_powerup_position(cell):
			continue
		free_cells.append(cell)

	if free_cells.is_empty():
		return false

	positions[type] = free_cells[rng.randi_range(0, free_cells.size() - 1)]
	return true


## Call after the dragon eats regular food (and the replacement food has spawned).
## Every STICKY_RICE_FOOD_INTERVAL pieces, a sticky rice power-up appears.
func on_food_eaten(board: Board, dragon: Dragon, food: Vector2i) -> void:
	if is_sticky_rice_active() or positions["sticky_rice"] != EMPTY_CELL:
		return

	sticky_rice_food_count += 1
	if sticky_rice_food_count < STICKY_RICE_FOOD_INTERVAL:
		return

	# Only reset the counter when it actually spawned, so a full board retries.
	if spawn("sticky_rice", board, dragon, food):
		sticky_rice_food_count = 0


## If a power-up sits on this cell, collect it and return its type ("" if none).
func collect_at(cell: Vector2i) -> String:
	for type in positions:
		if positions[type] == cell:
			collect(type)
			return type
	return ""


func collect(type: String) -> void:
	match type:
		"wasabi":
			wasabi_remaining = WASABI_DURATION
			spawn_timers["wasabi"] = WASABI_SPAWN_SECONDS
		"masago":
			masago_remaining = MASAGO_DURATION
			spawn_timers["masago"] = MASAGO_SPAWN_SECONDS
		"sticky_rice":
			sticky_rice_remaining = STICKY_RICE_DURATION
			sticky_rice_food_count = 0
	positions[type] = EMPTY_CELL


func is_powerup_position(cell: Vector2i) -> bool:
	for type in positions:
		if positions[type] == cell:
			return true
	return false


func get_position(type: String) -> Vector2i:
	return positions.get(type, EMPTY_CELL)


func is_active(type: String) -> bool:
	match type:
		"wasabi":
			return is_wasabi_active()
		"masago":
			return is_masago_active()
		"sticky_rice":
			return is_sticky_rice_active()
	return false


func is_wasabi_active() -> bool:
	return wasabi_remaining > 0.0


func is_masago_active() -> bool:
	return masago_remaining > 0.0


func is_sticky_rice_active() -> bool:
	return sticky_rice_remaining > 0.0


func get_tick_seconds() -> float:
	return WASABI_TICK_SECONDS if is_wasabi_active() else NORMAL_TICK_SECONDS


func get_spawn_remaining(type: String) -> float:
	return maxf(0.0, spawn_timers.get(type, 0.0))


func reset() -> void:
	elapsed = 0.0
	wasabi_remaining = 0.0
	masago_remaining = 0.0
	sticky_rice_remaining = 0.0
	sticky_rice_food_count = 0
	positions = {
		"wasabi": EMPTY_CELL,
		"masago": EMPTY_CELL,
		"sticky_rice": EMPTY_CELL,
	}
	clear_schedule()


func clear_schedule() -> void:
	spawn_timers = {
		"wasabi": WASABI_SPAWN_SECONDS,
		"masago": MASAGO_SPAWN_SECONDS,
	}
