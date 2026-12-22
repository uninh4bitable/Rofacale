/* C interface of native/spatial; src/ffi.rs and src/scene.rs are the other half. */
#ifndef SPATIAL_H
#define SPATIAL_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct Spatial Spatial;

/* A window: a handle that is never used again. The box is on the canvas of its tag, free of the
 * camera. */
typedef struct {
	uint64_t window;
	uint32_t output, tags;
	int32_t x, y, width, height;
} SpPlace;
typedef struct {
	uint32_t output, tag;
	double x, y, zoom;
} SpView;
typedef struct {
	const SpPlace *places;
	size_t places_len;
	const SpView *views;
	size_t views_len;
	uint64_t focus;
} SpScene;
/* views: the cameras the gesture moved, or where it was made if !views_moved. focus 0: leave it. */
typedef struct {
	const SpPlace *places;
	size_t places_len;
	const SpView *views;
	size_t views_len;
	bool views_moved;
	uint64_t focus;
} SpPlan;

/* What sp_command leaves to do: nothing, put the windows as planned, do so as a new gesture, or
 * look at the only place of the plan. */
enum { SP_NOTHING, SP_RESTORE, SP_GESTURE, SP_LOOK };

/* A group of windows. A folded one shows a symbol where its leader is. */
typedef struct {
	uint32_t id, windows;
	bool folded;
	uint64_t leader;
	const char *name;
} SpGroup;

/* An end of a wormhole: the middle of its marker, on the canvas of a tag. */
typedef struct {
	uint32_t output, tag;
	int32_t x, y;
} SpEnd;

Spatial *sp_new(void); /* reads what Instinct kept, if anything */
uint64_t sp_window_new(Spatial *s); /* 0 when 65536 windows are open */
void sp_window_gone(Spatial *s, uint64_t window);
/* One gesture, from its first change until everything it moved is at rest. */
void sp_begin(Spatial *s, const SpScene *now);
bool sp_end(Spatial *s, const SpScene *now);
bool sp_active(const Spatial *s);
/* One request of the control socket. Plan and reply are valid until the next request. */
enum { SP_CHRONOS, SP_NEXUS, SP_GRAVITY, SP_WORMHOLE, SP_INSTINCT };
uint32_t sp_command(Spatial *s, uint32_t to, const char *line, const SpScene *now, SpPlan *plan,
		const char **reply, size_t *reply_len);
/* Differs after any change of a group. */
uint64_t sp_revision(const Spatial *s);
/* The group at an index, or of a window if that is not 0. The name lives until the next call. */
bool sp_group(Spatial *s, size_t index, uint64_t window, SpGroup *group);
void sp_window_app(Spatial *s, uint64_t window, const char *app);
/* The user put window where now has it, as the last step of the history. */
void sp_placed(Spatial *s, uint64_t window, const SpScene *now);
/* Look for a proposal for a new window; 0 withdraws the one there is. Whether the outlines changed. */
bool sp_consider(Spatial *s, uint64_t window, const SpScene *now);
const char *sp_reason(Spatial *s); /* why, or NULL without a proposal; until the next call */
bool sp_instinct_on(const Spatial *s);
/* The first call sets one end of a wormhole, the second the other. */
bool sp_wormhole_mark(Spatial *s, SpEnd end);
/* The ID of the wormhole at an index and its two ends, or 0. */
uint32_t sp_wormhole(const Spatial *s, size_t index, SpEnd *ends);
/* What changed since the last call: lines of JSON for subscribers, or NULL. */
const char *sp_events(Spatial *s, size_t *len);
/* Whether windows make room by Gravity (off unless asked for). If so, plan says where they go for
 * held, a window of now that is new if fresh, or is empty with conflict set. sp_preview shows it until sp_gravity_end. */
bool sp_gravity(Spatial *s, uint64_t held, bool fresh, const SpScene *now, SpPlan *plan, bool *conflict);
bool sp_gravity_on(const Spatial *s);
void sp_gravity_end(Spatial *s);
/* What to outline: the windows that would make room, or the proposal if that was asked for. */
bool sp_preview(const Spatial *s, SpPlan *plan);

#endif
