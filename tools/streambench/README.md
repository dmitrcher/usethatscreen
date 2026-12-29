# streambench

Compares stream settings on a running UTS Native Touch connection. `bench.sh` scrolls a page of text on
the tablet's display, switches the settings between runs and averages the `METER` lines the host logs:

```sh
tools/streambench/bench.sh wifi out.txt 9 "lowLatency 120 3" "standardCapped 120 3"
```

Latency runs from the start of encoding to the client's acknowledgement that the frame was shown.
`gap` is the time between acknowledged frames. To compare clients under equal settings, set `test.fps` and
`test.kbps` with `defaults write com.usethatscreen.host.nativetouch`, and delete them afterwards.

## Results, 29 December 2026

M3 Max, macOS 27.3.1, HEVC, 80 Mbit/s asked. Tablet: Lenovo TB375FC (MediaTek), 1840×2944. Phone:
motorola edge 70 max (Snapdragon SM8845), 3168×1440. 5 GHz Wi-Fi 6 at about −60 dBm. Frames per second and
median latency; raw data in `results/`.

| Setting (rate control, Hz, frames in flight) | Tablet | Phone |
|---|---|---|
| USB, standard, 120, 3 | 75, 37 ms | 104, 20 ms |
| USB, standard, 120, 5 | 95, 32 ms | 106, 20 ms |
| USB, low latency, 120, 3 | – | 72, 41 ms |
| Wi-Fi, low latency, 120, 3 | 23, 124 ms | 62, 40 ms |
| Wi-Fi, standard + burst limit, 120, 3 | 51, 47 ms | 72, 33 ms |
| Wi-Fi, standard + burst limit, 120, 5 | 74, 55 ms | 74, 44 ms |
| Wi-Fi, standard + burst limit, 120, 8 | 92, 72 ms | 90, 55 ms |
| Wi-Fi, low latency, 60, 3 | 49, 54 ms | 50, 30 ms |
| Wi-Fi, standard + burst limit, 60, 3 | 54, 45 ms | 50, 27 ms |

One device of each kind, in one place. Wi-Fi runs vary a lot (39 to 97 fps within one setting), so small
differences mean nothing. Sharpness was not compared.
