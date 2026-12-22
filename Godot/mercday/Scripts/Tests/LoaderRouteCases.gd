class_name LoaderRouteCases extends RefCounted

#The plain launch route through the loading screen: from a running scene the loader builds the title menu, which is
#current, shown and running when the overlay ends, while every frame holds a current scene and none after the end is long.

static func title_route(res: Dictionary) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var request: Dictionary = GameSession.take()
	var keep_source: Callable = SaveIndex.source
	var keep_enabled: bool = SaveGame.enabled
	SaveIndex.source = TitleMenuTests.save_rows(false)
	SaveKit.scratch_root()
	var need: Dictionary = LaunchCouplingTests.map_rows()
	need[String(TitleMenu.ROW_SAVES)] = true
	var scene: Node = tree.current_scene
	var old: Control = Control.new()
	tree.root.add_child(old)
	tree.current_scene = old
	var screen: LoadingScreen = LoadingScreen.open(tree, LaunchRoute.TITLE_SCENE)
	var open_null: bool = tree.current_scene == null
	var watch: LoaderWatch = null if screen == null else LoaderWatch.attach(screen)
	if watch != null:
		await watch.wait(TitleMenuTests.LOAD_WAIT_S)
	var built: Node = tree.current_scene
	var title: TitleMenu = built as TitleMenu
	var tag: String = "the title route"
	TestFixtures.check(res, "%s: the overlay opens and ends" % tag, watch != null and watch.ended and watch.done
		and not LoadingScreen.busy())
	if watch != null:
		TestFixtures.check(res, "%s: every frame from open to the frames after the end has a current scene" % tag,
			not open_null and watch.null_frames() == 0, "%d empty of %d" % [watch.null_frames(), watch.frame_null.size()])
		watch.check_rows(res, tag, need)
		TestFixtures.check(res, "%s: the title is the current scene, visible and running, and was shown at the settle step"
			% tag, title != null and title.visible and title.is_processing() and watch.shown_at_settle(),
			"%s visible %s running %s shown at settle %s" % [tree.current_scene, title != null and title.visible,
			title != null and title.is_processing(), watch.shown_at_settle()])
		watch.check_shown(res, tag)
		TestFixtures.check(res, "%s: the ended frame and the frames after it stay under %.0f ms" % [tag,
			LoaderWatch.GAP_LIMIT_MS], watch.done and watch.after_gap_ms() < LoaderWatch.GAP_LIMIT_MS,
			"longest %.1f ms" % watch.after_gap_ms())
		watch.check_bar(res, tag)
	if built != null and built != scene:
		built.queue_free()
	if is_instance_valid(old):
		old.queue_free()
	tree.current_scene = scene
	await tree.process_frame
	await tree.process_frame
	SaveKit.clear_scratch()
	SaveIndex.source = keep_source
	SaveGame.enabled = keep_enabled
	GameSession.take()
	if request["mode"] == &"new":
		GameSession.request_new()
	elif request["mode"] == &"load":
		GameSession.request_load(str(request["slot"]))
