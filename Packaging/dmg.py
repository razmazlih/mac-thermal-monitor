# Finder layout for dmgbuild, run from the repository root.
app = "Mac Thermal Monitor.app"
files = ["dist/" + app]
symlinks = {"Applications": "/Applications"}
window_rect = ((180, 160), (560, 260))
icon_size = 108
icon_locations = {app: (140, 115), "Applications": (420, 115)}
default_view = "icon-view"
show_toolbar = False
show_status_bar = False
show_sidebar = False
format = "UDZO"
