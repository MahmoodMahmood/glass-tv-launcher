import sys, cv2, numpy as np
# usage: accent.py photo.jpg [swatches.png]
# Suggests accent colours for a background: the most prominent vivid hues,
# lifted to a light, saturated tint that reads well on dark frosted glass.
img = cv2.imread(sys.argv[1]); small = cv2.resize(img, (320, 180), interpolation=cv2.INTER_AREA)
hls = cv2.cvtColor(small, cv2.COLOR_BGR2HLS).reshape(-1, 3).astype(np.float32)
h, l, s = hls[:, 0] * 2, hls[:, 1] / 255, hls[:, 2] / 255
vivid = (s > 0.35) & (l > 0.18) & (l < 0.85)
weights = s * (1 - np.abs(l - 0.5) * 1.4)
hist = np.zeros(36)
for hb, w in zip((h[vivid] // 10).astype(int) % 36, weights[vivid]): hist[hb] += w
hist = np.convolve(np.r_[hist[-1], hist, hist[0]], [0.25, 0.5, 0.25], 'valid')
order = np.argsort(hist)[::-1]
picks = []
for b in order:
    if all(min(abs(b - p), 36 - abs(b - p)) >= 3 for p in picks): picks.append(b)
    if len(picks) == 4: break
out = []
for b in picks:
    hue = b * 10 + 5
    sw = cv2.cvtColor(np.uint8([[[hue / 2, 0.72 * 255, 0.85 * 255]]]), cv2.COLOR_HLS2BGR)[0, 0]
    hexc = "%02X%02X%02X" % (sw[2], sw[1], sw[0])
    out.append((hexc, hist[b] / hist.sum()))
for hexc, share in out: print("%s  %.0f%%" % (hexc, share * 100))
if len(sys.argv) > 2:
    th = cv2.resize(img, (480, 270))
    bar = np.zeros((60, 480, 3), np.uint8)
    for i, (hexc, _) in enumerate(out):
        c = tuple(int(hexc[j:j + 2], 16) for j in (4, 2, 0))
        bar[:, i * 120:(i + 1) * 120] = c
    cv2.imwrite(sys.argv[2], np.vstack([th, bar]))
