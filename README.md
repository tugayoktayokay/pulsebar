# PulseBar

![PulseBar Hero](assets/hero.png)

**Ultra-lightweight native macOS menu bar cockpit for developers.**  
Replaces bloated system monitors + keep-awake utilities + manual `lsof | kill` port hunting in a single **zero-dependency Swift** binary.

---

## Features

- **Zero-Subprocess System Telemetry:** CPU, RAM (Activity Monitor accurate: App + Wired + Compressed), Battery & Thermal state via direct Mach / IOKit APIs.
- **Built-in Keep Awake (`IOPMAssertion`):** One-click sleep prevention (`∞`, `30m`, `1h`, `2h`, `4h`) — no separate Amphetamine/Caffeinate process needed.
- **Live Dev Port Killer:** Scans listening TCP ports (`:3000`, `:5173`, `:8080`, etc.) **only when the popover is open** (0.0% idle CPU). Open in browser or terminate with one click.
- **Fast Host / SSH Probe:** Non-blocking POSIX TCP socket checks for your local servers, Raspberry Pi, or remote nodes with live millisecond latency.
- **Native Bilingual UI:** Turkish, English, and macOS System language support.
- **Apple Silicon Native & Tiny Footprint:** Lazy-created popover, ~15–20 MB RAM, 0.0% idle CPU.

## Install

Download the latest `.dmg` from **[GitHub Releases](https://github.com/tugayoktayokay/pulsebar/releases)**, drag **PulseBar.app** to **Applications**, and launch.

> **First launch (macOS Gatekeeper):** Since this free open-source build is ad-hoc signed (not Apple notarized), macOS will warn on first open. Run once in Terminal:
> ```bash
> xattr -dr com.apple.quarantine /Applications/PulseBar.app
> ```
> Or open **System Settings → Privacy & Security → Open Anyway**.

## Build from Source

```bash
git clone https://github.com/tugayoktayokay/pulsebar.git
cd pulsebar
swift test
./scripts/package_app.sh
```

## License

MIT © [Tugay Oktay Okay](https://github.com/tugayoktayokay)
