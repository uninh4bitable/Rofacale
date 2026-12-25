/* Preloaded into a headless Lilith by scripts/lilith/test-lifetimes.sh: outputs that are pulled out, not only
 * switched off. A monitor that is unplugged, or gone after a suspend, is a wlr_output that is destroyed, and
 * nothing a Wayland client can ask for does that.
 * Commands, one per line, over the fifo UNPLUG_FIFO:  unplug NAME  ·  plug NAME WIDTH HEIGHT */
#define _GNU_SOURCE
#define WLR_USE_UNSTABLE
#include <dlfcn.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <wayland-server-core.h>
#include <wlr/backend.h>
#include <wlr/backend/headless.h>
#include <wlr/backend/multi.h>
#include <wlr/types/wlr_output.h>

struct plugged {
	struct wl_list link;
	struct wlr_output *output;
	struct wl_listener destroy;
};

static struct wl_list outputs;
static struct wl_listener added;
static struct wlr_backend *headless;
static char next_name[64];

static void
on_destroy(struct wl_listener *l, void *data)
{
	struct plugged *p = wl_container_of(l, p, destroy);
	(void)data;
	wl_list_remove(&p->destroy.link);
	wl_list_remove(&p->link);
	free(p);
}

/* Ahead of the compositor's own listener, so that a monitor comes back under the name it had. */
static void
on_added(struct wl_listener *l, void *data)
{
	struct plugged *p = calloc(1, sizeof(*p));
	(void)l;
	p->output = data;
	if (next_name[0])
		wlr_output_set_name(p->output, next_name);
	next_name[0] = '\0';
	p->destroy.notify = on_destroy;
	wl_signal_add(&p->output->events.destroy, &p->destroy);
	wl_list_insert(&outputs, &p->link);
}

static void
command(const char *line)
{
	char name[64];
	int w, h;
	struct plugged *p, *tmp;

	if (sscanf(line, "plug %63s %d %d", name, &w, &h) == 3 && headless) {
		snprintf(next_name, sizeof(next_name), "%s", name);
		wlr_headless_add_output(headless, (unsigned)w, (unsigned)h);
	} else if (sscanf(line, "unplug %63s", name) == 1) {
		wl_list_for_each_safe(p, tmp, &outputs, link) {
			if (!strcmp(p->output->name, name)) {
				wlr_output_destroy(p->output);
				break;
			}
		}
	}
}

static int
readable(int fd, uint32_t mask, void *data)
{
	char buf[512], *line, *rest = buf;
	ssize_t n = read(fd, buf, sizeof(buf) - 1);
	(void)mask;
	(void)data;
	if (n <= 0)
		return 0;
	buf[n] = '\0';
	while ((line = strsep(&rest, "\n")))
		command(line);
	return 0;
}

static void
find_headless(struct wlr_backend *b, void *data)
{
	(void)data;
	if (wlr_backend_is_headless(b))
		headless = b;
}

struct wlr_backend *
wlr_backend_autocreate(struct wl_event_loop *loop, struct wlr_session **session)
{
	struct wlr_backend *(*real)(struct wl_event_loop *, struct wlr_session **);
	struct wlr_backend *b;
	const char *path = getenv("UNPLUG_FIFO");
	int fd;

	*(void **)&real = dlsym(RTLD_NEXT, "wlr_backend_autocreate");
	b = real(loop, session);
	unsetenv("LD_PRELOAD");
	if (!b || !path || (fd = open(path, O_RDWR | O_NONBLOCK | O_CLOEXEC)) < 0)
		return b;
	wl_list_init(&outputs);
	if (wlr_backend_is_multi(b))
		wlr_multi_for_each_backend(b, find_headless, NULL);
	else
		find_headless(b, NULL);
	added.notify = on_added;
	wl_signal_add(&b->events.new_output, &added);
	wl_event_loop_add_fd(loop, fd, WL_EVENT_READABLE, readable, NULL);
	return b;
}
