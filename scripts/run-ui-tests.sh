#!/bin/bash
# Runs the simulator UI tests in YOUR terminal with a live progress bar.
#
#   scripts/run-ui-tests.sh                      # every class, one after another
#   scripts/run-ui-tests.sh WorkoutFlowUITests   # a single class
#
# The bottom line redraws every 2 seconds, so you can tell it is alive:
#   [██████░░░░░░░░░░░░░░░░░░] 3/11 tests  testing  running: testOpenExercise  02:41 ⠹
# Every finished test prints a ✓ or ✗ line above it with its count, e.g. "✓ [12/55] testOpenExercise (23s)".
# Captured output (an agent running it) gets one progress line a minute; .uitest-logs/progress.txt always has the latest.
# On exit the simulator, the Simulator app and Xcode's build/test processes are stopped so the Mac is not left slow.
# If the log goes quiet for a minute a warning appears.
# Press Ctrl-C at any time: it stops xcodebuild and shuts the simulator down.
# Gentle on the Mac: low CPU priority, one class at a time, hard per-test and per-class time limits.
set -u
cd "$(dirname "$0")/.."

# iPhone 15 Pro Max, the only device the app is used on. The id differs from Mac to Mac, so it is looked up by name.
UDID="${SIM_UDID:-$(xcrun simctl list devices available | sed -nE 's/^ *iPhone 15 Pro Max \(([0-9A-F-]{36})\).*/\1/p' | head -1)}"
CLASS_LIMIT_SECONDS="${CLASS_LIMIT_SECONDS:-900}"
QUIET_WARNING_SECONDS=60
BAR_WIDTH=24
LOGS=".uitest-logs"
mkdir -p "$LOGS"

# The simulator cannot read ~/Desktop, so the seed database is staged in /Users/Shared (see appUITests/UITestSeed.swift).
# Every class starts from a fresh copy. Only the diet tests get a made-up diet on top (nothing personal; see
# tools/diet-import/demo_diet.py); the other classes check the app as it is without a diet plan.
stage_database() {
  # UI_SEED_DB=output/fitness.sqlite runs a screenshot tour on the real data instead of the test fixture.
  cp "${UI_SEED_DB:-output/fitness.seed.sqlite}" /Users/Shared/fitness-ui-seed.sqlite
  if [ -n "${UI_WHOOP_SEED_DB:-}" ] && [ -f "${UI_WHOOP_SEED_DB}" ]; then
    cp "${UI_WHOOP_SEED_DB}" /Users/Shared/whoop-ui-seed.sqlite
  else
    rm -f /Users/Shared/whoop-ui-seed.sqlite
  fi
  if [ "$1" = "DietUITests" ] || [ "$1" = "PhaseAUITests" ] || [ "$1" = "PhaseDUITests" ] || [ "$1" = "PhaseGUITests" ] || [ "$1" = "PhaseHUITests" ] || [ "$1" = "PhaseIUITests" ] || [ "$1" = "PhaseJUITests" ]; then
    python3 tools/diet-import/demo_diet.py --db /Users/Shared/fitness-ui-seed.sqlite --replace >/dev/null
  fi
}

build_pid=""
# Everything a test run starts and leaves behind: the booted simulator, the Simulator app, and Xcode's build and test
# daemons, which keep gigabytes of memory after xcodebuild exits and make the Mac feel slow.
clean_up() {
  xcrun simctl shutdown all >/dev/null 2>&1
  osascript -e 'tell application "Simulator" to quit' >/dev/null 2>&1
  local pids
  pids=$(pgrep -x -u "$(id -u)" xcodebuild; pgrep -u "$(id -u)" -f 'XCBBuildService|SWBBuildService|testmanagerd|xctest|FitnessApp.app')
  [ -n "$pids" ] && kill $pids >/dev/null 2>&1
  sleep 2
  pids=$(pgrep -x -u "$(id -u)" xcodebuild; pgrep -u "$(id -u)" -f 'XCBBuildService|SWBBuildService')
  [ -n "$pids" ] && kill -9 $pids >/dev/null 2>&1
  printf 'cleaned up: simulator shut down, Simulator app quit, Xcode build and test processes stopped\n'
}
stop_everything() {
  [ -n "$build_pid" ] && kill "$build_pid" 2>/dev/null
  xcrun simctl shutdown all >/dev/null 2>&1
  printf '\r\033[K\nstopped. simulator shut down.\n'
}
trap 'stop_everything; exit 130' INT TERM
trap clean_up EXIT

classes=(WorkoutFlowUITests BodyProgressUITests MorePlanDataUITests DietUITests PhaseAUITests PhaseBUITests PhaseCUITests PhaseDUITests PhaseEUITests PhaseFUITests PhaseGUITests PhaseHUITests PhaseIUITests PhaseJUITests PhaseKUITests PhaseLUITests PhaseLTourUITests)
[ $# -gt 0 ] && classes=("$@")

total=0
for name in "${classes[@]}"; do total=$((total + $(grep -cE '^\s*func test' "appUITests/$name.swift"))); done
done_count=0
failed_count=0
skipped_count=0
failed_names=""
current_test=""
phase="building"
spinner=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
tick=0

bar() {
  local filled=0 i out=""
  [ "$total" -gt 0 ] && filled=$((done_count * BAR_WIDTH / total))
  for ((i = 0; i < BAR_WIDTH; i++)); do
    if [ "$i" -lt "$filled" ]; then out+="█"; else out+="░"; fi
  done
  printf '%s' "$out"
}

clock() { printf '%02d:%02d' $(($1 / 60)) $(($1 % 60)); }

# In a terminal the bottom line redraws every 2 s. When the output is captured (an agent, a log file) a redrawn line
# is noise, so one plain line is printed a minute instead. Either way .uitest-logs/progress.txt holds the latest line.
interactive=0; [ -t 1 ] && interactive=1
last_plain=0

draw() {  # $1 = seconds since start, $2 = seconds the log has been quiet
  local line
  line=$(printf '[%s] %d/%d tests  %s' "$(bar)" "$done_count" "$total" "$phase")
  [ -n "$current_test" ] && line+="  running: $current_test"
  line+=$(printf '  %s %s' "$(clock "$1")" "${spinner[$((tick % 10))]}")
  [ "$failed_count" -gt 0 ] && line+="  ✗$failed_count"
  [ "$2" -ge "$QUIET_WARNING_SECONDS" ] && line+="  ⚠ no output for $(clock "$2"), Ctrl-C to stop"
  printf '%s\n' "$line" >"$LOGS/progress.txt"
  if [ "$interactive" -eq 1 ]; then
    printf '\r\033[K%s' "$line"
  elif [ $(($1 - last_plain)) -ge 60 ]; then
    last_plain=$1
    printf '%s\n' "$line"
  fi
}

handle_line() {  # prints finished tests above the progress line
  local line="$1"
  if [[ "$line" =~ Test\ Case\ \'-\[FitnessAppUITests\.[A-Za-z]+\ ([A-Za-z0-9_]+)\]\'\ (started|passed|failed|skipped)(\ \(([0-9.]+)\ seconds\))? ]]; then
    local test="${BASH_REMATCH[1]}" state="${BASH_REMATCH[2]}" secs="${BASH_REMATCH[4]:-}"
    phase="testing"
    case "$state" in
      started) current_test="$test" ;;
      passed)  done_count=$((done_count + 1)); current_test=""; printf '\r\033[K  ✓ [%d/%d] %s (%ss)\n' "$done_count" "$total" "$test" "$secs" ;;
      skipped) done_count=$((done_count + 1)); skipped_count=$((skipped_count + 1)); current_test=""
               printf '\r\033[K  – [%d/%d] %s (skipped)\n' "$done_count" "$total" "$test" ;;
      failed)  done_count=$((done_count + 1)); failed_count=$((failed_count + 1)); failed_names+=" $test"; current_test=""
               printf '\r\033[K  ✗ [%d/%d] %s (%ss)\n' "$done_count" "$total" "$test" "$secs" ;;
    esac
  elif [[ "$line" =~ Test\ Case\ \'-\[FitnessAppUITests\.[A-Za-z]+\ ([A-Za-z0-9_]+)\]\'\ exceeded\ execution\ time ]]; then
    done_count=$((done_count + 1)); failed_count=$((failed_count + 1)); failed_names+=" ${BASH_REMATCH[1]}(time)"; current_test=""
    printf '\r\033[K  ✗ [%d/%d] %s (ran past its time allowance)\n' "$done_count" "$total" "${BASH_REMATCH[1]}"
  elif [[ "$line" =~ Executed\ [0-9]+\ tests? ]]; then
    # xcodebuild sometimes hangs after printing the final result; the main loop stops it shortly after this.
    tests_finished_at=$(date +%s)
  elif [[ "$line" == *"error:"* ]]; then
    printf '\r\033[K  ! %s\n' "$(printf '%s' "$line" | cut -c1-160)"
  fi
}

overall_start=$(date +%s)
status=0
echo "UI tests: $total tests in ${#classes[@]} class(es). Ctrl-C stops everything."

for name in "${classes[@]}"; do
  # A class with every test switched off would still cost a minute of building and booting, so it is not run at all.
  tests=$(grep -cE '^\s*func test' "appUITests/$name.swift")
  if [ "$tests" -eq "$(grep -c 'try UITestSeed.skipUntilTestDataIsBack()' "appUITests/$name.swift")" ]; then
    done_count=$((done_count + tests)); skipped_count=$((skipped_count + tests))
    printf '\n== %s   not run: all %d tests are switched off\n' "$name" "$tests"
    continue
  fi
  stage_database "$name"
  log="$LOGS/$name.log"
  rm -rf "$LOGS/$name.xcresult"; : >"$log"
  printf '\n== %s   started %s   (full log: %s)\n' "$name" "$(date +%H:%M:%S)" "$log"
  phase="building"; current_test=""; tests_finished_at=0; stopped_after_finish=0

  nice -n 10 xcodebuild test -project FitnessApp.xcodeproj -scheme FitnessApp \
    -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath .derived \
    -only-testing:"FitnessAppUITests/$name" \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 90 -maximum-test-execution-time-allowance 180 \
    -resultBundlePath "$LOGS/$name.xcresult" >"$log" 2>&1 &
  build_pid=$!

  class_start=$(date +%s); seen=0; last_size=0; last_growth=$class_start
  while kill -0 "$build_pid" 2>/dev/null; do
    sleep 2
    tick=$((tick + 1))
    now=$(date +%s)

    size=$(stat -f%z "$log" 2>/dev/null || echo 0)
    if [ "$size" -ne "$last_size" ]; then last_size=$size; last_growth=$now; fi

    total_lines=$(wc -l <"$log")
    if [ "$total_lines" -gt "$seen" ]; then
      # Stop at total_lines: a line written after the count would otherwise be read again on the next pass.
      while IFS= read -r line; do handle_line "$line"; done < <(sed -n "$((seen + 1)),$((total_lines))p" "$log")
      seen=$total_lines
    fi

    draw $((now - overall_start)) $((now - last_growth))

    # The result bundle (with its screenshots) is written after the last test; give it up to 90 s before stopping xcodebuild.
    if [ "$tests_finished_at" -gt 0 ] && [ $((now - tests_finished_at)) -ge 15 ] \
       && { [ -f "$LOGS/$name.xcresult/Info.plist" ] || [ $((now - tests_finished_at)) -ge 90 ]; }; then
      printf '\r\033[K  tests finished; stopping xcodebuild, which can hang on exit\n'
      stopped_after_finish=1
      kill "$build_pid" 2>/dev/null
      break
    fi

    if [ $((now - class_start)) -ge "$CLASS_LIMIT_SECONDS" ]; then
      printf '\r\033[K  TIMED OUT after %ss, stopping this class\n' "$CLASS_LIMIT_SECONDS"
      kill "$build_pid" 2>/dev/null
      failed_count=$((failed_count + 1)); failed_names+=" (timeout:$name)"
      break
    fi
  done

  wait "$build_pid" 2>/dev/null; code=$?
  build_pid=""
  # Pick up any lines written between the last poll and the process exiting.
  total_lines=$(wc -l <"$log")
  if [ "$total_lines" -gt "$seen" ]; then
    while IFS= read -r line; do handle_line "$line"; done < <(tail -n +"$((seen + 1))" "$log")
  fi
  # A run we stopped ourselves after the tests finished is judged by the test results, not by the killed exit code.
  [ "$stopped_after_finish" -eq 1 ] && code=0
  [ "$code" -ne 0 ] && status=1
  printf '\r\033[K== %s finished in %s, exit code %s\n' "$name" "$(clock $(($(date +%s) - class_start)))" "$code"
done

printf '\n'
if [ "$status" -eq 0 ] && [ "$failed_count" -eq 0 ]; then
  echo "NO UI TEST FAILED: $((done_count - skipped_count)) passed, $skipped_count skipped  ($(clock $(($(date +%s) - overall_start))))"
else
  echo "FAILED: $failed_count, skipped: $skipped_count  (${failed_names# })   details: $LOGS/"
  status=1
fi
exit $status
