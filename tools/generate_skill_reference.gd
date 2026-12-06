extends SceneTree

## Пересобирает «способности.txt» из SkillLibrary.ALL.
## Запуск: godot --headless --path . --script res://tools/generate_skill_reference.gd

const SkillLibraryScript = preload("res://scripts/skill_library.gd")


func _initialize() -> void:
	var changed := SkillLibraryScript.write_reference()
	print("Skill reference %s: %s" % [
		"updated" if changed else "already current",
		SkillLibraryScript.REFERENCE_PATH,
	])
	quit(0)
