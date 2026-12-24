/* --- Focus --- */
static const int sloppyfocus                       = 1;  /* 1 = focus follows the mouse pointer */
static const int bypass_surface_visibility         = 0;  /* 1 = idle inhibitors from any surface count, even invisible ones; 0 = only visible surfaces inhibit idle */

/* Colours below are filled from the runtime palette by palette_apply() (config.h). */

/* Background color of the empty canvas. */
static float rootcolor[4];

/* --- Wallpaper ---
 * Static wallpapers are drawn by the compositor so they follow the canvas (zoom and
 * parallax pan); Birthday sets the image at runtime with `lilithctl wallpaper PATH`.
 * Animated wallpapers are an mpvpaper layer above this one (docs/LILITH.md). */
static const char *wallpaper_path = "";  /* image at startup; "" = none until the shell sets one */
static const int wallpaper_mode = 1;  /* 1 = wallpaper follows canvas zoom and pan, 0 = static image fitted to the monitor (see wallpaper_fit) */
static float wallpaper_bgcolor[4];  /* fill color shown where the image does not cover the monitor */
static const int wallpaper_fit = 0;  /* mode 0 only: 0 = cover (fill and crop), 1 = contain (fit inside), other = stretch */
static const double wallpaper_zoom_strength = 0.35;  /* mode 1 only: exponent applied to the zoom factor; 1.0 = zooms with the windows, 0 = never zooms */
static const double wallpaper_pan_factor = 0.15;  /* mode 1 only: share of the canvas pan applied to the wallpaper; 1.0 = moves with windows, 0 = fixed, in between = parallax */
static const int wallpaper_edge = 1;  /* mode 1 only: 1 = never show the background color at the edges (image always covers the monitor) */

/* --- Window borders: each window has an inner and an outer border ---
 * Raster look: a thin surface-coloured inner gap and a 2 px outer line that only lights
 * up (accent) on the focused window, like the reference terminals. */
static const unsigned int innerborderpx = 2;
static float focused_inner_border_color[4];
static float urgent_inner_border_color[4];
static float unfocused_inner_border_color[4];

static const unsigned int outerborderpx = 2;
static float focused_outer_border_color[4];
static float urgent_outer_border_color[4];
static float unfocused_outer_border_color[4];

/* App ids of windows that draw their own edge, and have no border: the flesh of the terminal
 * (config/ghostty) ends ragged, and it is the flesh that dims when the window is not focused. */
static const char *const borderless[] = { "com.mitchellh.ghostty" };

/* Gap in pixels between windows when they snap to each other while being
 * moved or resized; negative values make neighbouring borders overlap. */
#define WINDOW_GAP 6

/* --- Spawn region: the rectangle drawn while dragging out an area on the
 *     empty canvas to choose where a new window opens --- */

/* 1 = every new window waits, hidden, until a region is drawn for it (or a click shows it as is);
 * 0 = new windows open at once, at their own size (patch 0005). Off here: the hidden
 * window and crosshair read as a freeze, and the shell's windows are placed over IPC anyway. */
static const int spawninteractive = 0;

/* Where they open then: 1 = around the pointer, all of them in view; 0 = in the middle of the view
 * (patch 0062). A dialog always opens in the middle. */
static const int spawnatcursor = 1;

/* Appearance: 0 = invisible, 1 = filled with SPAWNREGION_COLOR,
 * 2 = outlined using the spawnregion_* border settings below. */
#define SPAWNREGION_STYLE 2

/* Fill color for style 1 (0xRRGGBBAA); unused with style 2. */
#define SPAWNREGION_COLOR COLOR(0x1c0809c0)

static const unsigned int spawnregion_innerborderpx  = 1;
static const unsigned int spawnregion_outerborderpx  = 1;  /* outer border width in pixels */
static float spawnregion_inner_border_color[4];
static float spawnregion_outer_border_color[4];

/* Background color behind fullscreen windows. */
static float fullscreen_bg[4];
