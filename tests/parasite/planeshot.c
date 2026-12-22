/* Read the hardware cursor image back through ext-image-copy-capture.
 *   planeshot FRAMES MS FILE [SCALE]   raw: int32 width, height, hx, hy, then ARGB
 * SCALE picks the output by its scale. Gives up after ten seconds. */
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>
#include "capture.h"
#include "source.h"

static struct wl_shm *shm;
static struct wl_seat *seat;
static struct wl_output *output;
static int scale;
static struct ext_output_image_capture_source_manager_v1 *sources;
static struct ext_image_copy_capture_manager_v1 *captures;
static int32_t size[2], hot[2];
static int constrained, done;

static void o_geo(void *d, struct wl_output *o, int32_t x, int32_t y, int32_t w, int32_t h, int32_t s, const char *a, const char *b, int32_t t) {}
static void o_mode(void *d, struct wl_output *o, uint32_t f, int32_t w, int32_t h, int32_t r) {}
static void o_done(void *d, struct wl_output *o) {}
static void o_scale(void *d, struct wl_output *o, int32_t s) { if (!output && (!scale || s == scale)) output = o; }
static const struct wl_output_listener screen = {.geometry = o_geo, .mode = o_mode, .done = o_done, .scale = o_scale};

static void
add(void *d, struct wl_registry *r, uint32_t name, const char *i, uint32_t v)
{
	if (!strcmp(i, "wl_shm")) shm = wl_registry_bind(r, name, &wl_shm_interface, 1);
	if (!strcmp(i, "wl_seat")) seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
	if (!strcmp(i, "wl_output"))
		wl_output_add_listener(wl_registry_bind(r, name, &wl_output_interface, 2), &screen, NULL);
	if (!strcmp(i, ext_output_image_capture_source_manager_v1_interface.name))
		sources = wl_registry_bind(r, name, &ext_output_image_capture_source_manager_v1_interface, 1);
	if (!strcmp(i, ext_image_copy_capture_manager_v1_interface.name))
		captures = wl_registry_bind(r, name, &ext_image_copy_capture_manager_v1_interface, 1);
}
static void gone(void *d, struct wl_registry *r, uint32_t n) {}
static const struct wl_registry_listener registry = {add, gone};
static void c_enter(void *d, struct ext_image_copy_capture_cursor_session_v1 *s) {}
static void c_pos(void *d, struct ext_image_copy_capture_cursor_session_v1 *s, int32_t x, int32_t y) {}
static void c_hot(void *d, struct ext_image_copy_capture_cursor_session_v1 *s, int32_t x, int32_t y) { hot[0] = x; hot[1] = y; }
static const struct ext_image_copy_capture_cursor_session_v1_listener cursor = {c_enter, c_enter, c_pos, c_hot};
static void s_size(void *d, struct ext_image_copy_capture_session_v1 *s, uint32_t w, uint32_t h) { size[0] = (int)w; size[1] = (int)h; }
static void s_shm(void *d, struct ext_image_copy_capture_session_v1 *s, uint32_t f) {}
static void s_dev(void *d, struct ext_image_copy_capture_session_v1 *s, struct wl_array *a) {}
static void s_dma(void *d, struct ext_image_copy_capture_session_v1 *s, uint32_t f, struct wl_array *a) {}
static void s_done(void *d, struct ext_image_copy_capture_session_v1 *s) { constrained = 1; }
static const struct ext_image_copy_capture_session_v1_listener session = {s_size, s_shm, s_dev, s_dma, s_done, s_done};
static void f_tr(void *d, struct ext_image_copy_capture_frame_v1 *f, uint32_t t) {}
static void f_dmg(void *d, struct ext_image_copy_capture_frame_v1 *f, int32_t x, int32_t y, int32_t w, int32_t h) {}
static void f_time(void *d, struct ext_image_copy_capture_frame_v1 *f, uint32_t a, uint32_t b, uint32_t c) {}
static void f_ready(void *d, struct ext_image_copy_capture_frame_v1 *f) { done = 1; }
static void f_fail(void *d, struct ext_image_copy_capture_frame_v1 *f, uint32_t r) { done = r == EXT_IMAGE_COPY_CAPTURE_FRAME_V1_FAILURE_REASON_BUFFER_CONSTRAINTS ? 2 : -1; }
static const struct ext_image_copy_capture_frame_v1_listener frame = {f_tr, f_dmg, f_time, f_ready, f_fail};

int
main(int argc, char **argv)
{
	struct wl_display *dpy = wl_display_connect(NULL);
	struct ext_image_copy_capture_cursor_session_v1 *cs;
	struct ext_image_copy_capture_session_v1 *s;
	FILE *out;
	int n, ms;

	assert(dpy && argc >= 4 && (out = fopen(argv[3], "wb")));
	n = atoi(argv[1]);
	ms = atoi(argv[2]);
	scale = argc > 4 ? atoi(argv[4]) : 0;
	alarm(10);
	wl_registry_add_listener(wl_display_get_registry(dpy), &registry, NULL);
	wl_display_roundtrip(dpy);
	wl_display_roundtrip(dpy);
	assert(shm && seat && output && sources && captures);
	cs = ext_image_copy_capture_manager_v1_create_pointer_cursor_session(captures,
			ext_output_image_capture_source_manager_v1_create_source(sources, output), wl_seat_get_pointer(seat));
	ext_image_copy_capture_cursor_session_v1_add_listener(cs, &cursor, NULL);
	s = ext_image_copy_capture_cursor_session_v1_get_capture_session(cs);
	ext_image_copy_capture_session_v1_add_listener(s, &session, NULL);
	while (!constrained && wl_display_dispatch(dpy) >= 0)
		;
	while (n-- > 0) {
		size_t bytes = (size_t)size[0] * (size_t)size[1] * 4;
		int fd = memfd_create("shot", 0);
		void *map;
		struct wl_buffer *b;
		struct ext_image_copy_capture_frame_v1 *f = ext_image_copy_capture_session_v1_create_frame(s);
		assert(ftruncate(fd, (off_t)bytes) == 0);
		map = mmap(NULL, bytes, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
		b = wl_shm_pool_create_buffer(wl_shm_create_pool(shm, fd, (int)bytes), 0, size[0], size[1], size[0] * 4, 0);
		ext_image_copy_capture_frame_v1_add_listener(f, &frame, NULL);
		ext_image_copy_capture_frame_v1_attach_buffer(f, b);
		ext_image_copy_capture_frame_v1_damage_buffer(f, 0, 0, size[0], size[1]);
		ext_image_copy_capture_frame_v1_capture(f);
		for (done = 0; !done && wl_display_dispatch(dpy) >= 0;)
			;
		if (done < 0)
			return 1;
		if (done == 1) {
			fwrite(size, 4, 2, out);
			fwrite(hot, 4, 2, out);
			fwrite(map, 1, bytes, out);
		} else {
			n++; /* a headless plane changes size with its image */
		}
		ext_image_copy_capture_frame_v1_destroy(f);
		munmap(map, bytes);
		close(fd);
		usleep((useconds_t)ms * 1000);
	}
	return fclose(out);
}
