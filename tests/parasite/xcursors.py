"""An X11 window whose columns ask for cursors of one size: theme, private, theme...

Steam does this. The images share a size, so the compositor updates one texture
in place, and must still tell the drawings apart.
"""
import ctypes as C

X, R = C.CDLL("libX11.so.6"), C.CDLL("libXcursor.so.1")
X.XOpenDisplay.restype = C.c_void_p
for f in (X.XDefaultRootWindow, X.XCreateSimpleWindow, R.XcursorLibraryLoadCursor, R.XcursorImageLoadCursor):
    f.restype = C.c_ulong


class Image(C.Structure):
    _fields_ = [(n, C.c_uint) for n in ("version", "size", "width", "height", "xhot", "yhot", "delay")] + [
        ("pixels", C.POINTER(C.c_uint32))]


R.XcursorImageCreate.restype = C.POINTER(Image)
d = C.c_void_p(X.XOpenDisplay(None))
W, H = 800, 400
top = X.XCreateSimpleWindow(d, C.c_ulong(X.XDefaultRootWindow(d)), 0, 0, W, H, 0, C.c_ulong(0), C.c_ulong(0x202020))
X.XStoreName(d, C.c_ulong(top), b"xcursors")


def private(colour):
    i = R.XcursorImageCreate(24, 24)
    i.contents.xhot = i.contents.yhot = 1  # the hotspot of the default cursor
    for k in range(576):
        i.contents.pixels[k] = colour if k // 24 > 3 else 0xFFFFFFFF
    return R.XcursorImageLoadCursor(d, i)


def themed(name):
    return R.XcursorLibraryLoadCursor(d, name)


columns = [themed(b"left_ptr"), private(0xFF20C0FF), themed(b"text"), themed(b"pointer"), private(0xFF40FF40)]
children = []
for n, cursor in enumerate(columns):
    w = X.XCreateSimpleWindow(d, C.c_ulong(top), n * 100, 0, 100, 2000, 0, C.c_ulong(0), C.c_ulong(0x202020 + n * 0x101010))
    X.XDefineCursor(d, C.c_ulong(w), C.c_ulong(cursor))
    children.append(w)
X.XMapSubwindows(d, C.c_ulong(top))
X.XMapWindow(d, C.c_ulong(top))
X.XFlush(d)
event = (C.c_long * 24)()
while True:
    X.XNextEvent(d, C.byref(event))
