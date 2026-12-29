extends "res://disruptions/kind.gd"
## Part of the engine is out of use: some of the motors are cut out, or an engine gives less
## than it should. The train goes on, slower and pulling away weakly; the dispatcher lets sound
## trains of its own class past where it can. It lasts till a fitter has put it right at a call.
const Engines := preload("res://disruptions/engines.gd")
## The share of its power that is left, and what the driver reads.
const FAULTS := {
	electric = [[.67, "Two of the six motors are cut out: they ran too hot."], [.5, "One of the two sets of power electronics has shut down: half the motors are out."]],
	pair = [[.5, "The rear engine has shut down. The front one pulls alone."]],
	diesel = [[.67, "Two of the six motors are cut out: they ran too hot."], [.6, "The turbocharger gives too little air: the engine cannot be run at full power."]],
	demu = [[.5, "One of the two power cars has shut down."]],
	memu = [[.5, "Half of the motor coaches give no power."]],
	vande = [[.5, "One of the four-coach groups gives no power."]]}

func id() -> String: return "weak_engine"
func title() -> String: return "Engine short of power"
func weight(_w: RailWorld) -> float: return 1.2
func own_fault() -> Array: return ["few", "bad"]

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var t := Engines.draw(w, ctx)
	if t == null: return {}
	var faults: Array = FAULTS[Engines.sort(t)]
	return {train = t.id, fault = ctx.rng.randi_range(0, faults.size() - 1)}

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(35.0, 80.0)

func begin(run) -> void:
	var t: Train = Engines.under_way(run)
	if t == null: return run.finish()
	var faults: Array = FAULTS[Engines.sort(t)]
	var fault: Array = faults[int(run.place.get("fault", 0)) % faults.size()]
	var share: float = fault[0]
	if t.stock_kind in ["ported:vb16", "ported:vb16o"]: share = .75 # one group of four
	Engines.limp(run, t, share)
	run.stage = "going on with less power"
	run.tell(["driver"], "%s Go on with what is left, at %d km/h at most. A fitter will see to it at a station." % [fault[1], roundi(Engines.limping_kmh(share))], t.id)
	run.tell(["desk"], "%s %s is short of power and runs slower, at %d km/h at most. Let faster trains past where you can." % [t.id, Engines.where(run.world(), t), roundi(Engines.limping_kmh(share))], t.id)
	run.tell(["passengers"], "Our engine is short of power. We go on more slowly and will be late.", t.id, "info")

func tick(run) -> void:
	if Engines.under_way(run) == null: run.finish()

func can_end(run) -> bool: return Engines.at_a_call(run.train(run.place.train))

func end(run) -> void:
	if Engines.under_way(run) == null: return
	run.tell(["driver", "desk"], "%s: the fitter has put the engine right. It has its full power again." % run.place.train, run.place.train, "clear")
