## Power-up rules and timed spawn schedules, kept separate from Session movement.
class_name Powerups
extends RefCounted

const EMPTY_CELL := Vector2i(-1, -1)
const NORMAL_TICK_SECONDS := 0.1
const WASABI_TICK_SECONDS := 0.2
const WASABI_DURATION := 5.0
const MASAGO_DURATION := 8.0

var position := EMPTY_CELL
var type := ""
var elapsed := 0.0
var wasabi_remaining := 0.0
var masago_remaining := 0.0
var schedule: Array[Dictionary] = []
var rng: RandomNumberGenerator


func _init(random: RandomNumberGenerator) -> void:
	rng = random
	add_spawn("wasabi", 30.0, 30.0)
	add_spawn("masago", 40.0, 40.0)


## Add a timed power-up entry. repeat_interval is zero for a one-time spawn.
func add_spawn(powerup_type: String, at_seconds: float, repeat_interval := 0.0) -> void:
	(
		schedule
		. append(
			{
				"type": powerup_type,
				"at": at_seconds,
				"initial_at": at_seconds,
				"repeat_interval": repeat_interval,
				"triggered": false,
			}
		)
	)


func update(delta: float, board: Board, dragon: Dragon, food: Vector2i) -> void:
	wasabi_remaining = maxf(0.0, wasabi_remaining - delta)
	masago_remaining = maxf(0.0, masago_remaining - delta)
	elapsed += delta

	for entry in schedule:
		if elapsed >= entry.at:
			if not entry.triggered:
				entry.triggered = true
				spawn(powerup_type_from_entry(entry), board, dragon, food)

			if entry.repeat_interval > 0.0:
				while elapsed >= entry.at:
					entry.at += entry.repeat_interval
					entry.triggered = false


func update_time(delta: float, board: Board, dragon: Dragon, food: Vector2i) -> void:
	update(delta, board, dragon, food)


func powerup_type_from_entry(entry: Dictionary) -> String:
	return entry.type


func spawn(powerup_type: String, board: Board, dragon: Dragon, food: Vector2i) -> void:
	if position != EMPTY_CELL:
		return

	var free_cells: Array[Vector2i] = []
	for cell in board.tiles:
		if board.is_solid(cell):
			continue
		if cell in dragon.body or cell == food:
			continue
		free_cells.append(cell)

	if free_cells.is_empty():
		return

	position = free_cells[rng.randi_range(0, free_cells.size() - 1)]
	type = powerup_type


func collect() -> void:
	match type:
		"wasabi":
			wasabi_remaining = WASABI_DURATION
		"masago":
			masago_remaining = MASAGO_DURATION
	position = EMPTY_CELL
	type = ""


func is_wasabi_active() -> bool:
	return wasabi_remaining > 0.0


func is_masago_active() -> bool:
	return masago_remaining > 0.0


func get_tick_seconds() -> float:
	return WASABI_TICK_SECONDS if is_wasabi_active() else NORMAL_TICK_SECONDS


func reset() -> void:
	position = EMPTY_CELL
	type = ""
	elapsed = 0.0
	wasabi_remaining = 0.0
	masago_remaining = 0.0
	for entry in schedule:
		entry.at = entry.initial_at
		entry.triggered = false


func clear_schedule() -> void:
	schedule = []
