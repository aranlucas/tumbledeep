extends SceneTree
## Rewrites table.png after a palette change: godot --headless --path game -s pixel/bake_table.gd
func _init() -> void:
	Palette.table().get_image().save_png("res://pixel/table.png"); quit()
