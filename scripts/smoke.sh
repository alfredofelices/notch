#!/bin/bash
# End-to-end check of the bundled media adapter against Tools/FakePlayer.
#
#   scripts/smoke.sh
#
# Uses the adapter inside build/Notch.app. Override with ADAPTER_SCRIPT and ADAPTER_FRAMEWORK.
# Media commands go to whichever app is "now playing", so none is sent unless that app is
# the FakePlayer started here.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
script="${ADAPTER_SCRIPT:-$root/build/Notch.app/Contents/Resources/mediaremote-adapter.pl}"
framework="${ADAPTER_FRAMEWORK:-$root/build/Notch.app/Contents/Frameworks/MediaRemoteAdapter.framework}"
player="$root/build/tools/FakePlayer.app/Contents/MacOS/FakePlayer"
bundle_id="local.notch.fakeplayer"

[ -f "$script" ] || { echo "Adapter script not found: $script" >&2; exit 2; }
[ -d "$framework" ] || { echo "Adapter framework not found: $framework" >&2; exit 2; }
# The Perl loader needs an absolute framework path.
framework="$(cd "$framework" && pwd)"

# Another FakePlayer has the same bundle ID, so its test run and this one would cross commands.
if pgrep -x FakePlayer >/dev/null; then
    echo "Another FakePlayer is already running; try again when it has quit." >&2
    exit 2
fi

if [ ! -x "$player" ] || [ "$root/Tools/FakePlayer/main.swift" -nt "$player" ] \
    || [ "$root/Tools/FakePlayer/Info.plist" -nt "$player" ]; then
    "$root/Tools/FakePlayer/build.sh"
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/notch-smoke.XXXXXX")"
log="$work/commands.log"
player_pid=""
failures=0

cleanup() {
    if [ -n "$player_pid" ]; then
        kill "$player_pid" 2>/dev/null || true
        wait "$player_pid" 2>/dev/null || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# Runs the adapter, killed after 4 seconds if it hangs.
adapter() {
    /usr/bin/perl -e 'alarm shift; exec @ARGV or die "exec failed\n"' 4 \
        /usr/bin/perl "$script" "$framework" "$@"
}

now_playing() { adapter get --micros "$@" 2>>"$work/adapter.err" || echo null; }

field() { printf '%s' "$1" | /usr/bin/jq -r "$2"; }

is_ours() {
    [ "$(field "$1" '.bundleIdentifier // empty')" = "$bundle_id" ] \
        && [ "$(field "$1" '.processIdentifier // empty')" = "$player_pid" ]
}

# wait_for <jq condition> [get options]: polls for up to 4 s until our player satisfies it.
wait_for() {
    local condition="$1" deadline=$((SECONDS + 4)) info
    shift
    while :; do
        info="$(now_playing "$@")"
        if is_ours "$info" && [ "$(field "$info" "$condition")" = "true" ]; then
            return 0
        fi
        [ "$SECONDS" -lt "$deadline" ] || return 1
        sleep 0.2
    done
}

# send_safely <adapter arguments>: aborts the run unless our player is the now playing app.
send_safely() {
    local info
    info="$(now_playing --no-artwork)"
    if ! is_ours "$info"; then
        echo "STOP: now playing is '$(field "$info" '.bundleIdentifier // "nothing"')', not this FakePlayer. Nothing sent." >&2
        exit 1
    fi
    adapter "$@" 2>>"$work/adapter.err"
}

log_lines() { wc -l <"$log" | tr -d ' '; }

# logged <line count before the command> <exact line>: waits up to 2 s for the player to log it.
logged() {
    local deadline=$((SECONDS + 2))
    while :; do
        if tail -n "+$(($1 + 1))" "$log" | grep -x -F "$2" >/dev/null; then
            return 0
        fi
        [ "$SECONDS" -lt "$deadline" ] || return 1
        sleep 0.1
    done
}

report() {
    if [ "$2" -eq 0 ]; then
        echo "PASS  $1"
    else
        echo "FAIL  $1"
        failures=$((failures + 1))
    fi
}

# command_check <name> <logged line> <jq condition> <adapter arguments>
command_check() {
    local name="$1" line="$2" condition="$3" before status=0
    shift 3
    # Keeps a run where everything times out close to 30 s.
    if [ "$SECONDS" -ge 20 ]; then
        report "$name (skipped, out of time)" 1
        return
    fi
    before="$(log_lines)"
    send_safely "$@" || status=1
    logged "$before" "$line" || status=1
    wait_for "$condition" --no-artwork || status=1
    report "$name" "$status"
}

SECONDS=0
"$player" "$log" --seconds 60 &
player_pid=$!

# The player needs a moment to become the now playing app.
ready=1
for _ in 1 2; do
    if wait_for 'true' --no-artwork; then
        ready=0
        break
    fi
done
if [ "$ready" -ne 0 ]; then
    echo "FAIL  FakePlayer did not become the now playing app; no command was sent." >&2
    cat "$work/adapter.err" >&2 2>/dev/null || true
    exit 1
fi

status=0
wait_for '.title == "Test Song 1" and .artist == "Test Artist"' --no-artwork || status=1
report "title" "$status"

status=0
wait_for '(.artworkData // "" | length) > 0' || status=1
report "artwork" "$status"

command_check "toggle pauses" "toggle" '.playing == false' send 2
command_check "toggle resumes" "toggle" '.playing == true' send 2
command_check "next" "next" '.title == "Test Song 2"' send 4
command_check "previous" "previous" '.title == "Test Song 1"' send 5
command_check "seek" "pos 42.0" '.elapsedTimeMicros == 42000000' seek 42000000

if [ "$failures" -ne 0 ]; then
    echo "$failures check(s) failed. Player log:" >&2
    cat "$log" >&2
    cat "$work/adapter.err" >&2 2>/dev/null || true
    exit 1
fi
echo "All checks passed."
