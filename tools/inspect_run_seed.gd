extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or not args[0].is_valid_int() or str(int(args[0])) != args[0]:
		push_error("Usage: --script res://tools/inspect_run_seed.gd -- <signed integer seed> [spring|summer|autumn|winter]")
		quit(2)
		return
	var region := StringName(args[1]) if args.size() == 2 else RealmContent.SPRING
	if not RealmContent.is_implemented(region):
		push_error("Unknown map region: " + String(region))
		quit(2)
		return
	var run := SpringRun.begin(int(args[0]), false, region)
	if run == null or run.map == null:
		quit(1)
		return
	var nodes: Array[Dictionary] = []
	for node in run.map.all_nodes():
		nodes.append({
			"id": String(node.id), "layer": node.layer,
			"kind": SpringPlace.Kind.keys()[node.kind], "content": String(node.payload),
			"next": PackedStringArray(run.map.next_of(node.id)),
		})
	print(JSON.stringify({
		"seed": args[0], "region": String(region), "nodes": nodes,
		"graph_version": SpringMapGenerator.GRAPH_VERSION,
		"content_version": SpringMapContent.CONTENT_VERSION,
	}))
	quit()
