extends "res://tools/look.gd"
## Every family of game/house_styles.gd side by side in the game's own light, for drawing them
## (docs/houses.md): rows on a flat board high over the railway near Kollam.
##   <godot> --path . --resolution 1600x900 --script res://tools/house_catalogue.gd -- [options]
##   --kinds=tiled,box   only these       --count=5   houses in a row (sizes and seeds differ)
##   --time=HH:MM        railway clock    --rail=40   how near the line they think they are
##   --storeys=1,2       storeys used in turn           --out=<folder>
##   shed, hall, shops and tamilshops are kinds too.
const Styles := preload("res://game/house_styles.gd")
const Shops := preload("res://game/shop_styles.gd")
const Tamil := preload("res://game/tamil_towns.gd")
const SIZES := {"shed":[5,3.6],"hall":[32,14],"shops":[9.2,8.5],"tamilshops":[9.2,8.5],"tiled":[10,8],"slab":[10,9.5],"sloped":[12,10.5],"box":[12.5,11],"small":[5.5,5],"plain":[9,9.5],"village":[9,8],"row":[5.6,12],"lodge":[14,11],"tower":[26,18],"office":[16,14]}
const STOREYS := {"shed":[1],"hall":[1],"shops":[1,2,3,2,1,2],"tamilshops":[1,2,3,1],"tiled":[1,1,1,2],"slab":[1,2,1,2],"sloped":[2,1,2,1],"box":[2,2,1,2],"small":[1],"plain":[1,2,1,2],"village":[1],"row":[1,1,2],"lodge":[3,4,3],"tower":[9,13,7,15],"office":[3,4,5]}

## What the builders of a tile look for.
class Stand:
	extends RefCounted
	var origin:=Vector3.ZERO
	var batch
	var assets
	var materials
	var root: Node3D
	var library:=RefCounted.new()

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1) if "=" in a else "1"
	preload("res://game/gi_participation.gd").install(self)
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	world.clock_start=_clock(str(args.get("time","12:00")))-world.time
	var stand_in:=Train.new("LOOK",20.0);stand_in.lifecycle="active"
	world.trains.clear();world.trains[stand_in.id]=stand_in
	var place:=_place(str(args.get("at","xz:35848,118367")))
	_put_train(stand_in,place)
	stage=Node3D.new();root.add_child(stage)
	wv=preload("res://game/geographic_world.gd").new();wv.selected_train=stand_in.id;wv.build(world,stage)
	cam=Fly.new();cam.far=8000;cam.fov=50.0;stage.add_child(cam);cam.make_current()
	lamp_car=Node3D.new();stage.add_child(lamp_car)
	var streamer:=Streamer.new();streamer.wv=wv;stage.add_child(streamer)
	root.use_taa=true;root.msaa_3d=Viewport.MSAA_2X;root.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	if args.has("no-gi"):
		for node in stage.find_children("*","WorldEnvironment",true,false):node.environment.sdfgi_enabled=false;node.environment.ssil_enabled=false
	var base: Vector3=place.point-wv.coordinate_origin+Vector3(0,120,0)
	var board:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(700,700);board.mesh=plane
	var ground:=StandardMaterial3D.new();ground.albedo_color=Color(.13,.15,.07);ground.roughness=1.0;board.material_override=ground
	board.position=base;stage.add_child(board)
	var kinds: PackedStringArray=str(args.get("kinds",",".join(Styles.NAMES+["shed","hall","shops","tamilshops"]))).split(",",false)
	var out: String=str(args.get("out","res://.local/look/catalogue"));DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var count:=int(args.get("count","4"));var rail:=float(args.get("rail","40"))
	var row:=0;var began:=0
	var porches:=preload("res://game/residential_lighting.gd").new(stage)
	var hour:=_clock(str(args.get("time","12:00")))/3600.0
	for name in kinds:
		var kind: int=Styles.NAMES.find(name)
		var holder:=Node3D.new();holder.position=base+Vector3(0,0,row*60.0);stage.add_child(holder)
		var batch=preload("res://game/geographic_mesh.gd").new()
		var stand:=Stand.new();stand.batch=batch;stand.assets=wv.assets;stand.materials=wv.materials;stand.root=holder
		var x:=0.0;var time:=0
		var levels: Array=STOREYS[name]
		if args.has("storeys"):levels=Array(str(args.storeys).split(",")).map(func(v):return int(v))
		for k in count:
			var at:=Vector2(k*37.25+row*11.5+float(args.get("seed","0")),k*13.75+row*91.0)
			var w: float=SIZES[name][0]*lerpf(.85,1.2,Styles._h(at,1));var d: float=SIZES[name][1]*lerpf(.85,1.15,Styles._h(at,2))
			x+=w*.5
			var t:=Time.get_ticks_usec()
			if name in ["shops","tamilshops"]:
				Shops.draw(stand,{centre=Vector2(x,0),along=Vector2(-1,0),out=Vector2(0,-1),width=w,depth=d,low=-.2,high=0.0,storeys=levels[k%levels.size()],seed=Styles._h(at,3),tamil=name=="tamilshops",units=2,at=at,rail=rail,town=.6})
				x+=w*.5+.05;continue
			var s:={w=w,d=d,storeys=levels[k%levels.size()],low=-.2,high=0.0,at=at,rail=rail,town=.5,tamil=name in ["plain","village","row"],blank=0}
			if name=="shed":Styles.shed(batch,Vector2(x,0),Vector2(-1,0),Vector2(0,-1),s,k%2==0)
			elif name=="hall":Styles.hall(batch,Vector2(x,0),Vector2(-1,0),Vector2(0,-1),s)
			else:Styles.draw(batch,Vector2(x,0),Vector2(-1,0),Vector2(0,-1),s,kind)
			if s.has("porch"):
				if not stand.library.has_meta("drawn_porches"):stand.library.set_meta("drawn_porches",[])
				stand.library.get_meta("drawn_porches").append({position=s.porch,seed=Styles._h(at,11)})
			time+=Time.get_ticks_usec()-t
			x+=w*.5+(5.0 if name!="row" else 0.0)
		var tris:=0
		for part in batch.bulk:tris+=batch.bulk[part].v.size()/2
		print("CATALOGUE %s: %.2f ms and %d triangles a house" % [name,time*.001/count,tris/count])
		batch.finish(holder,wv.materials,"Catalogue");Tamil.finish_signs(stand)
		var tall:=maxf(22.0,int(levels.max())*1.7) if name=="tower" else (9.0 if name in ["lodge","office"] else 3.2)
		var span:=x+4.0
		var middle: Vector3=holder.position+Vector3(x*.5,tall,0)
		var back:=maxf(span*.5/tan(deg_to_rad(25.0))/1.78,tall*1.15/tan(deg_to_rad(25.0)) if name=="tower" else 0.0)+3.0
		for shot in [["front",Vector3(-span*.10,tall*.2+1.5,back)],["above",Vector3(span*.30,back*.42,back*.80)]]:
			for other in stage.get_children():
				if other!=holder and other.name.begins_with("Row"):other.visible=false
			cam.aim(middle+shot[1],middle)
			await _settle(began==0);began=1
			porches.update({row={node=holder,origin=holder.position,night_sites=stand.library.get_meta("drawn_porches",[])}},holder.position+Vector3(x*.5,2,8),Vector3.ZERO,wv.day_night.state.night,hour,true)
			for i in 20:await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s-%s-%s.png" % [out,name,str(args.get("time","12:00")).replace(":",""),shot[0]])
		if args.has("lights"):
			for lamp in root.find_children("*","Light3D",true,false):
				if lamp.is_visible_in_tree() and not lamp is DirectionalLight3D and lamp.global_position.distance_to(middle)<80.0:print("LAMP " ,lamp.get_path()," ",lamp.global_position-holder.position," ",lamp.light_color," ",lamp.light_energy)
		holder.name="Row%d" % row;holder.visible=false
		row+=1
	quit()
