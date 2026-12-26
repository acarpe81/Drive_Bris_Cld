extends SceneTree
## Saves pictures of the street for checking by eye:
##   godot --path godot --script res://tools/shot.gd -- folder name,x,z,degrees[,lights][,unmarked][,getaway[:seconds]][,game:script][,clean][,chase[,tail]][,from:x:y:z:x:y:z][,walk:right:degrees:up][,look:left:up][,air:right:up:back][,by:right:up:ahead] ...
## `from` looks from one point to another instead of from behind the car. `walk` stands some metres to the right
## of the car, turned to the right by some degrees and looking up by some more, without the car.
## `look` turns the view round the car, as the mouse does, by some degrees to the left and some upwards.
## `getaway` has the player in the red car, with police after it, after some seconds of driving off (none if not given). With
## `tail`, a police car is right behind it.
## `chase` also brings the helicopter over the suspect; `air` looks at it from some metres to its right, above and
## behind it.
## `by` looks at the player's car from some metres to its right, above the road and ahead of it.
## `game:ambulance_game` has the player in the vehicle of a game with a script of that name, before its first call.
## `name,area,number,0` stands where a game starts in one of Areas.ALL. `clean` leaves out the words and the small
## map. The pictures in areas/, for the start menu, are made with both, 800 wide.
## Without a graphics card, use a small screen and FRAMES=8 for a quicker, rougher picture.

func _init() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	print("picture size ", root.size)
	var main: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	print("loaded at ", Time.get_ticks_msec() / 1000, " s")
	main.start_in(0)
	main.automatic = false
	main.set_detail(_setting("DETAIL", 0))
	main.car.player_drives = false
	_lighten(main, OS.get_environment("WITHOUT").split(","))
	var fov: float = main.camera.fov
	for shot in args.slice(1):
		var bits := shot.split(",")
		if bits[1] == "area":
			var spot := Areas.spot(main.street, int(bits[2]))
			bits[1] = str(spot.at.x)
			bits[2] = str(spot.at.y)
			bits[3] = str(rad_to_deg(spot.heading))
		var heading := deg_to_rad(float(bits[3]))
		var flee := -1.0
		var game := ""
		for bit in bits:
			if bit.begins_with("getaway"):
				flee = float(bit.get_slice(":", 1)) if ":" in bit else 0.0
			elif bit.begins_with("game:"):
				game = "res://scripts/%s.gd" % bit.get_slice(":", 1)
		main.play_as(flee >= 0)
		main.take_on(game)
		main.car.player_drives = false
		main.suspect_car.player_drives = false
		main.put_player(float(bits[1]), float(bits[2]), heading)
		main.car.use_car("unmarked" in bits)
		if game:
			main.mode.vehicle.player_drives = false
			main.mode.vehicle.lights_on = "lights" in bits
		elif flee < 0:
			main.car.lights_on = "lights" in bits
			main.car.show()
		main.get_node("Screen").show()
		main.camera.fov = fov
		if "chase" in bits:
			main.chase.start(main.car.handling)
		# Let the traffic settle, then hold everything still.
		main.set_physics_process(false)
		main.set_process(true)
		for i in 600:
			main._physics_process(1.0 / 120)
		if game: # take back a call that has come in
			main.mode.begin()
			main.mode.vehicle.lights_on = "lights" in bits
		if flee >= 0:
			main.put_player(float(bits[1]), float(bits[2]), heading)
			main.new_chase()
			for i in int(flee * 120):
				var short: float = 13 - main.chase.suspect.speed
				main.suspect_car.pedals = {"throttle": clampf(short, 0, 1), "brake": 0.0, "steer": clampf(angle_difference(main.chase.suspect.heading, heading) * 3, -1, 1), "handbrake": false}
				main._physics_process(1.0 / 120)
			main.yaw = main.chase.suspect.heading
			if "tail" in bits:
				var me: Suspect = main.chase.suspect
				var after := me.pos - CarState.facing(me.heading) * 9
				main.car.put_at(after.x, after.y, me.heading, me.y)
				main._physics_process(1.0 / 120)
		if "tail" in bits and flee < 0:
			var suspect: Suspect = main.chase.suspect
			var behind := suspect.pos - CarState.facing(suspect.heading) * 9
			main.car.put_at(behind.x, behind.y, suspect.heading)
			main.yaw = suspect.heading
			main._physics_process(1.0 / 120)
		if "chase" in bits:
			var place := Vector3(main.chase.suspect.pos.x, main.chase.suspect.y, main.chase.suspect.pos.y)
			main.chase.elapsed = Helicopter.SETS_OFF_AFTER
			for i in 1500:
				main.helicopter.update(1.0 / 60, main.chase, place, main.car.position)
		main.get_node("Screen/Keys").visible = false
		if "clean" in bits:
			main.get_node("Screen").hide()
		for bit in bits:
			if bit.begins_with("look:"):
				var n := bit.split(":")
				main.look.turn = deg_to_rad(float(n[1]))
				main.look.lift = -deg_to_rad(float(n[2]))
			elif bit.begins_with("from:"):
				var n := bit.split(":")
				await process_frame
				main.set_process(false)
				main.camera.look_at_from_position(Vector3(float(n[1]), float(n[2]), float(n[3])), Vector3(float(n[4]), float(n[5]), float(n[6])))
			elif bit.begins_with("air:"):
				var n := bit.split(":")
				await process_frame
				main.set_process(false)
				var middle: Vector3 = main.helicopter.position + Vector3(0, 1.6, 0)
				main.camera.look_at_from_position(middle + main.helicopter.body.basis * Vector3(float(n[1]), float(n[2]), float(n[3])), middle)
			elif bit.begins_with("by:"):
				var n := bit.split(":")
				await process_frame
				main.set_process(false)
				var mine: Node3D = main.my_car()
				var eye: Vector3 = mine.position + mine.basis * Vector3(float(n[1]), 0, -float(n[3]))
				eye.y = Terrain.surface(Vector2(eye.x, eye.z), mine.position.y) + float(n[2])
				main.camera.look_at_from_position(eye, mine.position + Vector3(0, 0.75, 0))
				main.camera.fov = 40
			elif bit.begins_with("walk:"):
				var n := bit.split(":")
				await process_frame
				main.set_process(false)
				var ahead := CarState.facing(heading)
				var stand: Vector2 = main.my_car().handling.pos + Vector2(-ahead.y, ahead.x) * float(n[1])
				var eye := Vector3(stand.x, Terrain.surface(stand, main.car.position.y) + 1.7, stand.y)
				var way := Vector3(ahead.x, 0, ahead.y).rotated(Vector3.UP, -deg_to_rad(float(n[2])))
				main.camera.look_at_from_position(eye, eye + way + Vector3.UP * tan(deg_to_rad(float(n[3]))))
				main.camera.fov = 65
				main.car.hide()
				main.get_node("Screen").hide()
		# Hold the flashing lights still, so that every picture shows the same moment.
		for police: PoliceCar in [main.car] + main.pursuit.cars():
			police.set_process(false)
			police.flash(0.1 + police.beat)
		if game:
			main.mode.vehicle.set_process(false)
			main.mode.vehicle.flash(0.1)
		# Lighting settles over a number of frames.
		for i in _setting("FRAMES", 40):
			await process_frame
			if OS.has_environment("TIMES"):
				print("frame ", i, " at ", Time.get_ticks_msec() / 1000, " s")
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [args[0], bits[0]])
		print(bits[0], " saved, ", Engine.get_frames_drawn(), " frames, ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " draw calls, ", Time.get_ticks_msec() / 1000, " s")
	quit()


func _setting(name: String, otherwise: int) -> int:
	return int(OS.get_environment(name)) if OS.has_environment(name) else otherwise


## Leaves out costly parts, to see what each one adds.
func _lighten(main: Node3D, without: PackedStringArray) -> void:
	for folder in ["Trees", "Lamps", "Ground", "Buildings"]:
		if folder.to_lower() in without:
			main.get_node("Street/" + folder).free()
	if "lawn" in without:
		main.lawn.hide()
	if "sharpening" in without:
		root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		root.scaling_3d_scale = 1.0
	if "shadows" in without:
		RenderingServer.viewport_set_positional_shadow_atlas_size(root.get_viewport_rid(), 2048)
		RenderingServer.directional_shadow_atlas_set_size(1024, true)
		for light: Light3D in main.find_children("*", "Light3D", true, false):
			light.distance_fade_shadow = 20
	if "corners" in without:
		main.environment.ssao_enabled = false
	if "reflections" in without:
		main.environment.ssr_enabled = false
