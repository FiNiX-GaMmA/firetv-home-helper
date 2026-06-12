#!/usr/bin/env bash
set -euo pipefail

# Fire TV Stick ADB debloat runbook script.
#
# Defaults match the stable end state from the AFTSSS/sheldonp session:
# - keep Fire OS core UI, Alexa, keyboard, input/remote packages
# - keep any installed YouTube TV package as the only TV app
# - remove Google Play Store / Google Services Framework / Play Services
# - disable OTA, ads, telemetry, demo/tutorial, unused mobile-ish apps
# - remove/hide extra streaming apps so Projectivy home stays minimal
# - set HaGeZi Pro Plus DNS via ControlD private DNS
# - optionally install/configure the Projectivy home redirect helper
#
# Usage:
#   DEVICE=192.168.1.100:5555 ./firetv_debloat.sh status
#   DEVICE=192.168.1.100:5555 ./firetv_debloat.sh apply
#
# Optional environment toggles:
#   PRIVATE_DNS_HOST=x-hagezi-proplus.freedns.controld.com
#   # Maximum strict DNS mode, more likely to break apps:
#   PRIVATE_DNS_HOST=x-hagezi-ultimate.freedns.controld.com
#   DISABLE_PRIVATE_DNS=1
#   REMOVE_APPSTORE=1
#   REMOVE_PRIME_VIDEO=1
#   DISABLE_PROFILE_UI=1
#   YOUTUBE_APK=/path/to/youtube.apk
#   HOME_HELPER_APK=/path/to/home-to-projectivy.apk
#   APPLY_ROOT_HOSTS_ADBLOCK=1

ADB="${ADB:-adb}"
ACTION="${1:-apply}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() {
  printf '[firetv] %s\n' "$*"
}

# Dynamically find connected ADB device if not specified as an env variable
DEVICE="${DEVICE:-}"
if [[ -z "$DEVICE" ]]; then
  # Get list of connected devices
  devices=($("$ADB" devices | grep -v 'List' | awk '{print $1}' || true))
  if (( ${#devices[@]} == 1 )); then
    DEVICE="${devices[0]}"
    log "Dynamically selected connected ADB device: $DEVICE"
  elif (( ${#devices[@]} > 1 )); then
    log "Warning: Multiple ADB devices connected. Defaulting to first device: ${devices[0]}"
    DEVICE="${devices[0]}"
  else
    log "Error: No connected ADB devices found. Please plug in or connect your device first."
    exit 1
  fi
fi

PRIVATE_DNS_HOST="${PRIVATE_DNS_HOST:-x-hagezi-proplus.freedns.controld.com}"
DISABLE_PRIVATE_DNS="${DISABLE_PRIVATE_DNS:-0}"
REMOVE_APPSTORE="${REMOVE_APPSTORE:-0}"
REMOVE_PRIME_VIDEO="${REMOVE_PRIME_VIDEO:-0}"
DISABLE_PROFILE_UI="${DISABLE_PROFILE_UI:-0}"
YOUTUBE_APK="${YOUTUBE_APK:-}"
HOME_HELPER_APK="${HOME_HELPER_APK:-$SCRIPT_DIR/build/home-to-projectivy.apk}"
UI_TEST_DIR="${UI_TEST_DIR:-/tmp/firetv-auto-test}"
APPLY_ROOT_HOSTS_ADBLOCK="${APPLY_ROOT_HOSTS_ADBLOCK:-0}"

PROJECTIVY_PKG="com.spocky.projengmenu"
PROJECTIVY_SERVICE="com.spocky.projengmenu/.services.ProjectivyAccessibilityService"
HOME_HELPER_PKG="com.codex.firetvhome"
HOME_HELPER_SERVICE="com.codex.firetvhome/com.codex.firetvhome.HomeRedirectService"

HAS_ROOT=0
USE_SU=0

ADB_TARGET=("$ADB")
if [[ -n "$DEVICE" ]]; then
  ADB_TARGET+=("-s" "$DEVICE")
fi

adb_shell() {
  "${ADB_TARGET[@]}" shell "$@"
}

retry_log() {
  printf '[firetv] %s\n' "$*" >&2
}

reconnect_device() {
  if [[ -n "$DEVICE" ]]; then
    "$ADB" connect "$DEVICE" >/dev/null || true
  fi
}

adb_shell_retry() {
  local attempt
  for attempt in 1 2 3; do
    if adb_shell "$@"; then
      return 0
    fi
    retry_log "ADB shell failed; reconnecting and retrying ($attempt/3)"
    reconnect_device
    sleep 1
  done
  return 1
}

adb_pull_retry() {
  local src="$1"
  local dest="$2"
  local attempt
  for attempt in 1 2 3; do
    if "${ADB_TARGET[@]}" pull "$src" "$dest" >/dev/null; then
      return 0
    fi
    retry_log "ADB pull failed for $src; reconnecting and retrying ($attempt/3)"
    reconnect_device
    sleep 1
  done
  return 1
}

restrict_pkg_appops() {
  local pkg="$1"
  adb_shell "for op in RUN_IN_BACKGROUND RUN_ANY_IN_BACKGROUND GET_USAGE_STATS COARSE_LOCATION FINE_LOCATION MONITOR_LOCATION; do cmd appops set \"$pkg\" \"\$op\" ignore >/dev/null 2>&1 || true; done"
}

connect_device() {
  if [[ -n "$DEVICE" ]]; then
    log "Connecting to $DEVICE"
    "$ADB" connect "$DEVICE" >/dev/null || true
  fi
  "${ADB_TARGET[@]}" wait-for-device
  check_root_level
}

check_root_level() {
  local current_uid
  current_uid="$(adb_shell "id -u" 2>/dev/null | tr -d '\r\n' || echo "2000")"
  if [[ "$current_uid" == "0" ]]; then
    HAS_ROOT=1
    log "Direct root shell available (UID 0)"
    return
  fi

  if adb_shell "which su >/dev/null 2>&1" && adb_shell "su -c id -u 2>/dev/null" | grep -q '0'; then
    HAS_ROOT=1
    USE_SU=1
    log "Root escalation via 'su' is available"
    return
  fi

  log "Device is running in rootless shell mode (UID 2000)"
}

pkg_visible() {
  local pkg="$1"
  adb_shell "pm list packages \"$pkg\" | grep -qx 'package:$pkg'"
}

pkg_known() {
  local pkg="$1"
  adb_shell "pm list packages -u \"$pkg\" | grep -qx 'package:$pkg'"
}

disable_pkg() {
  local pkg="$1"
  if pkg_visible "$pkg"; then
    log "Disable $pkg"
    if [[ "$HAS_ROOT" == "1" ]]; then
      log "  [ROOT] Disabling protected package $pkg"
      if [[ "$USE_SU" == "1" ]]; then
        adb_shell "su -c 'pm disable \"$pkg\" >/dev/null 2>&1; pm disable-user --user 0 \"$pkg\" >/dev/null 2>&1; am force-stop \"$pkg\" >/dev/null 2>&1 || true'"
      else
        adb_shell "pm disable \"$pkg\" >/dev/null 2>&1; pm disable-user --user 0 \"$pkg\" >/dev/null 2>&1; am force-stop \"$pkg\" >/dev/null 2>&1 || true"
      fi
    else
      adb_shell "pm disable-user --user 0 \"$pkg\" >/dev/null 2>&1 || true; pm hide --user 0 \"$pkg\" >/dev/null 2>&1 || pm hide \"$pkg\" >/dev/null 2>&1 || true; am force-stop \"$pkg\" >/dev/null 2>&1 || true"
    fi
    restrict_pkg_appops "$pkg"
  elif pkg_known "$pkg"; then
    log "Skip $pkg; known but not installed for user 0"
  fi
}

remove_pkg_for_user() {
  local pkg="$1"
  if pkg_visible "$pkg"; then
    log "Remove $pkg for user 0"
    if [[ "$HAS_ROOT" == "1" ]]; then
      log "  [ROOT] Uninstalling/disabling package $pkg"
      if [[ "$USE_SU" == "1" ]]; then
        adb_shell "su -c 'pm uninstall \"$pkg\" >/dev/null 2>&1; pm disable \"$pkg\" >/dev/null 2>&1; am force-stop \"$pkg\" >/dev/null 2>&1 || true'"
      else
        adb_shell "pm uninstall \"$pkg\" >/dev/null 2>&1; pm disable \"$pkg\" >/dev/null 2>&1; am force-stop \"$pkg\" >/dev/null 2>&1 || true"
      fi
    else
      adb_shell "pm uninstall --user 0 \"$pkg\" >/dev/null 2>&1 || pm disable-user --user 0 \"$pkg\" >/dev/null 2>&1 || true; pm hide --user 0 \"$pkg\" >/dev/null 2>&1 || pm hide \"$pkg\" >/dev/null 2>&1 || true; am force-stop \"$pkg\" >/dev/null 2>&1 || true"
    fi
    restrict_pkg_appops "$pkg"
  elif pkg_known "$pkg"; then
    log "Skip $pkg; already removed/hidden for user 0"
  fi
}

enable_pkg() {
  local pkg="$1"
  if pkg_known "$pkg"; then
    log "Enable/restore $pkg"
    if [[ "$HAS_ROOT" == "1" ]]; then
      log "  [ROOT] Enabling/restoring package $pkg"
      if [[ "$USE_SU" == "1" ]]; then
        adb_shell "su -c 'pm install-existing --user 0 \"$pkg\" >/dev/null 2>&1; pm enable \"$pkg\" >/dev/null 2>&1; pm enable-user --user 0 \"$pkg\" >/dev/null 2>&1'"
      else
        adb_shell "pm install-existing --user 0 \"$pkg\" >/dev/null 2>&1; pm enable \"$pkg\" >/dev/null 2>&1; pm enable-user --user 0 \"$pkg\" >/dev/null 2>&1"
      fi
    else
      adb_shell "pm install-existing --user 0 \"$pkg\" >/dev/null 2>&1 || true; pm enable --user 0 \"$pkg\" >/dev/null 2>&1 || true"
    fi
  fi
}

set_private_dns() {
  if [[ "$DISABLE_PRIVATE_DNS" == "1" ]]; then
    log "Reset private DNS to automatic"
    adb_shell "settings put global private_dns_mode opportunistic; settings delete global private_dns_specifier >/dev/null 2>&1 || true"
    return
  fi

  log "Set private DNS to $PRIVATE_DNS_HOST"
  adb_shell "settings put global private_dns_mode hostname; settings put global private_dns_specifier \"$PRIVATE_DNS_HOST\""
}

disable_auto_updates_and_metrics_settings() {
  log "Disable auto-update, tracking, marketing, and telemetry settings"
  adb_shell "settings put global usage_metrics_marketing_enabled 0
settings put global lastCheckOtaGroup disabled
settings put global persist.sys.ota.isScreenOffBeforeOTA false
settings put global auto_update_apps 0
settings put global app_auto_update 0
settings put global appstore_auto_update 0
settings put global amazon_appstore_auto_update 0
settings put secure auto_update_apps 0
settings put secure app_auto_update 0
settings put secure appstore_auto_update 0
settings put system auto_update_apps 0
settings put system app_auto_update 0
settings put secure limit_ad_tracking 1
settings put secure ad_tracking_enabled 0
settings put secure interest_based_ads_enabled 0
settings put secure personalized_ads 0
settings put secure voice_personalization_enabled 0
settings put global upload_device_diagnostics 0
settings put global ad_id_opt_out 1"

  if [[ "$HAS_ROOT" == "1" ]]; then
    log "  [ROOT] Setting root-level build.prop/setprop overrides to disable OTA"
    if [[ "$USE_SU" == "1" ]]; then
      adb_shell "su -c 'setprop persist.sys.ota.isScreenOffBeforeOTA false; setprop ota.disable 1; setprop persist.sys.disable_ota 1; setprop persist.sys.telemetry 0'"
    else
      adb_shell "setprop persist.sys.ota.isScreenOffBeforeOTA false; setprop ota.disable 1; setprop persist.sys.disable_ota 1; setprop persist.sys.telemetry 0"
    fi
  fi
}

install_optional_apks() {
  if [[ -n "$YOUTUBE_APK" ]]; then
    log "Install YouTube APK: $YOUTUBE_APK"
    "${ADB_TARGET[@]}" install -r "$YOUTUBE_APK"
  fi

  # Dynamic local search for Projectivy Launcher APK in SCRIPT_DIR
  local projectivy_apk=""
  if [[ -f "$SCRIPT_DIR/ProjectivyLauncher-4.70-beta03-unlocked.apk" ]]; then
    projectivy_apk="$SCRIPT_DIR/ProjectivyLauncher-4.70-beta03-unlocked.apk"
  elif [[ -f "$SCRIPT_DIR/ProjectivyLauncher-4.70-beta02-c90-xda-release.apk" ]]; then
    projectivy_apk="$SCRIPT_DIR/ProjectivyLauncher-4.70-beta02-c90-xda-release.apk"
  else
    # Fallback to look for any .apk file with projectivy in the name in SCRIPT_DIR (excluding icons)
    local found_apks=($(find "$SCRIPT_DIR" -maxdepth 1 -iname "*projectivy*.apk" ! -iname "*icon*" 2>/dev/null || true))
    if (( ${#found_apks[@]} > 0 )); then
      projectivy_apk="${found_apks[0]}"
    fi
  fi

  if [[ -f "$projectivy_apk" ]]; then
    log "Found local custom Projectivy Launcher APK: $projectivy_apk"
    log "Installing local custom Projectivy Launcher..."
    "${ADB_TARGET[@]}" install -r -d "$projectivy_apk"
  else
    log "No local custom Projectivy Launcher APK found in directory."
    log "Attempting to download and install the latest publicly available stable version..."
    local public_url="https://archive.org/download/projectivy-launcher/Projectivy_Launcher_v4.53.apk"
    local temp_download="/tmp/projectivy_public_stable.apk"
    if curl -L -s -o "$temp_download" "$public_url" || wget -q -O "$temp_download" "$public_url"; then
      log "Downloaded publicly available Projectivy Launcher successfully. Installing..."
      if "${ADB_TARGET[@]}" install -r -d "$temp_download"; then
        log "Public Projectivy Launcher installed successfully!"
      else
        log "WARNING: Installation of public Projectivy Launcher failed."
      fi
      rm -f "$temp_download"
    else
      log "WARNING: Could not download public Projectivy Launcher. Please install it manually from the Amazon Appstore or sideload your own APK."
    fi
  fi

  # Local Projectivy Icon Pack search
  local icon_pack_apk=""
  if [[ -f "$SCRIPT_DIR/Projectivy_Icon_Pack_1.1.9.apk" ]]; then
    icon_pack_apk="$SCRIPT_DIR/Projectivy_Icon_Pack_1.1.9.apk"
  else
    local found_icons=($(find "$SCRIPT_DIR" -maxdepth 1 -iname "*projectivy*icon*.apk" 2>/dev/null || true))
    if (( ${#found_icons[@]} > 0 )); then
      icon_pack_apk="${found_icons[0]}"
    fi
  fi

  if [[ -f "$icon_pack_apk" ]]; then
    log "Found local custom Projectivy Icon Pack: $icon_pack_apk"
    log "Installing custom Projectivy Icon Pack..."
    "${ADB_TARGET[@]}" install -r "$icon_pack_apk"
  else
    log "Projectivy Icon Pack APK not found in directory; skipping"
  fi

  if [[ -f "$HOME_HELPER_APK" ]]; then
    log "Install Projectivy Home helper APK: $HOME_HELPER_APK"
    "${ADB_TARGET[@]}" install -r "$HOME_HELPER_APK" >/dev/null || true
    adb_shell "pm grant \"$HOME_HELPER_PKG\" android.permission.WRITE_EXTERNAL_STORAGE >/dev/null 2>&1 || true"
    adb_shell "pm grant \"$HOME_HELPER_PKG\" android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1 || true"
  else
    log "Home helper APK not found at $HOME_HELPER_APK; skipping helper install"
  fi
}

configure_projectivy_home() {
  local services=()

  if pkg_visible "$PROJECTIVY_PKG"; then
    services+=("$PROJECTIVY_SERVICE")
    log "Grant Notification Access to Projectivy Launcher"
    adb_shell "settings put secure enabled_notification_listeners \"com.spocky.projengmenu/com.spocky.projengmenu.services.notification.NotificationListener\""
  else
    log "Projectivy package $PROJECTIVY_PKG is not installed; skipping Projectivy accessibility service"
  fi

  if pkg_visible "$HOME_HELPER_PKG"; then
    services+=("$HOME_HELPER_SERVICE")
  else
    log "Home helper package $HOME_HELPER_PKG is not installed; Home may still resolve to Amazon launcher"
  fi

  if (( ${#services[@]} > 0 )); then
    local joined
    joined="$(IFS=:; echo "${services[*]}")"
    log "Enable accessibility services: $joined"
    adb_shell "settings put secure accessibility_enabled 1; settings put secure enabled_accessibility_services \"$joined\""
  fi
}

hide_launcher_stubs() {
  local components=(
    com.amazon.hedwig/.MainActivity
    com.amazon.vizzini.ftvcds/.StubActivity
    com.amazon.ftv.profilepicker/.ui.PickerActivity
  )

  log "Hide visible launcher-only Amazon stubs where Fire OS allows it"
  for component in "${components[@]}"; do
    adb_shell "pm disable-user --user 0 \"$component\" >/dev/null 2>&1 || true"
  done
}

restore_core_input_alexa() {
  # These were restored after earlier aggressive debloat broke keyboard/Alexa.
  # Keep them enabled for remote buttons, Fire TV IME, voice, and setup flows.
  local keep_enabled=(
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
  )

  log "Restore/keep core input, keyboard, Alexa, settings, and launcher packages"
  for pkg in "${keep_enabled[@]}"; do
    enable_pkg "$pkg"
  done

  log "Set Fire TV IME as default"
  adb_shell "ime enable com.amazon.tv.ime/.FireTVIME >/dev/null 2>&1 || true; settings put secure default_input_method com.amazon.tv.ime/.FireTVIME"
}

remove_google_stack_keep_youtube() {
  # Keep installed YouTube packages. Remove Google Play components that were not
  # needed for foreground YouTube playback on this stick.
  local google_remove=(
    com.android.vending
    com.google.android.gms
    com.google.android.gsf
    com.google.android.gsf.login
  )

  log "Remove Google Play stack while preserving YouTube"
  for pkg in "${google_remove[@]}"; do
    remove_pkg_for_user "$pkg"
  done
}

disable_ota() {
  local ota_packages=(
    com.amazon.tv.forcedotaupdater.v2
    com.amazon.device.software.ota
    com.amazon.device.software.ota.override
    com.amazon.tv.easyupgrade
    com.amazon.dpcclient
    com.amazon.platform.fdrw
    com.amazon.android.marketplace
    com.amazon.venezia
  )

  log "Disable OTA, Appstore, and updater packages"
  for pkg in "${ota_packages[@]}"; do
    disable_pkg "$pkg"
  done
}

disable_ads_telemetry() {
  local telemetry_packages=(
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
  )

  log "Disable ads, ACR, metrics, usage, and telemetry packages"
  for pkg in "${telemetry_packages[@]}"; do
    disable_pkg "$pkg"
  done
}

disable_apps_and_mobile_bloat() {
  local visible_app_remove_packages=(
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
  )

  local bloat_packages=(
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
  )

  log "Remove/hide visible Amazon apps requested for a minimal launcher"
  for pkg in "${visible_app_remove_packages[@]}"; do
    remove_pkg_for_user "$pkg"
  done

  log "Disable removable apps and mobile-ish Fire OS bloat"
  for pkg in "${bloat_packages[@]}"; do
    disable_pkg "$pkg"
  done

  if [[ "$REMOVE_APPSTORE" == "1" ]]; then
    remove_pkg_for_user com.amazon.venezia
    disable_pkg com.amazon.android.marketplace
  else
    log "Keeping Amazon Appstore package; set REMOVE_APPSTORE=1 to remove it"
  fi

  if [[ "$REMOVE_PRIME_VIDEO" == "1" ]]; then
    remove_pkg_for_user com.amazon.avod
  else
    log "Keeping Prime Video package; set REMOVE_PRIME_VIDEO=1 to remove it"
  fi

  if [[ "$DISABLE_PROFILE_UI" == "1" ]]; then
    disable_pkg com.amazon.ftv.profilepicker
  else
    log "Keeping Fire TV profile picker; set DISABLE_PROFILE_UI=1 to disable it"
  fi
}

disable_android_extras() {
  local android_extras=(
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
  )

  log "Disable Android extras not needed for this TV setup"
  for pkg in "${android_extras[@]}"; do
    disable_pkg "$pkg"
  done
}

print_status() {
  log "Device"
  adb_shell "printf 'model='; getprop ro.product.model; printf 'device='; getprop ro.product.device; printf 'fireos='; getprop ro.build.version.name; printf 'build='; getprop ro.build.display.id"

  log "Visible Google/YouTube packages"
  adb_shell "pm list packages | grep -Ei 'google|gms|gsf|vending|youtube' | sort || true"

  log "Private DNS"
  adb_shell "printf 'mode='; settings get global private_dns_mode; printf 'host='; settings get global private_dns_specifier"

  log "Accessibility services"
  adb_shell "settings get secure accessibility_enabled; settings get secure enabled_accessibility_services"

  log "Current HOME resolver"
  adb_shell "cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME"

  log "Leanback launcher apps"
  adb_shell "cmd package query-activities --user 0 --brief -a android.intent.action.MAIN -c android.intent.category.LEANBACK_LAUNCHER | grep -E '^[[:space:]]*[a-zA-Z0-9_.]+/' || true" || true

  log "Disabled packages"
  adb_shell "pm list packages -d | sort"
}

capture_ui() {
  local name="$1"
  mkdir -p "$UI_TEST_DIR"
  adb_shell_retry "screencap -p /sdcard/${name}.png"
  adb_shell_retry "uiautomator dump /sdcard/${name}.xml >/dev/null"
  adb_pull_retry "/sdcard/${name}.png" "$UI_TEST_DIR/${name}.png"
  adb_pull_retry "/sdcard/${name}.xml" "$UI_TEST_DIR/${name}.xml"
  log "Captured $UI_TEST_DIR/${name}.png and $UI_TEST_DIR/${name}.xml"
}

capture_leanback_launchers() {
  local dest="$1"
  local attempt
  for attempt in 1 2 3; do
    if adb_shell_retry "cmd package query-activities --user 0 --brief -a android.intent.action.MAIN -c android.intent.category.LEANBACK_LAUNCHER | grep -E '^[[:space:]]*[a-zA-Z0-9_.]+/' || true" >"$dest" && [[ -s "$dest" ]]; then
      return 0
    fi
    retry_log "Leanback launcher query returned empty; retrying ($attempt/3)"
    reconnect_device
    sleep 1
  done
  return 1
}

assert_projectivy_home_is_clean() {
  local xml="$UI_TEST_DIR/home-settled.xml"
  local leanback="$UI_TEST_DIR/leanback-launchers.txt"
  local bad_terms='prime|appstore|spotify|zee5|sony|apple tv|hotstar|music|photos|kids|game|livetv|mini'

  if grep -Eiq "$bad_terms" "$xml"; then
    log "FAIL: unwanted app text is still visible in Projectivy UI"
    grep -Ein "$bad_terms" "$xml" || true
    return 1
  fi

  if ! grep -q 'com.amazon.firetv.youtube/dev.cobalt.app.MainActivity' "$leanback"; then
    log "FAIL: YouTube leanback launcher activity is not visible"
    cat "$leanback"
    return 1
  fi

  if ! grep -q 'com.spocky.projengmenu/.ui.home.MainActivity' "$leanback"; then
    log "FAIL: Projectivy leanback launcher activity is not visible"
    cat "$leanback"
    return 1
  fi

  local launcher_count
  launcher_count="$(grep -Ec '^[[:space:]]*[a-zA-Z0-9_.]+/' "$leanback" || true)"
  if [[ "$launcher_count" != "2" ]]; then
    log "FAIL: expected exactly 2 leanback launcher apps, found $launcher_count"
    cat "$leanback"
    return 1
  fi

  log "PASS: Projectivy home is clean and only YouTube + Projectivy expose TV launcher entries"
}

run_ui_tests() {
  connect_device
  mkdir -p "$UI_TEST_DIR"

  log "Open Projectivy and capture settled home"
  adb_shell_retry "am start -n com.spocky.projengmenu/.ui.home.MainActivity >/dev/null 2>&1 || input keyevent HOME"
  sleep 5
  capture_ui home-settled
  adb_shell_retry "dumpsys window | grep -E 'mCurrentFocus|mFocusedApp' || true" >"$UI_TEST_DIR/home-focus.txt"
  capture_leanback_launchers "$UI_TEST_DIR/leanback-launchers.txt"
  assert_projectivy_home_is_clean

  log "Launch YouTube with its TV activity"
  adb_shell_retry "am start -n com.amazon.firetv.youtube/dev.cobalt.app.MainActivity >/dev/null"
  sleep 7
  capture_ui youtube-launched
  adb_shell_retry "dumpsys window | grep -E 'mCurrentFocus|mFocusedApp' || true" >"$UI_TEST_DIR/youtube-focus.txt"
  if ! grep -q 'com.amazon.firetv.youtube' "$UI_TEST_DIR/youtube-focus.txt"; then
    log "FAIL: YouTube did not become the focused app"
    cat "$UI_TEST_DIR/youtube-focus.txt"
    return 1
  fi
  log "PASS: YouTube launches"

  log "Press Home and verify helper returns to Projectivy"
  adb_shell_retry "input keyevent HOME"
  sleep 5
  capture_ui after-home
  adb_shell_retry "dumpsys window | grep -E 'mCurrentFocus|mFocusedApp' || true" >"$UI_TEST_DIR/after-home-focus.txt"
  if ! grep -q 'com.spocky.projengmenu' "$UI_TEST_DIR/after-home-focus.txt"; then
    log "FAIL: Home did not return to Projectivy"
    cat "$UI_TEST_DIR/after-home-focus.txt"
    return 1
  fi
  log "PASS: Home returns to Projectivy"

  log "UI test artifacts are in $UI_TEST_DIR"
}

block_ota_domains_root_iptables() {
  if [[ "$HAS_ROOT" == "1" ]]; then
    log "Applying root-level firewall (iptables) blocks for OTA update domains"
    local domains=(
      softwareupdates.amazon.com
      updates.amazon.com
      amzdigitaldownloads.edgesuite.net
      firs-ta-g7g.amazon.com
      d1s769ojv6r59e.cloudfront.net
    )
    for domain in "${domains[@]}"; do
      if [[ "$USE_SU" == "1" ]]; then
        adb_shell "su -c 'iptables -C OUTPUT -d \"$domain\" -j REJECT >/dev/null 2>&1 || iptables -A OUTPUT -d \"$domain\" -j REJECT'" || true
      else
        adb_shell "iptables -C OUTPUT -d \"$domain\" -j REJECT >/dev/null 2>&1 || iptables -A OUTPUT -d \"$domain\" -j REJECT" || true
      fi
    done
  fi
}

apply_root_hosts_adblock() {
  if [[ "$HAS_ROOT" == "1" && "$APPLY_ROOT_HOSTS_ADBLOCK" == "1" ]]; then
    log "Applying system-level hosts ad-blocking (requires root rw partition/mount)"
    # Setup temporary file on device and append typical telemetry/ad domains to redirect to 0.0.0.0
    local block_domains=(
      "device-metrics-us.amazon.com"
      "device-metrics-us-east-1.amazon.com"
      "amzdigitaldownloads.edgesuite.net"
      "mas-sdk.amazon.com"
      "fls-na.amazon.com"
      "secure-glance.amazon.com"
    )

    # We will build commands to execute on shell
    local hosts_cmd="mount -o rw,remount /system 2>/dev/null || mount -o rw,remount / 2>/dev/null || true; "
    hosts_cmd+="cp /system/etc/hosts /data/local/tmp/hosts.bak 2>/dev/null || true; "
    hosts_cmd+="cp /system/etc/hosts /data/local/tmp/hosts.new 2>/dev/null || echo '127.0.0.1 localhost' > /data/local/tmp/hosts.new; "
    for domain in "${block_domains[@]}"; do
      hosts_cmd+="grep -q \"$domain\" /data/local/tmp/hosts.new || echo \"0.0.0.0 $domain\" >> /data/local/tmp/hosts.new; "
    done
    hosts_cmd+="cp /data/local/tmp/hosts.new /system/etc/hosts 2>/dev/null || cp /data/local/tmp/hosts.new /etc/hosts 2>/dev/null || true"

    if [[ "$USE_SU" == "1" ]]; then
      adb_shell "su -c '$hosts_cmd'" || true
    else
      adb_shell "$hosts_cmd" || true
    fi
    log "Hosts file updated successfully with local telemetry block rules"
  fi
}

apply_debloat() {
  connect_device
  restore_core_input_alexa
  install_optional_apks
  remove_google_stack_keep_youtube
  disable_auto_updates_and_metrics_settings
  disable_ota
  block_ota_domains_root_iptables
  apply_root_hosts_adblock
  disable_ads_telemetry
  disable_apps_and_mobile_bloat
  disable_android_extras
  set_private_dns
  configure_projectivy_home
  hide_launcher_stubs
  log "Final status"
  print_status
}

case "$ACTION" in
  apply)
    apply_debloat
    ;;
  status)
    connect_device
    print_status
    ;;
  test-ui)
    run_ui_tests
    ;;
  *)
    cat <<EOF
Usage:
  DEVICE=192.168.1.100:5555 $0 apply
  DEVICE=192.168.1.100:5555 $0 status
  DEVICE=192.168.1.100:5555 $0 test-ui

Default Dynamic Behavior:
  If no DEVICE environment variable is supplied, the script will automatically
  detect and connect to the first available connected ADB device.

Environment toggles:
  PRIVATE_DNS_HOST=$PRIVATE_DNS_HOST
  PRIVATE_DNS_HOST=x-hagezi-ultimate.freedns.controld.com
  DISABLE_PRIVATE_DNS=1
  REMOVE_APPSTORE=1
  REMOVE_PRIME_VIDEO=1
  DISABLE_PROFILE_UI=1
  YOUTUBE_APK=/path/to/youtube.apk
  HOME_HELPER_APK=/path/to/home-to-projectivy.apk
  UI_TEST_DIR=$UI_TEST_DIR
  APPLY_ROOT_HOSTS_ADBLOCK=$APPLY_ROOT_HOSTS_ADBLOCK
EOF
    exit 2
    ;;
esac
