extends "res://tests/framework/test_case.gd"

const SEED := 9223372036854775807
const PARTY := ["sakura", "sevrin"]


func _run() -> void:
	var store := FragmentStore.new()
	store.modules.append(FragmentCatalog.module_from_recipe("large", ["health", "defense"], "local_profile_fragment"))
	store.equipped_by_character["sakura"] = ["", "local_profile_fragment"]
	var exported := SeedChallengeCode.export_opening(SEED, true, PARTY, store)
	_check(exported.has("code"), "an installed build can be turned into a challenge code")
	if not exported.has("code"): return
	_check(SeedChallengeCode.export_opening(SEED, true, PARTY, store) == exported,
		"exporting the same opening yields the same portable code")
	var decoded := SeedChallengeCode.preview(exported.code)
	_check(decoded.get("preview") == exported.preview, "import reconstructs the exact opening snapshot")
	var opening: Dictionary = decoded.get("preview", {})
	if opening.is_empty(): return
	_check(opening.get("seed") == "9223372036854775807" and opening.get("hard_mode"),
		"signed 64-bit seed and hard mode are preserved without JSON rounding")
	var direct := SpringRun.begin(SEED, true)
	_check(opening.get("nodes") == SeedChallengeCode.map_nodes(direct.map),
		"challenge nodes, slots and edges come from the live map generator")
	_check(opening.party[0].character == "sakura" and opening.party[1].character == "sevrin"
		and opening.party[0].fragment_bonuses.health == store.total_bonus("sakura", "health")
		and opening.party[0].fragment_bonuses.defense == store.total_bonus("sakura", "defense"),
		"party order and the large module's main and sub bonuses survive import")
	var document := _decode_fixture(exported.code)
	_check(not JSON.stringify(document).contains("local_profile_fragment")
		and document.fragments.sakura[0].stats == ["health", "defense"]
		and opening.party[0].fragments == document.fragments.sakura,
		"the portable recipe contains the stats without local instance IDs")
	var minimum := SeedChallengeCode.export_opening(-9223372036854775807 - 1, false, PARTY, store)
	_check(SeedChallengeCode.preview(minimum.get("code", "")).get("preview", {}).get("seed") == "-9223372036854775808",
		"minimum signed seed survives production export and import")

	_check(SeedChallengeCode.export_opening(0, false, ["sakura", "sakura"], store).has("error"),
		"duplicate party members are rejected")
	_check(SeedChallengeCode.preview("ECHO1.!").has("error"), "invalid pasted characters report a readable error")
	var changed := document.duplicate(true)
	changed.seed = "9223372036854775808"
	_check(SeedChallengeCode.preview(_encode_fixture(changed)).get("error", "").contains("种子"),
		"the importer rejects a seed outside the supported integer range")
	changed.seed = "20261204"
	_check(SeedChallengeCode.preview(_encode_fixture(changed)).get("error", "").contains("开局条件"),
		"a changed opening is detected even with a valid seed and current version")
	changed = document.duplicate(true)
	changed.content_version += 1
	_check(SeedChallengeCode.preview(_encode_fixture(changed)).get("error", "").contains("版本"),
		"a code from a different content version reports incompatibility")
	changed = document.duplicate(true)
	changed.party[0] = "unknown_character"
	_check(SeedChallengeCode.preview(_encode_fixture(changed)).get("error", "").contains("队伍"),
		"the importer validates character references against the current catalogue")
	changed = document.duplicate(true)
	changed.fragments.sakura[0].stats[0] = "impossible_stat"
	_check(SeedChallengeCode.preview(_encode_fixture(changed)).get("error", "").contains("残片"),
		"unknown fragment stats fail before the fingerprint check")
	changed.fragments.sakura[0].stats[0] = "health"
	for index in range(4): changed.fragments.sakura.append(changed.fragments.sakura[0].duplicate(true))
	_check(SeedChallengeCode.preview(_encode_fixture(changed)).get("error", "").contains("残片"),
		"the importer enforces the normal equipment capacity even for well-formed recipes")
	_check(store.equipped_ids("sakura") == ["local_profile_fragment"] and store.revision == 0,
		"sharing and previewing leave the local build untouched")


func _decode_fixture(code: String) -> Dictionary:
	var payload := code.trim_prefix(SeedChallengeCode.PREFIX).replace("-", "+").replace("_", "/")
	payload += "=".repeat((4 - payload.length() % 4) % 4)
	return JSON.parse_string(Marshalls.base64_to_utf8(payload))


func _encode_fixture(document: Dictionary) -> String:
	var payload := Marshalls.utf8_to_base64(JSON.stringify(document)).replace("+", "-").replace("/", "_").rstrip("=")
	return SeedChallengeCode.PREFIX + payload
