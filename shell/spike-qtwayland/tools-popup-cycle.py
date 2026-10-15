# Minimal GTK4 client that pops a popover up and down a few times. Each cycle
# creates and destroys an xdg_popup, which is what GTK does constantly for
# menus and for its touch text handles.
import gi
gi.require_version("Gtk", "4.0")
from gi.repository import Gtk, GLib

state = {"n": 0}

def on_activate(app):
    win = Gtk.ApplicationWindow(application=app, title="popup test")
    label = Gtk.Label(label="popup test")
    win.set_child(label)
    pop = Gtk.Popover()
    pop.set_child(Gtk.Label(label="hello"))
    pop.set_parent(label)
    win.present()

    def cycle():
        state["n"] += 1
        if state["n"] % 2:
            print("popup", state["n"], flush=True)
            pop.popup()
        else:
            print("popdown", state["n"], flush=True)
            pop.popdown()
        if state["n"] >= 10:
            GLib.timeout_add(1500, lambda: (app.quit(), False)[1])
            return False
        return True

    GLib.timeout_add(900, cycle)

app = Gtk.Application(application_id="org.lumen.PopupTest")
app.connect("activate", on_activate)
app.run([])
