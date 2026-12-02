extends "res://tests/test_case.gd"


func test_moves_one_cell_per_tick() -> void:
	var dragon := Dragon.new(Vector2i(10, 10), 3)
	dragon.tick()
	assert_eq(dragon.body, [Vector2i(6, 5), Vector2i(5, 5), Vector2i(4, 5)])


func test_reversing_into_the_neck_is_ignored() -> void:
	var dragon := Dragon.new(Vector2i(10, 10))
	dragon.turn(Vector2i.LEFT)
	dragon.tick()
	assert_eq(dragon.heading, Vector2i.RIGHT)


func test_two_quick_turns_apply_on_successive_ticks() -> void:
	var dragon := Dragon.new(Vector2i(10, 10))
	dragon.turn(Vector2i.UP)
	dragon.turn(Vector2i.LEFT)
	dragon.tick()
	assert_eq(dragon.heading, Vector2i.UP)
	dragon.tick()
	assert_eq(dragon.heading, Vector2i.LEFT)


func test_does_not_wrap_at_the_edge() -> void:
	var dragon := Dragon.new(Vector2i(10, 10))
	for i in 5:
		dragon.tick()
	assert_eq(dragon.body[0], Vector2i(10, 5))


func test_growing_adds_ingredient_type() -> void:
	var dragon := Dragon.new(Vector2i(20, 20))

	dragon.tick(true, "tuna")
	dragon.tick(true, "ebi")
	dragon.tick(true, "tamago")

	assert_eq(
		dragon.segment_types,
		[
			"salmon",
			"salmon",
			"salmon",
			"salmon",
			"tuna",
			"ebi",
			"tamago",
		]
	)

	assert_eq(dragon.segment_types.size(), dragon.body.size())


func test_movement_preserves_ingredient_types() -> void:
	var dragon := Dragon.new(Vector2i(20, 20))

	dragon.tick(true, "tuna")

	var original_types := dragon.segment_types.duplicate()

	dragon.turn(Vector2i.UP)
	dragon.tick()
	dragon.tick()

	assert_eq(dragon.segment_types, original_types)
