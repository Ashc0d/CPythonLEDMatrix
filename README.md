# Pico W HUB75 GIF Player

This project converts a GIF into 64x64 BMP frames and plays those frames on the
Waveshare-style 64x64 HUB75 panel through CircuitPython.

## Files copied to the Pico

The deploy script copies only these runtime files:

- top-level project `*.py` files
- top-level project `*.toml` files, excluding `*.example.toml`
- `gif_frames\manifest.txt`
- `gif_frames\animation.bmp`
- everything in `libs\` to the Pico `lib\` folder

It does not copy the source GIF, README, scripts, build metadata, or the old
demo files.
Root-level `.py` and `.toml` files that no longer exist locally are removed
from the Pico during deploy, except `boot.py`.

Keep real Wi-Fi credentials in an untracked local `settings.toml`. Use
`settings.example.toml` as the public template.

`animation.bmp` is generated as a 24-bit BMP for better color accuracy on the
full-color RGB matrix. It is larger than an 8-bit BMP, but avoids heavy palette
loss from the GIF-to-BMP conversion.

## Deploy

Connect the Pico while CircuitPython is mounted, then run this from PowerShell:

```powershell
.\scripts\Deploy-ToPico.ps1 -Drive D:
```

To use a different GIF:

```powershell
.\scripts\Deploy-ToPico.ps1 -GifPath C:\path\to\animation.gif -Drive D:
```

Useful options:

- `-Fit Crop` fills the 64x64 panel and crops from the center.
- `-Fit Letterbox` keeps the whole GIF visible with black bars.
- `-Fit Stretch` stretches the GIF to 64x64.
- `-MaxFrames 80` limits how many frames are generated into the spritesheet.
- `-NoCopy` converts only, without writing to the Pico.

The Pico reads its onboard CircuitPython RTC, applies the Asia/Kolkata offset
(`UTC+05:30`), and renders `HH:MM` as white text on a black rectangle at the
top-right of the matrix. The RTC must already be set to UTC for the displayed
time to be accurate; the Pico W does not keep time across full power loss unless
your firmware or another script sets it again.
