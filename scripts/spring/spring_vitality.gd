class_name SpringVitality
extends RefCounted


static func unscaled_maximum(run) -> int:
	var carried: int = run.carry_max_health
	var row: Dictionary = run.party_vitals.get(run.hero_character_id, {})
	# #120/#121 snapshots can have a scaled carry alongside a known raw base.
	# Only that explicit provenance permits normalization; never guess an old
	# authored/equipment cap from the currently installed module percentage.
	if int(row.get("base_max_health", 0)) > 0 and carried == int(row.get("max_health", -1)):
		carried = int(row.base_max_health)
	return maxi(1, maxi(run.hero_base_max_health + run.bonus_max_health + run.stat_bonus("max_health"), carried))


static func effective_maximum(run) -> int:
	var core := unscaled_maximum(run)
	var row: Dictionary = run.party_vitals.get(run.hero_character_id, {})
	# No snapshot row means the run has not met its first battle yet, so nothing
	# has recorded a base: the equipped modules still scale the visible ceiling.
	if row.is_empty(): return _scaled(run, core)
	if int(row.get("base_max_health", 0)) <= 0: return core
	if int(row.base_max_health) == core: return maxi(1, int(row.max_health))
	return _scaled(run, core)


static func _scaled(run, core: int) -> int:
	return FragmentStore.health_max(run.hero_character_id, core)


## CONTRACT: _test_fragment_vitality_full_flow
static func sync(run, allow_revive: bool = false) -> void:
	# A brand-new run has no snapshot row until its first battle. Refresh the
	# cached ceiling (keeping the wounded ratio) instead of leaving the map on
	# the unscaled base while the battle layer already applies the modules.
	if not run.party_vitals.has(run.hero_character_id):
		var fresh_core := unscaled_maximum(run)
		var fresh_max := _scaled(run, fresh_core)
		var previous_fresh: int = maxi(1, run.hero_max_health)
		# No snapshot means no recorded base. A cached ceiling still equal to the
		# core has never had the modules applied, so their share follows the same
		# "full stays full" rule the battle layer uses. Any other ceiling means a
		# map effect already moved the core; keep health and only raise the cap.
		if previous_fresh == fresh_core and fresh_max != previous_fresh:
			run.hero_health = roundi(float(run.hero_health) * float(fresh_max) / float(previous_fresh))
		run.hero_max_health = fresh_max
		run.hero_health = clampi(run.hero_health, 0, fresh_max)
		return
	var row: Dictionary = run.party_vitals[run.hero_character_id]
	if int(row.get("base_max_health", 0)) > 0 and run.carry_max_health == int(row.get("max_health", -1)):
		run.carry_max_health = int(row.base_max_health)
	var core := unscaled_maximum(run)
	var scaled := _scaled(run, core)
	# A row without a recorded base is ambiguous: it is either a pre-module
	# snapshot (max == core) or a legacy snapshot that already contains the
	# bonus (carry carries the scaled value). Only the first may be scaled again.
	var has_base: bool = int(row.get("base_max_health", 0)) > 0
	var legacy_scaled: bool = not has_base and run.carry_max_health > 0
	var maximum := core
	if has_base:
		maximum = scaled
	elif legacy_scaled:
		maximum = int(row.get("max_health", core))
	elif int(row.get("max_health", core)) == core:
		maximum = scaled
	elif int(row.get("max_health", core)) > core:
		# Old scaled snapshot without carry metadata: keep the cap and record
		# the core it was derived from, so later syncs stay at the same value.
		maximum = int(row.max_health)
	var previous := maxi(1, int(row.get("max_health", core)))
	var previous_base := int(row.get("base_max_health", core))
	# A module-only change preserves the wounded ratio. Map max-health effects
	# already apply their own explicit heal and must not receive another one.
	if maximum != previous and previous_base == core:
		run.hero_health = roundi(float(run.hero_health) * float(maximum) / float(previous))
	if not legacy_scaled:
		row["base_max_health"] = core
	row["max_health"] = maximum
	run.hero_max_health = maximum
	if int(row.get("health", 0)) > 0 or allow_revive:
		run.hero_health = clampi(run.hero_health, 0, maximum)
		row["health"] = run.hero_health
	else:
		run.hero_health = 0


static func change_bonus(run, amount: int) -> void:
	if amount == 0: return
	sync(run)
	var row: Dictionary = run.party_vitals.get(run.hero_character_id, {})
	# A legacy snapshot with a scaled carry but no recorded base would otherwise
	# treat the new bonus as "already included" and swallow it. Derive the base
	# from the current module percentage once, then let the normal path scale it.
	if not row.is_empty() and int(row.get("base_max_health", 0)) <= 0 and run.carry_max_health > 0:
		var pct := 0.0
		var store = FragmentStore.load_store()
		if store != null: pct = store.total_bonus(run.hero_character_id, "health")
		var derived: int = run.carry_max_health
		# Only a carry equal to the displayed cap is the scaled value; a carry
		# below it is already the raw base and must not be divided again.
		if derived == int(row.get("max_health", derived)):
			derived = maxi(1, roundi(float(derived) / (1.0 + pct / 100.0)))
		row["base_max_health"] = derived
		run.carry_max_health = derived
	run.bonus_max_health = maxi(0, run.bonus_max_health + amount)
	if amount > 0: run.hero_health += amount
	run.hero_health = clampi(run.hero_health, 1 if run.hero_health > 0 else 0, effective_maximum(run))
	sync(run)


## Whether anything in the party is hurt. A reserve at 40% still needs the shop's
## rest service, and the lead alone being full must not hide that.
static func any_wounded(run) -> bool:
	if run.hero_health < run.effective_max_health():
		return true
	for cid in run.party_vitals:
		if str(cid) == run.hero_character_id:
			continue
		var row: Dictionary = run.party_vitals[cid]
		var hp: int = int(row.get("health", 0))
		var cap: int = int(row.get("max_health", 0))
		if hp > 0 and hp < cap:
			return true
	return false


## Heals everyone who is not the lead, by a flat amount or by a fraction of each
## one's own maximum. Returns the total actually restored. Retired members
## (`health == 0`) stay retired - a rest must not undo a defeat.
static func heal_reserves(run, amount: int, fraction: float = -1.0) -> int:
	var total := 0
	for cid in run.party_vitals:
		if str(cid) == run.hero_character_id:
			continue
		var row: Dictionary = run.party_vitals[cid]
		var hp: int = int(row.get("health", 0))
		var cap: int = int(row.get("max_health", 0))
		if hp <= 0 or hp >= cap:
			continue
		var delta: int = int(round(float(cap) * fraction)) if fraction > 0.0 else amount
		var after: int = mini(cap, hp + maxi(0, delta))
		if after > hp:
			row["health"] = after
			total += after - hp
	return total


## Everyone this run has ever fielded, from every place the roster is recorded.
## The shop and the reward roll filter against it, so a member who joined
## mid-run still counts.
static func active_roster(run) -> Array[String]:
	var ids: Array[String] = []
	for cid in run.party_character_ids:
		var sid := str(cid)
		if not sid.is_empty() and not ids.has(sid):
			ids.append(sid)
	for cid in run.party_vitals:
		var sid := str(cid)
		if not sid.is_empty() and not ids.has(sid):
			ids.append(sid)
	var loadouts: Dictionary = run.battle_carry.get("party_loadouts", {})
	for cid in loadouts:
		var sid := str(cid)
		if not sid.is_empty() and not ids.has(sid):
			ids.append(sid)
	if not run.hero_character_id.is_empty() and not ids.has(run.hero_character_id):
		ids.append(run.hero_character_id)
	return ids


## Team-wide percentage recovery with a per-member ceiling. Retired reserves stay
## retired, and each member's own maximum health determines the amount.
static func heal_team_fraction_capped(run, fraction: float, per_member_cap: int) -> int:
	if fraction <= 0.0 or per_member_cap <= 0:
		return 0
	run.sync_lead_vitals()
	var total_healed: int = 0
	var lead_amount: int = mini(per_member_cap, roundi(float(run.effective_max_health()) * fraction))
	if run.hero_health > 0:
		total_healed += run.heal_hero(lead_amount)
	for cid in run.party_vitals:
		if str(cid) == run.hero_character_id:
			continue
		var row: Dictionary = run.party_vitals[cid]
		var hp: int = int(row.get("health", 0))
		var cap: int = int(row.get("max_health", 0))
		if hp <= 0 or hp >= cap:
			continue
		var amount: int = mini(per_member_cap, roundi(float(cap) * fraction))
		var after: int = mini(cap, hp + maxi(0, amount))
		row["health"] = after
		total_healed += after - hp
	return total_healed
