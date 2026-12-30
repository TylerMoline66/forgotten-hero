extends SceneTree
## Turns the maps from build_valley_maps.py into Terrain3D data and the
## valley scene. Run from the project folder:
##   godot --headless --path . -s tools/valley/import_valley.gd -- /tmp/valley
##
## Writes:
##   terrain/valley/            Terrain3D region files (sculpt these in the editor)
##   terrain/valley_layout.json the stream's centre line and landmark spots
##   scenes/valley_terrain.tscn the Terrain3D node, painted material, collision
##
## Re-running it replaces any hand sculpting in terrain/valley, so once Tyler
## starts sculpting in the editor, don't run it again.

const SIZE := 1024
const ORIGIN := Vector3(-512, 0, -512)
const DATA_DIR := "res://terrain/valley"
# The rocky field behind the kids' house is its own shapeable earth
# (earth_patch.gd / voxel_field.gd), so the terrain has a hole there.
const FIELD_CENTER := Vector3(-8, 0, -16)
const FIELD_SIZE := Vector2(14, 10)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var src: String = args[0] if args.size() > 0 else "/tmp/valley"

	var hbytes := FileAccess.get_file_as_bytes(src + "/height.r32")
	assert(hbytes.size() == SIZE * SIZE * 4, "height.r32 is the wrong size")
	var height := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, hbytes)
	var color := Image.load_from_file(src + "/color.png")
	color.convert(Image.FORMAT_RGB8)

	var terrain: Node3D = ClassDB.instantiate("Terrain3D")
	terrain.name = "Terrain3D"
	terrain.set("region_size", 256)
	terrain.set("vertex_spacing", 1.0)
	var mat: Resource = ClassDB.instantiate("Terrain3DMaterial")
	mat.set("shader_override_enabled", true)
	mat.set("shader_override", load("res://scripts/painted_terrain.gdshader"))
	mat.set("world_background", 0)  # nothing outside the map; the ring of mountains hides the edge
	terrain.set("material", mat)
	# One plain base texture. The painted shader doesn't sample it, but with no
	# textures at all Terrain3D draws its checkerboard over any shader.
	var assets: Resource = ClassDB.instantiate("Terrain3DAssets")
	var base: Resource = ClassDB.instantiate("Terrain3DTextureAsset")
	base.set("name", "Painted (shader)")
	base.set("albedo_texture", _flat_texture(Color(1, 1, 1, 0)))
	base.set("normal_texture", _flat_texture(Color(0.5, 0.5, 1.0, 1.0)))
	assets.call("set_texture_asset", 0, base)
	terrain.set("assets", assets)
	root.add_child(terrain)
	await process_frame

	var data: Object = terrain.get("data")
	data.call("import_images", [height, null, color], ORIGIN, 0.0, 1.0)

	var x0 := int(FIELD_CENTER.x - FIELD_SIZE.x * 0.5)
	var x1 := int(FIELD_CENTER.x + FIELD_SIZE.x * 0.5)
	var z0 := int(FIELD_CENTER.z - FIELD_SIZE.y * 0.5)
	var z1 := int(FIELD_CENTER.z + FIELD_SIZE.y * 0.5)
	for x in range(x0, x1):
		for z in range(z0, z1):
			data.call("set_control_hole", Vector3(x + 0.5, 0, z + 0.5), true)
	data.call("update_maps")

	# Start from an empty folder (old region files would be loaded on top)
	var abs_dir := ProjectSettings.globalize_path(DATA_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	for f in DirAccess.get_files_at(abs_dir):
		DirAccess.remove_absolute(abs_dir.path_join(f))
	terrain.set("data_directory", DATA_DIR)
	data.call("save_directory", DATA_DIR)

	# Collision: built around the player as they move (cheap on an 8 GB Mac),
	# wide enough that thrown stones still land on real ground.
	terrain.set("collision_mode", 1)  # Dynamic / Game
	terrain.set("collision_radius", 96)
	terrain.set("collision_layer", 1)
	terrain.set("collision_mask", 1)
	terrain.set("cast_shadows", 1)
	terrain.set("free_editor_textures", false)

	var scene := PackedScene.new()
	scene.pack(terrain)
	var err := ResourceSaver.save(scene, "res://scenes/valley_terrain.tscn")
	print("scene saved: ", err)
	# Terrain3D turns on its checkerboard debug view when there are no texture
	# assets; our shader paints the land itself, so switch it off.
	var tscn := FileAccess.get_file_as_string("res://scenes/valley_terrain.tscn")
	tscn = tscn.replace("show_checkered = true", "show_checkered = false")
	var tf := FileAccess.open("res://scenes/valley_terrain.tscn", FileAccess.WRITE)
	tf.store_string(tscn)
	tf.close()

	var layout := FileAccess.get_file_as_string(src + "/valley.json")
	var f := FileAccess.open("res://terrain/valley_layout.json", FileAccess.WRITE)
	f.store_string(layout)
	f.close()
	print("height at village: ", data.call("get_height", Vector3(0, 0, 0)), "  overlook: ", data.call("get_height", Vector3(48, 0, 168)))
	quit()


func _flat_texture(c: Color) -> ImageTexture:
	var img := Image.create(16, 16, true, Image.FORMAT_RGBA8)
	img.fill(c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
