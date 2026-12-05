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
}

DIRECTIONS = ("Left", "Right", "Top", "Bottom")
WINDOW = (400, 300)
VISIBLE_PX = 8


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


def is_out_of_bounds(monitors, x, y, w, h, min_visible=100):
    """_IsWindowOutOfBounds(): at least ``min_visible`` pixels must be visible."""
    v_left, v_top, v_right, v_bottom = virtual_bounds(monitors)
    if x + w < v_left + min_visible:
        return True
    if x > v_right - min_visible:
        return True
    if y + h < v_top + min_visible:
        return True
    if y > v_bottom - min_visible:
        return True
    return False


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
