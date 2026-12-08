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
#         delayed  K1 held 10 min at its booked 06:50 departure (--delay=600 --delay-at=24600)
#         m014     M014 held 10 min at 19:15;  m012  M012 held 10 min at 16:30
#         k15, k20 K1 held 15 / 20 min at 06:50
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

kind_args() {
	case "$1" in
		normal) echo "";;
		delayed) echo "--delay=600 --delay-at=24600";;
		m014) echo "--delay=600 --delay-at=69300 --delay-service=M014";;
		m012) echo "--delay=600 --delay-at=59400 --delay-service=M012";;
		k15) echo "--delay=900 --delay-at=24600";;
		k20) echo "--delay=1200 --delay-at=24600";;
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
			extra=$(kind_args "$kind") || exit 1
			run="$name-$kind"
			(
				export APPDATA="$root/.local/appdata/$run"; mkdir -p "$APPDATA"
				"$godot" --headless --path "$root" --script res://tools/prepare_timetable_variant.gd -- \
					--pack=$pack --predictive --network --lively --native-core --output="$root/.local/runs/$run" $extra ${TRIAL_ARGS:-} \
					> "$root/.local/runs/logs/$run.log" 2>&1
				echo "EXIT $?" >> "$root/.local/runs/logs/$run.log"
			) &
			echo "started $run"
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
		sed -n '2,33p' "$0"; exit 2;;
esac
