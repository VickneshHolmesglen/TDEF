extends SceneTree

## Renders the campaign map's medallions: each map's boss before a wash of its own land.
## Run after a boss model or the painted map changes (opens a window for a few seconds):
##   Godot --path . --audio-driver Dummy --script tools/asset-pipeline/campaign_medallions.gd
## then let the editor import the files.

const OUT: String = "res://assets/art/campaign_map/medallion_%s.png"
const SIZE: int = 192
const RENDER: int = 768
## Part of the painting's width behind the figure.
const LAND_SHARE: float = 0.2


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var land: Image = (load("res://assets/art/campaign_map/campaign_map.png") as Texture2D).get_image()
	if land.is_compressed():
		land.decompress()
	land.convert(Image.FORMAT_RGBA8)
	var registry: Node = root.get_node("/root/GGameDataRegistry")
	var catalog: Resource = load("res://assets/data/bounties/bounty_catalog.tres")
	for bounty: Resource in catalog.bounties:
		if bounty.group != 1:  # WANTED: one notice per map, for its boss
			continue
		var view: SubViewport = load("res://src/presentation/unit3d/unit_viewport_3d.gd").new()
		view.size = Vector2i(RENDER, RENDER)
		view.msaa_3d = Viewport.MSAA_4X
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		view.frame_margin = 1.05
		root.add_child(view)
		view.show_model(bounty.monster_ids[0])
		view.turntable.rotation.y = deg_to_rad(24.0)
		for i: int in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var figure: Image = view.get_texture().get_image()
		view.queue_free()
		figure.convert(Image.FORMAT_RGBA8)
		_compose(figure, land, registry.get_mission_entry(bounty.from_map).map_position).save_png(OUT % bounty.from_map)
		print("medallion ", bounty.from_map)
	quit()


## The figure's upper part, as large as the disc allows, over the blurred land.
func _compose(figure: Image, land: Image, at: Vector2) -> Image:
	var used: Rect2i = figure.get_used_rect()
	var side: int = int(maxf(minf(used.size.x, used.size.y * 1.0), maxf(used.size.x, used.size.y) * 0.72) * 1.16)
	var from := Vector2i(used.get_center().x - side / 2, used.position.y - int(side * 0.1))
	var cut: Image = Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	cut.blit_rect(figure, Rect2i(from, Vector2i(side, side)), Vector2i(maxi(0, -from.x), maxi(0, -from.y)))
	cut.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	var span: int = int(land.get_width() * LAND_SHARE)
	var corner: Vector2i = (Vector2i(at * Vector2(land.get_size())) - Vector2i.ONE * (span / 2)).clamp(Vector2i.ZERO, land.get_size() - Vector2i.ONE * span)
	var disc: Image = land.get_region(Rect2i(corner, Vector2i.ONE * span))
	disc.resize(10, 10, Image.INTERPOLATE_LANCZOS)
	disc.resize(SIZE, SIZE, Image.INTERPOLATE_CUBIC)
	disc.adjust_bcs(0.72, 1.0, 1.1)
	disc.blend_rect(cut, Rect2i(0, 0, SIZE, SIZE), Vector2i.ZERO)
	var middle: float = SIZE * 0.5
	for y: int in SIZE:
		for x: int in SIZE:
			var color: Color = disc.get_pixel(x, y)
			color.a = clampf(middle - Vector2(x + 0.5 - middle, y + 0.5 - middle).length(), 0.0, 1.0)
			disc.set_pixel(x, y, color)
	return disc
