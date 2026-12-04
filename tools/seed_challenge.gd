extends SceneTree


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var result := {}
	if args.size() == 2 and args[0] == "preview":
		result = SeedChallengeCode.preview(args[1])
	elif args.size() in [3, 4] and args[0] == "export":
		result = _export(args)
	else:
		result = {"error": "Usage: export <signed seed> <normal|hard> [member1,member2] or preview <code>"}
	if result.has("error"):
		printerr(result.error)
		quit(2)
		return
	if result.has("code"):
		print(result.code)
	else:
		print(JSON.stringify(result.preview))
	quit()


func _export(args: PackedStringArray) -> Dictionary:
	var seed := args[1]
	if not seed.is_valid_int() or str(int(seed)) != seed or args[2] not in ["normal", "hard"]:
		return {"error": "种子或难度无效。"}
	var party: Array
	if args.size() == 4:
		party = Array(args[3].split(","))
	else:
		var squads := SquadLoadoutStore.read_state()
		if squads.is_empty(): return {"error": SquadLoadoutStore.last_error}
		party = squads.teams[int(squads.active_team)].members
	return SeedChallengeCode.export_opening(int(seed), args[2] == "hard", party, FragmentStore.load_store())
