# Upstream provenance

`config/quickshell/mugen-shell/` is the `shell/` directory of
[Mugen Shell](https://github.com/tmy7533018/mugen-shell) (MIT, © 2026 tmy7533018) at commit
`ae5ca0b84ee0be704e93c9ba3ca991a2527ad77f` (2026-11-13), plus the local changes listed below.
The pin lives in `upstream.env`; `install.sh` builds the upstream packages
(`mugen-shell`, `mugen-ai`, `mugen-audio`) from that commit.

To see a local change against upstream:

```bash
git clone https://github.com/tmy7533018/mugen-shell.git /tmp/mugen-upstream
git -C /tmp/mugen-upstream checkout "$(. ./upstream.env; echo $MUGEN_UPSTREAM_COMMIT)"
diff -ru /tmp/mugen-upstream/shell config/quickshell/mugen-shell
```

## Why upstream files changed

Every modification belongs to one of the features in `FEATURES.md`. Grouped by cause, so a future
upstream merge knows what each hunk is for (paths relative to the shell tree):

- **Game Mode** (`Motion.gameMode`, read from `$XDG_RUNTIME_DIR/mugen-game-mode`). Goal: no shell
  frames, layers or processes while a game runs.
  `lib/Motion.qml` adds the flag and forces `speed: 0` and `reduced`. Infinite animations stop in
  `BlobEffect`, `RippleRings`, `SongInfoDisplay` (title scroll), `MusicPlayerContent` (indeterminate
  glow), `WiFiContent` (refresh spinner), `LockGlowOrb`, `LockMoonPhase`. Glow layers turn off in
  `GlowText` and `GlowSvgIcon`. `CavaManager` stops the cava process, `WallpaperPlayback` pauses a
  video wallpaper. `reduceMotion` also follows Game Mode in `BarPanels` (weather),
  `CalendarFloatingContent` and `lock-shell.qml`.
- **Crimson palette** (`Colors.crimsonWallpaper`, from `wallp/shell-palette` in the cache, written by
  `scripts/wallpaper-palette.py`). Goal: upstream hard-codes blue/purple accents that clash with
  red wallpapers.
  `lib/Colors.qml` keeps the wallpaper seeds as `wallpaper*` and overrides the hex/surface/text
  tokens, and adds `configuredFace` (one source for the window tint, also used by `windows/Bar.qml`,
  `settings-shell.qml`, `yura-settings-shell.qml`). Crimson supplies theme *defaults* only: the glass
  opacity, light mode, a custom bar surface and the module-background palette still
  apply (`Colors.crimsonFaceAlpha`, `_crimsonDark`; `ModuleBackdrop.paletteMesh`, set by
  `windows/Bar.qml` and the preview in `content/settings/ModuleBackgroundSection.qml`). `windows/Bar.qml`
  keeps module backdrops under crimson, and never draws the bar outline (upstream drew it unless a
  custom surface turned it off): the tray menu grows out of the bar's shape without one, so the outline
  vanished whenever the tray opened. `content/settings/BarSurfaceSection.qml` drops the "Border" switch
  that would have done nothing. `ui/MugenSurface.qml` `matte` means "no border by default, no glass
  fade" and no longer paints a fixed-colour face; `content/settings/SettingsFrame.qml` uses
  `surfaceInsetCard`. `CalendarFloatingContent` keeps its matte face (and `calendar/NightSky.qml`
  hides its gradient). Fixed accent where upstream had literal colours:
  `MusicButton`, `MusicPlayerContent` (`controlAccent` instead of album-art colour),
  `ModuleBackdrop` (mesh colours), `BluetoothContent`, `WiFiContent`, `PowerMenuContent`,
  `ScreenshotMenuContent`, `WeatherContent`. `scripts/change-wallpaper.sh` and
  `scripts/wallp-restore.sh` run the palette detection (video wallpapers use their thumbnail).
- **Weather panel layout**. `WeatherContent` keeps the place name (or error text) on one line inside
  its card: a long name loses letter spacing, then shrinks to a floor, then elides, where upstream let
  it run into the hourly card.
- **Screen recorder**. `BarPanels` (recorder and recordings panels), `BarSection` (bar button),
  `lib/ModeManager.qml` (`screen-recorder`, `recordings`), `lib/SettingsManager.qml` +
  `settings.default.json` (`screenRecorder.systemAudio/microphone`). `NotificationManager` gains a
  quiet hint (`x-mugen-quiet`: listed, but no popup or chime, so the "started" notice is not filmed)
  and an `actionInvoked` signal emitted before the action frees the notification; `shell.qml`
  whitelists both hints (`extraHints`). `ScreenshotGalleryContent` became a thin wrapper over the
  shared `content/gallery/MediaGallery.qml`, which the recordings gallery also uses.
  `common/IconButton.qml` exposes `pressed` for the record button's press scale.
- **Power profiles**. The bar's `battery` slot now shows `PowerProfileButton` (same id and the same
  "only with a battery" rule, so saved layouts keep working; `BarLayoutRules` relabels it).
  `BarPanels` adds the panel, `ModeManager` the `power-profile` mode. The battery-percent setting
  went with the old indicator (`SettingsFloatingContent`, `settings-shell.qml`).
- **Game Mode button**. `BarSection`, `BarLayoutRules`, `SettingsManager`, `settings.default.json`.
  `BarLayoutRules` also migrates layouts saved before the recorder or Game Mode buttons existed.
- **Night Light button and display panel**. Same four files as Game Mode (the `night-light` item,
  placed after Game Mode in saved layouts too), `BarPanels` (the `display` panel), `ModeManager`
  (the `display` mode) and `lib/qmldir` (the `DisplayBackend` singleton). The engine behind them is
  native (`native/mugen-display`, DECISIONS D12).
- **Tray menus**. `ui/Tray.qml` is rewritten (hover to open, right-click pin, keyboard, accessible
  names); one shared `TrayMenu` per bar replaces upstream's per-tray anchor menus, so `BarSection`
  drops its owner tracking. `windows/Bar.qml` grows the surface for the menu, adds input-mask
  regions that follow the curve, takes keyboard focus while the menu is open, and sets the layer
  namespace `quickshell`.
- **App theme export**. `windows/Bar.qml` hosts `managers/AppThemeExport.qml` and hands it the
  clock and motion settings that the SDDM login reads (`greeterSettings`; `GREETER.md`).
- **Text antialiasing**. Every entry file (`shell.qml`, `settings-shell.qml`, `calendar-shell.qml`,
  `clock-shell.qml`, `lock-shell.qml`) sets
  `//@ pragma Env QSG_DISTANCEFIELD_ANTIALIASING=gray`: unset, Qt chose subpixel or greyscale text
  depending on whether the desktop portal answered at process start, so text changed look across restarts.
- **Idle cost of the managers**. `managers/BrightnessManager.qml` ran `brightnessctl` every 2 s; it
  now runs it once to find the device and reads the value only when the kernel reports a backlight
  change (`udevadm monitor --kernel --subsystem-match=backlight`), with the 2 s poll as the fallback.
  `managers/BatteryManager.qml` looked for the battery with bash on every 10 s poll and read it through
  bash; it now detects once (again after a failed read) and polls with one direct `cat`. Same values,
  thresholds and warnings; 42 → 6 process launches a minute (report 2026-12-10).
- **Lilith session and raster style** (`docs/LILITH.md`, DECISIONS D15–D17). Two new singletons:
  `lib/Lilith.qml` (control socket: tags, windows, commands) and `lib/Style.qml` (raster under
  Lilith, glass otherwise). A mechanical sweep routes every font family literal through
  `Theme.Style.font`/`codeFont` and every corner `radius:` through `Theme.Style.radius()` (most of
  the files listed below change only there; effect radii of Glow/FastBlur were left alone).
  `lib/Hypr.qml` and the Hyprland-only scripts (`dpms`, `game-mode`, `blur`, `mugen-lock`,
  `raise-window`, `take-screenshot`, `detached-window`) take a Lilith path when
  `XDG_CURRENT_DESKTOP` is Lilith (since D34 the Lilith path is the only one). `lib/Colors.qml` gains the raster palette; `MugenSurface`,
  `ModuleBackdrop`, `BlobEffect`, `Workspaces`, `SymbioteSelector`, `TraySymbiote` and the lock
  surface get raster variants; glow layers and hue-shifted accents switch off in raster.
  `AppThemeExport` + `scripts/apply-app-theme.py` write the palette to Lilith, foot, cava and an
  ASCII-art wallpaper, and the SDDM login's palette and ASCII data (`GREETER.md`); `wallpaper-opts.sh` replaces awww on Lilith; `change-wallpaper.sh` takes a
  video's palette from five frames instead of the first.

- **Real Wall (2026-12, D47).** `RealWallManager` and `RealWallSection` are ours. `Bar` loads the
  wallpaper managers only while the picture is shown, `ModeManager`, `IpcRouter` and
  `change-wallpaper.sh` refuse meanwhile, `wallp-restore.sh` picks the background.

- **LitMugen only (2026-12, D34).** Lilith is the only compositor, so the Hyprland paths are gone:
  `lib/Hypr.qml`, the Hyprland branches of the window, DPMS, lock, screenshot and Game Mode scripts,
  `scripts/blur.sh`, awww transitions and the Hyprland CTM backend of `mugen-display`. The fixed
  Lilith canvas row instantiates its controls directly, so the configurable side sections, their
  layout catalog (`lib/BarLayoutRules.qml`) and the traditional workspace model went with it.
  Removed features: the Yura assistant (`yura-shell.qml`, `lib/AiBackend.qml`, chat and settings
  pages), weather and geolocation, the power popup (the lock screen keeps its own actions), blur,
  bar surface/module background controls, the light/dark selector, About, the Reset page,
  wallpaper slideshow, brightness/saturation and transitions. Settings is a compact English panel
  with lazily built pages; Caffeine is a Quickshell `IdleInhibitor`; the lock input keeps focus
  synchronously, independent of the media subtree. Details: `MUGEN_SHELL_OPTIMIZATION_HANDOFF.md`.

## Modified upstream files (119)

- `calendar-shell.qml`
- `components/bar/BarPanels.qml`
- `components/bar/BarSection.qml`
- `components/bar/left/TimerPill.qml`
- `components/bar/left/VolumeIndicator.qml`
- `components/bar/right/IdleInhibitorToggle.qml`
- `components/bar/right/NotificationIcon.qml`
- `components/common/BarVisualizer.qml`
- `components/common/BlobEffect.qml`
- `components/common/Chip.qml`
- `components/common/CrossfadeArt.qml`
- `components/common/GlowSvgIcon.qml`
- `components/common/GlowText.qml`
- `components/common/IconButton.qml`
- `components/common/RippleRings.qml`
- `components/common/SectionTitle.qml`
- `components/common/SegmentedControl.qml`
- `components/common/Slider.qml`
- `components/common/Switch.qml`
- `components/content/AlbumArtDisplay.qml`
- `components/content/AppLauncherContent.qml`
- `components/content/bluetooth/AvailableDeviceItem.qml`
- `components/content/BluetoothContent.qml`
- `components/content/bluetooth/PairedDeviceItem.qml`
- `components/content/BrightnessContent.qml`
- `components/content/calendar/EventForm.qml`
- `components/content/calendar/EventList.qml`
- `components/content/CalendarFloatingContent.qml`
- `components/content/calendar/MonthGrid.qml`
- `components/content/calendar/NightSky.qml`
- `components/content/ClipboardContent.qml`
- `components/content/launcher/LauncherDragGhost.qml`
- `components/content/launcher/LauncherGroupPanel.qml`
- `components/content/MusicPlayerContent.qml`
- `components/content/NotificationContent.qml`
- `components/content/NotificationPopupContent.qml`
- `components/content/ScreenshotGalleryContent.qml`
- `components/content/ScreenshotMenuContent.qml`
- `components/content/settings/BluetoothSection.qml`
- `components/content/settings/ConnectivityList.qml`
- `components/content/settings/ConnectivityRow.qml`
- `components/content/settings/DisplayMonitorSection.qml`
- `components/content/SettingsFloatingContent.qml`
- `components/content/settings/KeybindsSection.qml`
- `components/content/settings/KnownNetworksSection.qml`
- `components/content/settings/SettingsFrame.qml`
- `components/content/settings/SoundSection.qml`
- `components/content/settings/WallpaperPauseAppsSection.qml`
- `components/content/settings/WallpaperPlaybackSection.qml`
- `components/content/settings/WifiSection.qml`
- `components/content/SongInfoDisplay.qml`
- `components/content/TimerContent.qml`
- `components/content/VolumeContent.qml`
- `components/content/volume/DeviceDropdown.qml`
- `components/content/WallpaperContent.qml`
- `components/content/WallpaperTile.qml`
- `components/content/WiFiContent.qml`
- `components/lock/LockBox.qml`
- `components/lock/LockCalendarMonth.qml`
- `components/lock/LockGlowOrb.qml`
- `components/lock/LockHourSand.qml`
- `components/lock/LockMediaBlock.qml`
- `components/lock/LockMoonPhase.qml`
- `components/lock/LockMote.qml`
- `components/lock/LockOrbBox.qml`
- `components/lock/LockPowerButton.qml`
- `components/lock/LockSurface.qml`
- `components/managers/BatteryManager.qml`
- `components/managers/BluetoothManager.qml`
- `components/managers/BrightnessManager.qml`
- `components/managers/CavaManager.qml`
- `components/managers/IdleInhibitorManager.qml`
- `components/managers/MusicPlayerManager.qml`
- `components/managers/NotificationManager.qml`
- `components/managers/ScreenshotManager.qml`
- `components/managers/WallpaperManager.qml`
- `components/managers/WallpaperPlayback.qml`
- `components/managers/WiFiManager.qml`
- `components/notification/NotificationItem.qml`
- `components/notification/NotificationPill.qml`
- `components/ui/AppContextMenu.qml`
- `components/ui/AppItemDelegate.qml`
- `components/ui/Clock.qml`
- `components/ui/MugenSurface.qml`
- `components/ui/NetworkItem.qml`
- `components/ui/PowerButton.qml`
- `components/ui/SearchField.qml`
- `components/ui/Tray.qml`
- `lib/AppUninstall.qml`
- `lib/Colors.qml`
- `lib/IconProvider.qml`
- `lib/IpcRouter.qml`
- `lib/Keybinds.qml`
- `lib/LauncherSearch.qml`
- `lib/ModeManager.qml`
- `lib/Motion.qml`
- `lib/qmldir`
- `lib/SettingsManager.qml`
- `lib/Typography.qml`
- `lib/WallpaperRules.qml`
- `lock-shell.qml`
- `scripts/change-wallpaper.sh`
- `scripts/detached-window.sh`
- `scripts/dpms.sh`
- `scripts/idle_inhibitor.sh`
- `scripts/idle-timer.sh`
- `scripts/mugen-lock.sh`
- `scripts/mugen-shell-ipc.sh`
- `scripts/qs-ipc.sh`
- `scripts/raise-window.sh`
- `scripts/take-screenshot.sh`
- `scripts/toggle-calendar.sh`
- `scripts/toggle-settings.sh`
- `scripts/wallpaper-opts.sh`
- `scripts/wallp-restore.sh`
- `settings.default.json`
- `settings-shell.qml`
- `shell.qml`
- `windows/Bar.qml`

## Files added locally (70)

- `assets/fonts/metropolis/Metropolis-Bold.otf`
- `assets/fonts/metropolis/SIL Open Font License.txt`
- `assets/icons/gamepad.svg`
- `assets/icons/notify/recorder.svg`
- `assets/icons/profile-balanced.svg`
- `assets/icons/profile-performance.svg`
- `assets/icons/profile-power-saver.svg`
- `assets/icons/record.svg`
- `assets/icons/rig/record/dot.svg`
- `assets/icons/rig/record/ring.svg`
- `assets/keybinds/lilith.json`
- `assets/shaders/display-preview.frag`
- `assets/shaders/display-preview.frag.qsb`
- `assets/shaders/raster-icon.frag`
- `assets/shaders/raster-icon.frag.qsb`
- `assets/shaders/raster-wallpaper.glsl`
- `assets/shaders/symbiote.frag`
- `assets/shaders/symbiote.frag.qsb`
- `assets/shaders/tint-wallpaper.glsl`
- `assets/shaders/tray-symbiote-haze.frag`
- `assets/shaders/tray-symbiote-haze.frag.qsb`
- `assets/textures/profile-preview.jpg`
- `clock-shell.qml`
- `components/bar/canvas/CanvasClock.qml`
- `components/bar/canvas/CanvasCoords.qml`
- `components/bar/left/ScreenRecordButton.qml`
- `components/bar/right/GameModeButton.qml`
- `components/bar/right/NightLightButton.qml`
- `components/bar/right/PowerProfileButton.qml`
- `components/common/RasterDigits.qml`
- `components/common/RasterTint.qml`
- `components/common/RecordRig.qml`
- `components/content/BookmarksContent.qml`
- `components/content/DisplayContent.qml`
- `components/content/gallery/MediaGallery.qml`
- `components/content/PowerProfileContent.qml`
- `components/content/RecordingGalleryContent.qml`
- `components/content/ScreenRecorderContent.qml`
- `components/content/settings/RealWallSection.qml`
- `components/content/settings/SettingButton.qml`
- `components/content/settings/SettingChoices.qml`
- `components/content/settings/SettingField.qml`
- `components/content/settings/SettingRow.qml`
- `components/content/settings/SettingSlider.qml`
- `components/content/settings/SettingToggle.qml`
- `components/content/SymbioteSelector.qml`
- `components/lock/LockInput.qml`
- `components/managers/AppThemeExport.qml`
- `components/managers/RealWallManager.qml`
- `components/managers/ScreenRecorderManager.qml`
- `components/ui/MatteSurface.qml`
- `components/ui/TrayMenu.qml`
- `components/ui/TrayMenuSurface.qml`
- `components/ui/TrayMotion.qml`
- `components/ui/TraySplineSpan.qml`
- `components/ui/TraySpring.qml`
- `components/ui/TraySymbiotePass.qml`
- `components/ui/TraySymbiote.qml`
- `components/ui/TrayTuning.qml`
- `lib/CanvasBookmarks.qml`
- `lib/DisplayBackend.qml`
- `lib/Lilith.qml`
- `lib/Style.qml`
- `scripts/apply-app-theme.py`
- `scripts/equibop-terminal.css`
- `scripts/game-mode.sh`
- `scripts/legcord-theme.css`
- `scripts/screen-recorder.py`
- `scripts/toggle-clock.sh`
- `scripts/wallpaper-palette.py`

## Upstream files removed locally (174)

- `assets/branding/logo-moon.svg`
- `assets/branding/logo-petal-0.svg`
- `assets/branding/logo-petal-1.svg`
- `assets/branding/logo-petal-2.svg`
- `assets/branding/logo-petal-3.svg`
- `assets/branding/logo-petal-4.svg`
- `assets/branding/logo-tile.svg`
- `assets/branding/mugen-shell-banner.png`
- `assets/branding/mugen-shell_logo.png`
- `assets/branding/mugen-shell_logo.svg`
- `assets/branding/mugen-social-preview.jpg`
- `assets/icons/ai.svg`
- `assets/icons/particle-rain.svg`
- `assets/icons/particle-snow.svg`
- `assets/icons/particle-wind.svg`
- `assets/icons/rig/app-launcher/sq0.svg`
- `assets/icons/rig/app-launcher/sq1.svg`
- `assets/icons/rig/app-launcher/sq2.svg`
- `assets/icons/rig/app-launcher/sq3.svg`
- `assets/icons/rig/bluetooth/bottom.svg`
- `assets/icons/rig/bluetooth-connected/bottom.svg`
- `assets/icons/rig/bluetooth-connected/dashes.svg`
- `assets/icons/rig/bluetooth-connected/stem.svg`
- `assets/icons/rig/bluetooth-connected/top.svg`
- `assets/icons/rig/bluetooth-searching/arc.svg`
- `assets/icons/rig/bluetooth-searching/bottom.svg`
- `assets/icons/rig/bluetooth-searching/dot.svg`
- `assets/icons/rig/bluetooth-searching/stem.svg`
- `assets/icons/rig/bluetooth-searching/top.svg`
- `assets/icons/rig/bluetooth/stem.svg`
- `assets/icons/rig/bluetooth/top.svg`
- `assets/icons/rig/music/headL.svg`
- `assets/icons/rig/music/headR.svg`
- `assets/icons/rig/music/stem.svg`
- `assets/icons/rig/wallpaper/roll.svg`
- `assets/icons/rig/wallpaper/sheet.svg`
- `assets/icons/rig/wifi/arc1.svg`
- `assets/icons/rig/wifi/arc2.svg`
- `assets/icons/rig/wifi/arc3.svg`
- `assets/icons/rig/wifi/dot.svg`
- `assets/icons/weather-clear.svg`
- `assets/icons/weather-clouds.svg`
- `assets/icons/weather-fog.svg`
- `assets/icons/weather-night.svg`
- `assets/icons/weather-rain.svg`
- `assets/icons/weather-snow.svg`
- `assets/icons/weather-thunder.svg`
- `assets/icons/weather-wind.svg`
- `assets/shaders/aurora.frag`
- `assets/shaders/aurora.frag.qsb`
- `components/bar/BarSeparator.qml`
- `components/bar/left/ClockDate.qml`
- `components/bar/left/LauncherButton.qml`
- `components/bar/left/MusicButton.qml`
- `components/bar/left/WallpaperButton.qml`
- `components/bar/left/WeatherIndicator.qml`
- `components/bar/left/YuraOrb.qml`
- `components/bar/right/AirplaneToggle.qml`
- `components/bar/right/BatteryIndicator.qml`
- `components/bar/right/BluetoothButton.qml`
- `components/bar/right/BrightnessIndicator.qml`
- `components/bar/right/WifiButton.qml`
- `components/bar/YuraMirror.qml`
- `components/common/ActionButton.qml`
- `components/common/BluetoothRig.qml`
- `components/common/ChoiceChips.qml`
- `components/common/LauncherRig.qml`
- `components/common/LogoMark.qml`
- `components/common/ModuleBackdrop.qml`
- `components/common/MusicRig.qml`
- `components/common/SettingLabel.qml`
- `components/common/SliderRow.qml`
- `components/common/SquashRig.qml`
- `components/common/SubtleButton.qml`
- `components/common/WallpaperRig.qml`
- `components/common/WifiRig.qml`
- `components/content/ai/AmbientOrb.qml`
- `components/content/ai/ApprovalCard.qml`
- `components/content/AiAssistantContent.qml`
- `components/content/AiAssistantFloatingContent.qml`
- `components/content/ai/AttachmentThumbs.qml`
- `components/content/ai/ChatBackdrop.qml`
- `components/content/ai/ChatComposer.qml`
- `components/content/ai/ChatMessage.qml`
- `components/content/ai/CodeBlock.qml`
- `components/content/ai/ConfirmStrip.qml`
- `components/content/ai/ConversationList.qml`
- `components/content/ai/MessageActions.qml`
- `components/content/ai/ModelSelector.qml`
- `components/content/ai/SuggestionChips.qml`
- `components/content/ai/ToolChips.qml`
- `components/content/ai/YuraChatSession.qml`
- `components/content/PowerMenuContent.qml`
- `components/content/settings/AboutSection.qml`
- `components/content/settings/AiBarModelSection.qml`
- `components/content/settings/AiCall.qml`
- `components/content/settings/AiConfigPut.qml`
- `components/content/settings/AirplaneModeSection.qml`
- `components/content/settings/AnimationSection.qml`
- `components/content/settings/BarIconsSection.qml`
- `components/content/settings/BarLayoutSection.qml`
- `components/content/settings/BarSurfaceSection.qml`
- `components/content/settings/BatteryPercentSection.qml`
- `components/content/settings/BlurSection.qml`
- `components/content/settings/CalendarWeekStartSection.qml`
- `components/content/settings/ClockSection.qml`
- `components/content/settings/DateFormatSection.qml`
- `components/content/settings/DoNotDisturbSection.qml`
- `components/content/settings/IdlePowerSection.qml`
- `components/content/settings/LauncherTerminalSection.qml`
- `components/content/settings/LauncherTypeToSearchSection.qml`
- `components/content/settings/LockScreenSection.qml`
- `components/content/settings/LockTimerSection.qml`
- `components/content/settings/ModuleBackgroundSection.qml`
- `components/content/settings/NotificationTimeoutSection.qml`
- `components/content/settings/ResetSection.qml`
- `components/content/settings/ThemeSection.qml`
- `components/content/settings/TimerSection.qml`
- `components/content/settings/VolumeStepSection.qml`
- `components/content/settings/WallpaperDisplaySection.qml`
- `components/content/settings/WallpaperPauseAppRow.qml`
- `components/content/settings/WallpaperSlideshowSection.qml`
- `components/content/settings/WallpaperTransitionSection.qml`
- `components/content/settings/WeatherSection.qml`
- `components/content/settings/WorkspaceSection.qml`
- `components/content/settings/YuraAdvancedSection.qml`
- `components/content/settings/YuraAppLaunchSection.qml`
- `components/content/settings/YuraAppRow.qml`
- `components/content/settings/YuraEnabledSection.qml`
- `components/content/settings/YuraHistorySection.qml`
- `components/content/settings/YuraLanguagePicker.qml`
- `components/content/settings/YuraLanguageTable.qml`
- `components/content/settings/YuraMcpAddServerForm.qml`
- `components/content/settings/YuraMcpExposeSection.qml`
- `components/content/settings/YuraMcpSection.qml`
- `components/content/settings/YuraMcpServerRow.qml`
- `components/content/settings/YuraMemorySection.qml`
- `components/content/settings/YuraPanelSideSection.qml`
- `components/content/settings/YuraPersonalitySection.qml`
- `components/content/settings/YuraPill.qml`
- `components/content/settings/YuraProviderSection.qml`
- `components/content/settings/YuraSectionHeader.qml`
- `components/content/settings/YuraServiceRestart.qml`
- `components/content/settings/YuraStatusText.qml`
- `components/content/settings/YuraThinkingSection.qml`
- `components/content/settings/YuraToolCategoriesSection.qml`
- `components/content/settings/YuraUiSection.qml`
- `components/content/WeatherContent.qml`
- `components/content/WeatherParticles.qml`
- `components/content/YuraSettingsContent.qml`
- `components/lock/LockWeatherBox.qml`
- `components/lock/LockWeatherTile.qml`
- `components/managers/ImeStatus.qml`
- `components/managers/WeatherManager.qml`
- `components/ui/DateLabel.qml`
- `components/ui/ImeIndicator.qml`
- `components/ui/PowerMenu.qml`
- `components/ui/ScreenshotButton.qml`
- `components/ui/Workspaces.qml`
- `components/yura/PanelOrb.qml`
- `components/yura/PanelResizeHandle.qml`
- `components/yura/YuraChatPanel.qml`
- `lib/AiBackend.qml`
- `lib/BarLayoutRules.qml`
- `lib/ChatText.qml`
- `lib/Hypr.qml`
- `lib/ModulePalettes.qml`
- `lib/YuraState.qml`
- `scripts/apply-theme-mode.sh`
- `scripts/blur.sh`
- `scripts/toggle-yura-settings.sh`
- `scripts/yura-window.sh`
- `yura-settings-shell.qml`
- `yura-shell.qml`
