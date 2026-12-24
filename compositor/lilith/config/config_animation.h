/*
 * Animation settings.
 * All durations are in seconds. All "bezier" strings are cubic-bezier easing
 * curves given as "x1,y1,x2,y2" (CSS cubic-bezier control points); values
 * above 1.0 on the y axis produce an overshoot.
 */

/* --- Tag (workspace) switching --- */
/* Game Mode switches these off at runtime (`lilithctl animations off`); inertia stays,
 * it is physics rather than decoration. */
#define LILITH_RUNTIME_ANIMATIONS 1
static int animations = 1;
/* How long they take, times the lengths below: `lilithctl animations 0.5`. The shell sets it to
 * what the user chose (animations.speed). */
#define LILITH_ANIMATION_SCALE 1
static double animationscale = 1.0;

#define animatetag   animations  /* 1 = animate tag switches, 0 = switch instantly */
#define tagstyle     2  /* 0 = whole view slides, 1 = old windows fade out in place, 2 = old windows play the close animation and new ones the open animation */
#define tagduration  (0.4 * animationscale)  /* length of the tag switch animation */
#define tagbezier    ".28,.67,.28,1.04"  /* easing curve of the tag switch animation */

/* 1 = the canvas view offset carries over when switching tags and windows
 * sent to another tag keep their on-screen position; 0 = every tag restores
 * its own saved view. */
#define TAG_KEEP_VIEW 1

/* --- Inertia: floating windows keep gliding after being flicked with
 *     the mouse and slowly come to rest --- */
#define animateinertia    1  /* 1 = enable inertia, 0 = windows stop as soon as released */
#define inertiatau        0.4  /* decay time constant: larger = longer glide */
#define inertiagain       0.6  /* multiplier applied to the measured release velocity */
#define inertiamaxspeed   2400  /* maximum glide speed (px/s) */
#define inertiaminstart   150  /* release speed (px/s) below which no glide starts */
#define inertiaminspeed   20  /* speed (px/s) below which the glide stops */
#define inertiawindowms   100  /* only pointer samples from the last N ms are used to estimate the release velocity */
#define inertiastalems    100  /* no glide if the pointer was idle for this many ms before release */
#define inertiashove      1  /* 1 = a Super+dragged window pushes the windows in its way (Super+Ctrl+drag never does) */
#define inertiaevict      1  /* 1 = a new window pushes the windows it opens over out of its way */
#define tetherslack       1.25  /* a tether is this much longer than the way it was bound over, before it pulls */
#define inertiaghostappid "birthday"  /* app id of shell windows: like dialogs, they never collide */

/* --- Canvas panning (homecanvas, movecanvas, centering windows, ...) --- */
#define animatecanvas animations  /* 1 = animate canvas movement, 0 = jump instantly */
#define canvasduration (0.7 * animationscale)  /* length of the canvas pan animation */
#define canvasbezier ".28,.67,.28,1.04"  /* easing curve of the canvas pan animation */

/* --- Windows are born out of the bar and devoured by it (src/window_ascii.h) --- */
#define windowglitch 1  /* Main window transitions */
#define animateclose   (animations && windowglitch)  /* 1 = enabled, 0 = windows vanish instantly */
#define closeduration  (1.300 * animationscale)  /* animation length */
#define closebezier    ".28,.67,.28,1.04"  /* easing curve */
#define closescale     0.8  /* final size relative to the original (1.0 = no shrink) */
#define closealpha     0.0  /* final opacity (0.0 = fully transparent) */

/* The terminal's font and the margin of its text, both as in config/ghostty/config.ghostty: in a terminal
 * every cell of the grid is then a character of it. */
static const char windowglitchfont[] = "Gallant Raster Term:size=13";
static const int windowglitchgrid[] = {54, 54};

/* --- Windows come out of it again --- */
#define animateopen   (animations && windowglitch)  /* 1 = enabled, 0 = windows appear instantly */
#define openduration  (1.000 * animationscale)  /* animation length */
#define openbezier    ".28,.67,.28,1.04"  /* easing curve */
#define openscale     0.8  /* starting size relative to the final size */
#define openalpha     0.0  /* starting opacity (0.0 = fully transparent) */

/* --- Canvas zoom --- */
#define ZOOMMIN 0.3  /* smallest allowed zoom factor (0.3 = 30%); also used to warn when the wallpaper is too small */
#define ZOOMMAX 1  /* largest allowed zoom factor (1 = 100%) */
#define animatezoom (animations ? 1.5 : 0)  /* non-zero = animate zoom changes, 0 = instant (only used as an on/off switch) */
#define zoomduration (0.42 * animationscale)  /* length of the zoom animation */
#define zoombezier ".22,1,.36,1"  /* Stop at the target without reversing direction. */
#define zoomnearest 0  /* Bilinear sampling keeps thin strokes steadier on scaled windows. */
#define movecanvasmouse_multiplier_is_affected_by_zoom 0  /* 1 = mouse canvas dragging is divided by the zoom factor, 0 = raw pointer distance */
#define ZOOM_IN_TOWARDS_CURSOR 0  /* reserved: not read by the current code (zoom is anchored at the center of the monitor) */
#define ZOOM_OUT_TOWARDS_CURSOR 0  /* reserved: not read by the current code (zoom is anchored at the center of the monitor) */
