"""Reference model of the multi-monitor coordinate math.

This mirrors the formulas used by the AutoIt sources so they can be verified
deterministically and offline. Monitors are ``(left, top, width, height)``.

The model exists because the real implementation calls WinAPI and cannot run
without Windows - but the failure modes are pure geometry: negative origins,
edge adjacency, clamping and degenerate (zero sized) monitor entries.
"""

from __future__ import annotations

# Layouts that break naive implementations: monitors left of / above the
# primary have negative coordinates.
LAYOUTS = {
    "left_of_primary": [(-1920, 0, 1920, 1080), (0, 0, 2560, 1440)],
    "right_of_primary": [(0, 0, 2560, 1440), (2560, 0, 1920, 1080)],
    "above_primary": [(0, -1080, 1920, 1080), (0, 0, 1920, 1080)],
    "three_screens_negative": [
        (-1920, -200, 1920, 1080), (0, 0, 2560, 1440), (2560, 0, 1920, 1080)
    ],
    "single": [(0, 0, 3840, 2160)],
    "stacked_with_offset": [(0, 0, 1920, 1080), (0, 1080, 1920, 1080)],
    # Desktops that are not one rectangle: every monitor parks at an outer
    # edge on some side, and the L-shape has a hole inside its bounding box.
    "grid_2x2": [
        (0, 0, 1920, 1080), (1920, 0, 1920, 1080),
        (0, 1080, 1920, 1080), (1920, 1080, 1920, 1080)
    ],
    "l_shape": [(0, 0, 1920, 1080), (1920, 0, 1920, 1080), (0, 1080, 1920, 1080)],
}

DIRECTIONS = ("Left", "Right", "Top", "Bottom")
WINDOW = (400, 300)
VISIBLE_PX = 8
MIN_VISIBLE = 100      # a window is lost when less than this is visible on an axis
SLIDE_IN_MARGIN = 50   # default slide-in distance from the monitor edge


def monitor_at_point(monitors, x, y):
    """_GetMonitorAtPoint(): half-open interval [left, right) x [top, bottom)."""
    for index, (left, top, width, height) in enumerate(monitors, start=1):
        if left <= x < left + width and top <= y < top + height:
            return index
    return 0


def nearest_monitor(monitors, x, y):
    best_index = 1
    best_distance = float("inf")
    for index, (left, top, width, height) in enumerate(monitors, start=1):
        cx = left + width / 2
        cy = top + height / 2
        distance = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
        if distance < best_distance:
            best_distance = distance
            best_index = index
    return best_index


def slide_out_position(monitor, win_w, win_h, direction, visible_px):
    """Window origin for a slide-out that leaves ``visible_px`` on screen."""
    left, top, width, height = monitor
    if direction == "Left":
        return left - win_w + visible_px, top
    if direction == "Right":
        return left + width - visible_px, top
    if direction == "Top":
        return left, top - win_h + visible_px
    if direction == "Bottom":
        return left, top + height - visible_px
    raise ValueError(direction)


def visible_sliver(monitor, win_w, win_h, direction, visible_px):
    """Visible part (width, height) of the slid-out window inside the monitor."""
    left, top, width, height = monitor
    win_x, win_y = slide_out_position(monitor, win_w, win_h, direction, visible_px)
    x0 = max(win_x, left)
    x1 = min(win_x + win_w, left + width)
    y0 = max(win_y, top)
    y1 = min(win_y + win_h, top + height)
    return max(0, x1 - x0), max(0, y1 - y0)


def has_adjacent(monitors, index, direction):
    """_HasAdjacentMonitor(): shared edge + perpendicular overlap."""
    left, top, width, height = monitors[index - 1]
    for other, (o_left, o_top, o_width, o_height) in enumerate(monitors, start=1):
        if other == index:
            continue
        overlaps_v = not (top + height <= o_top or top >= o_top + o_height)
        overlaps_h = not (left + width <= o_left or left >= o_left + o_width)
        if direction == "Left" and o_left + o_width == left and overlaps_v:
            return other
        if direction == "Right" and o_left == left + width and overlaps_v:
            return other
        if direction == "Top" and o_top + o_height == top and overlaps_h:
            return other
        if direction == "Bottom" and o_top == top + height and overlaps_h:
            return other
    return 0


def virtual_bounds(monitors):
    left = min(m[0] for m in monitors)
    top = min(m[1] for m in monitors)
    right = max(m[0] + m[2] for m in monitors)
    bottom = max(m[1] + m[3] for m in monitors)
    return left, top, right, bottom


def park_position(monitors, index, x, y, w, h, direction, visible_px=VISIBLE_PX):
    """_GetParkPosition(): slide-out target. The coordinate across the travel
    direction is kept, along the travel direction ``visible_px`` stay on the
    monitor."""
    left, top, width, height = monitors[index - 1]
    if direction == "Left":
        return left - w + visible_px, y
    if direction == "Right":
        return left + width - visible_px, y
    if direction == "Top":
        return x, top - h + visible_px
    if direction == "Bottom":
        return x, top + height - visible_px
    raise ValueError(direction)


def park_state(monitors, index, x, y, w, h, direction, parked=None):
    """_ParkWindow(): state after a slide-out - ``(origin rectangle, park
    target)``. The in-position is remembered once: ``parked`` is the state of
    an earlier slide-out, parking again from another edge keeps its origin."""
    origin = parked[0] if parked else (x, y, w, h)
    return origin, park_position(monitors, index, x, y, w, h, direction)


def visible_extent(monitors, x, y, w, h, horizontal):
    """_GetVisibleExtent(): union length of the visible window sections along
    one axis (``horizontal``: X, otherwise Y). Only monitors that overlap the
    window on the other axis contribute a section."""
    start, length = (x, w) if horizontal else (y, h)
    cross_start, cross_length = (y, h) if horizontal else (x, w)
    end = start + length
    sections = []
    for left, top, width, height in monitors:
        pos, size = (left, width) if horizontal else (top, height)
        c_pos, c_size = (top, height) if horizontal else (left, width)
        if c_pos + c_size > cross_start and c_pos < cross_start + cross_length:
            a, b = max(pos, start), min(pos + size, end)
            if b > a:
                sections.append((a, b))
    if not sections:
        return 0
    edges = sorted({edge for section in sections for edge in section})
    return sum(b - a for a, b in zip(edges, edges[1:])
               if any(s <= a and e >= b for s, e in sections))


def is_rect_out_of_bounds(monitors, x, y, w, h, min_visible=MIN_VISIBLE):
    """_IsRectOutOfBounds(): at least ``min_visible`` pixels must be visible
    along both axes, whatever the window's park state."""
    if w < 1 or h < 1:
        return True
    return (visible_extent(monitors, x, y, w, h, True) < min_visible
            or visible_extent(monitors, x, y, w, h, False) < min_visible)


def is_out_of_bounds(monitors, x, y, w, h, min_visible=MIN_VISIBLE, parked=False):
    """_IsWindowOutOfBounds(): a window is lost when less than ``min_visible``
    pixels are visible on an axis. A parked window keeps only a thin edge on
    purpose - it is lost when nothing of it is left visible."""
    if parked:
        return visible_extent(monitors, x, y, w, h, True) == 0
    return is_rect_out_of_bounds(monitors, x, y, w, h, min_visible)


def slide_in_position(monitors, index, x, y, w, h, direction, parked=None):
    """_GetSlideInPosition(): back to the position before the slide-out
    (``parked`` = state of park_state()). That only applies while the window
    still stands on the stored park target and the origin is reachable -
    otherwise ``SLIDE_IN_MARGIN`` px inside the monitor edge, the coordinate
    across the travel direction kept.

    The stored target is compared, not recomputed from ``index``: parked on a
    monitor seam the current monitor may already be the neighbour, whose edge
    lies somewhere else."""
    if parked is not None:
        (px, py, pw, ph), (tx, ty) = parked
        unmoved = abs(tx - x) <= 1 and abs(ty - y) <= 1
        if unmoved and not is_rect_out_of_bounds(monitors, px, py, pw, ph):
            return px, py
    left, top, width, height = monitors[index - 1]
    if direction == "Left":
        return left + SLIDE_IN_MARGIN, y
    if direction == "Right":
        return left + width - w - SLIDE_IN_MARGIN, y
    if direction == "Top":
        return x, top + SLIDE_IN_MARGIN
    if direction == "Bottom":
        return x, top + height - h - SLIDE_IN_MARGIN
    raise ValueError(direction)


def visual_index(monitors, index):
    """_GetVisualMonitorIndex(): 1-based order from left to right."""
    this_x = monitors[index - 1][0]
    return sum(1 for m in monitors if m[0] < this_x) + 1


def clamp_into_monitor(monitor, x, y, win_w, win_h):
    """_SmartMoveToMonitor(): _Max(left, _Min(target, left + width - win_w)).

    A window larger than its monitor collapses to the monitor origin instead of
    producing an inverted range.
    """
    left, top, width, height = monitor
    new_x = max(left, min(x, left + width - win_w))
    new_y = max(top, min(y, top + height - win_h))
    return new_x, new_y
