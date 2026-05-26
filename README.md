# Pico W HUB75 GIF Player

This project converts a GIF into 64x64 BMP frames and plays those frames on the
Waveshare-style 64x64 HUB75 panel through CircuitPython.

## Files copied to the Pico

The deploy script copies only these runtime files:

- `code.py`
- `gif_frames\manifest.txt`
- `gif_frames\animation.bmp`

It does not copy the source GIF, README, scripts, build metadata, or the old
demo files.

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
