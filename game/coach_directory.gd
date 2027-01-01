extends RefCounted
## Passenger navigation reads the formation and seat occupancy without reserving
## a seat or changing the simulated passenger manifest.
const CLASSES:={"1a":"AC first class","2a":"AC two tier","3a":"AC three tier","2s":"Second seating","cc":"AC chair car","sl":"Sleeper","gs":"General seating","slrd":"Divyang, luggage and guard"}

const LOCOS:={"ir_wap4":"WAP-4","ir_wap5":"WAP-5","ir_wdm3a":"WDM-3A","ir_wdm3d":"WDM-3D","ir_wdp4":"WDP-4","ir_wdp4b":"WDP-4B","ir_wdp4d":"WDP-4D","wag9":"WAG-9","wag12b_a":"WAG-12B","wag12b_b":"WAG-12B"}
const IR:={"ir_tejas_cc":"Tejas · AC chair car","ir_humsafar_3a":"Humsafar · AC three tier","ir_garibrath_3a":"Garib Rath · AC three tier",
	"ir_antyodaya_gs":"Antyodaya · General seating","ir_vistadome":"Vistadome · Observation car","ir_pantry":"Pantry car","ir_eog":"Power car",
	"ir_ddeck":"Double decker · AC chair car","ir_emu_dmc":"Suburban EMU · Motor coach","ir_chn_dmc":"Chennai EMU · Motor coach","ir_chn_tc":"Chennai EMU · Trailer","ir_chn_tl":"Chennai EMU · Trailer, ladies and first class","ir_memu_dmc":"MEMU · Motor coach","ir_demu_dpc":"DEMU · Power car"}

static func name(model: String,index: int) -> String:
	if model=="wap7":return "WAP-7 locomotive"
	if model=="ab2_wap5":return "WAP-5 locomotive"
	if model in LOCOS:return LOCOS[model]+" locomotive"
	if model in ["ir_emu_dmc","ir_memu_dmc","ir_demu_dpc"] or model.begins_with("ir_chn"):return "Car %d" % (index+1)
	return ("Coach %d" % index) if model.begins_with("icf_") or model.begins_with("lhb_") or model.begins_with("ab2_") or model.begins_with("ir_") else "Car %d" % (index+1)

static func description(model: String) -> String:
	if model.begins_with("vb_"):return "Vande Bharat · "+("Executive chair" if "_ec" in model else "Chair car")
	if IR.has(model):return IR[model]
	var family:="Amrit Bharat" if model.begins_with("ab2_") else model.get_slice("_",0).to_upper()
	return family+" · "+str(CLASSES.get(model.get_slice("_",1),model.to_upper()))

static func available(view,train,index: int) -> Array:
	var result:=[]
	if view.get("specs")==null or index<0 or index>=view.specs.size():return result
	var cars: Array=train.passengers.get("cars",[])
	var occupied: Array=cars[index].get("seats",[]) if index<cars.size() else []
	for seat in view.specs[index].passengers.size():
		if seat>=occupied.size() or int(occupied[seat])<0:result.append(seat)
	return result

static func entries(view,train,current_car: int=-1,bookmark: Dictionary={}) -> Array:
	var result:=[]
	for index in view.passenger_coaches():
		if view.get("formation")==null:
			result.append({index=index,label="Coach %d" % (index+1)});continue
		var model: String=view.formation[index].model
		var label:=name(model,index)+" · "+description(model)
		var total: int=view.specs[index].passengers.size()
		label+="\n%d / %d seats free" % [available(view,train,index).size(),total]
		if index==current_car:label+=" · YOU ARE HERE"
		if index==bookmark.get("car",-1):label+=" · Saved seat %d" % (int(bookmark.get("seat",0))+1)
		result.append({index=index,label=label})
	return result

static func empty_seat(view,train,preferred_car: int=-1) -> Dictionary:
	var coaches: Array=view.passenger_coaches()
	if preferred_car in coaches:coaches.erase(preferred_car);coaches.push_front(preferred_car)
	for car in coaches:
		var seats:=available(view,train,car)
		if not seats.is_empty():return {car=car,seat=seats[0]}
	return {}

## A coach's seats as a seat map: rows from the front of the train, each row left to
## right as seen facing the way the train is heading (or will head when it leaves), with
## the aisle marked. The user, 6 Dec 2026: "an option in menu to allow them to immediately
## move to any seat on any coach". Reads only; nothing is reserved.
static func seat_rows(view,train,index: int,here: int=-1) -> Array:
	if view.get("specs")==null or index<0 or index>=view.specs.size():return []
	var seats: Array=view.specs[index].passengers
	if seats.is_empty():return []
	var free:=available(view,train,index)
	var way:=1.0 if _faces_ahead(view,train,index) else -1.0
	var placed:=[]
	for i in seats.size():
		var p:=Vector3(seats[i].position[0],seats[i].position[1],seats[i].position[2])
		var f:=Vector3(seats[i].forward[0],seats[i].forward[1],seats[i].forward[2])
		# The car's model looks along -z: its +x is on the right when -z leads.
		placed.append({seat=i,number=i+1,along=-p.z*way,across=p.x*way,ahead=-f.z*way>0.0,free=i in free,here=i==here})
	placed.sort_custom(func(a,b):return a.along>b.along)
	var rows:=[]
	for seat in placed:
		if rows.is_empty() or absf(rows[-1][0].along-seat.along)>.3:rows.append([seat])
		else:rows[-1].append(seat)
	for row: Array in rows:
		row.sort_custom(func(a,b):return a.across<b.across)
		var widest:=.5;var aisle:=-1
		for k in row.size()-1:
			var gap: float=row[k+1].across-row[k].across
			if gap>widest:widest=gap;aisle=k
		for k in row.size():
			row[k].aisle_after=k==aisle
			row[k].window=k==0 or k==row.size()-1
	return rows

## Whether the car's model front (-z) points the way the train is heading: taken from its
## neighbour towards the leading end, so a car on a curve is judged by its own place.
static func _faces_ahead(view,train,index: int) -> bool:
	var cars: Array=view.get("cars") if view.get("cars")!=null else []
	if cars.size()<2 or index>=cars.size():return true
	var lead:=cars.size()-1 if train.cab_end==2 else 0
	var step:=1 if lead>index else -1
	var heading: Vector3
	if index==lead:heading=(cars[index] as Node3D).global_position-(cars[index+1 if lead==0 else index-1] as Node3D).global_position
	else:heading=(cars[index+step] as Node3D).global_position-(cars[index] as Node3D).global_position
	var front: Vector3=(cars[index] as Node3D).global_transform.basis*Vector3(0,0,-1)
	return front.dot(heading)>=0.0

## The page the seat map is shown on.
static func seat_page(view,train,index: int,here: int=-1) -> Dictionary:
	var rows:=seat_rows(view,train,index,here)
	var model: String=view.formation[index].model if view.get("formation")!=null else ""
	var title:=name(model,index)+("  ·  "+description(model) if not model.is_empty() else "")
	var total:=0;var open:=0
	for row: Array in rows:
		for seat in row:
			total+=1;open+=1 if seat.free else 0
	return {car=index,title=title,rows=rows,summary="%d of %d seats free. The front of the train is at the top; seats are shown as you would see them facing forward, window seats at each end of a row. ↑ faces the way the train is going, ↓ faces back. Taken seats cannot be chosen. The driver stays the AI while you ride." % [open,total]}
