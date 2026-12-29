# macOS captures the wrong virtual display

Found on 29 December 2026 on macOS 27.3.1 (M3 Max). Other versions and physical monitors were not tested.

**What it looked like.** A tablet and a phone were both second displays. After the tablet reconnected, it showed the
phone's desktop: a narrow strip with wide black sides.

**Cause.** macOS gives each display a unit number (`CGDisplayUnitNumber`). When one virtual display goes away and is created
again while another stays, the new one can get the number still in use. ScreenCaptureKit then captures the wrong one of
the two. The size, position and display ID that macOS reports stay correct.

| Checked | Result |
|---|---|
| A separate program capturing the tablet's display | It got the phone's picture too, so our capture code is not the cause |
| Phone on the right of the Mac, tablet on the left | Still wrong, so the arrangement is not the cause |
| Two test displays, both landscape | Still wrong, so the orientation is not the cause |
| Restarting the capture, up to ten times | Still wrong |
| Displays with different unit numbers | Right every time |

**Reproduce it** without a tablet: [`tools/display-unit-bug.swift`](../tools/display-unit-bug.swift) creates two displays,
replaces the first and prints what each capture shows:

```
Two new displays:
  A: unit 7, capture shows itself
  B: unit 8, capture shows itself
After A went away and came back:
  A: unit 8, capture shows THE WRONG DISPLAY
  B: unit 8, capture shows itself
```

**Workaround.** After creating a display, the app looks for another with the same unit number. If there is one, it creates the
display again while a small temporary display holds that number (`HostSession.setUpVirtualDisplay`,
`VirtualDisplay.sharesUnit`). This takes 1.3 to 1.7 s; the client gives up after 5. Virtual displays use a private macOS
interface (`CGVirtualDisplay`), so Apple promises nothing about them.
