# Animated backgrounds

Scripts for turning a still photo into a looping background video in which
the scenery moves (leaves, grass, clouds) but the people stay exactly as
photographed. The AI video model only supplies the motion; every frame gets
the real photo laid back over the people, and anything the model merely
"re-textures" without really moving (rocks, walls, benches) is frozen to the
real photo too.

Requirements: macOS (for `mask.swift`, Apple Vision), ffmpeg, Python 3 with
`numpy` and `opencv-python-headless`, and any image-to-video model that
accepts a start and end frame (Veo 3.1 and Seedance 2.5 both do).

## Steps

1. **Frame it.** Crop the photo so the people sit where the panels won't
   cover them (the clock column takes the left ~32% of the screen, the
   weather/apps column the right ~25%; use layout `right` to swap). If the
   photo isn't 16:9, pad the sides with flat grey and have an image model
   outpaint them ("replace the grey bars with a natural continuation…").
   Keep a copy of the cropped photo: it's the "original base" below.
2. **Animate it.** Feed the 16:9 frame to the video model as both the start
   and the end frame, prompting for gentle motion and a locked-off camera,
   with the people "completely still like a photograph". 8 s at 1080p, no
   audio.
3. **Mask the people.** `swiftc -O mask.swift -o mask && ./mask base.jpg mask.png`
4. **Composite.**
   `python3 composite.py base.jpg mask.png model_output.mp4 out.mp4 out.jpg out_blur.jpg 2.0 motion.jpg`
   This aligns the real photo to the video, pastes the people back, freezes
   areas without real motion (check `motion.jpg`: white = moving; raise
   `lo hi`, e.g. `0.35 0.7`, if rocks or walls still shimmer), trims any
   letterbox bars, and crossfades the last 2 s into the start for a seamless
   loop. It also writes the first frame and its blurred copy for the panels.
5. **Use it.** Put the three files in `assets/wallpapers/` (gitignored) and
   add an entry to `GLASS_BACKGROUNDS` in `glass.local.env`:
   `assets/wallpapers/out.jpg|assets/wallpapers/out_blur.jpg|assets/wallpapers/out.mp4||left`

`align.py` and `poster.py` make a still 16:9 background from an outpainted
image without animating it (real photo in the middle, AI-extended sides).

`accent.py photo.jpg swatches.png` suggests accent colours from the photo's
most prominent vivid hues; put the one you like as the entry's last field.
