#!/usr/bin/env bash
# Blocks until the compositor reports the session locked — before_sleep_cmd suspends once this returns.
set -uo pipefail
umask 077

RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/birthday"
READY_FILE="$RUNTIME_DIR/lock.secure"
PID_FILE="$RUNTIME_DIR/lock.pid"
ACQUIRE_FILE="$RUNTIME_DIR/lock.acquire"
LOG_FILE="$RUNTIME_DIR/lock.log"
SHELL_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
RUN="$SHELL_DIR/scripts/shell.sh"
READY_TIMEOUT_SEC=10
MAX_RESPAWNS=3

mkdir -p "$RUNTIME_DIR"

# `pgrep -f <pattern>` would match the shell running it.
pid_is_lock() {
  local args
  args=$(ps -p "$1" -o args= 2>/dev/null) || return 1
  # Its launcher counts: that execs into it.
  [[ "$args" == *"birthday-shell lock"* || "$args" == *"shell.sh lock"* ]]
}

lock_is_running() {
  local pid
  [[ -f "$PID_FILE" ]] || return 1
  pid=$(<"$PID_FILE")
  [[ -n "$pid" ]] || return 1
  pid_is_lock "$pid"
}

# 0 = secure, 1 = still not secure, 2 = the locker died first.
wait_for_ready() {
  local pid=$1 deadline=$((SECONDS + READY_TIMEOUT_SEC))
  while ((SECONDS < deadline)); do
    [[ -e "$READY_FILE" ]] && return 0
    kill -0 "$pid" 2>/dev/null || return 2
    sleep 0.05
  done
  return 1
}

# Initiate sleep inside the secure locker, serialized with its input handler.
# The logind before-sleep hook must never request another suspend.
if [[ "${1:-}" == "--suspend" ]]; then
  BIRTHDAY_LOCK_INSTANT=1 "${BASH_SOURCE[0]}" || exit 1
  lock_is_running || exit 1
  reply=$(timeout 2 "$RUN" call lock suspend "$(<"$PID_FILE")") || exit 1
  [[ "$reply" == ok ]] || exit 1
  exit 0
fi

# Sleep releases its inhibitor the moment the compositor reports locked, well before a fade ends.
if [[ "${1:-}" == "--instant" ]]; then
  export BIRTHDAY_LOCK_INSTANT=1 BIRTHDAY_BEFORE_SLEEP=1
  shift
fi

# This returns once secure, so a detached re-entry covers a crash.
if [[ "${1:-}" == "--watch" ]]; then
  watched=${2:-0}
  respawns=0
  while :; do
    # ps per tick would fork twice a second for the whole lock; identity is checked once.
    if pid_is_lock "$watched"; then
      tail -s 0.2 --pid="$watched" -f /dev/null 2>/dev/null \
        || while kill -0 "$watched" 2>/dev/null; do sleep 0.5; done
    fi
    # A newer lock is not this one's to restart; an absent pidfile means nobody replaced us.
    exec 9>"$ACQUIRE_FILE"
    flock 9
    current=$(cat "$PID_FILE" 2>/dev/null)
    [[ -n "$current" && "$current" != "$watched" ]] && exit 0
    # secure survives only a mid-session crash; a clean unlock or a pre-secure death removes it first.
    [[ -e "$READY_FILE" ]] || break
    if (( respawns >= MAX_RESPAWNS )); then
      echo "birthday-lock: gave up respawning after $respawns crashes, session stays locked, see $LOG_FILE" >&2
      break
    fi
    respawns=$((respawns + 1))
    rm -f "$READY_FILE"
    BIRTHDAY_LOCK_INSTANT=1 "$RUN" lock >>"$LOG_FILE" 2>&1 9>&- &
    watched=$!
    echo "$watched" > "$PID_FILE"
    exec 9>&-
  done
  rm -f "$PID_FILE"
  exec 9>&-
  exit 0
fi

# The check and the pidfile write are one step, or two callers both spawn a locker.
exec 9>"$ACQUIRE_FILE"
flock 9

if lock_is_running; then
  existing=$(<"$PID_FILE")
  exec 9>&-
  # A live locker is not a locked session: wait for it rather than trusting the pid.
  wait_for_ready "$existing"
  case $? in
    0)
      [[ ${BIRTHDAY_BEFORE_SLEEP:-} == 1 ]] || exit 0
      reply=$(timeout 2 "$RUN" call lock beforeSleep) || reply=exiting
      [[ "$reply" == ok ]] && exit 0
      # A successful auth was already animating out. Reacquire after its owner exits.
      [[ "$reply" == exiting ]] || exit 1
      timeout 3 tail -s 0.05 --pid="$existing" -f /dev/null || exit 1
      exec "${BASH_SOURCE[0]}" --instant
      ;;
    2)
      if [[ ${BIRTHDAY_BEFORE_SLEEP:-} == 1 ]]; then
        exec "${BASH_SOURCE[0]}" --instant
      fi
      echo "birthday-lock: the running lock screen exited before locking, see $LOG_FILE" >&2
      ;;
    *) echo "birthday-lock: the running lock screen is not secure after ${READY_TIMEOUT_SEC}s, see $LOG_FILE" >&2 ;;
  esac
  exit 1
fi

rm -f "$READY_FILE"

# The children must not inherit the acquisition fd, or it outlives this script.
"$RUN" lock >>"$LOG_FILE" 2>&1 9>&- &
lock_pid=$!
echo "$lock_pid" > "$PID_FILE"

setsid "${BASH_SOURCE[0]}" --watch "$lock_pid" >>"$LOG_FILE" 2>&1 9>&- &
disown 2>/dev/null || true

exec 9>&-

wait_for_ready "$lock_pid"
case $? in
  0) exit 0 ;;
  2)
    echo "birthday-lock: the lock screen exited before locking, see $LOG_FILE" >&2
    # Only the watcher can clear this under flock. A retry may already own the file.
    ;;
  *)
    # An orphan that never locked would stall the next attempt.
    echo "birthday-lock: not locked after ${READY_TIMEOUT_SEC}s, stopping it; see $LOG_FILE" >&2
    kill "$lock_pid" 2>/dev/null
    ;;
esac
exit 1
