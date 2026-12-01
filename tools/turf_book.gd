## Writes the base pack's tables into the rulebook's appendix (docs/turf_rules.md):
##   godot --headless -s res://tools/turf_book.gd
extends SceneTree

func _init() -> void:
	var path := ProjectSettings.globalize_path(TurfBook.BOOK)
	var text := FileAccess.get_file_as_string(path)
	var out := TurfBook.with_tables(text)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(out)
	f.close()
	print("wrote the appendix (%d characters)" % TurfBook.tables().length())
	quit(0)
