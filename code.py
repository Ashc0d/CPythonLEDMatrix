import time
from display_manager import init_display, error_screen
from clock_sync import sync_rtc_or_skip
from animation_player import read_delays, play_sprite_sheet, play_frames, read_frame_files

init_display()

sync_rtc_or_skip()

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
