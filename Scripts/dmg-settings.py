# The look of the DMG window, for dmgbuild. Scripts/make-dmg.sh uses this.
app = defines["app"]  # noqa: F821 (dmgbuild provides it)
files = [app]
symlinks = {"Applications": "/Applications"}
# Don't use hide_extensions: it tags the app and breaks its strict signature check.
icon = "App/Gus/Gus.icns"
background = "Assets/DMG/background.png"  # background@2x.png is picked up too
window_rect = ((240, 180), (680, 460))
icon_size = 128
text_size = 14
icon_locations = {"Gus.app": (170, 235), "Applications": (510, 235)}
format = "UDZO"
