import gc
import os
import time
import displayio
from display_manager import WIDTH, HEIGHT, show_group, refresh_display
from clock_overlay import make_clock_overlay, update_clock_label

FRAME_DIR = "/gif_frames"
MANIFEST = FRAME_DIR + "/manifest.txt"
SHEET_PATH = FRAME_DIR + "/animation.bmp"
DEFAULT_DELAY = 0.08


def make_player_group(tile_grid):
    group = displayio.Group()
    group.append(tile_grid)
    label = make_clock_overlay()
    group.append(label)
    return group, label


def read_delays():
    delays = []
    try:
        with open(MANIFEST, "r") as manifest:
            for line in manifest:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                parts = line.split(",")
                try:
                    delay = float(parts[-1].strip())
                except ValueError:
                    delay = DEFAULT_DELAY
                if delay <= 0:
                    delay = DEFAULT_DELAY
                delays.append(delay)
    except OSError:
        pass
    return delays


def read_frame_files():
    frames = []
    delays = read_delays()
    try:
        names = sorted(os.listdir(FRAME_DIR))
    except OSError:
        return []
    delay_index = 0
    for name in names:
        lower_name = name.lower()
        if not lower_name.endswith(".bmp") or lower_name == "animation.bmp":
            continue
        if delay_index < len(delays):
            delay = delays[delay_index]
        else:
            delay = DEFAULT_DELAY
        frames.append((FRAME_DIR + "/" + name, delay))
        delay_index += 1
    return frames


def play_sprite_sheet(delays):
    sheet_file = open(SHEET_PATH, "rb")
    bitmap = displayio.OnDiskBitmap(sheet_file)
    shader = getattr(bitmap, "pixel_shader", displayio.ColorConverter())
    tile_grid = displayio.TileGrid(
        bitmap,
        pixel_shader=shader,
        width=1,
        height=1,
        tile_width=WIDTH,
        tile_height=HEIGHT,
    )
    columns = bitmap.width // WIDTH
    rows = bitmap.height // HEIGHT
    frame_count = columns * rows
    if frame_count <= 0:
        sheet_file.close()
        return False
    if not delays:
        delays = [DEFAULT_DELAY] * frame_count
    elif len(delays) < frame_count:
        delays = delays + ([DEFAULT_DELAY] * (frame_count - len(delays)))
    group, clock_label = make_player_group(tile_grid)
    show_group(group)
    while True:
        for index in range(frame_count):
            tile_grid[0] = index
            update_clock_label(clock_label)
            refresh_display()
            time.sleep(delays[index])


def make_frame(path):
    frame_file = open(path, "rb")
    bitmap = displayio.OnDiskBitmap(frame_file)
    shader = getattr(bitmap, "pixel_shader", displayio.ColorConverter())
    tile_grid = displayio.TileGrid(
        bitmap,
        pixel_shader=shader,
        width=1,
        height=1,
        tile_width=bitmap.width,
        tile_height=bitmap.height,
    )
    return tile_grid, frame_file


def play_frames(frames):
    group = displayio.Group()
    label = make_clock_overlay()
    show_group(group)
    current_file = None
    while True:
        for path, delay in frames:
            try:
                tile_grid, next_file = make_frame(path)
            except OSError:
                continue
            while len(group):
                group.pop()
            group.append(tile_grid)
            group.append(label)
            if current_file:
                current_file.close()
            current_file = next_file
            update_clock_label(label)
            refresh_display()
            gc.collect()
            time.sleep(delay)
