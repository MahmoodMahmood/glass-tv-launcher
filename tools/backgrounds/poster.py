import sys, cv2, numpy as np
# usage: poster.py generated.png warped.png valid.png out_1920.jpg out_blur.jpg [feather_px]
gen = cv2.imread(sys.argv[1]).astype(np.float32)
warped = cv2.imread(sys.argv[2]).astype(np.float32)
valid = cv2.imread(sys.argv[3], 0)
f = int(sys.argv[6]) if len(sys.argv) > 6 else 60
# Original pixels everywhere inside the original photo, fading into the AI edges.
m = cv2.erode(valid, np.ones((3, 3), np.uint8), iterations=2 * f)
m = cv2.GaussianBlur(m.astype(np.float32) / 255, (0, 0), f / 2)[..., None]
out = warped * m + gen * (1 - m)
H, W = out.shape[:2]
tw = int(round(H * 16 / 9))
x0 = (W - tw) // 2
out = out[:, x0:x0 + tw] if tw <= W else out
big = cv2.resize(out, (1920, 1080), interpolation=cv2.INTER_AREA)
cv2.imwrite(sys.argv[4], np.clip(big, 0, 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 93])
small = cv2.resize(out, (960, 540), interpolation=cv2.INTER_AREA)
cv2.imwrite(sys.argv[5], cv2.GaussianBlur(np.clip(small, 0, 255).astype(np.uint8), (0, 0), 20), [cv2.IMWRITE_JPEG_QUALITY, 88])
print("crop x0", x0, "width", tw)
