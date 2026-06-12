# Fire TV Stick ADB Debloat Runbook

This documents the ADB-level Fire TV Stick setup from this session and pairs with
[`firetv_debloat.sh`](./firetv_debloat.sh).

The target device was:

```text
model: AFTSSS
device: sheldonp
Fire OS: 7.7.1.3 (PS7713/5443)
build: PS7713.5443N
Android: 9 / API 28
security patch: 2025-12-01
```

The runbook is intentionally rootless. It uses only `adb shell pm`,
`settings`, `ime`, and optional APK installs. It does not flash boot/vendor
partitions, bypass verified boot, or patch the Fire OS image.

## End State Captured

- Projectivy is the practical launcher experience.
- Amazon launcher remains installed because Fire OS protects it as the HOME
  resolver, but a small accessibility helper can redirect Home presses and
  Amazon launcher windows back to Projectivy.
- Fire TV keyboard, Alexa, Bluetooth/remote input, Settings, and setup-critical
  packages are kept enabled.
- OTA/update packages are disabled.
- Google Play Store, Google Play Services, Google Services Framework, and Google
  Account Manager are removed for user 0.
- Amazon Photos, miniTV, Amazon Kids/FreeTime, Game Center, Silk Browser, Amazon
  Music, and Live TV are removed or hidden for user 0 where Fire OS allows it.
- The final Projectivy home screen is trimmed to YouTube plus Settings. Extra
  streaming apps such as Prime Video/Firebat, Apple TV, SonyLIV, Spotify, ZEE5,
  Hotstar/JioHotstar variants are removed or hidden for user 0.
- Private DNS is upgraded from HaGeZi Pro to HaGeZi Pro Plus through ControlD
  for stricter DNS-level ad/tracker blocking.
- Automatic update settings are set to off where Fire OS exposes a setting.
- Appstore/update/OTA packages are disabled where allowed; protected Fire OS
  packages are force-stopped and restricted with app-ops because shell cannot
  fully disable protected packages without root.
- YouTube is preserved. On the current device the visible YouTube package is:

```text
com.amazon.firetv.youtube
```

- Private DNS is set to HaGeZi Pro Plus via ControlD:

```text
private_dns_mode=hostname
private_dns_specifier=x-hagezi-proplus.freedns.controld.com
```

For maximum strictness, you can set:

```sh
PRIVATE_DNS_HOST=x-hagezi-ultimate.freedns.controld.com ./firetv_debloat.sh apply
```

Ultimate is more likely to break app functionality. DNS blocking also cannot
match Brave-style cosmetic/script blocking inside DRM TV apps; many Prime Video
and TV-app ads are served through first-party or shared video/CDN endpoints.

## Files

- `firetv_debloat.sh` - replayable ADB debloat script.
- `FIRETV_DEBLOAT.md` - this document.
- Projectivy Home helper source and build output:

```text
./firetv-home-helper/
./firetv-home-helper/build/home-to-projectivy.apk
```

That helper redirects Home to Projectivy when Fire OS tries to foreground
Amazon's protected launcher. If the APK is not present, the script skips it and
still applies the rest of the debloat. Rebuilding it requires the Android SDK
build tools and a JDK.

## Basic Usage

By default, the script **automatically detects** your connected Fire TV Stick via ADB, so you do not need to supply any IP addresses manually. 

Make the script executable:

```sh
chmod +x ./firetv_debloat.sh
```

Check current device state (Auto-detects device):

```sh
./firetv_debloat.sh status
```

Apply the stable debloat profile (Auto-detects device):

```sh
./firetv_debloat.sh apply
```

Run the automated screenshot/UI/ADB test pass:

```sh
./firetv_debloat.sh test-ui
```

To target a specific remote device (e.g. over Wi-Fi network) manually:

```sh
DEVICE=192.168.1.100:5555 ./firetv_debloat.sh apply
```

## Optional Toggles

You can combine auto-detection with any optional environment flags:

Install a custom YouTube APK before cleanup:

```sh
YOUTUBE_APK=/path/to/youtube.apk ./firetv_debloat.sh apply
```

Install the custom compiled Projectivy Home helper APK:

```sh
HOME_HELPER_APK=./build/home-to-projectivy.apk ./firetv_debloat.sh apply
```

Remove the Amazon Appstore for user 0:

```sh
REMOVE_APPSTORE=1 ./firetv_debloat.sh apply
```

Remove Prime Video for user 0:

```sh
REMOVE_PRIME_VIDEO=1 ./firetv_debloat.sh apply
```

Disable Fire TV Profile selection picker:

```sh
DISABLE_PROFILE_UI=1 ./firetv_debloat.sh apply
```

Turn off the private DNS changes:

```sh
DISABLE_PRIVATE_DNS=1 ./firetv_debloat.sh apply
```

Use a different DNS-over-TLS hostname:

```sh
PRIVATE_DNS_HOST=x-hagezi-proplus.freedns.controld.com ./firetv_debloat.sh apply
```

Use the strictest ControlD/HaGeZi DNS endpoint:

```sh
PRIVATE_DNS_HOST=x-hagezi-ultimate.freedns.controld.com ./firetv_debloat.sh apply
```

## Package Groups

Google packages removed for user 0:

```text
com.android.vending
com.google.android.gms
com.google.android.gsf
com.google.android.gsf.login
```

Core packages kept/restored because disabling them broke or risks breaking
keyboard, Alexa, remote keys, or Fire OS settings:

```text
com.amazon.tv.ime
com.amazon.fireinputdevices
com.amazon.tcomm
com.amazon.tcomm.client
com.amazon.tcomm.jackson
com.amazon.device.bluetoothkeymaplib
com.amazon.device.bluetoothpa
com.amazon.autopairservice
com.amazon.tv.devicecontrol
com.amazon.tv.devicecontrolsettings
com.amazon.tv.routing
com.android.bluetooth
com.android.bluetoothmidiservice
com.amazon.ftv.xpicker
com.amazon.avls.experience
com.amazon.ale
com.amazon.vizzini
com.amazon.vizzini.ftvcds
com.amazon.alexa.datastore.app
com.amazon.alexamediaplayer.runtime.ftv
com.amazon.alexa.externalmediaplayer.fireos
com.amazon.tv.alexaalerts
com.amazon.tv.alexanotifications
com.amazon.audiohome
com.amazon.hedwig
com.ivona.orchestrator
com.ivona.tts.oem
com.amazon.tv.launcher
com.amazon.firehomestarter
com.amazon.tv.settings.v2
com.amazon.tv.settings.core
com.android.settings
com.amazon.device.settings
com.amazon.device.details
com.amazon.identity.auth.device.authorization
com.amazon.dcp
com.amazon.dcp.contracts.framework.library
com.amazon.dcp.contracts.library
```

OTA/update packages disabled:

```text
com.amazon.tv.forcedotaupdater.v2
com.amazon.device.software.ota
com.amazon.device.software.ota.override
com.amazon.tv.easyupgrade
com.amazon.dpcclient
com.amazon.platform.fdrw
com.amazon.android.marketplace
com.amazon.venezia
```

Some of these are protected by Fire OS. On the tested build, shell could not
fully disable protected packages such as `com.amazon.device.software.ota`,
`com.amazon.device.software.ota.override`, `com.amazon.platform.fdrw`, or
`com.amazon.venezia`. The script still force-stops them, applies app-op
restrictions, and disables the non-protected updater helpers.

The Appstore package `com.amazon.venezia` also has system-fixed location
permissions on this build. Shell cannot revoke those permissions without root,
but the script blocks its background execution and usage-stats app-ops.

Telemetry/ads/usage packages disabled:

```text
com.amazon.ceviche
com.amazon.client.metrics
com.amazon.client.metrics.api
com.amazon.device.metrics
com.amazon.dp.logger
com.amazon.tv.fw.metrics
com.amazon.perfc
com.amazon.perfcollection
com.amazon.wirelessmetrics.service
com.amazon.tv.acr
com.amazon.ftvads.deeplinking
com.amazon.hybridadidservice
com.amazon.tifobserver
com.amazon.logan
com.amazon.katoch
com.amazon.aiondec
com.amazon.spiderpork
com.amazon.tigris
com.amazon.ssmsys
com.amazon.ssm
com.amazon.neopactservice
com.amazon.privacypassservice
com.fireos.usagestats.proxy
com.amazon.tv.developer.dataservice
```

Apps/mobile-ish bloat disabled:

```text
com.netflix.ninja
com.amazon.imdb.tv.android.app
com.amazon.shoptv.client
com.amazon.shoptv.firetv.client
com.amazon.tv.website_launcher
com.amazon.tv.ottssocompanionapp
com.amazon.ftv.screensaver
com.amazon.sneakpeek
com.amazon.stillwatching.activity
com.amazon.storm.lightning.tutorial
com.amazon.tmm.tutorial
com.amazon.ods.kindleconnect
com.amazon.sharingservice.android.client.proxy
com.amazon.awvflingreceiver
com.amazon.alta.h2clientservice
com.amazon.dummy.alarmclock
com.amazon.dummy.calendar
com.amazon.dummy.contacts
com.amazon.dummy.gallery
in.startv.hotstar
com.hotstar.android.tv
com.disneyplus.hotstar
```

Visible Amazon apps removed/hidden for user 0:

```text
com.amazon.firebat
com.amazon.avod
com.amazon.bueller.photos
com.amazon.minitv.android.app
com.amazon.tahoe
com.amazon.kso.blackbird
com.amazon.recess
com.amazon.gamehub
com.amazon.cloud9
com.amazon.bueller.music
com.amazon.dummy.music
com.amazon.tv.livetv
```

Extra streaming apps removed/hidden for user 0 in the minimal profile:

```text
com.apple.atve.amazon.appletv
com.onemainstream.sonyliv.android
com.spotify.tv.android
com.zee5.amazon
in.startv.hotstar
com.hotstar.android.tv
com.disneyplus.hotstar
com.jio.media.ondemand
com.jio.jiotv
com.jio.hotstar
```

Launcher-only Amazon stubs hidden where component-level disabling is allowed:

```text
com.amazon.hedwig/.MainActivity
com.amazon.vizzini.ftvcds/.StubActivity
com.amazon.ftv.profilepicker/.ui.PickerActivity
```

Android extras disabled:

```text
com.android.bips
com.android.carrierconfig
com.android.companiondevicemanager
com.android.cts.ctsshim
com.android.cts.priv.ctsshim
com.android.documentsui
com.android.dreams.basic
com.android.htmlviewer
com.android.managedprovisioning
com.android.nfc
com.android.onetimeinitializer
com.android.printspooler
com.android.providers.calendar
com.android.providers.contacts
com.android.providers.downloads.ui
com.android.simappdialog
com.android.traceur
com.android.wallpaperbackup
com.android.wallpapercropper
com.android.wallpaperpicker
com.fireos.sdk.ftve.addp
com.svox.pico
```

## Recovery Commands

Re-enable a package:

```sh
adb shell pm install-existing --user 0 PACKAGE_NAME
adb shell pm enable --user 0 PACKAGE_NAME
```

Undo private DNS:

```sh
adb shell settings put global private_dns_mode opportunistic
adb shell settings delete global private_dns_specifier
```

Reset Fire TV keyboard as default:

```sh
adb shell ime enable com.amazon.tv.ime/.FireTVIME
adb shell settings put secure default_input_method com.amazon.tv.ime/.FireTVIME
```

Disable the Projectivy/Home helper accessibility redirect:

```sh
adb shell settings put secure enabled_accessibility_services com.spocky.projengmenu/.services.ProjectivyAccessibilityService
adb shell settings put secure accessibility_enabled 1
```

Remove the helper:

```sh
adb shell pm uninstall --user 0 com.codex.firetvhome
```

## Notes From The Session

The Appstore search keyboard issue was not fixed by re-enabling the Fire TV IME.
The Appstore search chip exposed itself as a button, not an editable field, so
Android never received a keyboard request.

The 4K experiment was reverted. `wm size 3840x2160` created a fake 4K app
canvas, but HDMI output and `sys.display-max-size` remained `1920x1080`, and the
screen went black under the fake canvas. The script does not apply that override.

According to Amazon's official device specifications for the **AFTSSS (Fire TV Stick 3rd Gen, codename: sheldonp)**:
- **Display Output:** Physically limited to a maximum of **1080p @ 60Hz**. It does not support 4K display output.
- **Hardware Decoders:** The SoC's hardware decoders only support up to **1080p @ 60fps** for H.265 (HEVC), H.264 (AVC), and VP9.
- **AV1 Support:** There is **no hardware AV1 decoding support** on this device.
- **YouTube 4K Requirement:** YouTube requires a 4K-capable display output alongside 4K-capable VP9 or AV1 hardware decoders to expose 4K stream options. Because the AFTSSS lacks both 4K display capabilities and 4K/AV1 hardware decoding, 4K YouTube playback cannot be supported on this hardware.
- **Software Video Decoding Limits:** Implementing software-based decoders (e.g. via custom compiled FFmpeg, VLC, or MPV packages) for 4K video is mathematically unviable on sheldonp's MT8695D Quad-core CPU (4x ARM Cortex-A53 @ 1.7GHz). Software-based decoding of 4K H.265 or VP9 streams requires high single-thread performance that mobile Cortex-A53 cores lack, resulting in immediate frame drops, visual stuttering, and core overheating. Real-time 4K rendering relies strictly on dedicated hardware fixed-function hardware decoders which do not physically exist on this SoC.

Root access cannot be unlocked remotely via ADB on this device/firmware (PS7713.5443N, April 2026 build).
- The device runs a production `adbd` build, flash is locked, verified boot is active, and there is no standard `su` binary in the shell environment.
- Software-based root exploits (such as `mtk-su`) are fully patched on security patches from late 2020 onward.
- The only known method to root or unlock the bootloader of the Fire TV Stick 3rd Gen (sheldonp) is the **kamakiri hardware-level exploit**, which requires opening the physical stick casing, shorting a resistor on the motherboard to ground during boot, and running bootloader unlock scripts from a local Linux host via USB.

However, to support users who have rooted their devices using physical exploits, the debloat script has been enhanced to be **root-aware**:
- It checks for direct root UID (0) or functional `su` escalation.
- If root is available, it bypasses the system's package protection policy to completely disable protected update packages like `com.amazon.device.software.ota` and `com.amazon.device.software.ota.override`.
- It installs a persistent or local `iptables` rule to drop outgoing traffic to Amazon's OTA update servers at the firewall level.
- It supports setting up a direct system-level hosts ad-blocking file if the system partition is remountable (`APPLY_ROOT_HOSTS_ADBLOCK=1`).
- If root is not available, the script falls back gracefully to standard rootless settings, force-stops, and app-ops restrictions to block updates as much as possible.

### System-Level Ad Blocking & Open-Source Media Players
For system-wide and application-level ad blocking on the Fire TV Stick, the following open-source tools are integrated or recommended:
1. **Private DNS-over-TLS (Rootless Adblocking):** 
   By default, the script configures Android's `private_dns_specifier` to use **ControlD with HaGeZi Pro Plus** (`x-hagezi-proplus.freedns.controld.com`). This blocks ad/tracker servers at the system-wide network layer. Because it is handled by the OS resolver, it works on any network connection (Wi-Fi/Ethernet) and is fully rootless-compatible.
2. **System `/etc/hosts` Adblocking (Root-Only):**
   If root access is available, the script can be run with `APPLY_ROOT_HOSTS_ADBLOCK=1` to remount the system partition writeable (`mount -o rw,remount /system`) and directly append telemetry and ad-serving block rules into `/system/etc/hosts`. This acts as an absolute physical loopback redirect (`0.0.0.0`) for target ad domains.
3. **Open-Source Ad-free Video Players:**
   Since DRM-protected native applications (like official YouTube, Hulu, etc.) hardcode or fetch ads through first-party CDNs making network-level blocking difficult, we recommend replacing them with dedicated open-source video players that intercept or strip ad segments:
   * **SmartTube (SmartTubeNext):** The premier open-source client for Android TV. It bypasses YouTube ads completely, implements SponsorBlock to skip sponsor segments, supports high-performance hardware decoding pipelines, and can be easily installed as the default video player.
   * **Kodi or Nova Video Player:** Lightweight, ad-free open-source local and network stream players.

## Verified Current State

After the stricter pass:

```text
private_dns_mode=hostname
private_dns_specifier=x-hagezi-proplus.freedns.controld.com
usage_metrics_marketing_enabled=0
lastCheckOtaGroup=disabled
auto_update_apps=0
appstore_auto_update=0
```

Connectivity still works after the DNS change. Protected packages that cannot
be disabled by shell have background execution and usage-stats app-ops set to
`ignore` where Android allows it.

The automated UI test after the final cleanup found only two Leanback launcher
activities:

```text
com.amazon.firetv.youtube/dev.cobalt.app.MainActivity
com.spocky.projengmenu/.ui.home.MainActivity
```

The settled Projectivy home UI dump showed only `YouTube` in the `TV Apps` row,
followed by Settings controls.

The final automated test artifacts from this session were:

```text
/tmp/firetv-auto-test-final/home-settled.png
/tmp/firetv-auto-test-final/home-settled.xml
/tmp/firetv-auto-test-final/youtube-launched.png
/tmp/firetv-auto-test-final/youtube-launched.xml
/tmp/firetv-auto-test-final/after-home.png
/tmp/firetv-auto-test-final/after-home.xml
/tmp/auto-test-09-helper-retry-final.png
/tmp/auto-test-09-helper-retry-final.xml
/tmp/auto-test-06-youtube-component.png
/tmp/auto-test-06-youtube-component.xml
```

The replayable script test writes fresh artifacts to `/tmp/firetv-auto-test` by
default, or to `UI_TEST_DIR=/path/to/output` if you want a different folder.
