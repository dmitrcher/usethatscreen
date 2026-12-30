# Vendored: Marionette packages

`AppleScreenSharing`, `RemoteDesktopCore`, `RemoteDesktopDecode` and `SwiftSRTP` come from
[TuringSoftware/Marionette](https://github.com/TuringSoftware/Marionette), commit
`46c05fa68e665b038f155c40d884f731fa794669`, under the Apache License 2.0 (`LICENSE-APACHE`, `NOTICE`).
`SwiftSRTP` contains libsrtp (BSD 3-Clause, see its `LICENSE`). Other parts of Marionette, including
its GPL code, are not here.

Changes made here:

- `AppleScreenSharing/Package.swift`: no tests and no SSH transport.
- `AppleScreenSharing`: a `receivesPictures` option, so a session can send touches without asking the
  Mac for screen updates (`SessionTiming`, `AppleScreenSharingBackend`, `ARDSessionCore`, `ARDEngine`).
  Such a session is ready once the Mac has sent its display layout, without waiting for a picture,
  and keeps none.
- `AppleScreenSharing`: fingers are kept per display, so two displays take touches at the same time
  (`ARDSessionCore`).
