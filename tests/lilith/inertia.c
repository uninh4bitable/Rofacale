/* Exercise the compositor's actual solver without a display, clients or a clock. */
#include <assert.h>
#include <math.h>
#include <stdio.h>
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

int
main(void)
{
	impact();
	free_motion();
	chains();
	contacts();
	translated();
	puts("PASS inertial window collisions");
	return 0;
}
