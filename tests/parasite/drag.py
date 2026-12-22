"""GTK 3 test window. Its cursors are surfaces it draws from the Xcursor theme.

left third: named "text"; middle: a private image; right: a drag source and,
below it, a target that accepts copies.
"""
import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GdkPixbuf, GLib, Gtk

win = Gtk.Window(title="drag")
win.set_default_size(900, 600)
grid = Gtk.Grid(column_homogeneous=True, row_homogeneous=True)
win.add(grid)


def area(column, row, height=1):
    box = Gtk.EventBox(visible=True)
    grid.attach(box, column, row, 1, height)
    return box


text, foreign, source, target = area(0, 0, 2), area(1, 0, 2), area(2, 0), area(2, 1)
entry = [Gtk.TargetEntry.new("text/plain", 0, 0)]
source.drag_source_set(Gdk.ModifierType.BUTTON1_MASK, entry, Gdk.DragAction.COPY)
source.connect("drag-data-get", lambda w, c, data, i, t: data.set_text("spore", -1))
target.drag_dest_set(Gtk.DestDefaults.ALL, entry, Gdk.DragAction.COPY)
target.connect("drag-data-received", lambda w, c, x, y, data, i, t: print("dropped", data.get_text(), flush=True))
win.connect("destroy", Gtk.main_quit)
win.show_all()
display = win.get_display()
text.get_window().set_cursor(Gdk.Cursor.new_from_name(display, "text"))
image = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, True, 8, 24, 24)
image.fill(0x20C0FFFF)
foreign.get_window().set_cursor(Gdk.Cursor.new_from_pixbuf(display, image, 3, 4))
GLib.timeout_add_seconds(25, Gtk.main_quit)
Gtk.main()
