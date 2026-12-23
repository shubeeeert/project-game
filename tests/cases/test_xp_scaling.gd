extends "res://tests/framework/test_case.gd"

const X = preload("res://scripts/xp_component.gd")

func run() -> void:
	assert_eq(X.xp_multiplier_for(-1.0), 1.0, "negative difficulty")
	assert_true(is_equal_approx(X.scaled_xp_for(2, 4), 4.6), "square root scaling")
	assert_eq(X.scaled_xp_for(-5, 1), 0.0, "negative reward")
	assert_eq(X.enemy_base("res://scenes/enemies/FastEnemy.tscn", false, true), 1.2, "fast")
	assert_eq(X.enemy_base("EliteEnemy", true, true), 0.0, "summoned")
	assert_eq(X.enemy_base("Boss3", false, true), 31.25, "flawless boss")
	assert_eq(X.clear_base(true, true), 7.0, "combined bonuses")
	assert_eq(X.clear_base(false, false), 2.0, "clear")
	var xp := X.new()
	xp.add_xp(5, true)
	assert_eq(xp.current_level, 2, "rare chest")
	assert_eq(xp.get_xp_to_next_level(), 12, "second threshold")
	xp.add_xp(33.25, true)
	assert_eq(xp.current_level, 4, "multiple levels")
	assert_true(is_equal_approx(xp.current_xp, 1.25), "fractional remainder")
	xp.free()

