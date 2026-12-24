/* What wlroots asks of the cursor plane, commit by commit, against a kernel that keeps one rule of
 * drm_atomic_helper_setup_commit(): a plane that was committed without a CRTC is busy until the
 * worker of that commit has ended, which is after the event of its frame. */
#include "backend/drm/atomic.c"
#include <errno.h>
#include <string.h>

enum { CONN = 1, CRTC, PRIMARY, CURSOR };
enum { P_CRTC_ID = 10, P_FB_ID, P_OTHER };
#define CHECK(x) do { if (!(x)) { fprintf(stderr, "cursor-plane.c:%d: %s\n", __LINE__, #x); exit(1); } } while (0)

struct _drmModeAtomicReq { bool cursor; uint64_t cursor_crtc; };
static struct { bool working, cursor_in, cursor_on; } kernel;
static bool visible;

drmModeAtomicReq *drmModeAtomicAlloc(void) { return calloc(1, sizeof(drmModeAtomicReq)); }
void drmModeAtomicFree(drmModeAtomicReq *r) { free(r); }
int drmModeAtomicAddProperty(drmModeAtomicReq *r, uint32_t id, uint32_t prop, uint64_t v) {
	r->cursor |= id == CURSOR;
	if (id == CURSOR && prop == P_CRTC_ID) r->cursor_crtc = v;
	return 1;
}
int drmModeAtomicCommit(int fd, drmModeAtomicReq *const r, uint32_t flags, void *data) {
	if ((flags & DRM_MODE_ATOMIC_NONBLOCK) && r->cursor && kernel.working) {
		errno = EBUSY;
		return -EBUSY;
	}
	kernel.cursor_in = r->cursor;
	if (r->cursor) kernel.cursor_on = r->cursor_crtc != 0;
	kernel.working = r->cursor && !r->cursor_crtc;
	return 0;
}
int drmModeCreatePropertyBlob(int fd, const void *d, size_t n, uint32_t *id) { *id = 7; return 0; }
int drmModeDestroyPropertyBlob(int fd, uint32_t id) { return 0; }
bool drm_connector_is_cursor_visible(struct wlr_drm_connector *conn) { return visible; }
bool drm_legacy_crtc_set_gamma(struct wlr_drm_backend *d, struct wlr_drm_crtc *c, size_t n, uint16_t *l) { return true; }
bool wlr_buffer_get_dmabuf(struct wlr_buffer *b, struct wlr_dmabuf_attributes *a) { return false; }
int wlr_drm_syncobj_timeline_export_sync_file(struct wlr_drm_syncobj_timeline *t, uint64_t p) { return -1; }
bool wlr_drm_syncobj_timeline_import_sync_file(struct wlr_drm_syncobj_timeline *t, uint64_t p, int fd) { return true; }
void _wlr_log(enum wlr_log_importance v, const char *fmt, ...) {}

static struct wlr_drm_plane primary = {.id = PRIMARY, .props = {.fb_id = P_FB_ID, .crtc_id = P_CRTC_ID}};
static struct wlr_drm_plane cursor = {.id = CURSOR, .props = {.fb_id = P_FB_ID, .crtc_id = P_CRTC_ID}};
static struct wlr_drm_crtc crtc = {.id = CRTC, .primary = &primary, .cursor = &cursor};
static struct wlr_drm_backend drm;
static struct wlr_drm_connector conn = {.id = CONN, .backend = &drm, .crtc = &crtc, .name = "TEST-1"};

/* The event of a frame is out. Its worker ends later, unless there is time. */
static void rest(void) { kernel.working = false; }

static bool frame(bool cursor_visible, bool modeset, bool active, bool test) {
	struct wlr_buffer buf = {.width = 64, .height = 64};
	struct wlr_drm_fb fb = {.id = 5, .wlr_buf = &buf};
	struct wlr_output_state base = {0};
	struct wlr_drm_connector_state cs = {.connector = &conn, .base = &base, .active = active,
		.primary_fb = &fb, .cursor_fb = &fb, .out_fence_fd = -1};
	struct wlr_drm_device_state ds = {.modeset = modeset, .nonblock = !modeset, .connectors = &cs, .connectors_len = 1};
	visible = cursor_visible;
	return atomic_device_commit(&drm, &ds, NULL, 0, test);
}

int main(void) {
	/* Who had the screen before may have left a cursor on it. */
	kernel.cursor_on = true;
	CHECK(frame(false, true, true, false) && kernel.cursor_in && !kernel.cursor_on);
	/* Hidden, one prompt frame after another. */
	for (int i = 0; i < 5; i++) CHECK(frame(false, false, true, false));
	rest();
	/* Shown: in every commit, for it may have moved. */
	for (int i = 0; i < 3; i++) CHECK(frame(true, false, true, false) && kernel.cursor_in && kernel.cursor_on);
	/* A test must not count as done, nor a commit that failed. */
	CHECK(frame(false, false, true, true));
	kernel.cursor_on = true, kernel.working = true;
	CHECK(!frame(false, false, true, false));
	rest();
	CHECK(frame(false, false, true, false) && kernel.cursor_in && !kernel.cursor_on);
	for (int i = 0; i < 5; i++) CHECK(frame(false, false, true, false) && !kernel.cursor_in);
	/* Another master in between: the modeset that follows says it again. */
	kernel.cursor_on = true;
	CHECK(frame(false, true, true, false) && !kernel.cursor_on);
	rest();
	/* Off and on again. */
	CHECK(frame(true, true, false, false) && !kernel.cursor_on);
	rest();
	CHECK(frame(true, true, true, false) && kernel.cursor_on);
	puts("cursor plane OK");
}
