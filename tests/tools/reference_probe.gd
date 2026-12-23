extends SceneTree

func _initialize() -> void:
	var expected := SkillLibrary.reference_text()
	var actual := FileAccess.get_file_as_string(SkillLibrary.REFERENCE_PATH)
	print("expected_len=", expected.length(), " actual_len=", actual.length())
	print("equal=", expected == actual)
	print("expected_head=", expected.substr(0, 180).c_escape())
	print("actual_head=", actual.substr(0, 180).c_escape())
	quit(0)
