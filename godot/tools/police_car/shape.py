"""The bodywork of the police car as one smooth solid, in metres.

A point is (x, y, s): x out from the middle of the car (both sides are alike), y up from the ground
and s ahead of the point midway between the axles. `solid` is below 0 inside the car. The sizes are
those of a Volvo XC60: 4.71 m long, 1.90 m wide, 1.66 m high and 2.865 m between the axles.
"""
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import gaussian_filter1d

AXLE = 1.4325
WHEEL = 0.37
ARCH_FRONT = 0.437
ARCH_REAR = 0.425
NOSE_FROM = 1.80  # where the sides begin to curve round to the front and the tail
TAIL_FROM = -1.85


def curve(points, soft=0.02, step=0.0005):
    """A curve through (at, value) points, rounded over `soft` metres so that reflections flow."""
    at, value = np.array(points, float).T
    grid = np.arange(at[0] - 0.4, at[-1] + 0.4, step)
    line = PchipInterpolator(at, value)(np.clip(grid, at[0], at[-1]))
    line = gaussian_filter1d(line, max(soft / step, 0.01), mode="nearest")
    return lambda t: np.interp(t, grid, line)


def step(a, b, t):
    t = np.clip((t - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def smax(a, b, k):
    """The larger of two, with the corner between them rounded."""
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.maximum(a, b) + h * h * k / 4


def smin(a, b, k):
    return -smax(-a, -b, k)


# Half the width at each height, at the doors, over the rear wheels and at the front wheels.
_DOORS = curve([(0.18, 0.84), (0.25, 0.875), (0.31, 0.915), (0.36, 0.926), (0.45, 0.926), (0.62, 0.932), (0.80, 0.943), (0.95, 0.947), (0.995, 0.944), (1.04, 0.925), (1.10, 0.893), (1.17, 0.862), (1.30, 0.803), (1.45, 0.728), (1.58, 0.652), (1.68, 0.585)], 0.012)
_HAUNCH = curve([(0.18, 0.84), (0.33, 0.915), (0.55, 0.932), (0.85, 0.948), (0.99, 0.951), (1.05, 0.940), (1.11, 0.908), (1.18, 0.865), (1.26, 0.822), (1.36, 0.772), (1.50, 0.695), (1.60, 0.632), (1.68, 0.58)], 0.014)
_WING = curve([(0.18, 0.84), (0.33, 0.915), (0.60, 0.932), (0.85, 0.946), (0.97, 0.943), (1.03, 0.922), (1.10, 0.880), (1.17, 0.846), (1.30, 0.785), (1.45, 0.71), (1.58, 0.64), (1.68, 0.575)], 0.014)

# How far ahead the nose is, and how far back the tail is, at each height on the middle line.
_NOSE = curve([(0.20, 2.17), (0.27, 2.25), (0.33, 2.298), (0.42, 2.300), (0.56, 2.312), (0.70, 2.318), (0.82, 2.312), (0.90, 2.292), (0.96, 2.255), (1.05, 2.20)], 0.015)
_TAIL = curve([(0.24, -2.20), (0.31, -2.29), (0.38, -2.365), (0.47, -2.402), (0.58, -2.408), (0.65, -2.402), (0.685, -2.385), (0.71, -2.338), (0.80, -2.325), (0.93, -2.322), (0.985, -2.352), (1.03, -2.374), (1.10, -2.368), (1.16, -2.338), (1.35, -2.140), (1.52, -1.945), (1.66, -1.80)], 0.009)
# The same without the hollow for the number plate, for the corners of the car.
_TAIL_CORNER = curve([(0.24, -2.20), (0.31, -2.29), (0.38, -2.365), (0.47, -2.402), (0.58, -2.408), (0.66, -2.396), (0.74, -2.372), (0.90, -2.368), (1.03, -2.374), (1.10, -2.368), (1.16, -2.338), (1.35, -2.140), (1.52, -1.945), (1.66, -1.80)], 0.012)

# Heights along the middle line: the bonnet, then the windscreen and roof.
_BONNET = curve([(0.7, 1.172), (0.975, 1.160), (1.375, 1.132), (1.725, 1.088), (2.0, 1.020), (2.16, 0.962), (2.27, 0.905), (2.36, 0.83)], 0.03)
_BONNET_FALL = curve([(0, 0), (0.25, 0.008), (0.45, 0.024), (0.62, 0.050), (0.80, 0.100), (0.95, 0.170)], 0.03)
_ROOF = curve([(-2.3, 1.50), (-2.0, 1.578), (-1.6, 1.625), (-1.1, 1.650), (-0.6, 1.652), (-0.15, 1.638), (0.1, 1.610), (0.26, 1.560), (0.60, 1.376), (0.975, 1.160), (1.5, 0.86), (2.3, 0.4)], 0.035)
_CREASE = curve([(0.8, 0.60), (1.4, 0.535), (2.0, 0.445), (2.3, 0.40)], 0.05)  # along each side of the bonnet


def from_wheel(y, s):
    """Distance from the nearer axle, seen from the side."""
    return np.hypot(np.abs(s) - AXLE, y - WHEEL)


def half_width(y, s):
    rear = 1 - step(-1.75, -0.75, s)
    front = step(0.45, 1.35, s)
    w = _DOORS(y) * (1 - rear - front) + _HAUNCH(y) * rear + _WING(y) * front
    # The band round each wheel arch stands proud of the wing.
    r = from_wheel(y, s)
    low = 1 - step(0.86, 1.0, y)
    w = w + 0.013 * (1 - step(0.503, 0.557, r)) * low
    # Hollows low in the doors, sharp along the bottom and fading out upwards and to the ends.
    along = step(-1.02, -0.80, s) * (1 - step(0.62, 0.86, s))
    top = 0.655 - 0.02 * step(-0.3, 0.8, s)
    w = w - 0.020 * along * step(0.468, 0.490, y) * (1 - step(0.50, top, y))
    return w


def ground_plan(x, y, s):
    """How far a point is outside the sides, the nose and the tail, all in one."""
    w = half_width(y, s)
    out = x - w
    a = _NOSE(y) - NOSE_FROM
    p = 2.12
    t = np.maximum(s - NOSE_FROM, 0) / a
    nose = w * ((t**p + (np.maximum(x, 0) / w) ** p) ** (1 / p) - 1)
    out = np.where(s > NOSE_FROM, nose, out)
    corner = step(0.50, 0.74, x)
    tail = _TAIL(y) * (1 - corner) + _TAIL_CORNER(y) * corner
    upper = step(1.02, 1.28, y)
    a = 0.56 * (1 - upper) + 0.30 * upper
    begin = tail + a
    p = 2.45 + 0.4 * upper
    t = np.maximum(begin - s, 0) / a
    back = w * ((t**p + (np.maximum(x, 0) / w) ** p) ** (1 / p) - 1)
    return np.where(s < begin, back, out)


def bonnet(x, s):
    ridge = 0.009 * (1 - step(0, 0.075, x - _CREASE(s))) * (1 - step(2.0, 2.25, s))
    return _BONNET(s) - _BONNET_FALL(x) + ridge - 0.009


def roof(x, s):
    bow = 0.50 * x * x * step(-0.25, 0.30, s)  # the windscreen curves back towards its sides
    return _ROOF(s + bow) - 0.032 * (x / 0.6) ** 2


def solid(x, y, s):
    x = np.abs(x)
    around = ground_plan(x, y, s)
    top = np.maximum(bonnet(x, s), roof(x, s))
    d = np.abs(bonnet(x, s) - roof(x, s))
    top = top + np.maximum(0.03 - d, 0) ** 2 / 0.12
    over = y - top
    k = 0.055 + 0.035 * step(0.9, 1.4, s) * (1 - step(1.9, 2.2, s))
    body = smax(around, over, k)
    # The spoiler carries the roof on past the back window.
    wing = np.maximum.reduce([y - (1.592 + 0.10 * (s + 2.0)) + 0.03 * (x / 0.6) ** 2, 1.553 + 0.055 * (s + 2.0) - 0.028 * (x / 0.6) ** 2 - 0.05 * step(0.47, 0.60, x) - y, -2.0 + 0.10 * x**2 - s, s + 1.70, x - 0.605 - 0.12 * (s + 1.7)])
    body = smin(body, wing, 0.012)
    # Flat underneath, higher at both ends.
    floor = 0.262 + 0.05 * step(1.85, 2.35, s) + 0.07 * step(1.9, 2.4, -s)
    return smax(body, floor - y, 0.035)


def gradient(points, e=0.005):
    x, y, s = points.T
    return np.stack([
        solid(x + e, y, s) - solid(x - e, y, s),
        solid(x, y + e, s) - solid(x, y - e, s),
        solid(x, y, s + e) - solid(x, y, s - e),
    ], 1) / (2 * e)


def settle(points, times=3):
    """Moves points onto the surface."""
    for _ in range(times):
        g = gradient(points)
        points = points - g * (solid(*points.T) / np.maximum((g * g).sum(1), 1e-6))[:, None]
    return points


def normals(points):
    g = gradient(points)
    return g / np.linalg.norm(g, axis=1, keepdims=True)
