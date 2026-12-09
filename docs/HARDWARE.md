# Hardware detection and drivers

`lib/hw.sh` (read-only) builds a report from `lspci -nn` (PCI class + vendor:device IDs, not
marketing names), `/proc/cpuinfo`, `uname -r`, `/proc/modules`, `/sys/class/power_supply`,
`/sys/class/dmi/id/chassis_type`, `systemd-detect-virt`, `pacman`, `/sys/module/nvidia/version`
and, inside a running Hyprland, `hyprctl monitors all -j`. It never reads serial numbers, UUIDs,
MAC addresses or hostnames. `make hw` prints the report and proposed packages.

## GPU topology → packages

| Detected | Proposed (official repos) | Notes |
|---|---|---|
| Intel | `mesa vulkan-intel intel-media-driver` | `libva-intel-driver` instead for pre-Broadwell (manual) |
| AMD | `mesa vulkan-radeon` | VA-API is in `mesa` |
| VM (virtio/qxl/vmware/vbox) | `mesa` | no microcode |
| NVIDIA Turing or newer (device id ≥ 0x1e00) | `nvidia-open` (stock kernel), `nvidia-open-lts` (LTS), `nvidia-open-dkms` + headers (any other kernel, e.g. zen), `nvidia-utils libva-nvidia-driver egl-wayland` | open kernel modules |
| NVIDIA Maxwell/Pascal/Volta | none automated | AUR `nvidia-580xx-dkms` (590+ dropped these GPUs) |
| NVIDIA Kepler | none automated | AUR `nvidia-470xx-dkms` (unsupported upstream) |
| Hybrid (Intel/AMD + NVIDIA) | both sets + `nvidia-prime` | iGPU keeps driving the session |
| CPU microcode | reported only | needs a bootloader entry; not automated |

Generation ranges follow the Arch wiki NVIDIA driver table and the Arch news item on the
590 driver (Pascal and older moved to the 580xx legacy branch; main packages switched to the
open modules). Check the wiki before changing the ranges.

**Existing drivers are never replaced.** `nvidia_action`:

- `keep` — module loaded and its version equals the userspace package (`nvidia-utils`, or a
  provider such as `nvidia-utils-tkg` from nvidia-all). Nothing is proposed.
- `review` — module and userspace differ (pending reboot or broken update): reported, not fixed.
- `install` — no NVIDIA driver at all, Turing+: packages proposed, installed only after confirmation.
- `manual` — legacy GPU: documented, not automated.

DKMS packages need the headers for each installed kernel (`linux-zen-headers` for `linux-zen`, …);
the proposal includes the running kernel's. `doctor.sh` checks that the DKMS module is built for
the running kernel and that the headers are installed.

## Generated `local.lua`

`scripts/hw/gen-hypr-local.sh` writes `~/.config/hypr/configs/local.lua` once (never overwritten):

- Always: `ELECTRON_OZONE_PLATFORM_HINT=auto`.
- NVIDIA-only: `__GLX_VENDOR_LIBRARY_NAME`, `GBM_BACKEND=nvidia-drm`, `NVD_BACKEND=direct`, and
  `LIBVA_DRIVER_NAME=nvidia` only if `libva-nvidia-driver` is installed.
- Hybrid: the same lines **commented out**, because forcing the session onto the dGPU costs power
  and only works when it can drive the panel. Uncomment deliberately.
- Monitors: from `hyprctl monitors` when Hyprland runs — each output at its current resolution
  with the highest refresh rate it offers, current position and scale. Otherwise one catch-all
  rule (`output = ""`, `preferred`, `auto`). No resolution or refresh rate is ever hard-coded.

Laptop vs desktop (battery or chassis type) is reported; no power policy is forced either way:
the Power Profiles panel drives `power-profiles-daemon`.

## Tested

- Real hardware: one hybrid Intel Alder Lake + NVIDIA GTX 1650 Mobile laptop (Turing, open DKMS
  driver from nvidia-all, linux-zen). Detection and `--dotfiles-only` deploy flows only;
  driver installation itself has **not** been executed by this installer anywhere.
- Fixtures (`tests/fixtures/hw/`, logic only): AMD desktop, RTX 30 desktop, Intel LTS laptop,
  AMD + Pascal laptop, NVIDIA version mismatch, virtio VM.
