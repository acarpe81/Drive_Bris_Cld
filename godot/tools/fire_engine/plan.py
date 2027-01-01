"""The sizes of the fire engine, in metres: x to the right of its middle, y up, s ahead of the middle of its length.
It is the rescue pump of Avon Fire & Rescue Service: a Volvo FL with a body by Emergency One, in service since 2021.
The wheelbase (4.4 m) is published for the same lorry and body; the other sizes are measured from photographs."""
import numpy as np

from skin import Skin

HALF = 4.00
WIDE = 1.25
AXLES = (2.70, -1.70)
WHEEL = 0.45
TRACK = 1.03
ARCH = 0.555

ease = lambda a, b, t: (lambda u: u * u * (3 - 2 * u))(np.clip((np.asarray(t, float) - a) / (b - a), 0, 1))

# Upright up to the windscreen, which leans back; the roof is a little narrower than the doors.
CAB = Skin(1.19, 0.62, 4.00, 0.24, 2.76, 0.30, 0.05, lean=lambda y: 0.34 * np.clip((np.asarray(y, float) - 1.72) / 0.98, 0, 1.15) ** 1.15 + 0.03 * ease(1.0, 1.72, y), narrow=lambda y: 0.075 * ease(1.55, 2.85, y))
BODY = Skin(1.25, -HALF, 0.55, 0.35, 2.58, 0.03, 0.05)

# Windows and doors of the cab's side, as (s, y).
FRONT_WINDOW = [(3.55, 1.76), (3.40, 2.56), (2.74, 2.59), (2.74, 1.96), (2.96, 1.76)]
MIDDLE_WINDOW = [(2.56, 1.80), (2.50, 2.52), (2.17, 2.52), (2.10, 1.80)]
REAR_WINDOW = [(2.04, 1.79), (2.02, 2.59), (1.23, 2.59), (1.23, 2.00), (1.52, 1.79)]
UNDER_WINDOWS = [(2.60, 1.62), (2.60, 1.80), (1.50, 1.80), (1.64, 1.62)]  # black plastic
FRONT_DOOR = [(3.62, 0.94), (3.62, 1.80), (3.46, 2.66), (2.65, 2.66), (2.65, 0.94)]
REAR_DOOR = [(2.08, 0.94), (2.13, 2.66), (1.11, 2.66), (1.11, 0.94)]
STRIPE = (1.455, 1.585)  # the yellow band along the cab
FRONT_BAND = (1.255, 1.395)  # and over its nose
CAB_FLOOR = 0.92  # the lower edge of the red paint
# Lockers behind roller shutters, as (ahead, behind, low, high).
LOCKERS = [(0.45, -1.02, 0.44, 2.33), (-1.20, -2.60, 1.13, 2.33), (-2.76, -3.86, 0.64, 2.33)]
BAND = (2.385, 2.545)  # the yellow band with the name
WHEEL_HOUSE = [(-1.06, 0.2), (-1.06, 0.72), (-1.34, 1.02), (-2.06, 1.02), (-2.34, 0.72), (-2.34, 0.2)]
REAR_DOORS = (0.60, 0.66, 1.90)  # half their width, low and high
SLOT = (0.80, 1.98, 3.0)  # where the big ladder comes down at the back: half its width, its floor there, and its length
REST = ((-3.95, 2.08), (2.15, 3.31))  # the big ladder's foot and head, as (s, y)
UNDER_MIRROR = [(3.57, 1.78), (3.50, 1.67), (3.04, 1.66), (2.86, 1.84), (2.96, 1.90), (3.56, 1.90)]
MUDGUARD = [(3.38, 0.92), (3.24, 1.10), (3.08, 1.19), (2.46, 1.19), (2.28, 1.08), (2.12, 0.88), (2.04, 0.64), (2.04, 0.34), (2.16, 0.34), (2.70, 0.40), (3.26, 0.60), (3.26, 0.92)]
SKIRT = [(-HALF, 0.58), (-2.34, 0.40), (0.55, 0.40)]  # the body's lower edge, which rises towards the back
# The front, as (metres from the middle, y).
SCREEN = [(1.04, 1.84), (1.03, 2.60), (-0.3, 2.63), (-0.3, 1.74), (0.92, 1.77)]
PANEL = [(-0.3, 1.392), (0.55, 1.394), (0.78, 1.405), (0.862, 1.43), (0.895, 1.55), (0.99, 1.67), (1.09, 1.80), (1.09, 1.90), (-0.3, 1.90)]
GRILLE = [(-0.3, 0.935), (0.62, 0.935), (0.665, 1.0), (0.665, 1.235), (-0.3, 1.235)]
CORNER = [(1.31, 0.94), (0.955, 0.935), (0.935, 1.36), (1.0, 1.405), (1.31, 1.425)]  # white, on both corners
LAMP = [(1.075, 0.795), (0.845, 0.785), (0.700, 0.450), (0.975, 0.510)]
BUMPER = [(1.43, 0.895), (0.75, 0.895), (0.735, 0.84), (0.66, 0.57), (0.55, 0.462), (-0.3, 0.462), (-0.3, 0.325), (0.70, 0.325), (1.0, 0.53), (1.43, 0.62)]
MIDDLE = [(0.75, 0.895), (-0.3, 0.895), (-0.3, 0.462), (0.55, 0.462), (0.66, 0.57), (0.735, 0.84)]
CHIN = [(1.43, 0.62), (1.0, 0.53), (0.70, 0.325), (-0.3, 0.325), (-0.3, 0.27), (1.43, 0.27)]
