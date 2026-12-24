/* Exercise the compositor's actual solver without a display, clients or a clock. */
#include <assert.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "inertia.h"

#define N(a) (sizeof(a) / sizeof((a)[0]))
#define CLOSE(x, y) assert(fabs((x) - (y)) < 1e-6)

static Glide
box(double x, double y, double w, double h, double vx, double vy)
{
	return (Glide){ .axis = {{x, w, vx, 0}, {y, h, vy, 0}}, .mass = w * h };
}

static double
energy(Glide *a, size_t n)
{
	double e = 0;
	for (size_t i = 0; i < n; i++)
		for (int j = 0; j < 2; j++)
			e += a[i].mass * a[i].axis[j].v * a[i].axis[j].v;
	return e;
}

static void
advance(Glide *a, size_t n, double dt)
{
	double before = energy(a, n);
	glide_step(a, n, dt, 0.4, 20);
	assert(energy(a, n) <= before * (1 + 1e-12));
}

static void
compare(Glide *a, Glide *b, size_t n)
{
	for (size_t i = 0; i < n; i++)
		for (int j = 0; j < 2; j++) {
			CLOSE(a[i].axis[j].p, b[i].axis[j].p);
			CLOSE(a[i].axis[j].v, b[i].axis[j].v);
		}
}

static void
impact(void)
{
	Glide a[] = {box(-40, 0, 30, 40, 1400, 220), box(0, 0, 60, 40, 0, 0)};
	double d = exp(-0.04 / 0.4);
	advance(a, N(a), 0.04);
	CLOSE(a[1].axis[0].v, 1400 * 0.4 * d);
	CLOSE(a[0].axis[0].v, 1400 * 0.2 * d);
	CLOSE(a[0].axis[0].v + 2 * a[1].axis[0].v, 1400 * d);
	CLOSE(a[0].axis[1].v, 220 * d);
	CLOSE(a[1].axis[1].v, 0);
	Glide wall[] = {box(-7, -100, 3, 3, 2400, 310), box(0, -100, 1, 50, 0, 0)};
	wall[1].mass = 0;
	advance(wall, 2, 0.05);
	CLOSE(wall[0].axis[0].p, -3);
	CLOSE(wall[0].axis[0].v, 0);
	CLOSE(wall[1].axis[0].p, 0);
	assert(wall[0].axis[1].p > -100);
	Glide fast[] = {box(0, 0, 2, 2, 2400, 0), box(30, 0, 2, 2, -2400, 0)};
	advance(fast, 2, 0.05);
	assert(fast[0].axis[0].v < 0 && fast[1].axis[0].v > 0);
	assert(fast[0].axis[0].p + 2 <= fast[1].axis[0].p);
}

static void
free_motion(void)
{
	/* Existing overlap and parallel edge contact are not impacts. */
	Glide a[] = {box(-20, 0, 50, 50, 600, 0), box(10, 20, 50, 20, 0, 0), box(50, 50, 50, 50, 0, 0)};
	for (int i = 0; i < 100; i++)
		advance(a, 3, 0.02);
	CLOSE(a[0].axis[0].p, -20 + (600 - 20) * 0.4);
	CLOSE(a[1].axis[0].p, 10);
	CLOSE(a[2].axis[0].p, 50);
	assert(!glide_step(a, 3, 0.1, 0.4, 20));
	/* A diagonal path can both enter and exit in a single update. */
	Glide b[] = {box(-30, -60, 4, 4, 900, 1800), box(0, 0, 4, 4, 0, 0)};
	advance(b, 2, 0.05);
	assert(b[1].axis[1].v > 0);
	Glide miss[] = {box(-30, -40, 4, 4, 900, 1800), box(0, 0, 4, 4, 0, 0)};
	advance(miss, 2, 0.05);
	CLOSE(miss[1].axis[1].v, 0);
}

static void
chains(void)
{
	Glide ref[6];
	int rates[] = {60, 30, 75, 144, 240};
	for (size_t r = 0; r < N(rates); r++) {
		Glide a[N(ref)];
		int hz = rates[r];
		for (size_t i = 0; i < N(a); i++)
			a[i] = box(1000, -500 + 17.0 * i, 20, 15, 0, i == 0 ? 2400 : 0);
		for (int frame = 0; frame < 3 * hz; frame++) {
			advance(a, N(a), 1.0 / hz);
			for (size_t i = 1; i < N(a); i++)
				assert(a[i-1].axis[1].p + 15 <= a[i].axis[1].p + 1e-6);
		}
		assert(a[N(a)-1].axis[1].p > -415);
		CLOSE(energy(a, N(a)), 0);
		if (r == 0) {
			for (size_t i = 0; i < N(a); i++)
				ref[i] = a[i];
		} else
			compare(a, ref, N(a));
	}
}

static void
contacts(void)
{
	/* Two independent contacts at exactly the end of a frame. */
	double v = 1000, dt = -0.4 * log(1 - 10 / (0.4 * v));
	Glide a[] = {
		box(0, 0, 10, 10, v, 0), box(20, 0, 10, 10, 0, 0),
		box(0, 20, 10, 10, v, 0), box(20, 20, 10, 10, 0, 0),
	};
	Glide row[128];
	advance(a, N(a), dt);
	advance(a, N(a), 0.01);
	CLOSE(a[1].axis[0].v, 0.6 * v * exp(-(dt + 0.01) / 0.4));
	CLOSE(a[3].axis[0].v, a[1].axis[0].v);

	/* A weak normal impulse dies out even as the other axis keeps sliding. */
	Glide slide[] = {box(0, 0, 10, 10, 24, 500), box(10, 0, 10, 10, 0, 0)};
	advance(slide, 2, 0.01);
	CLOSE(slide[0].axis[0].v, 0);
	CLOSE(slide[1].axis[0].v, 0);
	assert(slide[0].axis[1].v > 0);

	/* A packed row against a pinned window stays in place. */
	for (size_t i = 0; i < 8; i++)
		row[i] = box(100 - 10.0 * i, 0, 10, 10, i == 7 ? 2400 : 0, i == 7 ? -500 : 0);
	row[0].mass = 0;
	advance(row, 8, 0.1);
	for (size_t i = 0; i < 8; i++)
		CLOSE(row[i].axis[0].p, 100 - 10.0 * i);
	assert(row[7].axis[1].p < 0);

	/* A long touching chain dissipates below cutoff in a single instant. */
	for (size_t i = 0; i < N(row); i++)
		row[i] = box(10.0 * i, 0, 10, 10, i == 0 ? 2400 : 0, 0);
	assert(!glide_step(row, N(row), 0.008, 0.4, 20));
	for (size_t i = 0; i < N(row); i++)
		CLOSE(row[i].axis[0].p, 10.0 * i);
}

static void
translated(void)
{
	/* Moving the camera between frames adds the same offset to each
	 * rectangle. Compare irregular updates to a single long frame. */
	Glide a[] = {
		box(-450, -280, 110, 160, 2400, 300), box(-320, -250, 160, 150, 0, 0),
		box(-154, -240, 50, 100, -200, 0), box(10, -180, 85, 110, -50, -70),
	};
	Glide ref[N(a)];
	double steps[] = {0.006, 0.033, 0.002, 0.017, 0.042};
	for (size_t i = 0; i < N(a); i++)
		ref[i] = a[i];
	advance(ref, N(ref), 1.0);
	for (int r = 0; r < 10; r++) {
		double pan = r % 2 ? -2000 : 2000;
		for (size_t i = 0; i < N(a); i++) {
			a[i].axis[0].p += pan;
			a[i].axis[1].p -= pan;
		}
		for (size_t i = 0; i < N(steps); i++)
			advance(a, N(a), steps[i]);
	}
	compare(a, ref, N(a));
}

static Glide
fixed(double x, double y, double w, double h)
{
	Glide g = box(x, y, w, h, 0, 0);
	g.mass = 0;
	return g;
}

static double
right(const Glide *g)
{
	return g->axis[0].p + g->axis[0].size;
}

/* What the compositor does on a pointer event: shove, then put the held
 * window exactly where the pointer says, whatever stopped it in the sweep. */
static bool
hold(Glide *a, size_t n, size_t h, double x, double y, double ux, double uy)
{
	Glide orig[16];
	bool moved;

	assert(n <= N(orig));
	moved = glide_shove(a, orig, n, h, x - a[h].axis[0].p, y - a[h].axis[1].p, ux, uy);
	a[h].axis[0].p = x;
	a[h].axis[1].p = y;
	return moved;
}

/* Only pairs that did not overlap at the start may overlap at the end. */
static void
no_new_overlap(const Glide *before, const Glide *after, size_t n, size_t skip)
{
	for (size_t i = 0; i < n; i++)
		for (size_t j = i + 1; j < n; j++)
			if (i != skip && j != skip && !glide_overlap(&before[i], &before[j]))
				assert(glide_overlap(&after[i], &after[j]) < 1e-6);
}

static void
shove(void)
{
	Glide o[8];
	/* A slow push moves the neighbour exactly as far as the pusher reaches into it,
	 * at the pusher's speed, and keeps its own sideways glide. */
	Glide a[] = {box(0, 0, 100, 100, 0, 0), box(110, 0, 50, 100, 0, 77)};
	assert(hold(a, 2, 0, 30, 0, 45, 0));
	CLOSE(a[1].axis[0].p, 130);
	CLOSE(a[1].axis[1].p, 0);
	CLOSE(a[1].axis[0].v, 45);
	CLOSE(a[1].axis[1].v, 77);
	/* Moving away, holding still or along the contact pushes nothing. */
	assert(!hold(a, 2, 0, 0, 0, -45, 0));
	assert(!hold(a, 2, 0, 0, 0, 0, 0));
	assert(!hold(a, 2, 0, 30, 0, 45, 0));
	assert(hold(a, 2, 0, 40, 0, 45, 0));
	assert(!hold(a, 2, 0, 40, 40, 0, 300));
	CLOSE(a[1].axis[0].p, 140);
	CLOSE(a[1].axis[1].p, 0);

	/* A faster neighbour keeps its speed. One coming back is turned around
	 * at most to the pusher's speed, and never pushed back into it. */
	Glide b[] = {box(0, 0, 100, 100, 0, 0), box(100, 0, 50, 100, 900, 0)};
	assert(hold(b, 2, 0, 10, 0, 300, 0));
	CLOSE(b[1].axis[0].v, 900);
	b[1].axis[0].v = -300;
	assert(hold(b, 2, 0, 20, 0, 120, 0));
	CLOSE(b[1].axis[0].v, 120);
	b[1].axis[0].v = -300;
	assert(hold(b, 2, 0, 30, 0, -50, 0));
	CLOSE(b[1].axis[0].v, 0);

	/* A thin window crossed in a single event is carried, not tunnelled. */
	Glide c[] = {box(0, 0, 100, 100, 0, 0), box(150, 30, 2, 40, 0, 0)};
	assert(hold(c, 2, 0, 500, 0, 2400, 0));
	CLOSE(c[1].axis[0].p, 600);
	assert(!glide_overlap(&c[0], &c[1]));

	/* A chain closes up behind the pusher and stops where the push ends. */
	Glide d[] = {
		box(0, 0, 100, 100, 0, 0), box(105, 0, 50, 100, 0, 0),
		box(160, -20, 50, 100, 0, 0), box(300, 0, 50, 100, 0, 0),
	};
	Glide before[N(d)];
	for (size_t i = 0; i < N(d); i++)
		before[i] = d[i];
	assert(hold(d, N(d), 0, 100, 0, 600, 0));
	CLOSE(d[1].axis[0].p, 200);
	CLOSE(d[2].axis[0].p, 250);
	CLOSE(d[3].axis[0].p, 300);
	CLOSE(d[3].axis[0].v, 0);
	CLOSE(d[2].axis[0].v, 600);
	no_new_overlap(before, d, N(d), N(d));

	/* Against a fixed window the row stops and the pointer still wins:
	 * the held window overlaps instead of moving the fixed one. */
	Glide e[] = {box(0, 0, 100, 100, 0, 0), box(110, 0, 50, 100, 0, 0), fixed(170, 0, 10, 100)};
	assert(hold(e, 3, 0, 100, 0, 600, 0));
	CLOSE(e[1].axis[0].p, 120);
	CLOSE(e[2].axis[0].p, 170);
	/* The next frame settles the press against the fixed window. */
	e[0].mass = 0;
	glide_step(e, 3, 1.0 / 60, 0.4, 20);
	CLOSE(e[1].axis[0].p, 120);
	CLOSE(e[1].axis[0].v, 0);
	/* That overlap is now pre-existing: further moves leave it alone. */
	assert(!hold(e, 3, 0, 110, 0, 600, 0));
	CLOSE(e[1].axis[0].p, 120);

	/* A window already under the held one stays there. */
	Glide f[] = {box(0, 0, 100, 100, 0, 0), box(50, 50, 100, 100, 0, 0)};
	assert(!hold(f, 2, 0, 20, 0, 300, 0));
	CLOSE(f[1].axis[0].p, 50);

	/* Sliding past a corner: the neighbour moves only while it is touched,
	 * within one sub-step. In contact from x 105 until the held window's top
	 * passes y 10, it would stop at 110 exactly. */
	Glide g[] = {box(0, 0, 100, 100, 0, 0), box(105, -60, 50, 70, 0, 0)};
	assert(hold(g, 2, 0, 20, 20, 200, 200));
	assert(g[1].axis[0].p >= 110 - 1e-9 && g[1].axis[0].p <= 110 + GLIDE_SHOVE_STEP);
	CLOSE(g[1].axis[1].p, -60);

	/* Diagonal pushes move a neighbour along the contact normal only. */
	Glide h[] = {box(0, 0, 100, 100, 0, 0), box(104, 40, 50, 50, 0, 0)};
	assert(hold(h, 2, 0, 24, 16, 300, 200));
	CLOSE(h[1].axis[0].p, 124);
	CLOSE(h[1].axis[1].p, 40);
	CLOSE(h[1].axis[0].v, 300);
	CLOSE(h[1].axis[1].v, 0);
	(void)o;
}

static void
shove_events(void)
{
	/* One large event and many small ones end in the same place. */
	Glide one[] = {box(0, 0, 100, 100, 0, 0), box(130, 10, 40, 60, 0, 0), box(190, 0, 30, 100, 0, 0)};
	Glide many[N(one)];
	for (size_t i = 0; i < N(one); i++)
		many[i] = one[i];
	assert(hold(one, N(one), 0, 160, 0, 900, 0));
	for (int x = 1; x <= 160; x++)
		hold(many, N(many), 0, x, 0, 900, 0);
	compare(one, many, N(one));
	CLOSE(one[1].axis[0].p, 260);
	CLOSE(one[2].axis[0].p, 300);

	/* Rubbing back and forth never builds up speed. */
	Glide r[] = {box(0, 0, 100, 100, 0, 0), box(100, 0, 50, 50, 0, 0)};
	for (int i = 0; i < 200; i++) {
		hold(r, 2, 0, r[0].axis[0].p + 3, 0, 300, 0);
		assert(fabs(r[1].axis[0].v) <= 300 + 1e-9);
		r[0].mass = 0;
		glide_step(r, 2, 0.001, 0.4, 20);
		r[0].mass = 100 * 100;
		hold(r, 2, 0, r[0].axis[0].p - 2, 0, -300, 0);
		assert(fabs(r[1].axis[0].v) <= 300 + 1e-9);
		assert(r[0].axis[0].p + 100 <= r[1].axis[0].p + 1e-9);
	}

	/* Far from the origin the result is the same, to rounding. */
	Glide near[] = {box(0, 0, 100, 100, 0, 0), box(110, 30, 50, 40, 0, 0)};
	Glide far[] = {box(-4e6, 3e6, 100, 100, 0, 0), box(-4e6 + 110, 3e6 + 30, 50, 40, 0, 0)};
	hold(near, 2, 0, 37, 11, 500, 150);
	hold(far, 2, 0, -4e6 + 37, 3e6 + 11, 500, 150);
	assert(fabs(far[1].axis[0].p + 4e6 - near[1].axis[0].p) < 1e-6);
	assert(fabs(far[1].axis[1].p - 3e6 - near[1].axis[1].p) < 1e-6);

	/* Dialogs and shell windows are ghosts: the held window passes over them. */
	Glide g[] = {box(0, 0, 100, 100, 0, 0), box(120, 0, 50, 50, 0, 0)};
	g[1].ghost = true;
	assert(!hold(g, 2, 0, 80, 0, 600, 0));
	CLOSE(g[1].axis[0].p, 120);
}

static void
run_to_rest(Glide *a, size_t n, int hz)
{
	for (int frame = 0; frame < 30 * hz; frame++)
		if (!glide_step(a, n, 1.0 / hz, 0.4, 20))
			return;
	assert(!"never came to rest");
}

static void
driven(void)
{
	int rates[] = {60, 30, 75, 144, 240};
	Glide ref[3];
	for (size_t r = 0; r < N(rates); r++) {
		/* A driven body covers exactly L at v0 = L / tau + cutoff and carries
		 * a row along at its own speed, without a bounce. */
		Glide a[] = {
			box(0, 0, 100, 100, 300 / 0.4 + 20, 0),
			box(150, 20, 100, 60, 0, 0), box(260, -30, 100, 60, 0, 0),
		};
		a[0].driven = true;
		run_to_rest(a, N(a), rates[r]);
		CLOSE(a[0].axis[0].p, 300);
		CLOSE(a[1].axis[0].p, 400);
		CLOSE(a[2].axis[0].p, 500);
		CLOSE(energy(a, N(a)), 0);
		if (r == 0) {
			for (size_t i = 0; i < N(a); i++)
				ref[i] = a[i];
		} else
			compare(a, ref, N(a));
	}
	/* Irregular frame lengths agree with a single run to rest. */
	Glide x[] = {box(0, 0, 100, 100, 0, 640), box(30, 150, 60, 60, 0, 0), box(-50, 240, 90, 40, 0, -100)};
	Glide y[N(x)];
	double steps[] = {0.006, 0.033, 0.002, 0.017, 0.042, 0.1, 0.25};
	x[0].driven = true;
	for (size_t i = 0; i < N(x); i++)
		y[i] = x[i];
	glide_step(x, N(x), INFINITY, 0.4, 20);
	for (int i = 0; i < 40; i++)
		glide_step(y, N(y), steps[i % N(steps)], 0.4, 20);
	compare(x, y, N(x));

	/* A fixed window stops a driven body, and its receivers never pass it. */
	Glide w[] = {box(0, 0, 100, 100, 1000, 0), box(120, 0, 30, 100, 0, 0), fixed(250, -100, 20, 300)};
	w[0].driven = true;
	glide_step(w, 3, INFINITY, 0.4, 20);
	CLOSE(w[1].axis[0].p, 220);
	CLOSE(w[0].axis[0].p, 120);

	/* Driven bodies meeting head-on stop; one catching up carries the other. */
	Glide h[] = {box(0, 0, 100, 100, 800, 0), box(150, 0, 100, 100, -800, 0)};
	h[0].driven = h[1].driven = true;
	glide_step(h, 2, INFINITY, 0.4, 20);
	CLOSE(right(&h[0]), h[1].axis[0].p);
	CLOSE(h[0].axis[0].p, 25);
	Glide c[] = {box(0, 0, 100, 100, 900, 0), box(110, 0, 100, 100, 100, 0)};
	c[0].driven = c[1].driven = true;
	glide_step(c, 2, INFINITY, 0.4, 20);
	CLOSE(right(&c[0]), c[1].axis[0].p);
	CLOSE(c[0].axis[0].p, (900 - 20) * 0.4);

	/* A ghost neither stops nor is moved by anything. */
	Glide g[] = {box(0, 0, 100, 100, 500, 0), box(150, 0, 100, 100, 0, 0)};
	g[0].driven = true;
	g[1].ghost = true;
	glide_step(g, 2, INFINITY, 0.4, 20);
	CLOSE(g[0].axis[0].p, (500 - 20) * 0.4);
	CLOSE(g[1].axis[0].p, 150);
}

/* Plan every overlapped body, run to rest, then check s kept its place and is clear. */
static void
evict_all(Glide *a, size_t n, size_t s)
{
	Glide tmp[16], before[16];

	for (size_t i = 0; i < n; i++)
		before[i] = a[i];
	for (size_t i = 0; i < n; i++)
		glide_evict(a, tmp, n, i, s, 0.4, 20);
	run_to_rest(a, n, 144);
	CLOSE(a[s].axis[0].p, before[s].axis[0].p);
	CLOSE(a[s].axis[1].p, before[s].axis[1].p);
	no_new_overlap(before, a, n, s);
}

static void
evict(void)
{
	Glide tmp[8];
	/* Partial overlap leaves through the nearer side, by exactly the overlap. */
	Glide a[] = {box(0, 0, 200, 200, 0, 0), box(150, 40, 100, 100, 0, 0)};
	assert(!glide_evict(a, tmp, 2, 0, 0, 0.4, 20));
	assert(glide_evict(a, tmp, 2, 1, 0, 0.4, 20));
	CLOSE(a[1].axis[0].v, 50 / 0.4 + 20);
	CLOSE(a[1].axis[1].v, 0);
	run_to_rest(a, 2, 60);
	CLOSE(a[1].axis[0].p, 200);
	CLOSE(a[1].axis[1].p, 40);

	/* Coincident centres resolve the same way every time: the shorter axis,
	 * then +x before -x and +y before -y. */
	Glide b[] = {box(0, 0, 300, 200, 0, 0), box(0, 0, 300, 200, 0, 0)};
	assert(glide_evict(b, tmp, 2, 1, 0, 0.4, 20));
	CLOSE(b[1].axis[1].v, 200 / 0.4 + 20);
	Glide b2[] = {box(0, 0, 200, 200, 0, 0), box(80, 80, 40, 40, 0, 0)};
	assert(glide_evict(b2, tmp, 2, 1, 0, 0.4, 20));
	CLOSE(b2[1].axis[0].v, 120 / 0.4 + 20);
	evict_all(b2, 2, 0);
	CLOSE(b2[1].axis[0].p, 200);

	/* A large window behind the near side makes the longer free exit cheaper. */
	Glide c[] = {box(0, 0, 200, 200, 0, 0), box(150, 50, 100, 100, 0, 0), box(255, -100, 400, 400, 0, 0)};
	assert(glide_evict(c, tmp, 3, 1, 0, 0.4, 20));
	assert(c[1].axis[0].v == 0 && c[1].axis[1].v > 0);
	evict_all(c, 3, 0);
	CLOSE(c[2].axis[0].p, 255);

	/* With room, the near side still wins and the neighbour is carried along. */
	Glide d[] = {box(0, 0, 200, 200, 0, 0), box(150, 50, 100, 100, 0, 0), box(255, 60, 40, 40, 0, 0)};
	evict_all(d, 3, 0);
	CLOSE(d[1].axis[0].p, 200);
	CLOSE(d[2].axis[0].p, 300);

	/* A fixed window rules out the side it blocks. */
	Glide e[] = {box(0, 0, 200, 200, 0, 0), box(150, 40, 100, 100, 0, 0), fixed(250, -500, 10, 1000)};
	assert(glide_evict(e, tmp, 3, 1, 0, 0.4, 20));
	assert(e[1].axis[0].v == 0);
	evict_all(e, 3, 0);

	/* Boxed in by fixed windows, nothing moves at all. */
	Glide f[] = {
		box(0, 0, 200, 200, 0, 0), box(150, 40, 100, 100, 0, 0),
		fixed(250, -500, 10, 1000), fixed(-500, 140, 1000, 10), fixed(-500, 30, 1000, 10),
		fixed(-60, -500, 10, 1000),
	};
	assert(!glide_evict(f, tmp, N(f), 1, 0, 0.4, 20));
	assert(f[1].axis[0].v == 0 && f[1].axis[1].v == 0);

	/* A window already leaving keeps its course and only speeds up. */
	Glide g[] = {box(0, 0, 200, 200, 0, 0), box(150, 40, 100, 100, 0, 60)};
	g[1].driven = true;
	assert(glide_evict(g, tmp, 2, 1, 0, 0.4, 20));
	CLOSE(g[1].axis[1].v, 160 / 0.4 + 20);
	CLOSE(g[1].axis[0].v, 0);

	/* Ghosts are neither sent away nor in the way. */
	Glide h[] = {box(0, 0, 200, 200, 0, 0), box(150, 40, 100, 100, 0, 0)};
	h[1].ghost = true;
	assert(!glide_evict(h, tmp, 2, 1, 0, 0.4, 20));

	/* Several windows under a new one, a chain beyond them, and a second
	 * window opening over the first one while everything is still moving. */
	Glide s[] = {
		box(400, 300, 600, 400, 0, 0), box(350, 250, 300, 200, 0, 0), box(700, 500, 400, 300, 0, 0),
		box(380, 620, 250, 150, 0, 0), box(1110, 520, 200, 200, 0, 0), box(-400, 280, 300, 300, 0, 0),
	};
	evict_all(s, N(s), 0);
	for (size_t i = 1; i < N(s); i++)
		assert(glide_overlap(&s[0], &s[i]) < 1e-6);
	Glide t[] = {
		box(0, 0, 300, 200, 0, 0), box(250, 0, 200, 200, 0, 0), box(0, 0, 300, 200, 0, 0),
	};
	Glide tb[N(t)];
	for (size_t i = 0; i < N(t); i++)
		tb[i] = t[i];
	glide_evict(t, tmp, 2, 1, 0, 0.4, 20);
	glide_step(t, 2, 0.05, 0.4, 20);
	for (size_t i = 0; i < 3; i++)
		glide_evict(t, tmp, 3, i, 2, 0.4, 20);
	run_to_rest(t, 3, 60);
	CLOSE(t[2].axis[0].p, 0);
	assert(glide_overlap(&t[0], &t[2]) < 1e-6 && glide_overlap(&t[1], &t[2]) < 1e-6);
	no_new_overlap(tb, t, 3, 2);

	/* The second window must not send the first one onto the window still
	 * leaving it: that pair overlaps, so no sweep would keep them apart. */
	Glide u[] = {box(0, 0, 420, 320, 0, 0), box(50, 20, 400, 300, 0, 0), box(0, 0, 420, 320, 0, 0)};
	glide_evict(u, tmp, 2, 1, 0, 0.4, 20);
	CLOSE(u[1].axis[1].v, 300 / 0.4 + 20);
	glide_step(u, 2, 0.05, 0.4, 20);
	assert(glide_overlap(&u[0], &u[1]) > 0);
	for (size_t i = 0; i < 2; i++)
		glide_evict(u, tmp, 3, i, 2, 0.4, 20);
	assert(u[0].axis[1].v < 0);
	run_to_rest(u, 3, 60);
	assert(glide_overlap(&u[0], &u[1]) < 1e-6);
	assert(glide_overlap(&u[0], &u[2]) < 1e-6 && glide_overlap(&u[1], &u[2]) < 1e-6);
}

/* What inertia_spawn does for body s: plan the bodies it covers, most covered first. */
static void
spawn(Glide *a, Glide *tmp, size_t n, size_t s)
{
	bool done[16] = {0};

	for (size_t round = 0; round < n; round++) {
		size_t k = n;
		for (size_t i = 0; i < n; i++)
			if (!done[i] && i != s && glide_overlap(&a[i], &a[s]) > 0
					&& (k == n || glide_overlap(&a[i], &a[s]) > glide_overlap(&a[k], &a[s])))
				k = i;
		if (k == n)
			return;
		done[k] = true;
		glide_evict(a, tmp, n, k, s, 0.4, 20);
	}
}

/* The compositor's frames between two spawns: a body that stopped is no longer driven. */
static void
frames(Glide *a, size_t n, double seconds, int hz)
{
	for (int f = 0; f < seconds * hz; f++) {
		glide_step(a, n, 1.0 / hz, 0.4, 20);
		for (size_t i = 0; i < n; i++)
			if (!a[i].axis[0].v && !a[i].axis[1].v)
				a[i].driven = false;
	}
}

static void
carry(void)
{
	/* Carried: driven, overlapping, ahead and the same way. k rests with its right
	 * edge at 100 + 0.4 * (500 - 20) = 292, so the one ahead must travel 232. */
	Glide c[5] = {
		box(0, 0, 100, 100, 500, 0), box(60, 0, 100, 100, 300, 0),
		box(-60, 0, 100, 100, 300, 0), box(60, 0, 100, 100, 0, -300),
		box(60, 0, 100, 100, -300, 0),
	};

	for (size_t i = 0; i < N(c); i++)
		c[i].driven = true;
	glide_carry(c, N(c), 0.4, 20);
	CLOSE(c[1].axis[0].v, 232 / 0.4 + 20);
	CLOSE(c[2].axis[0].v, 300);
	CLOSE(c[3].axis[0].v, 0);
	CLOSE(c[3].axis[1].v, -300);
	CLOSE(c[4].axis[0].v, -300);
	c[1].axis[0].v = 300;
	c[1].driven = false;
	glide_carry(c, N(c), 0.4, 20);
	CLOSE(c[1].axis[0].v, 300);

	/* What the carried body overlaps ahead is carried in turn. */
	Glide r[3] = {
		box(0, 0, 100, 100, 500, 0), box(60, 0, 100, 100, 300, 0), box(150, 0, 100, 100, 300, 0),
	};

	for (size_t i = 0; i < N(r); i++)
		r[i].driven = true;
	glide_carry(r, N(r), 0.4, 20);
	CLOSE(r[1].axis[0].v, 232 / 0.4 + 20);
	CLOSE(r[2].axis[0].v, (60 + 232 + 100 - 150) / 0.4 + 20);

	/* The same chain listed front first takes more than one pass. */
	Glide q[3] = {
		box(150, 0, 100, 100, 300, 0), box(60, 0, 100, 100, 300, 0), box(0, 0, 100, 100, 500, 0),
	};

	for (size_t i = 0; i < N(q); i++)
		q[i].driven = true;
	glide_carry(q, N(q), 0.4, 20);
	CLOSE(q[1].axis[0].v, 232 / 0.4 + 20);
	CLOSE(q[0].axis[0].v, (60 + 232 + 100 - 150) / 0.4 + 20);

	/* A body already leaving that the next window speeds up carries too, from the next
	 * step: it now rests with its right edge at 200, past where the one ahead would have
	 * stopped. */
	Glide e[3] = {
		box(0, 0, 100, 100, 0, 0), box(40, 0, 100, 100, 100, 0), box(120, 0, 100, 100, 100, 0),
	}, tmp[3];

	e[1].driven = e[2].driven = true;
	assert(glide_evict(e, tmp, N(e), 1, 0, 0.4, 20));
	CLOSE(e[1].axis[0].v, 60 / 0.4 + 20);
	glide_carry(e, N(e), 0.4, 20);
	CLOSE(e[2].axis[0].v, (200 - 120) / 0.4 + 20);
}

/* Every step puts overlapping windows leaving the same way in order, not only the
 * eviction that set a speed: a faster one behind, or one an impact speeds up later,
 * would otherwise slide through the one ahead. */
static void
reconcile(void)
{
	/* Faster behind, never carried by an eviction. Without the step's carry they rest
	 * at 232 and 132, on each other. */
	Glide f[2] = { box(0, 0, 100, 100, 600, 0), box(60, 0, 100, 100, 200, 0) };

	f[0].driven = f[1].driven = true;
	frames(f, N(f), 5, 144);
	assert(glide_overlap(&f[0], &f[1]) < 1e-6);
	assert(f[1].axis[0].p >= f[0].axis[0].p + 100 - 1e-6);

	/* An impact from behind: b2 hits b0, which then moves at 900 still overlapping b1,
	 * whose speed was only enough to clear b0 at 100. */
	Glide h[3] = {
		box(0, 0, 100, 100, 100, 0), box(60, 0, 100, 100, (0 + 32 + 100 - 60) / 0.4 + 20, 0),
		box(-150, 0, 100, 100, 900, 0),
	};

	for (size_t i = 0; i < N(h); i++)
		h[i].driven = true;
	frames(h, N(h), 5, 144);
	for (size_t i = 0; i < N(h); i++)
		for (size_t j = i + 1; j < N(h); j++)
			assert(glide_overlap(&h[i], &h[j]) < 1e-6);
	assert(h[2].axis[0].p < h[0].axis[0].p && h[0].axis[0].p < h[1].axis[0].p);

	/* The other way along y. Left alone: a pair moving apart, a pair on different rows
	 * (sweeps handle contact there) and a body with motion on both axes. */
	Glide y[2] = { box(0, 300, 100, 100, 0, -700), box(0, 250, 100, 100, 0, -150) };
	Glide o[6] = {
		box(0, 0, 100, 100, -300, 0), box(60, 0, 100, 100, 300, 0),
		box(0, 200, 100, 100, 500, 0), box(60, 320, 100, 100, 300, 0),
		box(0, 500, 100, 100, 500, 0), box(60, 500, 100, 100, 300, 50),
	};

	y[0].driven = y[1].driven = true;
	frames(y, N(y), 5, 144);
	assert(glide_overlap(&y[0], &y[1]) < 1e-6 && y[1].axis[1].p < y[0].axis[1].p);
	for (size_t i = 0; i < N(o); i++)
		o[i].driven = true;
	glide_carry(o, N(o), 0.4, 20);
	CLOSE(o[0].axis[0].v, -300);
	CLOSE(o[1].axis[0].v, 300);
	CLOSE(o[3].axis[0].v, 300);
	CLOSE(o[5].axis[0].v, 300);
}

/* A quick run of Super+Return: identical centred windows opened while the previous
 * ones are still leaving. None may come to rest on another, and the run ends as a
 * slow one does, where each window has stopped before the next opens. */
static void
burst(void)
{
	double gaps[] = {0.05, 0.1, 0.15, 0.25, 0.4};
	int hz[] = {60, 144};

	for (size_t g = 0; g < N(gaps); g++)
		for (size_t r = 0; r < N(hz); r++) {
			Glide a[9], slow[9], tmp[9];
			size_t n = 0;

			for (int k = 0; k < 9; k++) {
				if (n) {
					frames(a, n, gaps[g], hz[r]);
					frames(slow, n, 30, hz[r]);
				}
				slow[n] = a[n] = box(556, 236, 808, 608, 0, 0);
				n++;
				spawn(a, tmp, n, n - 1);
				spawn(slow, tmp, n, n - 1);
			}
			frames(a, n, 30, hz[r]);
			frames(slow, n, 30, hz[r]);
			for (size_t i = 0; i < n; i++) {
				assert(!a[i].axis[0].v && !a[i].axis[1].v);
				for (size_t j = i + 1; j < n; j++)
					if (glide_overlap(&a[i], &a[j]) >= 1e-6) {
						fprintf(stderr, "burst gap %.2f s at %d Hz: windows %zu and %zu overlap\n",
							gaps[g], hz[r], i, j);
						assert(!"windows overlap after a burst");
					}
			}
			for (size_t i = 0; i < n; i++) {
				assert(fabs(a[i].axis[0].p - slow[i].axis[0].p) < 1e-3);
				assert(fabs(a[i].axis[1].p - slow[i].axis[1].p) < 1e-3);
			}
			CLOSE(a[n - 1].axis[0].p, 556);
			CLOSE(a[n - 1].axis[1].p, 236);
		}
}

/* Random bursts of new windows through a model of the compositor: inertia_gather,
 * inertia_spawn's order and inertia_publish's rounding, at 144 Hz. A run opens 3 to 10
 * windows of random size near the centre, 0.02 to 0.3 s apart; its slow twin opens the same
 * windows 5 s apart, each settled before the next. Seeds are portable (xorshift64). */
typedef struct {
	double x, y, fx, fy, vx, vy, w, h;
	bool moving, leaving;
	int id;
} Win;

static Win wins[16];
static Glide scene[32];
static size_t nwins;
static uint64_t rng;
static bool tracing;

static double
uniform(double lo, double hi)
{
	rng ^= rng << 13;
	rng ^= rng >> 7;
	rng ^= rng << 17;
	return lo + (hi - lo) * (double)(rng >> 11) * 0x1.0p-53;
}

static void
model_gather(void)
{
	for (size_t i = 0; i < nwins; i++) {
		const Win *c = &wins[i];

		scene[i] = (Glide){
			.axis = {
				{c->x + (c->moving ? c->fx : 0), c->w, c->moving ? c->vx : 0, 0},
				{c->y + (c->moving ? c->fy : 0), c->h, c->moving ? c->vy : 0, 0},
			},
			.mass = c->w * c->h,
			.driven = c->moving && c->leaving,
		};
	}
}

/* Whole positions; the fraction and the velocity are kept while the scene moves. */
static bool
model_publish(void)
{
	bool active = false;

	for (size_t i = 0; i < nwins; i++)
		active |= scene[i].axis[0].v || scene[i].axis[1].v;
	for (size_t i = 0; i < nwins; i++) {
		Win *c = &wins[i];
		const Glide *b = &scene[i];
		double x, y;

		if (!c->moving && b->axis[0].p == c->x && b->axis[1].p == c->y
				&& !b->axis[0].v && !b->axis[1].v)
			continue;
		x = floor(b->axis[0].p + 0.5);
		y = floor(b->axis[1].p + 0.5);
		c->fx = b->axis[0].p - x;
		c->fy = b->axis[1].p - y;
		c->vx = b->axis[0].v;
		c->vy = b->axis[1].v;
		c->moving = active;
		c->leaving = b->driven && (b->axis[0].v || b->axis[1].v);
		c->x = x;
		c->y = y;
	}
	return active;
}

/* The new window is index 0, as at the head of the compositor's client list. */
static void
model_spawn(void)
{
	size_t n = nwins, prev = 0;
	double last = INFINITY;
	bool moved = false;

	model_gather();
	for (;;) {
		size_t k = n;
		double most = 0;

		for (size_t i = 1; i < n; i++) {
			double o = glide_overlap(&scene[i], &scene[0]);

			if (o && (o < last || (o == last && i > prev)) && (k == n || o > most)) {
				k = i;
				most = o;
			}
		}
		if (k == n)
			break;
		moved |= glide_evict(scene, scene + n, n, k, 0, 0.4, 20);
		if (tracing)
			printf("  id%d leaves at (%.1f, %.1f)\n", wins[k].id,
				scene[k].axis[0].v, scene[k].axis[1].v);
		last = most;
		prev = k;
	}
	if (moved)
		model_publish();
}

static void
model_frames(double seconds)
{
	for (int f = 0; f < seconds * 144; f++) {
		model_gather();
		glide_step(scene, nwins, 1.0 / 144, 0.4, 20);
		if (!model_publish())
			return; /* at rest: later frames change nothing */
	}
}

static void
model_show(const char *when)
{
	printf("%s\n", when);
	for (size_t i = 0; i < nwins; i++)
		printf("  id%d %g,%g %gx%g v=(%.1f, %.1f)%s\n", wins[i].id, wins[i].x, wins[i].y,
			wins[i].w, wins[i].h, wins[i].moving ? wins[i].vx : 0,
			wins[i].moving ? wins[i].vy : 0, wins[i].moving && wins[i].leaving ? " leaving" : "");
}

/* Returns how many pairs overlap once everything has settled. */
static int
model_run(uint64_t seed, bool slow, size_t *count, double *gap)
{
	int bad = 0;

	rng = seed * 0x9E3779B97F4A7C15u + 1;
	nwins = 0;
	*count = 3 + (size_t)uniform(0, 8);
	*gap = uniform(0.02, 0.3);
	for (size_t k = 0; k < *count; k++) {
		double w, h, x, y;
		char when[48];

		if (nwins)
			model_frames(slow ? 5 : *gap);
		memmove(&wins[1], &wins[0], nwins * sizeof(*wins));
		w = floor(uniform(300, 900));
		h = floor(uniform(200, 700));
		x = floor(960 - w / 2 + uniform(-150, 150));
		y = floor(540 - h / 2 + uniform(-150, 150));
		wins[0] = (Win){ .x = x, .y = y, .w = w, .h = h, .id = (int)k };
		nwins++;
		if (tracing)
			printf("id%zu opens\n", k);
		model_spawn();
		snprintf(when, sizeof(when), "after id%zu opened", k);
		if (tracing)
			model_show(when);
	}
	model_frames(30);
	if (tracing)
		model_show("at rest");
	for (size_t i = 0; i < nwins; i++)
		for (size_t j = i + 1; j < nwins; j++) {
			Glide a = box(wins[i].x, wins[i].y, wins[i].w, wins[i].h, 0, 0);
			Glide b = box(wins[j].x, wins[j].y, wins[j].w, wins[j].h, 0, 0);

			if (glide_overlap(&a, &b) > 0) {
				bad++;
				if (tracing)
					printf("OVERLAP id%d id%d\n", wins[i].id, wins[j].id);
			}
		}
	return bad;
}

/* Prints each seed that ends with an overlap; returns the runs that did, fast and slow. */
static void
model_bursts(uint64_t runs, bool verbose, int *fast, int *slow)
{
	*fast = *slow = 0;
	for (uint64_t seed = 1; seed <= runs; seed++) {
		size_t count;
		double gap;
		int f = model_run(seed, false, &count, &gap), w = model_run(seed, true, &count, &gap);

		*fast += f > 0;
		*slow += w > 0;
		if (verbose && (f || w))
			printf("seed %llu: %zu windows, %.3f s apart: fast %d, slow %d\n",
				(unsigned long long)seed, count, gap, f, w);
	}
}

/* Known residuals, docs/LILITH_BACKLOG.md (LB-2). Measured on 4acbf28+33: no overlap after
 * the 3000 fast runs, two after slow ones (seeds 223 and 2657). Lower these bounds once it is
 * fixed, never raise them. */
static void
random_bursts(void)
{
	int fast, slow;

	model_bursts(3000, false, &fast, &slow);
	assert(fast == 0 && slow <= 2);
}

/* Two windows on a tether, for a while. Returns how far apart their near edges end. */
static double
drawn(Glide *a, Glide *b, bool held, double limit, double seconds, double *fastest)
{
	Glide g[4];
	double dt = 1.0 / 60;

	*fastest = 0;
	for (double t = 0; t < seconds; t += dt) {
		double far = b->axis[0].p - a->axis[0].p - a->axis[0].size;
		glide_tug(held ? NULL : a, b, 1, 0, far - limit, dt);
		g[0] = *a;
		g[1] = *b;
		glide_step(g, 2, dt, 0.4, 20);
		*a = g[0];
		*b = g[1];
		*fastest = fmax(*fastest, fabs(b->axis[0].v));
	}
	return b->axis[0].p - a->axis[0].p - a->axis[0].size;
}

static void
tug(void)
{
	Glide a = box(0, 0, 400, 300, 0, 0), b = box(1400, 0, 400, 300, 0, 0), big = box(1400, 0, 1200, 900, 0, 0);
	Glide was[2] = {a, b};
	double fast, slow, far, p;

	/* Loose, or within the slack: nothing. */
	assert(!glide_tug(&a, &b, 1, 0, GLIDE_TUG_SLACK, 0.016));
	assert(!glide_tug(NULL, NULL, 1, 0, 500, 0.016));
	compare(was, (Glide[]){a, b}, 2);
	/* Nothing is made of it: what one gets the other gives. */
	assert(glide_tug(&a, &b, 0.6, 0.8, 500, 0.016));
	CLOSE(a.axis[0].v + b.axis[0].v, 0);
	CLOSE(a.axis[1].v + b.axis[1].v, 0);
	assert(a.axis[0].v > 0 && b.axis[0].v < 0);
	/* Nor across it. */
	CLOSE(a.axis[0].v * 0.8 - a.axis[1].v * 0.6, 0);
	/* The heavy one gives less. */
	a = was[0];
	assert(glide_tug(&a, &big, 1, 0, 500, 0.016));
	assert(-big.axis[0].v * 8 < a.axis[0].v);
	CLOSE(a.axis[0].v * a.mass + big.axis[0].v * big.mass, 0);
	/* It comes within the limit, is not flung against the other one, and stands. */
	a = was[0];
	b = was[1];
	far = drawn(&a, &b, true, 300, 3, &fast);
	assert(far > 200 && far <= 300 + GLIDE_TUG_SLACK);
	CLOSE(b.axis[0].v, 0);
	/* So does a heavy one, more slowly. */
	a = was[0];
	big = box(1400, 0, 1200, 900, 0, 0);
	p = big.axis[0].p;
	far = drawn(&a, &big, true, 300, 3, &slow);
	assert(big.axis[0].p < p && far > 150 && far <= 300 + GLIDE_TUG_SLACK && slow < fast);
	/* Both of them, if nobody holds one. */
	a = was[0];
	b = was[1];
	drawn(&a, &b, false, 300, 3, &fast);
	assert(a.axis[0].p > 100 && b.axis[0].p < 1300);
	/* What comes too fast is slowed down. */
	b = box(1400, 0, 400, 300, -3000, 0);
	assert(glide_tug(NULL, &b, 1, 0, 40, 0.016));
	assert(b.axis[0].v > -3000);
}

static void
haul(void)
{
	double to[2] = {100, 50}, dt = 1.0 / 60, from[] = {130, 900, 9000};

	for (size_t i = 0; i < N(from); i++) {
		Glide g = box(from[i], 400, 400, 300, 0, 0);
		double t = 0, was = INFINITY;

		while (!glide_haul(&g, to, t, dt)) {
			double far = hypot(g.axis[0].p - to[0], g.axis[1].p - to[1]);
			/* Straight there, never past it, and soon. */
			assert(far < was && t < 1.1);
			was = far;
			g.driven = true;
			glide_step(&g, 1, dt, 0.4, 20);
			t += dt;
		}
		CLOSE(g.axis[0].p, to[0]);
		CLOSE(g.axis[1].p, to[1]);
		CLOSE(g.axis[0].v, 0);
	}
}

int
main(int argc, char **argv)
{
	if (argc == 3 && !strcmp(argv[1], "bursts")) {
		int fast, slow;
		uint64_t runs = strtoull(argv[2], NULL, 10);

		model_bursts(runs, true, &fast, &slow);
		printf("%llu runs: %d fast and %d slow ended with an overlap\n",
			(unsigned long long)runs, fast, slow);
		return 0;
	}
	if (argc == 4 && !strcmp(argv[1], "trace")) {
		size_t count;
		double gap;

		tracing = true;
		model_run(strtoull(argv[2], NULL, 10), !strcmp(argv[3], "slow"), &count, &gap);
		return 0;
	}
	if (argc > 1) {
		fputs("usage: inertia [bursts RUNS | trace SEED fast|slow]\n", stderr);
		return 2;
	}
	impact();
	free_motion();
	chains();
	contacts();
	translated();
	puts("PASS inertial window collisions");
	shove();
	shove_events();
	puts("PASS drag shoves");
	driven();
	evict();
	carry();
	reconcile();
	burst();
	random_bursts();
	puts("PASS spawn evictions");
	tug();
	haul();
	puts("PASS tethers");
	return 0;
}
