#!/usr/bin/env python3
"""Fills in what rules.css cannot say itself: build.py RULES.css > userChrome.css. Run by build.sh."""
import math, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from flesh import END, FRAMES, SIDE            # noqa: E402


def heave(steps):
    """linear() as stairs: whole frames of the flesh and never half of one, slow at the ends."""
    ease = lambda t: t * t * (3 - 2 * t)
    at = [0.0]
    for k in range(1, steps + 1):                    # when the eased way has come to the middle of a step
        lo, hi, goal = 0.0, 1.0, (k - 0.5) / steps
        for _ in range(40):
            mid = (lo + hi) / 2
            lo, hi = (mid, hi) if ease(mid) < goal else (lo, mid)
        at.append(lo)
    ends = at[1:] + [1.0]
    return "linear(%s)" % ", ".join("%.5g %.4g%% %.4g%%" % (k / steps, a * 100, b * 100) for k, (a, b) in enumerate(zip(at, ends)))


def pull(points=24, damp=7.0, swing=7.0):
    """A weight on a soft spring, let go: 1 - e^(-at) (cos wt + a/w sin wt)."""
    f = lambda t: 1 - math.exp(-damp * t) * (math.cos(swing * t) + damp / swing * math.sin(swing * t))
    return "linear(%s)" % ", ".join("%.4g" % (f(k / points) if k < points else 1) for k in range(points + 1))


def insist(css):
    """userChrome.css is a sheet of the user, and those lose against Zen's own without !important, whatever they select.
    Every declaration gets one here. Not in @keyframes and @property, where it is void."""
    out, part, frames = [], "", []         # frames: for each open brace, whether it is inside of keyframes
    for piece in re.findall(r"/\*.*?\*/|\"[^\"]*\"|[{};]|[^\"{};/]+|/", css, flags=re.S):
        if piece.startswith("/*"): out.append(part + piece); part = ""; continue
        if piece not in "{};" or len(piece) != 1: part += piece; continue
        body = part.rstrip()
        if piece == "{": frames.append(bool(re.search("@(keyframes|property)", part)) or bool(frames and frames[-1]))
        elif body.strip() and not body.strip().startswith("@") and not (frames and frames[-1]) and "!important" not in body:
            part = body + " !important" + part[len(body):]
        if piece == "}": frames.pop()
        out.append(part + piece); part = ""
    return "".join(out) + part


if __name__ == "__main__":
    names = dict(HEAVE=heave(FRAMES - 1), PULL=pull(), SIDE=SIDE * FRAMES, END=END * FRAMES,
                 LASTSIDE=SIDE * (FRAMES - 1), LASTEND=END * (FRAMES - 1))
    sys.stdout.write(insist(re.sub(r"\$(LASTSIDE|LASTEND|HEAVE|PULL|SIDE|END)", lambda m: str(names[m[1]]), open(sys.argv[1]).read())))
