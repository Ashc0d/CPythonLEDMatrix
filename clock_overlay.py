import time
import rtc
import terminalio
import adafruit_display_text.label
from display_manager import WIDTH

TEXT_COLOR = 0xFFFFFF
TEXT_BG_COLOR = 0x000000
TEXT_PADDING = 1
TEXT_CHAR_WIDTH = 6
CLOCK_TEXT_WIDTH = 5 * TEXT_CHAR_WIDTH


def format_rtc_time():
    try:
        now = rtc.RTC().datetime
        return "{:02d}:{:02d}".format(now.tm_hour, now.tm_min)
    except Exception:
        return "--:--"


def make_clock_overlay():
    label = adafruit_display_text.label.Label(
        terminalio.FONT,
        text=format_rtc_time(),
        color=TEXT_COLOR,
        background_color=TEXT_BG_COLOR,
        padding_left=TEXT_PADDING,
        padding_right=TEXT_PADDING,
        padding_top=TEXT_PADDING,
        padding_bottom=TEXT_PADDING,
        x=WIDTH - CLOCK_TEXT_WIDTH - TEXT_PADDING,
        y=8,
    )
    return label


def update_clock_label(label):
    next_text = format_rtc_time()
    if label.text != next_text:
        label.text = next_text
