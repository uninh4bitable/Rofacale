# Every route by which a program can ask for a cursor.
cat > /tmp/shape.qml <<'QML'
import QtQuick
Window {
    width: 500; height: 500; visible: true; color: "navy"
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: cursorShape = Qt.BlankCursor
    }
}
QML
wait_window() { for _ in {1..40}; do run lilithctl activewindow | grep -q "$1" && sleep 0.5 && return 0; sleep 0.15; done; fail "no window $1"; }
case $1 in
qt)
  run qml6 /tmp/shape.qml >"$res/qt.log" 2>&1 & child=$!
  wait_window 'app_id'
  vin "move 960 540" "rel 2 2"
  want cursor_shape pointer "cursor-shape-v1"; want cycle 1 "pointer"; want melting 0 "at rest"
  planes 1 0 pointer; sprites pointer | grep 'hot 8 1'
  vin click
  want cursor_shape client "hidden by the client"; want cycle 0 "hidden"
  a=$(field drawn); sleep 1; [[ $(field drawn) == "$a" ]] || fail "drawing while hidden"
  run grim -c -g '940,520 40x40' "$res/hidden.png"
  [[ $(magick "$res/hidden.png" -format %k info:) == 1 ]] || fail "hidden cursor is visible"
  run lilithctl reload-cursor; want cursor_shape client "reload keeps it hidden"
  # The pointer leaves the window: the desktop's own cursor grows back.
  vin "move 200 200" "rel 1 1"
  want cursor_shape default "leaving"; want cycle 1 "leaving"
  kill $child; wait $child || true ;;
gtk | xwayland)
  if [[ $1 == gtk ]]; then backend=wayland; else backend=x11; fi
  run env GDK_BACKEND=$backend python3 tests/parasite/drag.py >"$res/gtk.log" 2>&1 & child=$!
  wait_window 'drag'; sleep 1
  read -r x y w h < <(run lilithctl activewindow | jq -r '[.x,.y,.w//.width,.h//.height]|map(floor)|join(" ")')
  echo "window $x $y $w $h"
  at() { vin "move $((x + w * $1 / 100)) $((y + h * $2 / 100))" "rel 1 1" "rel 1 0"; }
  at 16 50
  want cursor_shape text "a theme surface"; want cycle 1 "a theme surface"
  planes 6 60 text; sprites text | tee "$res/text.txt" | tail -1
  if grep alien "$res/text.txt"; then fail "foreign frame"; fi
  at 50 50
  want cursor_shape client "a private image"; want cycle 0 "a private image"
  run grim -c -g "$((x + w / 2 - 12)),$((y + h / 2 - 12)) 30x30" "$res/private.png"
  magick "$res/private.png" -format %c histogram:info: | grep -qi '20C0FF' || fail "the private image is not shown"
  if [[ $1 == gtk ]]; then
    at 84 25
    (vin "move $((x + w * 84 / 100)) $((y + h / 4))" "rel 1 1" "down" "wait 100" "rel 20 20 8 20" "wait 700" "rel 0 $((h * 45 / 100)) 12 20" "wait 900" "up" "wait 300") & hand=$!
    sleep 0.85; want cursor_shape grabbing "dragging"; planes 1 0 drag; sprites drag | grep 'hot 12 14'
    sleep 0.7; want cursor_shape copy "over a target that copies"
    wait $hand
    [[ $(field cursor_shape) != grabbing && $(field cursor_shape) != copy ]] || fail "the claw never let go"
    grep 'dropped spore' "$res/gtk.log"
  fi
  kill $child; wait $child || true ;;
swap)
  run python3 -I tests/parasite/xcursors.py >"$res/x.log" 2>&1 & child=$!
  wait_window 'xcursors'; sleep 0.5
  read -r x y < <(run lilithctl activewindow | jq -r '[.x,.y]|map(floor)|join(" ")')
  column() { # COLUMN SHAPE CYCLE [COLOUR]
    vin "move $((x + $1 * 100 + 50)) $((y + 120))" "rel 1 1"
    want cursor_shape "$2" "column $1"; want cycle "$3" "column $1"
    [[ -z ${4:-} ]] || {
      run grim -c -g "$((x + $1 * 100 + 40)),$((y + 110)) 40x40" "$res/$1.png"
      magick "$res/$1.png" -format %c histogram:info: | grep -qi "$4" || fail "column $1 shows another image"
    }
  }
  # In and out of the window, the first time included: one creature throughout.
  for _ in 1 2 3; do
    column 0 default 1; column 3 pointer 1
    vin "move $((x + 350)) $((y - 80))" "rel 1 1"; want cursor_shape default "outside"; sleep 0.1
    [[ $(field born) == 0 ]] || fail "entering an X11 window restarted the creature"
  done
  for _ in 1 2; do
    column 1 client 0 20C0FF; column 0 default 1; column 4 client 0 40FF40; column 1 client 0 20C0FF
    column 0 default 1; a=$(field born)
    column 3 pointer 1; column 2 text 1; column 3 pointer 1; column 0 default 1; column 3 pointer 1
    [[ $(field born) == "$a" ]] || fail "a form came out of nothing between two theme cursors"
  done
  kill $child; wait $child || true ;;
grips)
  run qml6 /tmp/shape.qml >"$res/qt.log" 2>&1 & child=$!
  wait_window 'app_id'
  vin "move 960 540" "rel 2 2"; want cursor_shape pointer "hover"
  (vin "move 960 540" "mods 64" "down" "wait 100" "rel 90 30 20 10" "wait 800" "up" "mods 0" "wait 300") & hand=$!
  sleep 0.8; want cursor_shape grabbing "moving a window"; want cycle 1 "moving a window"; wait $hand
  [[ $(field cursor_shape) == pointer ]] || fail "the grip did not return to the client's cursor"
  for i in {1..15}; do vin "mods 64" "down" "rel 8 3 2 4" "up" "mods 0"; done
  [[ $(field cursor_shape) == pointer ]] || fail "state lost after rapid grips"
  debug | grep -o 'commit_failures=.' | sort -u
  kill $child; wait $child || true ;;
lock)
  vin "move 960 540" # the seat has no pointer before the first device
  run "$clients/plock/target/release/plock" lock fs 4 >"$res/lock.log" & child=$!
  sleep 1.2; vin "move 960 540" "rel 42 14 7 7"
  want cycle 0 "a locked pointer"
  a=$(field drawn); vin "rel 42 14 7 7"; run lilithctl reload-cursor; [[ $(field cycle) == 0 ]] || fail "awake under a lock"
  echo "frames drawn under the lock: $(($(field drawn) - a))"
  wait $child
  grep -m1 locked "$res/lock.log"; [[ $(grep -c 'rel 6.00,2.00' "$res/lock.log") == 14 ]] || fail "relative motion"
  vin "rel 3 3"; want cycle 1 "after the lock"
  run "$clients/xgrab/target/release/xgrab" ewmh confine 3 >"$res/xgrab.log" & child=$!
  sleep 1; vin "move 960 540" "rel 21 10" "rel -30 5"; wait $child; grep -im1 grab "$res/xgrab.log" ;;
esac
echo "$1 OK"
