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

### Twice the frame rate for the encoder, and Wi-Fi kept awake

Later the same day, on the phone. Before and after each change, runs in alternating order:

| Change | Measured | Before | After |
|---|---|---|---|
| Encoder told to expect twice the rate | time to encode, USB, 60 Hz | 18 ms | 9 ms |
| | time to encode, USB, 120 Hz, burst limit | 23 ms | 8 ms |
| | latency, USB, 60 Hz | 26 ms | 17 ms |
| Client keeps Wi-Fi awake | ping | 33 ms | 13 ms |
| | latency while typing, 95th percentile | 128 ms | 65 ms |
| Both | latency, Wi-Fi, 60 Hz, 95th percentile | 70 ms | 29 ms |

The bitrate stays within the request: 29 of 30 Mbit/s. Two ideas made no measurable difference and are not in
the app: marking the connection as interactive video, and low-latency rate control without the burst limit.

The table above was measured before these changes. One device of each kind, in one place. Wi-Fi runs vary a lot (39 to 97 fps within one setting), so small
differences mean nothing. Sharpness was not compared.

Check the band on the device itself first (`adb shell cmd wifi status`). The tablet had joined a router's 2.4 GHz network
(802.11n, 52 Mbit/s) while the Mac was on 5 GHz, under one network name:

| Tablet over Wi-Fi | 2.4 GHz | 5 GHz |
|---|---|---|
| 60 Hz, 3 frames in flight | 35 fps | 55 fps |
| 60 Hz, 95th percentile latency | 181 ms | 61 ms |
| 120 Hz, 5 frames in flight | not measured | 96 fps, 38 ms median |

The band was not recorded for the tablet's Wi-Fi column in the first table, so its figures may be from 2.4 GHz.

To measure Wi-Fi with the cable attached, turn off "Switch Between Cable and Wi-Fi Automatically" and pick the device
under Wi-Fi in the menu.

In the later result files a row reads `label mode fps frames doubled-rate Wi-Fi-awake`.
