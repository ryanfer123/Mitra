# Read by dmgbuild. All paths are relative to the repository root.
import os
format = "ULFO"
filesystem = "HFS+"
files = [os.path.abspath("build/release/Mitra.app")]
symlinks = {"Applications": "/Applications"}
icon = os.path.abspath("app/Assets/Mitra.icns")
background = os.path.abspath("build/installer.tiff")
window_rect = ((160, 140), (620, 390))
icon_locations = {"Mitra.app": (155, 189), "Applications": (465, 189)}
icon_size = 106
text_size = 14
show_icon_preview = True
