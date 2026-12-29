extends SceneTree
## Packs what tools/sky/make_cloud_noise.mjs made into assets/sky (see there).
func _initialize() -> void:
	var from: String=OS.get_cmdline_user_args()[0]
	var map:=Image.create_from_data(1024,1024,false,Image.FORMAT_RGBA8,FileAccess.get_file_as_bytes(from+"/map.bin"))
	print(ResourceSaver.save(map,"res://assets/sky/cloud_map.res",ResourceSaver.FLAG_COMPRESS))
	# (The solid noise as one tall picture, 128 slices under each other: game/sky_clouds.gd cuts it.)
	var raw:=FileAccess.get_file_as_bytes(from+"/noise.bin")
	var tall:=Image.create_from_data(128,128*128,false,Image.FORMAT_R8,raw)
	print(ResourceSaver.save(tall,"res://assets/sky/cloud_noise.res",ResourceSaver.FLAG_COMPRESS))
	var sheet:=Image.create_from_data(512,512,false,Image.FORMAT_RGBA8,FileAccess.get_file_as_bytes(from+"/sheet.bin"))
	sheet.generate_mipmaps()
	print(ResourceSaver.save(sheet,"res://assets/sky/cloud_sheets.res",ResourceSaver.FLAG_COMPRESS))
	for part in [["map",map],["sheet",sheet]]:
		for c in 4:
			var n: int=part[1].get_width();var g:=Image.create(n,n,false,Image.FORMAT_L8)
			for y in n:for x in n:
				var p: Color=part[1].get_pixel(x,y);var v: float=[p.r,p.g,p.b,p.a][c];g.set_pixel(x,y,Color(v,v,v))
			g.save_png("%s/%s%d.png" % [from,part[0],c])
	tall.get_region(Rect2i(0,2560,128,128)).save_png(from+"/noise20.png")
	quit()
