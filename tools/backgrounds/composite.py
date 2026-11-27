import os, sys, subprocess, cv2, numpy as np
# usage: composite.py original_base.jpg person_mask.png video.mp4 out.mp4 poster.jpg blur.jpg [crossfade_secs] [motion_map.jpg|-] [lo] [hi]
# env FREEZE_GREY_SKY=1 also freezes plain overcast sky (drops stray birds).
# Pastes the real photo back over the people on every frame; areas with no real (optical-flow) motion are frozen
# to the true photo, which removes the AI's "boiling" texture on rocks, walls, etc.
base = cv2.imread(sys.argv[1]); pmask = cv2.imread(sys.argv[2], 0)
xf = float(sys.argv[7]) if len(sys.argv) > 7 else 2.0
cap = cv2.VideoCapture(sys.argv[3]); fps = cap.get(cv2.CAP_PROP_FPS) or 24
frames = []
while True:
    ok, f = cap.read()
    if not ok: break
    frames.append(f)
H, W = frames[0].shape[:2]
# Trim any black letterbox rows/columns the model added, then scale back up.
rows = frames[0].mean(axis=(1, 2)); cols = frames[0].mean(axis=(0, 2))
t = int(np.argmax(rows > 8)); b = int(np.argmax(rows[::-1] > 8)); l = int(np.argmax(cols > 8)); r = int(np.argmax(cols[::-1] > 8))
if t or b or l or r:
    t, b, l, r = [v + 1 if v else 0 for v in (t, b, l, r)]
    print("trimming bars t%d b%d l%d r%d" % (t, b, l, r))
    frames = [cv2.resize(f[t:H - b, l:W - r], (W, H), interpolation=cv2.INTER_CUBIC) for f in frames]
def feats(im, w):
    s = w / im.shape[1]; g = cv2.cvtColor(cv2.resize(im, None, fx=s, fy=s, interpolation=cv2.INTER_AREA), cv2.COLOR_BGR2GRAY)
    k, d = cv2.SIFT_create(8000).detectAndCompute(g, None); return k, d, s
k1, d1, s1 = feats(base, 1600); k2, d2, s2 = feats(frames[0], 1920)
good = [a for a, b in cv2.BFMatcher().knnMatch(d1, d2, k=2) if a.distance < 0.7 * b.distance]
p1 = np.float32([k1[a.queryIdx].pt for a in good]) / s1
p2 = np.float32([k2[a.trainIdx].pt for a in good]) / s2
A, inl = cv2.estimateAffinePartial2D(p1, p2, method=cv2.RANSAC, ransacReprojThreshold=3)
print("align inliers", int(inl.sum()), "scale %.4f tx %.1f ty %.1f" % (np.hypot(A[0,0], A[1,0]), A[0,2], A[1,2]))
layer = cv2.warpAffine(base, A, (W, H), flags=cv2.INTER_AREA).astype(np.float32)
valid = cv2.warpAffine(np.full(base.shape[:2], 255, np.uint8), A, (W, H))
valid = cv2.GaussianBlur(cv2.erode(valid, np.ones((3, 3), np.uint8), iterations=12).astype(np.float32) / 255, (0, 0), 4)[..., None]
# People: always the true photo.
pm = cv2.warpAffine(pmask, A, (W, H))
pm = cv2.dilate((pm > 110).astype(np.uint8) * 255, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9)))
pm = cv2.GaussianBlur(pm.astype(np.float32) / 255, (0, 0), 3)[..., None]
# Never reach past the edge of the true photo (the layer is black there).
inside = cv2.erode(cv2.warpAffine(np.full(base.shape[:2], 255, np.uint8), A, (W, H)), np.ones((3, 3), np.uint8), iterations=3)
pm = pm * cv2.GaussianBlur(inside.astype(np.float32) / 255, (0, 0), 1.5)[..., None]
# Real motion map from optical flow (max over the clip), at half res.
small = [cv2.cvtColor(cv2.resize(f, (W // 2, H // 2), interpolation=cv2.INTER_AREA), cv2.COLOR_BGR2GRAY) for f in frames]
mag = np.zeros(small[0].shape, np.float32)
for i in range(0, len(small) - 6, 3):
    fl = cv2.calcOpticalFlowFarneback(small[i], small[i + 6], None, 0.5, 3, 21, 3, 5, 1.1, 0)
    mag = np.maximum(mag, cv2.GaussianBlur(np.hypot(fl[..., 0], fl[..., 1]), (0, 0), 4))
mag = cv2.GaussianBlur(mag, (0, 0), 10)
lo, hi = float(sys.argv[9]) if len(sys.argv) > 9 else 0.07, float(sys.argv[10]) if len(sys.argv) > 10 else 0.2
w = np.clip((mag - lo) / (hi - lo), 0, 1); w = w * w * (3 - 2 * w)
w = cv2.resize(w, (W, H))[..., None]
# Optional: freeze plain overcast sky (bright, grey) to drop stray birds etc.
if os.environ.get("FREEZE_GREY_SKY"):
    hsv = cv2.cvtColor(np.clip(layer, 0, 255).astype(np.uint8), cv2.COLOR_BGR2HSV)
    sky = ((hsv[..., 2] > 140) & (hsv[..., 1] < 45)).astype(np.uint8) * 255
    sky = cv2.morphologyEx(sky, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
    sky[int(H * 0.55):] = 0
    sky = cv2.GaussianBlur(sky.astype(np.float32) / 255, (0, 0), 6)[..., None]
    # outside the true photo use the AI frame's own grey sky
    hsv0 = cv2.cvtColor(frames[0], cv2.COLOR_BGR2HSV)
    sky0 = ((hsv0[..., 2] > 140) & (hsv0[..., 1] < 45)).astype(np.uint8) * 255
    sky0[int(H * 0.55):] = 0
    sky0 = cv2.GaussianBlur(cv2.morphologyEx(sky0, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8)).astype(np.float32) / 255, (0, 0), 6)[..., None]
    skym = sky * valid + sky0 * (1 - valid)
    w = w * (1 - skym)
    print("froze grey sky %.1f%%" % (100 * (skym > 0.5).mean()))
if len(sys.argv) > 8 and sys.argv[8] != "-":
    cv2.imwrite(sys.argv[8], cv2.resize((w[..., 0] * 255).astype(np.uint8), (960, 540)))
print("moving fraction %.1f%%" % (100 * (w > 0.5).mean()))
# Static source: the true photo where it exists, else the AI's first frame.
static = layer * valid + frames[0].astype(np.float32) * (1 - valid)
freeze = 1 - w
comp = []
for f in frames:
    o = f.astype(np.float32) * (1 - freeze) + static * freeze
    o = o * (1 - pm) + layer * pm
    comp.append(np.clip(o, 0, 255).astype(np.uint8))
L = len(comp); Tn = int(round(fps * xf)); outf = []
for k in range(L - Tn):
    if k < Tn:
        a = (k + 0.5) / Tn
        outf.append(np.clip(comp[L - Tn + k].astype(np.float32) * (1 - a) + comp[k].astype(np.float32) * a, 0, 255).astype(np.uint8))
    else:
        outf.append(comp[k])
enc = subprocess.Popen(["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgr24",
    "-s", f"{W}x{H}", "-r", str(fps), "-i", "-", "-vf", "scale=1920:1080:flags=lanczos,format=yuv420p",
    "-c:v", "libx264", "-preset", "slow", "-crf", "20", "-profile:v", "high", "-level", "4.1",
    "-movflags", "+faststart", "-an", sys.argv[4]], stdin=subprocess.PIPE)
for f in outf: enc.stdin.write(f.tobytes())
enc.stdin.close(); enc.wait()
first = cv2.resize(outf[0], (1920, 1080), interpolation=cv2.INTER_AREA)
cv2.imwrite(sys.argv[5], first, [cv2.IMWRITE_JPEG_QUALITY, 93])
cv2.imwrite(sys.argv[6], cv2.GaussianBlur(cv2.resize(first, (960, 540), interpolation=cv2.INTER_AREA), (0, 0), 20), [cv2.IMWRITE_JPEG_QUALITY, 88])
print("frames", len(outf))
