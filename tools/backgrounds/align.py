import sys, cv2, numpy as np
# usage: align.py original.jpg generated.png out_prefix
orig = cv2.imread(sys.argv[1]); gen = cv2.imread(sys.argv[2]); out = sys.argv[3]
def small(im, w=1600):
    s = w / im.shape[1]; return cv2.resize(im, None, fx=s, fy=s, interpolation=cv2.INTER_AREA), s
o, so = small(orig, 1400); g, sg = small(gen, 2000)
sift = cv2.SIFT_create(8000)
k1, d1 = sift.detectAndCompute(cv2.cvtColor(o, cv2.COLOR_BGR2GRAY), None)
k2, d2 = sift.detectAndCompute(cv2.cvtColor(g, cv2.COLOR_BGR2GRAY), None)
m = cv2.BFMatcher().knnMatch(d1, d2, k=2)
good = [a for a, b in m if a.distance < 0.7 * b.distance]
p1 = np.float32([k1[a.queryIdx].pt for a in good]) / so
p2 = np.float32([k2[a.trainIdx].pt for a in good]) / sg
A, inl = cv2.estimateAffinePartial2D(p1, p2, method=cv2.RANSAC, ransacReprojThreshold=4)
print("matches", len(good), "inliers", int(inl.sum()))
sc = np.hypot(A[0,0], A[1,0]); ang = np.degrees(np.arctan2(A[1,0], A[0,0]))
print("scale %.5f rot %.4f deg tx %.1f ty %.1f" % (sc, ang, A[0,2], A[1,2]))
np.save(out + "_affine.npy", A)
warped = cv2.warpAffine(orig, A, (gen.shape[1], gen.shape[0]), flags=cv2.INTER_LANCZOS4)
valid = cv2.warpAffine(np.full(orig.shape[:2], 255, np.uint8), A, (gen.shape[1], gen.shape[0]))
diff = cv2.absdiff(warped, gen).mean(axis=2)
diff[valid < 255] = 0
print("mean abs diff inside original: %.2f" % diff[valid == 255].mean())
cv2.imwrite(out + "_diff.jpg", cv2.resize(np.clip(diff * 4, 0, 255).astype(np.uint8), None, fx=0.25, fy=0.25))
cv2.imwrite(out + "_warped.png", warped); cv2.imwrite(out + "_valid.png", valid)
