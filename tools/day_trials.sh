#!/bin/bash
# Trials of the Round the Clock day on the native core, headless, no saved states
# (docs/new-day.md, "Running times from physics"). Run from the project folder.
#
#   bash tools/day_trials.sh author <name> [author args...]
#       tools/author_round_the_clock_timetable.gd into .local/trials/<name>.json (log
#       <name>.log, plan <name>.plan.json), then the timetable checks' instant checks on it
#       (tools/check_day_pack.gd, <name>.check.log). Author args as that tool takes them, e.g.
#       --trial=res://.local/trials/<moves>.json (use another name than the pack's: the
#       file system ignores case), --booking-mode=floor, --planner=<setting>=on|off|<number>.
#   bash tools/day_trials.sh run <name> <pack> <kind>...
#       a full day of <pack> (res:// path) for each kind, all in the background at once:
#         normal   as booked
#         delayed  K1 held 10 min at its booked departure (06:50 in R118: --delay=600 --delay-at=24600)
#         m014     M014 held 10 min at its booked departure (19:15 in R118)
#         m012     M012 held 10 min at its booked departure (16:30 in R118)
#         k15, k20 K1 held 15 / 20 min at its booked departure
#         m132, m004, l059 ... that service held 10 min at its booked departure
#       The hold clocks are read from the pack (each train's first departure), so a re-timed
#       K1, M014 or M012 is held at its new time; the run's log says which ("HOLD ...").

#       into .local/runs/<name>-<kind> (audit.json, traffic.jsonl), log .local/runs/logs/<name>-<kind>.log.
#       Each run takes one core for 50-90 min; mind how many run at once.
#       TRIAL_ARGS adds arguments to every run (e.g. TRIAL_ARGS=--enable-rule=<rule>).
#   bash tools/day_trials.sh wait <run>...
#       until those runs (<name>-<kind>) have ended; prints how each ended.
#
# Then: python -I tools/day_trial_report.py table A=.local/runs/<a-run> B=.local/runs/<b-run> ...
#       python -I tools/day_trial_report.py waits .local/runs/<run> [--over=20]
#       python -I tools/day_trial_report.py live <run>... (long waits so far in running trials)
#
# Godot: .local/godot/Godot_v4.7.2-stable_win64_console.exe (GODOT overrides). Every run has
# its own user folder under .local/appdata (APPDATA), and TRAIN_GAME_NATIVE_CORE=1.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
godot="${GODOT:-$root/.local/godot/Godot_v4.7.2-stable_win64_console.exe}"
export TRAIN_GAME_NATIVE_CORE=1
mkdir -p "$root/.local/trials" "$root/.local/runs/logs" "$root/.local/appdata"

# A train's first booked departure in the pack, in seconds from midnight.
departure_of() {
	python -I -c "import json,sys; d=[s['departure'] for s in json.load(open(sys.argv[1],encoding='utf-8'))['services'] if s['id']==sys.argv[2]][0]; h,m=d.split(':'); print(int(h)*3600+int(m)*60)" "$root/${2#res://}" "$1"
}

kind_args() {
	case "$1" in
		normal) echo "";;
		delayed) echo "--delay=600 --delay-at=$(departure_of K1 "$2")";;
		m014) echo "--delay=600 --delay-at=$(departure_of M014 "$2") --delay-service=M014";;
		m012) echo "--delay=600 --delay-at=$(departure_of M012 "$2") --delay-service=M012";;
		k15) echo "--delay=900 --delay-at=$(departure_of K1 "$2")";;
		k20) echo "--delay=1200 --delay-at=$(departure_of K1 "$2")";;
		[klmsv][0-9]*) local id; id=$(echo "$1" | tr a-z A-Z); echo "--delay=600 --delay-at=$(departure_of $id "$2") --delay-service=$id";;
		*) echo "unknown kind $1" >&2; return 1;;
	esac
}

case "${1:-}" in
	author)
		name=$2; shift 2
		export APPDATA="$root/.local/appdata/author-$name"; mkdir -p "$APPDATA"
		"$godot" --headless --path "$root" --script res://tools/author_round_the_clock_timetable.gd -- \
			--output=res://.local/trials/$name.json --plan="$root/.local/trials/$name.plan.json" "$@" > "$root/.local/trials/$name.log" 2>&1
		echo "EXIT $?" >> "$root/.local/trials/$name.log"
		"$godot" --headless --path "$root" --script res://tools/check_day_pack.gd -- \
			--pack=res://.local/trials/$name.json --list=run_too_fast,single_line_meet,single_line_follow,headway > "$root/.local/trials/$name.check.log" 2>&1
		grep -v "^LOG \|^UNRESOLVED \|^NOT ROUTED " "$root/.local/trials/$name.log" | grep "services=\|physics\|AUTHORED\|EXIT"
		echo "unresolved: $(grep -c '^UNRESOLVED ' "$root/.local/trials/$name.log")"
		grep "QUICK\|^  [a-z]" "$root/.local/trials/$name.check.log"
		;;
	run)
		name=$2; pack=$3; shift 3
		for kind in "$@"; do
			extra=$(kind_args "$kind" "$pack") || exit 1
			run="$name-$kind"
			(
				export APPDATA="$root/.local/appdata/$run"; mkdir -p "$APPDATA"
				echo "HOLD $kind: $extra" > "$root/.local/runs/logs/$run.log"
				"$godot" --headless --path "$root" --script res://tools/prepare_timetable_variant.gd -- \
					--pack=$pack --predictive --network --lively --native-core --output="$root/.local/runs/$run" $extra ${TRIAL_ARGS:-} \
					>> "$root/.local/runs/logs/$run.log" 2>&1
				echo "EXIT $?" >> "$root/.local/runs/logs/$run.log"
			) &
			echo "started $run $extra"
		done
		;;
	wait)
		shift
		for run in "$@"; do
			until grep -q "^EXIT" "$root/.local/runs/logs/$run.log" 2>/dev/null; do sleep 20; done
			echo "$run: $(grep -o '"report":"[^"]*"' "$root/.local/runs/logs/$run.log" | cut -c11-120)"
		done
		;;
	*)
		sed -n '2,36p' "$0"; exit 2;;
esac
