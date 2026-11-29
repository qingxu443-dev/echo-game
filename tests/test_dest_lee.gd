extends "res://tests/framework/test_case.gd"
const B=preload("res://scripts/battle/battle_controller.gd")
const C=preload("res://scripts/battle/character_catalog.gd")
const R=preload("res://scripts/battle/skill_registry.gd")
const Runtime=preload("res://scripts/battle/character_skill_runtime.gd")
const Lee=preload("res://scripts/battle/dest_lee_skill_effects.gd")
const Math=preload("res://scripts/battle/combat_math.gd")
const IGNITION:StringName=&"dest_lee_ignition"
func _run()->void:
	_sheet()
	_blackflame()
	_black_rain()
	_dot()
	_city_burn()
	_death_embers()
	_daybreak()
	_enemy_phase_application()
	_death_embers_recovery()
	_chest_safety_dot_order_bench_and_armor()
func _battle(roster:Array[String]=["dest_lee"],allies:Array[Vector2i]=[],enemies:Array[Vector2i]=[Vector2i(3,1),Vector2i(6,6)]):
	var b=B.new()
	root.add_child(b)
	b.start_encounter(Vector2i(1,1),enemies,[],[],roster,allies)
	return b
func _ignite(b,id:String,stacks:int)->void:
	b.statuses.apply_status(IGNITION,"dest_lee",id,stacks,2,-1,&"",&"replace")
	var s=b.statuses.get_status(id,IGNITION)
	if s!=null:
		s.enemy_turns_remaining=2
func _sheet()->void:
	_check(C.has_definition("dest_lee"),"Dest Lee registered")
	var s=C.get_definition("dest_lee")
	_check(s.max_health==1650 and s.attack==500 and s.defense==145 and s.magic_resistance==110,"approved panel")
	var skills=R.active_skills_for_character("dest_lee")
	_check(R.skills_for_character("dest_lee").size()==5,"five ordered slots")
	var blackflame=null
	var black_rain=null
	var daybreak=null
	for sk in skills:
		_check(Runtime.supports(sk.executor_id),"executor exists: "+String(sk.skill_id))
		if sk.skill_id==&"dest_lee_blackflame_shot":
			blackflame=sk
		elif sk.skill_id==&"dest_lee_black_rain":
			black_rain=sk
		elif sk.skill_id==&"dest_lee_daybreak_ends":
			daybreak=sk
	_check(blackflame!=null and is_equal_approx(blackflame.damage_multiplier,1.0),"Blackflame catalog multiplier is 100%")
	_check(black_rain!=null and is_equal_approx(black_rain.damage_multiplier,0.30),"Black Rain catalog multiplier is 30%")
	_check(daybreak!=null and daybreak.hit_multipliers==[0.50,0.50,0.50,1.00],"Daybreak catalog rounds are 50/50/50/100%")
func _blackflame()->void:
	var b=_battle()
	var e=b.get_actor("vanguard_00")
	e.magic_resistance=150
	var hp=e.health
	_check(b.request_skill(&"dest_lee_blackflame_shot","vanguard_00"),"Blackflame resolves")
	_check(hp-e.health==Math.calculate_damage(Math.calculate_raw_damage(b.get_actor("dest_lee").attack,1.0),150),"Blackflame deals 100% ATK")
	var s=b.statuses.get_status(e.actor_id,IGNITION)
	_check(s!=null and s.stacks==1 and s.enemy_turns_remaining==2,"Blackflame applies one ignition stack")
	b.queue_free()
func _black_rain()->void:
	var b=_battle()
	var e=b.get_actor("vanguard_00")
	e.magic_resistance=150
	var hp=e.health
	_check(b.request_skill(&"dest_lee_black_rain","",Vector2i(2,1)),"Black Rain aims at empty cell")
	_check(hp-e.health==Math.calculate_damage(Math.calculate_raw_damage(b.get_actor("dest_lee").attack,0.30),150),"Black Rain deals 30% ATK")
	var s=b.statuses.get_status(e.actor_id,IGNITION)
	_check(s!=null and s.stacks==2,"Black Rain fills ignition to two stacks")
	b.queue_free()
func _dot()->void:
	var b=_battle()
	var lee=b.get_actor("dest_lee")
	var a=b.get_actor("vanguard_00")
	var z=b.get_actor("vanguard_01")
	a.magic_resistance=0
	z.magic_resistance=0
	_ignite(b,a.actor_id,1)
	_ignite(b,z.actor_id,2)
	var ah=a.health
	var zh=z.health
	Lee.tick_ignition(b)
	_check(ah-a.health==Math.calculate_raw_damage(lee.attack,0.25),"one stack DOT is 25% ATK")
	_check(zh-z.health==Math.calculate_raw_damage(lee.attack,0.40),"two stack DOT is 40% ATK")
	b.queue_free()
func _city_burn()->void:
	var roster:Array[String]=["dest_lee"]
	var allies:Array[Vector2i]=[]
	var enemies:Array[Vector2i]=[Vector2i(3,1),Vector2i(4,1)]
	var b=_battle(roster,allies,enemies)
	var a=b.get_actor("vanguard_00")
	var z=b.get_actor("vanguard_01")
	a.magic_resistance=150
	z.magic_resistance=150
	_ignite(b,a.actor_id,1)
	var ah=a.health
	var zh=z.health
	_check(b.request_skill(&"dest_lee_city_burn"),"City Burn resolves")
	_check(ah-a.health==Math.calculate_damage(Math.calculate_raw_damage(500,1.6),150),"direct target gets 160% ATK")
	_check(zh-z.health==Math.calculate_damage(Math.calculate_raw_damage(500,0.65),150),"non-target gets one 65% splash")
	_check(not b.statuses.has_status(a.actor_id,IGNITION),"direct target ignition cleared")
	b.queue_free()
func _death_embers()->void:
	var roster:Array[String]=["dest_lee","sakura"]
	var allies:Array[Vector2i]=[Vector2i(1,2)]
	var enemies:Array[Vector2i]=[Vector2i(2,2),Vector2i(3,2),Vector2i(6,6)]
	var b=_battle(roster,allies,enemies)
	b.set_active_character("sakura")
	var dead=b.get_actor("vanguard_00")
	var near=b.get_actor("vanguard_01")
	near.magic_resistance=0
	dead.health=1
	_ignite(b,dead.actor_id,1)
	var hp=near.health
	_check(b.request_skill(&"sakura_pierce_blossom",dead.actor_id),"Sakura kills ignited enemy with Lee present")
	_check(dead.is_defeated(),"original target defeated")
	_check(hp-near.health==Math.calculate_raw_damage(500,0.8),"Death Embers hits orthogonal neighbour")
	var s=b.statuses.get_status(near.actor_id,IGNITION)
	_check(s!=null and s.stacks==1,"Death Embers ignites survivor")
	b.queue_free()
func _daybreak()->void:
	var b=_battle()
	var lee=b.get_actor("dest_lee")
	var e=b.get_actor("vanguard_00")
	e.magic_resistance=150
	e.max_health=5000
	e.health=5000
	lee.ultimate_energy=5
	var hp=e.health
	_check(b.request_skill(&"dest_lee_daybreak_ends","",Vector2i(1,1)),"Daybreak targets own cell")
	var expected=Math.calculate_damage(Math.calculate_raw_damage(500,0.50),150)*3+Math.calculate_damage(Math.calculate_raw_damage(500,1.00),150)
	_check(hp-e.health==expected,"Daybreak resolves four rounds")
	_check(lee.ultimate_energy==0,"Daybreak spends full energy")
	var s=b.statuses.get_status(e.actor_id,IGNITION)
	_check(s!=null and s.stacks==2,"later rounds refresh ignition")
	b.queue_free()
func _death_embers_recovery()->void:
	var enemies:Array[Vector2i]=[Vector2i(3,1),Vector2i(4,1),Vector2i(6,6)]
	var b=_battle(["dest_lee"],[],enemies)
	var lee=b.get_actor("dest_lee")
	lee.health=650
	lee.healing_efficiency=500.0
	for i in range(3):
		var enemy=b.get_actor("vanguard_%02d"%i)
		enemy.max_health=5000
		enemy.health=5000
		enemy.magic_resistance=0
		_ignite(b,enemy.actor_id,1)
	Lee.tick_ignition(b)
	_check(lee.health==766,"Death Embers restores 6% of missing HP at most twice for ignition DOT")
	_check(lee.health<lee.max_health,"ignition DOT recovery cannot exceed max HP")
	_check(lee.healing_efficiency==500.0,"recovery does not rewrite fragment healing efficiency")
	_check(b.request_skill(&"dest_lee_city_burn"),"City Burn triggers active ignition recovery")
	_check(lee.health==869,"active ignition detonation has its own two-trigger recovery cap")
	_check(lee.health<lee.max_health,"active recovery cannot exceed max HP")
	b.turn_number+=1
	for i in range(3):
		var enemy=b.get_actor("vanguard_%02d"%i)
		enemy.health=5000
		_ignite(b,enemy.actor_id,1)
	Lee.tick_ignition(b)
	_check(lee.health>869,"ignition DOT recovery budget resets on the next enemy turn")
	b.queue_free()
func _enemy_phase_application()->void:
	var b=_battle()
	var e=b.get_actor("vanguard_00")
	e.magic_resistance=0
	b.phase=b.BattlePhase.ENEMY
	Lee._ignite(b,e,1)
	var hp=e.health
	Lee.tick_ignition(b)
	_check(e.health==hp,"mid-enemy-phase ignition skips current DOT")
	b.statuses.tick_enemy_phase()
	var s=b.statuses.get_status(e.actor_id,IGNITION)
	_check(s!=null and s.enemy_turns_remaining==2,"two full enemy phases remain")
	b.queue_free()
func _chest_safety_dot_order_bench_and_armor()->void:
	# 1. Dest Lee AOE & Death Embers must protect friendly Relic Chests while still breaking boss ward_nodes.
	var b=B.new()
	root.add_child(b)
	b.start_encounter(Vector2i(1,1),[Vector2i(2,1),Vector2i(3,1)],[],["boss_thousand_boughs","vanguard"],["dest_lee"],[],[],1)
	var chest_cell:=Vector2i(1,2)
	b.beacons[chest_cell]={"id":"test_chest","cell":chest_cell,"health":2,"max_health":2,"opened":false,"loot":{}}
	var ward_cell:=Vector2i(2,2)
	b.beacons[ward_cell]={"id":"test_ward","cell":ward_cell,"health":700,"max_health":700,"opened":false,"loot":{},"kind":"ward_node","owner_id":"boss_thousand_boughs_00"}
	var boss=b.get_actor("boss_thousand_boughs_00")
	var armor_before:int=boss.armor_layers
	b.get_actor("dest_lee").ultimate_energy=5
	_check(b.request_skill(&"dest_lee_daybreak_ends","",Vector2i(2,1)),"Daybreak hits area with chest, ward and boss")
	_check(int(b.beacons[chest_cell]["health"])==2,"Daybreak does not destroy friendly Relic Chest")
	_check(int(b.beacons[ward_cell]["health"])<700,"Daybreak damages boss ward_node")
	_check(boss.armor_layers<armor_before,"Daybreak counts as heavy break against boss armor")
	b.queue_free()

	# 2. Enemy-phase ignition DOT killing A must NOT swallow B's due ignition DOT.
	var b2=_battle(["dest_lee"],[],[Vector2i(3,1),Vector2i(4,1)])
	var ea=b2.get_actor("vanguard_00")
	var eb=b2.get_actor("vanguard_01")
	ea.magic_resistance=0
	eb.magic_resistance=0
	ea.health=1
	eb.max_health=5000
	eb.health=5000
	_ignite(b2,ea.actor_id,1)
	_ignite(b2,eb.actor_id,1)
	b2.phase=b2.BattlePhase.ENEMY
	Lee.tick_ignition(b2)
	var expected_dot:=Math.calculate_raw_damage(500,0.25)
	var expected_ember:=Math.calculate_raw_damage(500,0.80)
	_check(5000-eb.health==expected_dot+expected_ember,"neighbour keeps due ignition DOT even when earlier enemy triggers Death Embers")
	b2.queue_free()

	# 3. Benched or defeated Dest Lee does not detonate Death Embers.
	var b3=_battle(["dest_lee","sakura"],[Vector2i(1,2)],[Vector2i(2,2),Vector2i(3,2),Vector2i(6,6)])
	b3.set_active_character("sakura")
	var lee3=b3.get_actor("dest_lee")
	lee3.is_benched=true
	var dead3=b3.get_actor("vanguard_00")
	var near3=b3.get_actor("vanguard_01")
	near3.magic_resistance=0
	dead3.health=1
	_ignite(b3,dead3.actor_id,1)
	var hp_near3=near3.health
	_check(b3.request_skill(&"sakura_pierce_blossom",dead3.actor_id),"Sakura kills ignited target while Lee is benched")
	_check(near3.health==hp_near3,"benched Dest Lee does not fire Death Embers")
	b3.queue_free()
