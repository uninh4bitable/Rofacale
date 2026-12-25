/* The transition of a window on a bare GPU: its ends are the window itself, to the pixel, and nothing;
 * in between it and what devours it are all over the output, inside the box that the compositor repaints. What it
 * shows in letters of the font is read as those letters. All of that holds with a pointer that whips
 * through it and a canvas that is thrown about, and what is there does follow them. */
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <fcntl.h>
#include <gbm.h>
#include <stddef.h>
#include <stdio.h>
#include "src/window_ascii.h"

enum { OW = 1920, OH = 1080 };
static uint8_t out[OH][OW][4];
static int failed;

/* A font of blots: only that they differ matters. */
enum { LW = 9, LH = 18, GX = 14, GY = 12, LINE = 30 };
static uint8_t letters[ASC_LETTERS * LW * LH];
static const AscFont font = {LW, LH, letters};

#define CHECK(ok, ...) do { if (!(ok)) { failed = 1; fprintf(stderr, "FAIL " __VA_ARGS__); fputc('\n', stderr); } } while (0)

/* A step of 1/60 s with a pointer that is thrown from side to side, on a canvas that jumps. */
static void
stir(Ascii *a, int step, double gone, int hand, int x, int y)
{
	const float t = (float)step / 60;
	const AscHand h = {hand, {OW / 2.0f + 700 * sinf(t * 23), OH / 2.0f + 380 * cosf(t * 17)},
		{16100 * cosf(t * 23), -6460 * sinf(t * 17)}, {step % 7 ? 0 : 90, step % 11 ? 0 : -70}, {(float)x, (float)y, 1}};
	asc_stir(a, &h, gone, 1 / 60.0);
}

static void
frame(Ascii *a, int x, int y, double gone, float box[4])
{
	AscPlace place = {OW, OH, {0, 0}, {1, 0}, {0, 1}};
	AscFrame f = {.x = x, .y = y, .zoom = 1, .gone = gone, .seconds = gone};
	int i;
	for (i = 1; i < ASC_INKS; i++)
		f.ink[i][0] = f.ink[i][1] = f.ink[i][2] = 0.2f * (float)i;
	glClearColor(0, 0, 1, 1);
	glClear(GL_COLOR_BUFFER_BIT);
	asc_grow(a, &f);
	asc_draw(a, &f, &place);
	glReadPixels(0, 0, OW, OH, GL_RGBA, GL_UNSIGNED_BYTE, out);
	asc_reach(a, gone, (const float[]){(float)x, (float)y, 1}, box);
}

/* How many pixels are not those of the ground; how many of them are outside the box; how many differ
 * from the picture of the window. */
static void
look(const uint8_t *win, int x, int y, int w, int h, const float box[4], int *touched, int *astray, int *wrong)
{
	int i, j;
	*touched = *astray = *wrong = 0;
	for (j = 0; j < OH; j++)
		for (i = 0; i < OW; i++) {
			const uint8_t *p = out[j][i];
			int in = i >= x && i < x + w && j >= y && j < y + h;
			if (p[0] || p[1] || p[2] != 255) {
				++*touched;
				*astray += (float)i < box[0] - 2 || (float)i > box[2] + 2
						|| (float)j < box[1] - 2 || (float)j > box[3] + 2;
			}
			if (in) {
				const uint8_t *q = win + ((j - y) * w + i - x) * 4;
				*wrong += abs(p[0] - q[0]) > 1 || abs(p[1] - q[1]) > 1 || abs(p[2] - q[2]) > 1;
			} else
				*wrong += p[0] || p[1] || p[2] != 255;
		}
}

/* The motion itself: whole at one end, nowhere a jump. A birth is thrown, so it is still swinging when all of it is
 * there, and quiet before the clock stops. Its pieces come one after the other. */
static void
motion(int x, int y, int w, int h, int opens)
{
	enum { LAST = ASC_TIMES - 1 };
	static Ascii a;
	const AscWindow o = {x, y, w, h, {OW, OH}, {OW / 2, OH}, {GX, GY}, 1, 1, {x + w / 3, y + h / 2}, opens};
	float *flow = NULL, *rope = NULL, off[ASC_TIMES] = {0}, jump = 0;
	int line, z, i, j, k, waves = 0, out = 0;
	AscCell *cells;

	memset(&a, 0, sizeof(a));
	a.opens = opens;
	a.width = w;
	a.height = h;
	a.cell[0] = LW;
	a.cell[1] = LH;
	a.columns = (w + LW) / LW;
	a.rows = (h + LH) / LH;
	cells = asc_layout(&a, &o, 11, &flow, &rope);
	line = a.pieces * ASC_WIDE * 2;
	for (z = LAST; z >= 0; z--) {
		int free_ = 0;
		for (j = 0; j < a.pieces; j++) {
			float far = 0;
			for (i = 0; i < ASC_NET * ASC_NET; i++) {
				const float *at = flow + (size_t)z * (size_t)(ASC_WIDE * line) + (i / ASC_NET + 1) * line + (j * ASC_WIDE + i % ASC_NET + 1) * 2;
				float len = hypotf(at[0], at[1]);
				CHECK(isfinite(len), "%dx%d opens %d: lost at %d", w, h, opens, z);
				far = fmaxf(far, len);
				for (k = 0; k < 2 && z < LAST; k++)
					jump = fmaxf(jump, fabsf(at[k] - at[k + ASC_WIDE * line]));
			}
			off[z] = fmaxf(off[z], far);
			free_ += 1 - (float)z / LAST > a.piece[j].born;
		}
		waves += free_ > out;
		out = free_;
	}
	CHECK(off[0] == 0, "%dx%d opens %d: ends %f beside its place", w, h, opens, (double)off[0]);
	CHECK(jump < 260, "%dx%d opens %d: jumps by %f", w, h, opens, (double)jump);
	if (opens) {
		CHECK(off[LAST * 3 / 10] > 2 && off[LAST * 3 / 10] < 160, "%dx%d: %f away when it is whole", w, h, (double)off[LAST * 3 / 10]);
		CHECK(off[LAST / 32] < 4, "%dx%d: %f away at the end", w, h, (double)off[LAST / 32]);
		CHECK(waves > 2, "%dx%d: %d pieces come in %d goes", w, h, a.pieces, waves);
	}
	free(cells);
	free(flow);
	free(rope);
}

/* A window that takes another size while it is born: the guts stay where they are, and what they have
 * thrown up they do not throw up again. */
static void
resized(AscTools *tools)
{
	static Ascii a, b;
	AscWindow o = {600, 290, 702, 492, {OW, OH}, {OW / 2, OH}, {GX, GY}, 1, 1, {900, 500}, 1};
	float jump = 0;
	int i, g, k, drops[2] = {0};

	CHECK(asc_new(&a, tools, &o, &font, 7), "nothing to draw with");
	for (i = 0; i <= 34; i++)
		stir(&a, i, 1 - i / 75.0, 1, o.x, o.y);
	o.width -= 90;
	o.height -= 60;
	CHECK(asc_new(&b, tools, &o, &font, 7), "nothing to draw with");
	asc_carry(&b, &a);
	stir(&b, 35, 1 - 35 / 75.0, 1, o.x, o.y);
	for (g = 0; g < b.guts; g++)
		for (k = 0; k < ASC_ROPE; k++)
			jump = fmaxf(jump, hypotf(b.knot[g][k][0] - a.knot[g][k][0], b.knot[g][k][1] - a.knot[g][k][1]));
	for (i = 0; i < ASC_DROPS; i++) {
		drops[0] += a.drop[i].kind >= 0;
		drops[1] += b.drop[i].kind >= 0;
	}
	CHECK(a.guts == b.guts && jump < 150, "resized: a gut is %f away from where it was", (double)jump);
	CHECK(drops[1] <= drops[0] + 6, "resized: %d drops, and %d before", drops[1], drops[0]);
	asc_free(&a);
	asc_free(&b);
}

int
main(int argc, char **argv)
{
	static const int windows[][4] = {{608, 293, 702, 492}, {20, 40, 1880, 1000}, {-300, 700, 640, 480}, {1500, 10, 97, 61}};
	struct gbm_device *gbm = argc > 1 ? gbm_create_device(open(argv[1], O_RDWR | O_CLOEXEC)) : NULL;
	EGLDisplay d = gbm ? eglGetPlatformDisplay(EGL_PLATFORM_GBM_KHR, gbm, NULL) : EGL_NO_DISPLAY;
	EGLint want[] = {EGL_CONTEXT_CLIENT_VERSION, 2, EGL_NONE};
	EGLContext e;
	GLuint target, fbo;
	size_t n;

	if (!d || !eglInitialize(d, NULL, NULL) || !eglBindAPI(EGL_OPENGL_ES_API)
			|| !(e = eglCreateContext(d, EGL_NO_CONFIG_KHR, EGL_NO_CONTEXT, want))
			|| !eglMakeCurrent(d, EGL_NO_SURFACE, EGL_NO_SURFACE, e)) {
		fputs("no EGL here\n", stderr);
		return 77;
	}
	for (n = 0; n < sizeof(letters); n++)
		letters[n] = asc_hash((uint32_t)(n / (LW * LH)) * 64 + (uint32_t)(n % (LW * LH) / LW / 3 * 3 + n % LW / 3), 5) % 4 ? 0 : 255;
	for (n = 0; n < 2 * sizeof(windows) / sizeof(*windows); n++)
		motion(windows[n / 2][0], windows[n / 2][1], windows[n / 2][2], windows[n / 2][3], n % 2);
	glGenTextures(1, &target);
	glBindTexture(GL_TEXTURE_2D, target);
	glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, OW, OH, 0, GL_RGBA, GL_UNSIGNED_BYTE, NULL);
	glGenFramebuffers(1, &fbo);
	glBindFramebuffer(GL_FRAMEBUFFER, fbo);
	glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, target, 0);
	glViewport(0, 0, OW, OH);
	glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
	{
		static AscTools tools;
		resized(&tools);
		asc_drop(&tools);
	}
	for (n = 0; n < sizeof(windows) / sizeof(*windows); n++) {
		int x = windows[n][0], y = windows[n][1], w = windows[n][2], h = windows[n][3], i, touched, astray, wrong, wide = 0;
		uint8_t *win = malloc((size_t)(w * h) * 4);
		float box[4];
		Ascii a;
		static AscTools tools;
		float still[2] = {0, 0};
		/* Noise, and on it a line of letters where the grid is. */
		for (i = 0; i < w * h * 4; i++)
			win[i] = i % 4 == 3 ? 255 : (uint8_t)(asc_hash((uint32_t)i, 3) & 127);
		for (i = 0; i < LW * LH * 10; i++) {
			int px = GX + i % (LW * 10), py = GY + i / (LW * 10);
			if (px < w && py < h)
				memset(win + (py * w + px) * 4, letters[(LINE + i % (LW * 10) / LW) * LW * LH + i / (LW * 10) * LW + i % LW] / 2, 3);
		}
		if (!asc_new(&a, &tools, &(AscWindow){x, y, w, h, {OW, OH}, {OW / 2, OH}, {GX, GY}, 1, n % 2, {x + w / 5, y + h / 4}, n % 2}, &font, 7 + (uint32_t)n)) {
			CHECK(0, "window %zu: nothing to draw with", n);
			return 1;
		}
		asc_dye(&a, (const float[]){0, 0, 0}, (const float[]){1, 1, 1}, (const float[]){0.9f, 0, 0});
		glBindTexture(GL_TEXTURE_2D, a.shot);
		glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, w, h, GL_RGBA, GL_UNSIGNED_BYTE, win);
		asc_developed(&a);
		{
			uint8_t mark[64][4];
			int first = (GX - a.from[0]) / LW, seen = 0, many = (w - GX) / LW < 10 ? (w - GX) / LW : 10;
			GLuint reader;
			glGenFramebuffers(1, &reader);
			glBindFramebuffer(GL_FRAMEBUFFER, reader);
			glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, a.mark, 0);
			glReadPixels(first, (GY - a.from[1]) / LH, many, 1, GL_RGBA, GL_UNSIGNED_BYTE, mark);
			glDeleteFramebuffers(1, &reader);
			for (i = 0; i < many; i++)
				seen += mark[i][3] == LINE + i + 1;
			CHECK(seen == many, "window %zu: %d of %d letters read", n, seen, many);
		}
		glBindFramebuffer(GL_FRAMEBUFFER, fbo);
		glViewport(0, 0, OW, OH);
		CHECK(!(n % 2) || (fabsf(a.hit[0] - (float)(w / 5)) <= 0.05f * (float)w && fabsf(a.hit[1] - (float)(h / 4)) <= 0.05f * (float)h),
				"window %zu is not struck where the pointer is", n);
		for (i = 0; i < 40; i++)
			stir(&a, i, 0, 1, x, y);
		frame(&a, x, y, 0, box);
		look(win, x, y, w, h, box, &touched, &astray, &wrong);
		CHECK(!wrong, "window %zu whole: %d pixels are not the window", n, wrong);
		stir(&a, i, 1, 1, x, y);
		frame(&a, x, y, 1, box);
		look(win, x, y, w, h, box, &touched, &astray, &wrong);
		CHECK(!touched, "window %zu gone: %d pixels left", n, touched);
		/* The canvas carries the window off meanwhile, and the bar stays. */
		for (i = 1; i < 24; i++) {
			const int ox = x - i * 40, oy = y - i * 9;
			int k, g, off = 0;
			for (k = 0; k < 3; k++)
				stir(&a, 40 + i * 3 + k, i / 24.0, 1, ox, oy);
			CHECK(isfinite(a.strays) && a.strays < 900, "window %zu at %d/24 strays by %f", n, i, (double)a.strays);
			for (g = 0; g < a.guts; g++)
				off += fabsf(a.knot[g][0][0] - OW / 2.0f) > 330 || a.knot[g][0][1] < OH - 1;
			CHECK(!off, "window %zu at %d/24: %d guts are torn out of the bar", n, i, off);
			frame(&a, ox, oy, i / 24.0, box);
			look(win, ox, oy, w, h, box, &touched, &astray, &wrong);
			CHECK(!astray, "window %zu at %d/24: %d pixels outside the damage", n, i, astray);
			wide += touched > 0;
		}
		/* Back in the bar, wherever the window went: nothing of it is anywhere else. */
		frame(&a, x - 960, y, 0.94, box);
		for (i = 0, astray = 0; i < OW * OH; i++)
			astray += i / OW < OH - 330 && out[i / OW][i % OW][0];
		CHECK(!astray, "window %zu: %d pixels were not eaten", n, astray);
		/* On a light ground it is flesh too: the more light the lighter, and never as light as the ground. */
		{
			const float ground[3] = {0.9f, 0.9f, 0.88f}, dark[3] = {0.1f, 0.1f, 0.1f}, red[3] = {0.5f, 0.1f, 0.1f};
			uint8_t dye[2][ASC_KINDS * ASC_SHADES][4];
			int part, bad = 0;
			asc_day(dye, ground, red);
			for (part = 0; part < 2; part++)
				for (i = 0; i < ASC_KINDS * ASC_SHADES; i++) {
					const uint8_t *c = dye[part][i], *b = dye[part][i ? i - 1 : 0];
					bad += (i % ASC_SHADES && c[1] < b[1]) || (part && c[1] > 200);
				}
			CHECK(!bad, "by day %d shades are out of order", bad);
			CHECK(!a.day, "window %zu: black is taken for day", n);
			asc_dye(&a, ground, dark, red);
			CHECK(a.day, "window %zu: white is taken for night", n);
			frame(&a, x, y, 0.5, box);
			look(win, x, y, w, h, box, &touched, &astray, &wrong);
			CHECK(touched && !astray, "window %zu by day: %d pixels, %d outside the damage", n, touched, astray);
			asc_dye(&a, (const float[]){0, 0, 0}, (const float[]){1, 1, 1}, (const float[]){0.9f, 0, 0});
		}
		/* Left alone it comes to rest, but for its own trembling. */
		still[0] = a.strays;
		for (i = 0; i < 240; i++) {
			const AscHand none = {.now = {(float)x, (float)y, 1}};
			asc_stir(&a, &none, 0.5, 1 / 60.0);
		}
		still[1] = a.strays;
		CHECK(still[1] > 0.5f && still[1] < 120, "window %zu: the skin strays by %f, and alone by %f", n, (double)still[0], (double)still[1]);
		CHECK(wide > 20, "window %zu shows in %d of 23 frames", n, wide);
		asc_free(&a);
		CHECK(!a.program && !a.count && glGetError() == GL_NO_ERROR, "window %zu: GL", n);
		free(win);
		if (n + 1 == sizeof(windows) / sizeof(*windows)) {
			asc_drop(&tools);
			CHECK(!tools.program && glGetError() == GL_NO_ERROR, "programs: GL");
		}
	}
	if (!failed)
		puts("ok windows and characters: exact ends, everything inside the damage, letters read, alive, born");
	return failed;
}
