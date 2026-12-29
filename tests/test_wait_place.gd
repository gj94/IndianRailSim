extends RefCounted
## The place a wait is written down for (tools/prepare_timetable_variant.gd, place_of).
const Variant_ := preload("res://tools/prepare_timetable_variant.gd")

func test_a_line_block_keeps_its_name_when_the_next_station_begins_with_p():
	for pair: Array in [["STKT_P3", "STKT"], ["PTJ_P1", "PTJ"], ["PLL_PGT_D6", "PLL_PGT_D6"], ["MGK_PNQ_U0_C1", "MGK_PNQ_U0_C1"], ["CBE_PORTAL_U", "CBE_PORTAL_U"], ["SRR_DEPOT_LU_ROAD2", "SRR_DEPOT_LU_ROAD2"]]:
		if Variant_.place_of(pair[0]) != pair[1]: return "%s became %s" % [pair[0], Variant_.place_of(pair[0])]
	return true
