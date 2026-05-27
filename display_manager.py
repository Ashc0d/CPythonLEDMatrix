import board
import displayio
import framebufferio
import rgbmatrix

WIDTH = 64
HEIGHT = 64
BIT_DEPTH = 6

DISPLAY = None


def init_display():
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
    global DISPLAY
    DISPLAY = framebufferio.FramebufferDisplay(matrix, auto_refresh=False, rotation=180)


def show_group(group):
    if DISPLAY is None:
        return
    try:
        DISPLAY.root_group = group
    except AttributeError:
        DISPLAY.show(group)


def refresh_display():
    if DISPLAY is None:
        return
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
