extends "res://tests/test_case.gd"

const NONE := Vector2i(-1, -1)


func _new_session() -> Session:
	var session := Session.new(Vector2i(20, 20))
	session.start(Vector2i.RIGHT)
	return session


func test_wasabi_spawns_after_30_seconds() -> void:
	var session := _new_session()

	session.update_time(29.0)
	assert_eq(session.powerup, NONE)

	session.update_time(1.0)
	assert_true(session.powerup != NONE)
	assert_eq(session.powerup_type, "wasabi")


func test_masago_spawns_after_40_seconds() -> void:
	var session := _new_session()

	session.update_time(39.0)
	assert_eq(session.powerups.get_position("masago"), NONE)

	session.update_time(1.0)
	assert_true(session.powerups.get_position("masago") != NONE)


func test_sticky_rice_repeats_every_seven_actual_food() -> void:
	var session := _new_session()
	var powerups: Powerups = session.powerups

	for round_number in 2:
		for i in 6:
			powerups.on_food_eaten(session.board, session.dragon, session.food)
		assert_eq(powerups.get_position("sticky_rice"), NONE)

		powerups.on_food_eaten(session.board, session.dragon, session.food)
		assert_true(powerups.get_position("sticky_rice") != NONE)
		assert_eq(powerups.sticky_rice_food_count, 0)

		powerups.collect("sticky_rice")
		powerups.sticky_rice_remaining = 0.0


func test_masago_doubles_eating_growth() -> void:
	var session := _new_session()
	session.powerups.collect("masago")

	var initial_size := session.dragon.body.size()
	session.food = session.dragon.next_head()
	session.food_type = "tuna"
	session.tick()

	assert_eq(session.dragon.body.size(), initial_size + 1)
	assert_eq(session.score, 2)

	# The bonus segment arrives on the next step, never on top of the tail.
	session.food = Vector2i(2, 2)
	session.tick()

	assert_eq(session.dragon.body.size(), initial_size + 2)

	var seen := {}
	for cell in session.dragon.body:
		assert_true(not seen.has(cell))
		seen[cell] = true


func test_masago_bonus_growth_does_not_count_toward_sticky_rice() -> void:
	var session := _new_session()
	session.powerups.collect("masago")

	assert_true(session.is_masago_active())
	assert_eq(session.powerups.sticky_rice_food_count, 0)

	session.food = session.dragon.next_head()
	session.tick()

	assert_eq(session.powerups.sticky_rice_food_count, 1)


func test_masago_and_sticky_rice_spawn_separately() -> void:
	var session := _new_session()
	var powerups: Powerups = session.powerups

	session.update_time(40.0)
	var masago: Vector2i = powerups.get_position("masago")
	assert_true(masago != NONE)
	assert_eq(powerups.get_position("sticky_rice"), NONE)

	powerups.sticky_rice_food_count = Powerups.STICKY_RICE_FOOD_INTERVAL - 1
	powerups.on_food_eaten(session.board, session.dragon, session.food)

	var sticky_rice: Vector2i = powerups.get_position("sticky_rice")
	assert_true(sticky_rice != NONE)
	assert_true(sticky_rice != masago)
	assert_eq(powerups.get_position("masago"), masago)


func test_collecting_sticky_rice_by_walking_into_it() -> void:
	var session := _new_session()
	session.powerups.positions["sticky_rice"] = session.dragon.next_head()
	session.food = Vector2i(2, 2)

	session.tick()

	assert_true(session.is_sticky_rice_active())
	assert_eq(session.powerups.get_position("sticky_rice"), NONE)


func test_food_during_sticky_rice_does_not_count_toward_next_powerup() -> void:
	var session := _new_session()

	session.powerups.collect("sticky_rice")
	session.powerups.sticky_rice_food_count = 4
	session.food = session.dragon.body[0] + Vector2i(2, 0)

	session.tick()

	assert_true(session.is_sticky_rice_active())
	assert_eq(session.powerups.sticky_rice_food_count, 4)


func test_restart_clears_all_powerup_effects() -> void:
	var session := _new_session()

	for type in ["wasabi", "masago", "sticky_rice"]:
		session.powerups.collect(type)
	session.powerups.sticky_rice_food_count = 6
	session.powerups.positions["masago"] = Vector2i(3, 3)

	session.restart()

	assert_eq(session.wasabi_remaining, 0.0)
	assert_eq(session.masago_remaining, 0.0)
	assert_eq(session.sticky_rice_remaining, 0.0)
	assert_eq(session.powerups.sticky_rice_food_count, 0)
	assert_eq(session.powerups.get_position("masago"), NONE)
	assert_eq(session.powerup, NONE)
	assert_true(not session.is_wasabi_active())
	assert_true(not session.is_masago_active())
	assert_true(not session.is_sticky_rice_active())


func test_all_powerups_expire_properly() -> void:
	var session := _new_session()

	for type in ["wasabi", "masago", "sticky_rice"]:
		session.powerups.collect(type)
	session.sync_powerup_fields()

	assert_eq(session.wasabi_remaining, 5.0)
	assert_eq(session.masago_remaining, 8.0)
	assert_eq(session.sticky_rice_remaining, 10.0)

	session.update_time(5.0)
	assert_true(not session.is_wasabi_active())
	assert_true(session.is_masago_active())
	assert_true(session.is_sticky_rice_active())
	assert_eq(session.get_tick_seconds(), 0.1)

	session.update_time(3.0)
	assert_true(session.is_sticky_rice_active())
	assert_true(not session.is_masago_active())
	assert_eq(session.masago_remaining, 0.0)

	session.update_time(2.0)
	assert_true(not session.is_wasabi_active())
	assert_true(not session.is_masago_active())
	assert_true(not session.is_sticky_rice_active())
	assert_eq(session.sticky_rice_remaining, 0.0)


func test_no_powerup_activates_growth() -> void:
	for type in ["wasabi", "masago", "sticky_rice"]:
		var session := _new_session()
		var initial_size := session.dragon.body.size()

		session.food = Vector2i(2, 2)
		session.powerups.positions[type] = session.dragon.next_head()

		session.tick()

		assert_eq(session.dragon.body.size(), initial_size)
		assert_eq(session.score, 0)
		assert_eq(session.powerups.get_position(type), NONE)

		match type:
			"wasabi":
				assert_true(session.is_wasabi_active())
				assert_eq(session.wasabi_remaining, 5.0)
				assert_eq(session.get_tick_seconds(), 0.2)
			"masago":
				assert_true(session.is_masago_active())
				assert_eq(session.masago_remaining, 8.0)
			"sticky_rice":
				assert_true(session.is_sticky_rice_active())
				assert_eq(session.sticky_rice_remaining, 10.0)


func test_powerups_support_custom_spawn_timers() -> void:
	var session := _new_session()
	var powerups: Powerups = session.powerups

	powerups.spawn_timers["wasabi"] = 10.0
	powerups.update_time(9.0, session.board, session.dragon, session.food)
	assert_eq(powerups.get_position("wasabi"), NONE)

	powerups.update_time(1.0, session.board, session.dragon, session.food)
	session.sync_powerup_fields()
	assert_true(powerups.get_position("wasabi") != NONE)
	assert_true(session.powerup != NONE)


func test_powerups_spawn_on_free_cells() -> void:
	for type in ["wasabi", "masago", "sticky_rice"]:
		var session := Session.new(Vector2i(20, 20))

		assert_true(session.powerups.spawn(type, session.board, session.dragon, session.food))
		var cell: Vector2i = session.powerups.get_position(type)

		assert_true(cell != NONE)
		assert_true(cell != session.food)
		assert_true(not cell in session.dragon.body)
		assert_true(not session.board.is_solid(cell))


func test_masago_repeats_every_40_seconds() -> void:
	var session := _new_session()
	var powerups: Powerups = session.powerups

	session.update_time(40.0)
	assert_true(powerups.get_position("masago") != NONE)

	# Collect it; the timer is paused while the effect runs, then restarts at 40.
	powerups.collect("masago")
	session.update_time(Powerups.MASAGO_DURATION)
	assert_eq(powerups.get_position("masago"), NONE)

	session.update_time(40.0)
	assert_true(powerups.get_position("masago") != NONE)


func test_sticky_rice_reappears_after_effect_expires() -> void:
	var session := _new_session()

	session.powerups.collect("sticky_rice")
	assert_true(session.is_sticky_rice_active())

	session.update_time(10.0)
	assert_true(not session.is_sticky_rice_active())

	session.powerups.sticky_rice_food_count = Powerups.STICKY_RICE_FOOD_INTERVAL - 1
	session.food = session.dragon.next_head()
	session.tick()

	assert_true(session.powerups.get_position("sticky_rice") != NONE)
	assert_eq(session.powerups.sticky_rice_food_count, 0)


func test_powerup_spawn_timers_are_independent() -> void:
	var session := _new_session()

	session.powerups.collect("wasabi")
	assert_eq(session.powerups.get_spawn_remaining("wasabi"), 30.0)

	session.update_time(5.0)
	assert_true(not session.is_wasabi_active())
	assert_eq(session.powerups.get_spawn_remaining("wasabi"), 30.0)
	assert_eq(session.powerups.get_spawn_remaining("masago"), 35.0)

	session.update_time(5.0)
	assert_eq(session.powerups.get_spawn_remaining("wasabi"), 25.0)
	assert_eq(session.powerups.get_spawn_remaining("masago"), 30.0)
