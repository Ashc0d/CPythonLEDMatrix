import gc
import os
import time

import board
import displayio
import framebufferio
import rgbmatrix


WIDTH = 64
HEIGHT = 64
BIT_DEPTH = 6

FRAME_DIR = "/gif_frames"
MANIFEST = FRAME_DIR + "/manifest.txt"
SHEET_PATH = FRAME_DIR + "/animation.bmp"
DEFAULT_DELAY = 0.08


displayio.release_displays()

matrix = rgbmatrix.RGBMatrix(
    width=WIDTH,
    height=HEIGHT,
    bit_depth=BIT_DEPTH,
    rgb_pins=[
        board.GP2,
        board.GP3,
        board.GP4,
        board.GP5,
        board.GP8,
        board.GP9,
    ],
    addr_pins=[
        board.GP10,
        board.GP16,
        board.GP18,
        board.GP20,
        board.GP22,
    ],
    clock_pin=board.GP11,
    latch_pin=board.GP12,
    output_enable_pin=board.GP13,
    tile=1,
    serpentine=True,
    doublebuffer=True,
)

DISPLAY = framebufferio.FramebufferDisplay(matrix, auto_refresh=False, rotation=180)


def show_group(group):
    try:
        DISPLAY.root_group = group
    except AttributeError:
        DISPLAY.show(group)


def refresh_display():
    try:
        DISPLAY.refresh(minimum_frames_per_second=0)
    except TypeError:
        DISPLAY.refresh()


def error_screen(color):
    bitmap = displayio.Bitmap(WIDTH, HEIGHT, 1)
    palette = displayio.Palette(1)
    palette[0] = color
    group = displayio.Group()
    group.append(displayio.TileGrid(bitmap, pixel_shader=palette))
    show_group(group)
    refresh_display()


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

    group = displayio.Group()
    group.append(tile_grid)
    show_group(group)

    while True:
        for index in range(frame_count):
            tile_grid[0] = index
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
    show_group(group)
    current_file = None

    while True:
        for path, delay in frames:
            try:
                tile_grid, next_file = make_frame(path)
            except OSError:
                continue

            if len(group):
                group.pop()

            group.append(tile_grid)

            if current_file:
                current_file.close()
            current_file = next_file

            refresh_display()
            gc.collect()
            time.sleep(delay)


delays = read_delays()

try:
    play_sprite_sheet(delays)
except OSError:
    pass

frames = read_frame_files()
if frames:
    play_frames(frames)

error_screen(0x200000)
while True:
    time.sleep(1)
