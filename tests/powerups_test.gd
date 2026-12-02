extends "res://tests/test_case.gd"


func test_wasabi_spawns_after_30_seconds() -> void:
	var session := Session.new(Vector2i(20, 20))

	session.start(Vector2i.RIGHT)
	session.update_time(29.0)

	assert_eq(session.powerup, Vector2i(-1, -1))

	session.update_time(1.0)

	assert_true(session.powerup != Vector2i(-1, -1))
	assert_eq(session.powerup_type, "wasabi")


func test_wasabi_spawns_on_free_cell() -> void:
	var session := Session.new(Vector2i(20, 20))

	session.spawn_powerup()

	assert_true(session.powerup != session.food)
	assert_true(not session.powerup in session.dragon.body)
	assert_true(not session.board.is_solid(session.powerup))


func test_wasabi_activates_without_growth() -> void:
	var session := Session.new(Vector2i(20, 20))
	var initial_size := session.dragon.body.size()

	session.start(Vector2i.RIGHT)

	session.food = Vector2i(2, 2)
	session.powerup = session.dragon.next_head()
	session.powerup_type = "wasabi"

	session.tick()

	assert_true(session.is_wasabi_active())
	assert_eq(session.wasabi_remaining, 5.0)
	assert_eq(session.get_tick_seconds(), 0.2)
	assert_eq(session.dragon.body.size(), initial_size)
	assert_eq(session.score, 0)


func test_wasabi_expires() -> void:
	var session := Session.new(Vector2i(20, 20))

	session.start(Vector2i.RIGHT)

	session.powerup_type = "wasabi"
	session.collect_powerup()

	session.update_time(4.0)
	assert_true(session.is_wasabi_active())

	session.update_time(1.0)
	assert_true(not session.is_wasabi_active())
	assert_eq(session.get_tick_seconds(), 0.1)


func test_restart_clears_powerups() -> void:
	var session := Session.new(Vector2i(20, 20))

	session.start(Vector2i.RIGHT)
	session.powerup_type = "wasabi"
	session.collect_powerup()
	session.spawn_powerup()

	session.restart()

	assert_eq(session.wasabi_remaining, 0.0)
	assert_eq(session.powerup_spawn_timer, 0.0)
	assert_eq(session.powerup, Vector2i(-1, -1))
	assert_eq(session.powerup_type, "")
	assert_true(not session.is_wasabi_active())


func test_powerups_support_custom_spawn_schedules() -> void:
	var session := Session.new(Vector2i(20, 20))
	session.start(Vector2i.RIGHT)

	session.powerups.clear_schedule()
	session.powerups.add_spawn("wasabi", 10.0)
	session.powerups.update_time(9.0, session.board, session.dragon, session.food)
	assert_eq(session.powerups.position, Vector2i(-1, -1))

	session.powerups.update_time(1.0, session.board, session.dragon, session.food)
	session.sync_powerup_fields()
	assert_true(session.powerup != Vector2i(-1, -1))


func test_masago_spawns_after_40_seconds() -> void:
	var session := Session.new(Vector2i(20, 20))
	session.clear_powerups_schedule()
	session.powerups.add_spawn("masago", 40.0, 40.0)
	session.start(Vector2i.RIGHT)

	session.update_time(39.0)
	assert_eq(session.powerup, Vector2i(-1, -1))

	session.update_time(1.0)
	session.sync_powerup_fields()
	assert_eq(session.powerup_type, "masago")


func test_masago_activates_for_eight_seconds() -> void:
	var session := Session.new(Vector2i(20, 20))
	session.start(Vector2i.RIGHT)
	session.powerup = session.dragon.next_head()
	session.powerup_type = "masago"

	session.tick()

	assert_true(session.is_masago_active())
	assert_eq(session.masago_remaining, 8.0)

	session.update_time(8.0)
	assert_true(not session.is_masago_active())


func test_masago_doubles_eating_growth() -> void:
	var session := Session.new(Vector2i(20, 20))
	session.start(Vector2i.RIGHT)
	session.powerup = session.dragon.next_head()
	session.powerup_type = "masago"
	session.tick()

	var initial_size := session.dragon.body.size()
	session.food = session.dragon.next_head()
	session.food_type = "tuna"
	session.tick()

	assert_eq(session.dragon.body.size(), initial_size + 2)
	assert_eq(session.score, 2)


func test_powerups_expire_independently() -> void:
	var session := Session.new(Vector2i(20, 20))
	session.start(Vector2i.RIGHT)

	session.powerup_type = "wasabi"
	session.collect_powerup()
	session.update_time(3.0)

	session.powerup_type = "masago"
	session.collect_powerup()

	assert_true(session.is_wasabi_active())
	assert_true(session.is_masago_active())
	assert_eq(session.wasabi_remaining, 2.0)
	assert_eq(session.masago_remaining, 8.0)

	session.update_time(2.0)
	assert_true(not session.is_wasabi_active())
	assert_true(session.is_masago_active())
	assert_eq(session.masago_remaining, 6.0)
	assert_eq(session.get_tick_seconds(), 0.1)

	session.update_time(6.0)
	assert_true(not session.is_wasabi_active())
	assert_true(not session.is_masago_active())
	assert_eq(session.masago_remaining, 0.0)
