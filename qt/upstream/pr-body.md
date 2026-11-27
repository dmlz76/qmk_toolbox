## Description

This adds a Linux version of QMK Toolbox: `qt/`, a third implementation in Python with PySide6 (Qt 6), next to the native macOS and Windows apps. CI builds it as a Debian package for Ubuntu 26.04 (amd64 and arm64), and the packages are attached to releases and the beta along with the other apps.

It has the native apps' features: all 18 bootloader types with the same VID/PIDs and flasher arguments, flash, Exit DFU, Clear EEPROM, set handedness, Auto-Flash, Show All Devices, `qmk:` links, the HID console and the key tester.

`macos/` and `windows/` are not changed. The code mirrors the Swift app's structure file for file (`USB/Bootloader/CaterinaDevice.swift` ↔ `usb/bootloader/caterina_device.py`), so changes can be carried across, and a test fails if the VID/PID table drifts from `USBListener.swift`. The bootloader classes, VID/PID table and process runner have no Qt or USB imports, so the tests need no hardware or display.

Python and Qt were chosen because pyusb, hidapi and pyserial cover USB, HID and serial ports on all three systems, so there is very little per-OS code, and the app also runs on macOS and Windows for development and testing.

### The concerns raised in #59 and #396

- **Flashers that only work on some distributions.** The flashers are not taken from any distribution's packages: the package bundles QMK's own [qmk_flashutils](https://github.com/qmk/qmk_flashutils) builds (release 20260711, all eight tools), which are statically linked and so do not depend on the distribution's libraries. The release is pinned and checked against `SHA256SUMS` when the package is built. Run from source, the app falls back to flashers on `PATH` and logs how to install a missing one.
- **Distributions.** The app has no distribution-specific code; device access comes from QMK's [qmk_udev](https://github.com/qmk/qmk_udev) rules. The package itself is for Ubuntu 26.04 and later, because it uses Ubuntu's own Python and PySide6 rather than bundling them. On other distributions the app runs from source with uv, but there is no package for them.
- **Maintenance.** CI runs the tests with the exact Python packages the `.deb` depends on, then builds, installs and starts the package on both architectures. The VID/PID test catches the most likely kind of drift from the native apps.

### The Linux package

- Bundles qmk_flashutils (see above) and qmk_udev's rules with `qmk_id` (v0.1.23), both pinned in `build-deb.sh`; nothing is downloaded at run time.
- Depends only on packages from the Ubuntu archive (`python3-pyside6.qtwidgets`, `python3-usb`, `python3-serial`, `python3-hid`, ...), so `apt install ./qmk-toolbox_*.deb` installs everything.
- Desktop entry, `.hex` file type and `qmk:` URL handler, and a single instance (opening a file raises the running window).
- The udev rules give non-root access to bootloaders and only to QMK's HID endpoints, and keep ModemManager off serial bootloaders. The app waits until udev has set up a device before using it, and logs an error pointing to the rules if it can't open a bootloader.

### Changes outside `qt/`

- `.github/workflows/build.yml`: a `build_linux` job for amd64 (`ubuntu-latest`) and arm64 (`ubuntu-24.04-arm`), each in an `ubuntu:26.04` container. It runs the tests with Ubuntu's own Python packages, builds the `.deb`, installs it with apt and checks that the app keeps running for 5 seconds. The publish jobs wait for it and attach the `.deb` files.
- `.github/labeler.yml`: a `linux` label for changes under `qt/`.
- `readme.md`: Ubuntu in the requirements, the udev rules, download links and `apt install`.

### For the maintainers

- **A third implementation to keep in step.** A new bootloader or VID/PID, or changed flasher arguments, also needs a change in `qt/`: `usb/bootloader/bootloader_type.py`, the table and `create_device` in `usb/device_factory.py`, one module per bootloader in `usb/bootloader/`, and the startup messages in `ui/main_window.py`.
- **Version bumps** also touch `qt/pyproject.toml` (the package's version) and the Linux download links in `readme.md`, whose file names include the version.
- **Maintainer field** of the CI-built packages: the repository variables `DEBFULLNAME`/`DEBEMAIL`, defaulting to `QMK <hello@qmk.fm>`.
- **Flasher licences.** The package's `copyright` file lists each flasher's licence and points to qmk_flashutils at the pinned commit for their source, as the native apps do for the flashers they bundle. If you would rather ship the source, qmk_flashutils at that commit, with its submodules, could be attached to each release.
- **Files shared with the Windows app.** On Windows, this version reads (never changes) `windows/QMK Toolbox/Resources/`: its installer bundles `libusb-1.0.dll`, `qmk_driver_installer.exe` and `drivers.txt` from there, and run from a checkout it also uses the flashers there. Moving or renaming them breaks it, and a new entry in `drivers.txt` reaches its installer too.
- **macOS and Windows builds of this version** (`packaging/macos/build-app.sh`, `packaging/windows/build-installer.py`) are local only: not in CI, not released, and not signed (ad hoc on macOS). They install as "QMK Toolbox (Qt)" next to the native app without replacing it.
- **Only testable after merging:** the publish steps' `.deb` paths and the readme's download links.

### Testing

- 123 unit tests (2 skipped as platform-specific) pass on Ubuntu 26.04, macOS and Windows, and CI passes on a fork: all four builds, with the tests run on amd64 and arm64.
- On hardware, with Atmel DFU keyboards (ATmega32U4 and ATmega16U2): flashing (erase, program, validate, reset), the HID console and the key tester, with the installed `.deb` on Ubuntu 26.04 (amd64, GNOME on Wayland), and with the locally built app and installer on macOS 27 (arm64) and Windows 11 (x64). Auto-Flash and Exit DFU were also checked on macOS.
- Not tested on hardware: the other bootloaders (their command lines are covered by unit tests), including serial port matching for Caterina, AVRISP and SAM-BA and ModemManager on Linux, and LUFA Mass Storage; the arm64 package with a keyboard (CI installs and starts it); X11 sessions; distributions other than Ubuntu.

<details>
<summary>Deliberate differences from the native apps</summary>

- `dfu-programmer reset` is stopped after 5 seconds: on macOS 27 it sometimes never returns after the keyboard has already reset. A note is logged and the flash counts as complete.
- The flash buttons are disabled while Auto-Flash is on.
- Serial ports and LUFA MS mount points are looked up when flashing, not waited for when the bootloader connects; "Serial port not found!" is logged if there is none, as in the Windows app.
- `qmk:` links download only http(s) links to `.hex`/`.bin` files.
- The key tester draws a PC-style ANSI keyboard with the extra ISO key, on every system; on macOS the modifiers are labelled Alt and GUI.
- On Windows, drivers are installed by an installer task or Tools > Install Drivers…, and there is no check that a bootloader has the right driver.
- On Linux, `.bin` files are not registered with the app: their type is `application/octet-stream`, and claiming it would offer the app for every unknown file.

</details>

Developed with [Claude Code](https://claude.com/claude-code); the commits carry `Co-Authored-By` trailers.

## Types of Changes

- [ ] Core
- [ ] Bugfix
- [x] New feature
- [ ] Enhancement/optimization
- [x] Documentation

## Issues Fixed or Closed by This PR

* #500

🤖 Generated with [Claude Code](https://claude.com/claude-code)
