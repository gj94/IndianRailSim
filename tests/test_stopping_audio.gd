extends RefCounted
const Sound := preload("res://game/platform_audio.gd")

func test_squeal_character_is_stable_and_varies_between_wheels():
	var a:=Sound.squeal_character("B12/3")
	if a.hash()!=Sound.squeal_character("B12/3").hash():return "Same wheelset must keep its note"
	var notes:={}
	for i in 40:notes[snappedf(Sound.squeal_character("K1/%d"%i).note,.001)]=true
	if notes.size()<10:return "Wheelsets should ring at varied notes"
	for i in 40:
		var c:=Sound.squeal_character("K1/%d"%i)
		if c.note<.87 or c.note>1.13 or c.floor<=0 or c.floor>.25:return "Character out of range: "+str(c)
	return true
