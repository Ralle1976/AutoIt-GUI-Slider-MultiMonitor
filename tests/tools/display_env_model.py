"""Reference model of the display-environment logic.

Mirrors the pure decision logic of ``src/modules/DpiAwareness.au3`` and
``src/modules/MonitorChange.au3`` so it can be verified deterministically
and offline. The real implementation calls WinAPI and cannot run without
Windows - but the failure modes are pure decisions:

* a monitor layout changed (added / removed / moved / resized),
* the active monitor has to be re-assigned after that change,
* the coordinate space of the monitor rectangles versus the coordinate
  space of the window APIs (DPI virtualization) do not match.

A monitor is a tuple ``(left, top, width, height)``.
"""

from __future__ import annotations

# DPI awareness modes - mirrors src/includes/Constants.au3
DPI_AWARENESS_UNAWARE = 0
DPI_AWARENESS_SYSTEM = 1
DPI_AWARENESS_PER_MONITOR = 2
DPI_AWARENESS_PER_MONITOR_V2 = 3

DEFAULT_DPI = 96

# A scale factor outside this range is not a Windows display scale.
MIN_PLAUSIBLE_SCALE = 0.25
MAX_PLAUSIBLE_SCALE = 1.0


class Reconciliation:
    """Outcome of reconciling the internal state with a new layout."""

    def __init__(self, changed, new_index, reason, must_recenter,
                 added=0, removed=0, moved=0, resized=0):
        self.changed = changed
        self.new_index = new_index
        self.reason = reason
        self.must_recenter = must_recenter
        self.added = added
        self.removed = removed
        self.moved = moved
        self.resized = resized

    def __repr__(self):
        return (f"Reconciliation(changed={self.changed}, new_index={self.new_index}, "
                f"reason={self.reason!r}, must_recenter={self.must_recenter})")


def layout_fingerprint(monitors):
    """_GetMonitorLayoutFingerprint(): stable signature of a layout."""
    if not monitors:
        return ""
    parts = ["n=%d" % len(monitors)]
    for left, top, width, height in monitors:
        parts.append("%dx%d@%d,%d" % (width, height, left, top))
    return "|".join(parts)


def diff_layouts(old, new):
    """Which monitors were added, removed, moved or resized.

    A monitor that only changed its position counts as *moved*, one that
    changed its size counts as *resized*. The same monitors in a different
    order count as *reordered* - the geometry is identical, but the index
    of every monitor changed.
    """
    old = list(old)
    new = list(new)
    removed = [rect for rect in old if rect not in new]
    added = [rect for rect in new if rect not in old]
    moved = []
    resized = []

    for rect in old:
        if rect in new:
            continue
        same_size = [other for other in new if other[2:] == rect[2:]]
        if same_size:
            moved.append((rect, same_size[0]))
        else:
            resized.append(rect)

    reordered = bool(not (added or removed or moved or resized) and old != new)

    return {
        "added": added,
        "removed": removed,
        "moved": moved,
        "resized": resized,
        "reordered": reordered,
        "changed": bool(added or removed or moved or resized or reordered),
    }


def find_monitor_by_rect(monitors, left, top, width, height):
    """_FindMonitorByRect(): 1-based index of an exactly matching monitor."""
    for index, rect in enumerate(monitors, start=1):
        if rect == (left, top, width, height):
            return index
    return 0


def monitor_at_point(monitors, x, y):
    """_GetMonitorAtPoint(): half-open interval [left, right) x [top, bottom)."""
    for index, (left, top, width, height) in enumerate(monitors, start=1):
        if left <= x < left + width and top <= y < top + height:
            return index
    return 0


def reconcile(current_index, old_monitors, new_monitors, window_center=None):
    """Decide which monitor is active after the layout changed.

    The order matches _RefreshMonitorLayout():
      1. the monitor with an identical rectangle - it was only sorted
         differently,
      2. the monitor the window is on,
      3. the primary monitor.
    """
    delta = diff_layouts(old_monitors, new_monitors)
    if not delta["changed"]:
        return Reconciliation(False, current_index, "unchanged", False)

    new_index = 0
    reason = "unknown"

    if 1 <= current_index <= len(old_monitors):
        new_index = find_monitor_by_rect(new_monitors, *old_monitors[current_index - 1])
        if new_index:
            reason = "rect-match"

    if new_index == 0 and window_center is not None:
        new_index = monitor_at_point(new_monitors, *window_center)
        if new_index:
            reason = "window-center"

    if new_index == 0:
        new_index = 1
        reason = "primary-fallback"

    return Reconciliation(
        True, new_index, reason, new_index != current_index,
        added=len(delta["added"]), removed=len(delta["removed"]),
        moved=len(delta["moved"]), resized=len(delta["resized"]),
    )


def scale_monitor_rect(rect, scale):
    """_ScaleMonitorRects(): monitor rectangle into the window coordinate space."""
    left, top, width, height = rect
    return (int(left * scale), int(top * scale), int(width * scale), int(height * scale))


def scale_monitors(monitors, scale):
    return [scale_monitor_rect(rect, scale) for rect in monitors]


def scale_point(point, scale):
    """Physical pixel -> window coordinate."""
    return (point[0] * scale, point[1] * scale)


def is_point_in_monitors(x, y, monitors, scale=1.0):
    """_IsPointInMonitors(): is the point inside one of the rectangles?"""
    for left, top, width, height in monitors:
        left *= scale
        top *= scale
        width *= scale
        height *= scale
        if left <= x < left + width and top <= y < top + height:
            return True
    return False


def coordinate_scale(awareness, logical_virtual_width, physical_virtual_width,
                     monitors=()):
    """_GetMonitorCoordinateScale(): factor between the two coordinate spaces.

    ``logical_virtual_width`` is SM_CXVIRTUALSCREEN, ``physical_virtual_width``
    the width of the monitor union. Both measure the same thing, so their
    quotient *is* the conversion factor: equal widths mean both spaces are
    identical (1.0), a different width means the window APIs report
    virtualized coordinates.

    In a per-monitor aware process both spaces are identical, so the factor
    is 1.0 regardless of the measurement.
    """
    if awareness in (DPI_AWARENESS_PER_MONITOR, DPI_AWARENESS_PER_MONITOR_V2):
        return 1.0
    if awareness == DPI_AWARENESS_SYSTEM:
        return 1.0

    monitors = list(monitors)
    if not monitors or physical_virtual_width <= 0 or logical_virtual_width <= 0:
        return 1.0

    scale = logical_virtual_width / physical_virtual_width
    if scale <= MIN_PLAUSIBLE_SCALE or scale > MAX_PLAUSIBLE_SCALE:
        return 1.0
    return scale


def virtual_bounds(monitors):
    left = min(rect[0] for rect in monitors)
    top = min(rect[1] for rect in monitors)
    right = max(rect[0] + rect[2] for rect in monitors)
    bottom = max(rect[1] + rect[3] for rect in monitors)
    return left, top, right, bottom


def physical_virtual_width(monitors):
    """Width of the monitor union - the physical counterpart of SM_CXVIRTUALSCREEN."""
    left, _top, right, _bottom = virtual_bounds(monitors)
    return right - left


def monitor_for_window_point(monitors, window_center, scale):
    """Which monitor holds the window centre, given the coordinate scale.

    With ``scale`` applied the monitor rectangles live in the same space as
    the window coordinates; without it the comparison mixes two spaces and
    picks the wrong monitor near a border.
    """
    return monitor_at_point(scale_monitors(monitors, scale),
                            window_center[0], window_center[1])


def dpi_scale_factor(dpi):
    """_GetMonitorScaleFactor(): UI scale of a monitor."""
    return dpi / DEFAULT_DPI


def reported_dpi(awareness, monitor_dpi, system_dpi=DEFAULT_DPI):
    """GetDpiForMonitor(): the DPI the API reports for one monitor.

    The answer depends on the awareness of the *calling* process: a
    per-monitor aware process gets the DPI the user set for that display, a
    system aware process gets the system DPI for every monitor, an unaware
    process always gets 96 - whatever the display is set to.
    """
    if awareness in (DPI_AWARENESS_PER_MONITOR, DPI_AWARENESS_PER_MONITOR_V2):
        return monitor_dpi
    if awareness == DPI_AWARENESS_SYSTEM:
        return system_dpi
    return DEFAULT_DPI


def window_scale(awareness, monitor_dpi, system_dpi=DEFAULT_DPI):
    """_GetMonitorScale(): the factor the windows of the app use on a monitor.

    In a per-monitor aware process the DPI of that monitor decides: the
    windows grow with the display scaling of the monitor they stand on, so
    they keep their physical size on every desk. In a system aware process
    Windows scales the whole process with the system - the windows have to
    keep the system factor there, or their texts no longer fit their
    controls.
    """
    if awareness in (DPI_AWARENESS_PER_MONITOR, DPI_AWARENESS_PER_MONITOR_V2):
        if monitor_dpi > 0:
            return monitor_dpi / DEFAULT_DPI
    return system_dpi / DEFAULT_DPI


def font_points(points, dpi, screen_scale=1.0):
    """_SetWindowFont(): the points a font needs to be as big as it belongs.

    AutoIt computes a font in points from the screen of the process - not
    from the monitor the window stands on (measured on the gate machine: a
    font in points stays 193x24 pixel on every monitor). The points of the
    monitor are the points of the screen times the ratio of the two DPIs.
    """
    if screen_scale <= 0:
        screen_scale = 1.0
    if dpi <= 0:
        dpi = DEFAULT_DPI * screen_scale
    return points * dpi / (DEFAULT_DPI * screen_scale)
