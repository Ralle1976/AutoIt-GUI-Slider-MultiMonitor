"""Reference model of the visualizer layout.

Mirrors the pure geometry of ``src/modules/VisualizationLayout.au3``: the
monitor rectangles of the virtual desktop, drawn into a fixed band of the
visualizer window with one common factor. Nothing is sorted or pushed
together - a gap between two monitors stays a gap, a monitor above another
stays above it. The DPI scale of a monitor never enters the geometry, it is
label text only.

A monitor is a tuple ``(left, top, width, height)``, a drawn rectangle is
``(x, y, width, height)`` in visualizer pixels.
"""

from __future__ import annotations

# Canvas of the visualizer - mirrors $g_iVisWidth / $g_iVisHeight
CANVAS_WIDTH = 600
CANVAS_HEIGHT = 400

# Areas of the canvas - mirrors the $VIS_* constants
MARGIN_X = 40            # left and right of the map
MAP_TOP = 72             # first row below the subtitle
FOOTER_PAD = 8           # footer to window edge, hint to map
LEGEND_COLUMNS = 3       # legend entries per row
LEGEND_ROW_HEIGHT = 16
HINT_HEIGHT = 16         # the hint line above the legend

# The map always fits its band: 0.01 still maps a desk 52000 px wide (twelve
# 4K monitors in a row). The limits only stop absurd geometry.
MIN_SCALE = 0.01
MAX_SCALE = 2.0

# The visible edge of a parked window is drawn at least this wide, so the
# strip stays visible inside its outline
MIN_SLIVER = 2

# The info button of the title row - mirrors $VIS_INFO_*
INFO_WIDTH = 100
INFO_TOP = 14
INFO_HEIGHT = 30


def info_button_rect(width=CANVAS_WIDTH):
    """_GetInfoButtonRect(): (x, y, w, h) - top right, beside the title."""
    return width - MARGIN_X - INFO_WIDTH, INFO_TOP, INFO_WIDTH, INFO_HEIGHT


def legend_rows(count):
    """_GetLegendRows(): rows the legend needs for ``count`` monitors."""
    if count <= 0:
        return 0
    return (count + LEGEND_COLUMNS - 1) // LEGEND_COLUMNS


def map_band(count, width=CANVAS_WIDTH, height=CANVAS_HEIGHT):
    """_GetVisualMapBand(): (top, bottom) of the rows the map may use."""
    bottom = height - FOOTER_PAD - legend_rows(count) * LEGEND_ROW_HEIGHT - HINT_HEIGHT
    return MAP_TOP, bottom


def hint_row(count, height=CANVAS_HEIGHT):
    """First row of the hint line - between the map and the legend."""
    return height - FOOTER_PAD - legend_rows(count) * LEGEND_ROW_HEIGHT - HINT_HEIGHT


def visual_layout(monitors, width=CANVAS_WIDTH, height=CANVAS_HEIGHT):
    """_BuildVisualLayout(): the drawn rectangles and the common factor.

    Returns ``(rects, scale)``, or ``None`` without monitors. The band the
    map may use depends on the number of monitors - more legend rows leave
    less room for the map.
    """
    monitors = list(monitors or [])
    if not monitors:
        return None

    left = min(rect[0] for rect in monitors)
    top = min(rect[1] for rect in monitors)
    total_w = max(rect[0] + rect[2] for rect in monitors) - left
    total_h = max(rect[1] + rect[3] for rect in monitors) - top

    band_top, band_bottom = map_band(len(monitors), width, height)
    scale_x = (width - 2 * MARGIN_X) / total_w if total_w > 0 else 1.0
    scale_y = (band_bottom - band_top) / total_h if total_h > 0 else 1.0
    scale = min(scale_x, scale_y)
    scale = min(max(scale, MIN_SCALE), MAX_SCALE)

    offset_x = (width - total_w * scale) / 2
    offset_y = band_top + ((band_bottom - band_top) - total_h * scale) / 2
    rects = [(offset_x + (rect[0] - left) * scale,
              offset_y + (rect[1] - top) * scale,
              rect[2] * scale,
              rect[3] * scale) for rect in monitors]
    return rects, scale


def hit_test(rects, x, y):
    """_GetMonitorAtVisualizerPoint(): 1-based monitor at (x, y), 0 in a gap.

    Shared edges go to the monitor that is drawn last, like the paint order.
    """
    for index in range(len(rects), 0, -1):
        rect_x, rect_y, rect_w, rect_h = rects[index - 1]
        if rect_x <= x <= rect_x + rect_w and rect_y <= y <= rect_y + rect_h:
            return index
    return 0


def legend_cells(count, width=CANVAS_WIDTH, height=CANVAS_HEIGHT):
    """(x, y) of the legend entry of every monitor, in monitor order."""
    top = height - FOOTER_PAD - legend_rows(count) * LEGEND_ROW_HEIGHT
    column_width = (width - 2 * MARGIN_X) / LEGEND_COLUMNS
    cells = []
    for index in range(count):
        row, column = divmod(index, LEGEND_COLUMNS)
        cells.append((MARGIN_X + column * column_width, top + row * LEGEND_ROW_HEIGHT))
    return cells


def window_marker(rect, rel_x, rel_y, rel_w, rel_h, side=None):
    """_GetWindowMarkerRect(): the slider window inside a drawn monitor.

    ``rel_*`` place and size the window relative to the monitor (0..1 for a
    window that is completely on it). ``side`` names the edge the window is
    parked at (Left / Right / Top / Bottom): the marker then hugs that edge
    of the monitor rectangle. It never leaves the rectangle - outside it
    would cover a neighbouring monitor or the legend, where the arrangement
    no longer tells which monitor it belongs to.
    """
    x = rect[0] + rel_x * rect[2]
    y = rect[1] + rel_y * rect[3]
    w = rel_w * rect[2]
    h = rel_h * rect[3]
    if side == "Left":
        x = rect[0]
    elif side == "Right":
        x = rect[0] + rect[2] - w
    elif side == "Top":
        y = rect[1]
    elif side == "Bottom":
        y = rect[1] + rect[3] - h
    w = min(w, rect[2])
    h = min(h, rect[3])
    x = min(max(x, rect[0]), rect[0] + rect[2] - w)
    y = min(max(y, rect[1]), rect[1] + rect[3] - h)
    return x, y, w, h


def visible_sliver(marker, side, pixels):
    """_GetVisibleSliverRect(): the strip of a parked window that stays
    visible on the monitor.

    ``pixels`` is the drawn width of the visible edge. The strip lies along
    the parked edge of the marker and is never wider than the marker.
    """
    pixels = max(pixels, MIN_SLIVER)
    if side in ("Left", "Right"):
        pixels = min(pixels, marker[2])
        x = marker[0] if side == "Left" else marker[0] + marker[2] - pixels
        return x, marker[1], pixels, marker[3]
    pixels = min(pixels, marker[3])
    y = marker[1] if side == "Top" else marker[1] + marker[3] - pixels
    return marker[0], y, marker[2], pixels


def park_edge_point(pos, side):
    """_GetParkEdgePoint(): the point of a parked window that lies on its
    monitor - the last pixel of the edge that stays visible.

    ``pos`` is the window the way WinGetPos() returns it: (x, y, width,
    height). The middle of a parked window hangs over the neighbour when
    that one shares the park edge, so the middle cannot tell which monitor
    the window is parked on. Any other side keeps the middle.
    """
    x = pos[0] + pos[2] / 2
    y = pos[1] + pos[3] / 2
    if side == "Left":
        x = pos[0] + pos[2] - 1
    elif side == "Right":
        x = pos[0]
    elif side == "Top":
        y = pos[1] + pos[3] - 1
    elif side == "Bottom":
        y = pos[1]
    return x, y
