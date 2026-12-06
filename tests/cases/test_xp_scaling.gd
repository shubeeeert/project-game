extends "res://tests/framework/test_case.gd"

## Опыт от сложности: за каждые 0.1 сложности награда растёт на 10%.
## Множитель линейный: 1 + difficulty (0.1 → 1.1, 1.0 → 2.0).

const XPComponentScript = preload("res://scripts/xp_component.gd")

func run() -> void:
	_test_multiplier()
	_test_scaled_reward()
	_test_default_progression()

func _test_multiplier() -> void:
	assert_true(is_equal_approx(XPComponentScript.xp_multiplier_for(0.0), 1.0),
		"zero difficulty must keep the base XP multiplier")
	assert_true(is_equal_approx(XPComponentScript.xp_multiplier_for(0.1), 1.1),
		"0.1 difficulty must add 10% XP")
	assert_true(is_equal_approx(XPComponentScript.xp_multiplier_for(0.2), 1.2),
		"0.2 difficulty must add 20% XP")
	assert_true(is_equal_approx(XPComponentScript.xp_multiplier_for(0.5), 1.5),
		"0.5 difficulty must add 50% XP")
	assert_true(is_equal_approx(XPComponentScript.xp_multiplier_for(1.0), 2.0),
		"1.0 difficulty must double XP")
	assert_true(is_equal_approx(XPComponentScript.xp_multiplier_for(5.0), 6.0),
		"5.0 difficulty must give a sixfold XP multiplier")
	assert_true(is_equal_approx(XPComponentScript.xp_multiplier_for(-3.0), 1.0),
		"negative difficulty must not reduce XP")

func _test_scaled_reward() -> void:
	assert_true(is_equal_approx(XPComponentScript.scaled_xp_for(1.0, 0.1), 1.1),
		"base 1 XP must become 1.1 at difficulty 0.1")
	assert_true(is_equal_approx(XPComponentScript.scaled_xp_for(3.0, 0.1), 3.3),
		"base 3 XP must become 3.3 at difficulty 0.1")
	assert_true(is_equal_approx(XPComponentScript.scaled_xp_for(10.0, 1.0), 20.0),
		"base 10 XP must become 20 at difficulty 1.0")
	assert_true(is_zero_approx(XPComponentScript.scaled_xp_for(0.0, 5.0)),
		"zero base XP must stay zero")
	assert_true(is_zero_approx(XPComponentScript.scaled_xp_for(-10.0, 5.0)),
		"negative base XP must not become a reward")

func _test_default_progression() -> void:
	var xp = XPComponentScript.new()
	assert_eq(int(xp.xp_per_enemy), 1, "an enemy must give 1 base XP")
	assert_eq(int(xp.base_xp_to_level), 5, "level 2 must require 5 base XP")
	assert_eq(int(xp.get_xp_to_next_level()), 5, "level 2 threshold must start at 5")
	assert_true(is_zero_approx(float(xp.current_xp)), "XP must start at zero")
	xp.free()
