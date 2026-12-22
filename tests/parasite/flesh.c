/* Exercise the compositor's sprite and metamorphosis code without Lilith.
 *   flesh PACK check            every pair of forms, interruptions, recognition
 *   flesh PACK film HOLD NAME...   raw 48x48 ink frames of a walk through the forms,
 *                                  each shown for HOLD frames */
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "cursor_flesh.h"

static int
changed(const uint8_t *a, const uint8_t *b)
{
	int i, n = 0;
	for (i = 0; i < FLESH_ROOM * FLESH_ROOM; i++)
		n += a[i] != b[i];
	return n;
}

static int
mass(const uint8_t *a)
{
	int i, n = 0;
	for (i = 0; i < FLESH_ROOM * FLESH_ROOM; i++)
		n += a[i] > FleshEdge;
	return n;
}

static uint32_t
other_palette(const void *sprite, int x, int y)
{
	uint32_t ink = flesh_nibble(sprite, x, y);
	return ink ? 0xff000000u + ink * 7919 : 0;
}

static uint32_t
photo(const void *unused, int x, int y)
{
	(void)unused;
	return 0xff000000u + (uint32_t)(x * y);
}

static int
check(void)
{
	static uint8_t before[FLESH_ROOM * FLESH_ROOM], last[FLESH_ROOM * FLESH_ROOM];
	struct timespec t0, t1;
	uint32_t a, b;
	int steps = 0, pairs = 0, thin = 0, still = 0, mid = FLESH_ROOM / 2 * FLESH_ROOM + FLESH_ROOM / 2;
	double us, worst = 0, total = 0, flow = 0;

	for (a = 0; a < flesh.count; a++) {
		const struct flesh_shape *s = &flesh.shapes[a];
		/* The same drawing in other colours is ours. One pixel off is not. */
		uint64_t hash = flesh_hash(other_palette, flesh_sprite(s, 0));
		uint8_t edited[FLESH_CELLS / 2];
		if (flesh_recognise(hash) != s) {
			printf("%s is not recognised\n", s->name);
			return 1;
		}
		memcpy(edited, flesh_sprite(s, 0), sizeof(edited));
		edited[140] ^= 1;
		if (flesh_recognise(flesh_hash(other_palette, edited))) {
			printf("%s: foreign artwork accepted\n", s->name);
			return 1;
		}
	}
	if (flesh_recognise(flesh_hash(photo, NULL)))
		return 1;
	for (a = 0; a < flesh.count; a++) {
		for (b = 0; b < flesh.count; b++) {
			const struct flesh_shape *from = &flesh.shapes[a], *to = &flesh.shapes[b];
			int low, m;
			if (a == b)
				continue;
			flesh_place(flesh_room, from, 7);
			memcpy(before, flesh_room, sizeof(before));
			low = mass(before);
			clock_gettime(CLOCK_MONOTONIC, &t0);
			flesh_melt(to, FLESH_STEPS - 1);
			clock_gettime(CLOCK_MONOTONIC, &t1);
			us = (double)(t1.tv_sec - t0.tv_sec) * 1e6 + (double)(t1.tv_nsec - t0.tv_nsec) / 1e3;
			total += us;
			worst = us > worst ? us : worst;
			pairs++;
			memcpy(last, before, sizeof(last));
			while (clock_gettime(CLOCK_MONOTONIC, &t0), flesh_flow()) {
				clock_gettime(CLOCK_MONOTONIC, &t1);
				flow += (double)(t1.tv_sec - t0.tv_sec) * 1e6 + (double)(t1.tv_nsec - t0.tv_nsec) / 1e3;
				still += !changed(last, flesh_room);
				if (flesh_room[mid] != FleshBone) {
					printf("%s > %s: step %d\n", from->name, to->name, melt.step);
					return 1;
				}
				m = mass(flesh_room);
				low = m < low ? m : low;
				memcpy(last, flesh_room, sizeof(last));
				steps++;
			}
			thin += low < 25;
			/* Interrupt half way and turn back. */
			flesh_place(flesh_room, from, 7);
			flesh_melt(to, 0);
			flesh_flow();
			flesh_flow();
			memcpy(last, flesh_room, sizeof(last));
			flesh_melt(from, 0);
			flesh_flow();
			if (changed(last, flesh_room) > 420) {
				printf("%s > %s: interruption jumps %d cells\n", from->name, to->name, changed(last, flesh_room));
				return 1;
			}
		}
	}
	printf("%d pairs, %d frames, %d of them still, %d pairs nearly vanish\n", pairs, steps, still, thin);
	if (still * 100 > steps)
		return 1;
	printf("melt %.1f us mean %.1f us worst, flow %.1f us\n", total / pairs, worst, flow / steps);
	clock_gettime(CLOCK_MONOTONIC, &t0);
	for (a = 0; a < 20000; a++) {
		static uint32_t px[FLESH_CELLS];
		flesh_paint(px, FLESH_N, &flesh.shapes[a % flesh.count], a, 1);
		before[a % 7] ^= (uint8_t)px[a % FLESH_CELLS];
	}
	clock_gettime(CLOCK_MONOTONIC, &t1);
	printf("paint %.2f us\n", ((double)(t1.tv_sec - t0.tv_sec) * 1e9 + (double)(t1.tv_nsec - t0.tv_nsec)) / 2e7);
	return 0;
}

int
main(int argc, char **argv)
{
	FILE *f = argc > 2 ? fopen(argv[1], "rb") : NULL;
	long size;
	uint8_t *data;
	int i, k;

	if (!f || fseek(f, 0, SEEK_END) || (size = ftell(f)) <= 0)
		return 2;
	rewind(f);
	data = malloc((size_t)size);
	if (fread(data, 1, (size_t)size, f) != (size_t)size || flesh_open(data, (size_t)size - 1)
			|| !flesh_open(data, (size_t)size))
		return 3;
	fclose(f);
	if (!strcmp(argv[2], "check"))
		return check();
	for (i = 4; i < argc; i++) {
		const struct flesh_shape *s = flesh_find(argv[i]);
		unsigned frame = 0;
		if (!s)
			return 4;
		if (i > 4) {
			flesh_melt(s, FLESH_STEPS - 1);
			while (flesh_flow()) {
				fwrite(flesh_room, sizeof(flesh_room), 1, stdout);
				frame++;
			}
		}
		for (k = 0; k < atoi(argv[3]); k++, frame++) {
			flesh_place(flesh_room, s, frame);
			fwrite(flesh_room, sizeof(flesh_room), 1, stdout);
		}
	}
	return 0;
}
