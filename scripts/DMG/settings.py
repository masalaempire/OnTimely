"""Finder layout for the OnTimely disk image, loaded by dmgbuild."""

import os

app = defines["app"]
format = "UDZO"
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}
icon = os.path.join(app, "Contents", "Resources", "OnTimely.icns")
background = defines["background"]
window_rect = ((180, 140), (640, 400))
icon_size = 112
text_size = 14
icon_locations = {"OnTimely.app": (158, 188), "Applications": (482, 188)}

# Leave the signed app's Finder metadata alone. Setting hide_extensions
# would add a com.apple.FinderInfo attribute and invalidate strict verification.
