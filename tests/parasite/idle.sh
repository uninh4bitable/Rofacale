# Nobody touches anything: the creature sleeps, and wakes with the first event.
vin "move 800 520"
want cycle 1 "after input"
sleep 80
[[ $(field cycle) == 1 ]] || fail "asleep too early"
sleep 12
[[ $(field cycle) == 0 ]] || fail "still awake"
a=$(field drawn); sleep 3; [[ $(field drawn) == "$a" ]] || fail "drawing in its sleep"
vin "rel 1 1 1"
want cycle 1 "after waking up"
echo "idle OK"
