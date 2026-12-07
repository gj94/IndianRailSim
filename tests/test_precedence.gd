extends RefCounted
const P:=preload("res://sim/precedence.gd")
const Network:=preload("res://sim/timetables/kerala_network.gd")

func test_network_categories_map_to_expected_tiers():
	var p: Dictionary=Network.PRIORITIES
	for pair in [["local","passenger"],["mail","mail"],["superfast","superfast"],["vb","vb"]]:
		if P.tier(p[pair[0]])!=pair[1]:return "%s -> %s" % [pair[0],P.tier(p[pair[0]])]
	return P.tier(15)=="empty"

func test_aging_never_crosses_into_a_higher_category_within_budget():
	var p: Dictionary=Network.PRIORITIES
	for pair in [[p.local,p.mail],[p.mail,p.superfast],[p.superfast,p.vb],[15,20]]:
		var waited: float=P.hold_budget(pair[0])
		if P.effective(pair[0],waited)>=pair[1]:return "%d aged %.1f within its budget" % [pair[0],P.effective(pair[0],waited)]
	return true

func test_starved_train_eventually_outranks_everything():
	# A passenger held far beyond its budget by a stream of faster trains
	# must still get a path: aging resumes past other categories.
	var p: Dictionary=Network.PRIORITIES
	var waited: float=P.hold_budget(p.local)+30*60
	return P.effective(p.local,waited)>P.effective(p.vb,0)

func test_aging_still_orders_trains_within_a_category():
	# Two passengers: the one waiting longer goes first.
	return P.effective(30,600)>P.effective(30,0) and P.effective(30,600)>P.effective(35,0)

func test_unwaited_priority_is_unchanged():
	return P.effective(55,0)==55.0 and P.effective(95,0)==95.0

func test_vb_keeps_ageing_above_everything():
	return P.effective(95,600)>95.0 and P.outranks(95,89) and not P.outranks(75,74)

func test_lower_categories_may_be_held_longer():
	var p: Dictionary=Network.PRIORITIES
	return P.hold_budget(p.local)>P.hold_budget(p.mail) and P.hold_budget(p.mail)>P.hold_budget(p.superfast) and P.hold_budget(p.superfast)>P.hold_budget(p.vb)
