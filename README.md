# Fire TV Stick Customization & Vanilla Launcher Suite

This repository contains a dynamic, root-aware ADB debloating system, an automatic compilation suite, and configuration runbooks to convert a Fire TV Stick (specifically target-tested on **AFTSSS / Sheldonp / Fire OS 7**) into an ad-free, telemetry-free, and streamlined Google-free Android TV interface styled after the Apple TV UI.

## 🌟 Key Features

1. **Dynamic Device Discovery:** Auto-detects and connects to any active ADB device over USB or network. No hardcoded private IP addresses or device serials required.
2. **Comprehensive Debloating:** Freezes or disables over 120+ bloatware packages, tracking modules, promotional installers, and system metrics collectors.
3. **Pristine Ad-blocking & Privacy:** Disables ad-ID personalization, diagnostics tracking, and voice profiling settings. It sets up private **DNS-over-TLS (via ControlD + HaGeZi Pro Plus)** to filter ad servers at the network layer.
4. **Root-Aware Enforcement:** Bypasses system package locks to completely disable protected update engines (like `com.amazon.device.software.ota`) and registers system-level firewall blocks using `iptables` if root permissions (`su` or UID 0) are detected.
5. **Self-Contained Theme Installer APK:** Includes a custom compiled Android Accessibility Service APK (`home-to-projectivy.apk`) that automatically redirects Home-presses to the custom launcher and extracts a high-resolution Apple TV abstract background directly onto your device's local storage.
6. **Bypassed Notification Locks:** Programmatically authorizes third-party launcher background notification listeners on Fire OS devices, which normally hide these settings.

---

## 📂 Project Structure

* `firetv_debloat.sh` — The primary interactive shell runbook. Handles package checking, debloating, privacy setting injection, secure listener registration, and dynamic APK installations.
* `build_helper.sh` — Compiles the home helper service APK directly from source using your local Android Studio Java compiler and Android SDK build-tools.
* `FIRETV_DEBLOAT.md` — The detailed developer runbook containing chipset analyses, software limits, and advanced configuration settings.
* `src/` & `res/` — Android Java source code and XML resources for the custom compiled Home helper service.
* `ProjectivyLauncher-4.70-beta03-unlocked.apk` — Premium-unlocked beta Custom Launcher.
* `Projectivy_Icon_Pack_1.1.9.apk` — The official companion premium icon pack package.

---

## 🛠️ Quick Start Guide

### Prerequisites
1. Ensure your Fire TV Stick is on the same local network, **ADB Debugging** is turned on under *Settings ➔ My Fire TV ➔ Developer Options*, and the stick is connected to your computer.
2. Verify that `adb` is installed and the device is authorized on your host system (`adb devices` shows `device`).

### 1. Check Device Connection State
This command will dynamically discover, connect to, and print out information from your connected Fire TV Stick:
```sh
chmod +x ./firetv_debloat.sh
./firetv_debloat.sh status
```

### 2. Compile Your Custom Helper APK
To pack the embedded Apple TV theme wallpaper directly into the installer package, compile the project using your local Android Studio Java runtime:
```sh
chmod +x ./build_helper.sh
./build_helper.sh
```

### 3. Run the Debloat & Installation Suite
Apply the complete customization profile:
```sh
./firetv_debloat.sh apply
```

---

## 🍏 Apple TV Theme Visual Setup

On your Fire TV Stick home screen, press the **Home** button to launch Projectivy, navigate to **Projectivy Settings** (gear icon) using your remote, and apply these layouts:

1. **Frost-glass Wallpaper:**
   * Go to **Settings** ➔ **UI** ➔ **Background**
   * Change background type to **User Image**
   * Select `/sdcard/Projectivy/apple_tv_wallpaper.jpg` *(This file is automatically extracted from your custom-built helper app when it starts)*.
2. **Rounded Tile Cards:**
   * Go to **Settings** ➔ **UI** ➔ **Cards**
   * Set **Corner Radius** to **12dp** or **16dp** (gives cards that smooth rounded Apple look).
   * Set **Scale on Focus** to **115%** (activates dynamic hover zoom).
3. **Horizontal Layout Grid:**
   * Go to **Settings** ➔ **UI** ➔ **Grid**
   * Change **Columns Count** to **5** or **6** columns.
   * Turn **OFF** "Display Card Titles/Subtitles" (hides subtitles below panels to keep the home screen clean).
4. **Cinematic View:**
   * Go to **Settings** ➔ **UI** ➔ **Status Bar**
   * Turn **ON** "Hide Status Bar" for an edge-to-edge layout.

---

## 🔒 Security & Privacy Notice
* This repository **does not contain any PII (Personally Identifiable Information)**, private Wi-Fi configurations, or hardcoded IP addresses.
* All device handshakes, IP connections, and authorizations are fetched dynamically at runtime.

## ⚖️ License & Disclaimer
This project is intended for research, optimization, and development purposes only. All custom APK files, third-party companion tools, and launcher release binaries are intellectual properties of their respective developers. Use responsibly.
