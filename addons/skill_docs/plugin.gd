@tool
extends EditorPlugin

## Держит «способности.txt» в актуальном состоянии. Файловая система редактора
## сообщает об изменении скриптов, после чего справочник перегенерируется из
## SkillLibrary.ALL. Если содержимое не изменилось, файл не перезаписывается.

const SkillLibraryScript = preload("res://scripts/skill_library.gd")

var _filesystem: EditorFileSystem = null


func _enter_tree() -> void:
	_filesystem = EditorInterface.get_resource_filesystem()
	if _filesystem != null and not _filesystem.filesystem_changed.is_connected(_refresh):
		_filesystem.filesystem_changed.connect(_refresh)
	call_deferred("_refresh")


func _exit_tree() -> void:
	if _filesystem != null and _filesystem.filesystem_changed.is_connected(_refresh):
		_filesystem.filesystem_changed.disconnect(_refresh)
	_filesystem = null


func _refresh() -> void:
	SkillLibraryScript.write_reference()
