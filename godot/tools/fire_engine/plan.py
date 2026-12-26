"""The sizes of the fire engine, in metres: x to the right of its middle, y up, s ahead of the middle of its length.
A two-axle pumping engine with a crew cab, as most British brigades run. No maker's name, and an invented brigade."""
import numpy as np

from skin import Skin

HALF = 3.90
WIDE = 1.25
AXLES = (2.42, -1.55)
WHEEL = 0.475
TRACK = 1.03
ARCH = 0.60

ease = lambda a, b, t: (lambda u: u * u * (3 - 2 * u))(np.clip((np.asarray(t, float) - a) / (b - a), 0, 1))

# The windscreen leans back a little, and the cab narrows over the doors.
CAB = Skin(1.22, 0.78, 3.82, 0.46, 2.70, 0.26, 0.05, lean=lambda y: 0.16 * ease(1.45, 2.9, y) + 0.05 * ease(1.1, 0.4, y), narrow=lambda y: 0.05 * ease(1.5, 2.9, y))
BODY = Skin(1.24, -HALF, 0.66, 0.50, 2.86, 0.03, 0.05)

# Side windows and doors of the cab, as (s, y).
FRONT_WINDOW = [(3.34, 1.60), (3.30, 2.40), (2.36, 2.44), (2.36, 1.46), (2.95, 1.46)]
REAR_WINDOW = [(1.98, 1.46), (1.98, 2.44), (1.02, 2.44), (1.02, 1.46)]
FRONT_DOOR = [(3.46, 0.92), (3.46, 2.52), (2.24, 2.52), (2.24, 1.14), (2.98, 1.10), (3.02, 0.92)]
REAR_DOOR = [(2.10, 0.62), (2.10, 2.52), (0.90, 2.52), (0.90, 0.62), (1.60, 0.62)]
# Lockers behind roller shutters, as (ahead, behind, low, high).
LOCKERS = [(0.55, -0.72, 0.66, 2.30), (-0.86, -2.26, 1.16, 2.30), (-2.40, -3.74, 0.66, 2.30)]
PUMP = (0.86, 0.98, 2.30)  # the one at the back: half its width, low and high
MARKED = (1.24, 1.76)  # the heights between which the squares run along the sides
