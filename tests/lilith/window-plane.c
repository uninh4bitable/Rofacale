/* Exercise the actual projection on wlroots scene rects without an output. */
#define main lilith_entry
#include "src/lilith.c"
#undef main
#include <assert.h>

int
main(void)
{
	struct wlr_scene *stage = wlr_scene_create();
	CloseNode pieces[80] = {0};
	CloseAnim a = {.w = 1000, .h = 700, .zr = 1, .n = 1, .nodes = pieces};
	int directions[2][4] = {0};
	int maximum[2] = {0};
	a.tree = wlr_scene_tree_create(&stage->tree);
	for (size_t row = 0; row < LENGTH(cuts); ++row) {
		int x = 0;
		int y = row ? cuts[row - 1].end * a.h / 1000 : 0;
		for (size_t col = 0; col < LENGTH(cuts[row].right) && x < a.w; ++col) {
			int end = windowfx_right(&a, row, col);
			CloseNode *n = &pieces[a.n++];
			n->ax = x;
			n->ay = y;
			n->w = end - x;
			n->h = cuts[row].end * a.h / 1000 - y;
			n->cell = row * LENGTH(cuts[row].right) + col;
			n->type = WLR_SCENE_NODE_RECT;
			n->node = &wlr_scene_rect_create(a.tree, n->w, n->h, n->color)->node;
			x = end;
		}
	}
	for (int open = 0; open < 2; open++) {
		a.open = open;
		for (int frame = 0; frame <= 50; frame++) {
			windowfx_apply(&a, frame / 50.0);
			for (int j = 1; j < a.n; j++) {
				CloseNode *n = &pieces[j];
				struct wlr_scene_rect *r = wlr_scene_rect_from_node(n->node);
				int dx = n->node->x - n->ax, dy = n->node->y - n->ay;
				if (frame == (open ? 50 : 0))
					assert(n->node->enabled && !dx && !dy && r->width == n->w && r->height == n->h);
				if (!n->node->enabled)
					continue;
				/* Opening moves pixels and changes samples, never scales cells. */
				if (open)
					assert(r->width == n->w && r->height == n->h);
				if (open || frame < 27) {
					directions[open][0] += dx < -40;
					directions[open][1] += dx > 40;
					directions[open][2] += dy < -40;
					directions[open][3] += dy > 40;
					maximum[open] = MAX(maximum[open], abs(dx) + abs(dy));
				}
			}
		}
		for (int i = 0; i < 4; ++i)
			assert(directions[open][i]);
	}
	assert(maximum[0] > maximum[1]);
	wlr_scene_node_destroy(&stage->tree.node);
	printf("ok plane, endpoints, 4 directions, max L1 opening %d closing %d\n", maximum[1], maximum[0]);
}
