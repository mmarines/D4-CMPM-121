class_name Dragon
extends RefCounted

const MAX_QUEUED_TURNS := 2

var size: Vector2i
var body: Array[Vector2i] = []
var segment_types: Array[String] = []
var heading := Vector2i.RIGHT
var _turns: Array[Vector2i] = []
var _pending_growth: Array[String] = []  # ingredients for segments still to be added


func _init(grid_size: Vector2i, length := 4) -> void:
	size = grid_size

	@warning_ignore("integer_division")
	var start := grid_size / 2

	var starting_types: Array[String] = [
		"salmon",
		"tuna",
		"tamago",
		"ebi",
	]

	for i in length:
		body.append(start - heading * i)
		segment_types.append(starting_types[i % starting_types.size()])


func turn(direction: Vector2i) -> void:
	var last: Vector2i = heading if _turns.is_empty() else _turns.back()

	if direction == last or direction == -last or _turns.size() >= MAX_QUEUED_TURNS:
		return

	_turns.append(direction)


func next_head() -> Vector2i:
	var next_heading := heading

	if not _turns.is_empty():
		next_heading = _turns.front()

	return body[0] + next_heading


## Grow by one extra segment on a later tick (the tail stays put while it appears),
## so no two segments ever share a cell.
func queue_growth(ingredient := "salmon") -> void:
	_pending_growth.append(ingredient)


func is_growing() -> bool:
	return not _pending_growth.is_empty()


func tick(grow := false, ingredient := "salmon") -> void:
	if not _turns.is_empty():
		heading = _turns.pop_front()

	body.push_front(body[0] + heading)

	if grow:
		segment_types.append(ingredient)
	elif not _pending_growth.is_empty():
		segment_types.append(_pending_growth.pop_front())
	else:
		body.pop_back()
