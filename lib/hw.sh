#!/usr/bin/env bash
# Hardware detection. Sourced. Read-only: never loads modules or installs anything.
#
# Every probe can be replaced by a fixture directory (DF_HW_FIXTURE=dir) so the
# decision logic is testable without the hardware. Fixture files (all optional):
#   lspci        output of `lspci -nn` (class lines only are used)
#   cpuinfo      /proc/cpuinfo excerpt (vendor_id line)
#   kernel       output of `uname -r`
#   modules      one loaded module name per line (as `lsmod` first column)
#   packages     `pacman -Q` output (name version)
#   batteries    one power_supply name per line whose type is Battery
#   chassis      /sys/class/dmi/id/chassis_type number
#   virt         output of `systemd-detect-virt` ("none" on bare metal)
#   monitors     `hyprctl monitors all -j` JSON
#   nvidia_version  /sys/module/nvidia/version

_hw_fx() { [[ -n "${DF_HW_FIXTURE:-}" ]]; }
_hw_read() { [[ -f "$DF_HW_FIXTURE/$1" ]] && cat -- "$DF_HW_FIXTURE/$1"; return 0; }

hw_lspci() {
  if _hw_fx; then _hw_read lspci; return; fi
  command -v lspci > /dev/null && lspci -nn 2> /dev/null || true
}
hw_cpu_vendor() {
  local v
  if _hw_fx; then v=$(_hw_read cpuinfo); else v=$(grep -m1 '^vendor_id' /proc/cpuinfo 2> /dev/null || true); fi
  case "$v" in *GenuineIntel*) echo intel ;; *AuthenticAMD*) echo amd ;; *) echo other ;; esac
}
hw_kernel() { if _hw_fx; then _hw_read kernel; else uname -r; fi; }
hw_modules() { if _hw_fx; then _hw_read modules; else awk 'NR>1{print $1}' /proc/modules 2> /dev/null; fi; }
hw_pkg_version() { # name -> version or empty (honours "provides" via pacman -Qq? no: exact name)
  if _hw_fx; then _hw_read packages | awk -v n="$1" '$1==n{print $2}'; else pacman -Q "$1" 2> /dev/null | awk '{print $2}'; fi
}
# Is something providing $1 installed? (nvidia-utils-tkg provides nvidia-utils, etc.)
hw_have_pkg() {
  if _hw_fx; then _hw_read packages | awk -v n="$1" '$1==n || $1 ~ ("^" n "-") {f=1} END{exit !f}'; else pacman -T "$1" > /dev/null 2>&1; fi
}
hw_virt() {
  if _hw_fx; then _hw_read virt; return; fi
  local v
  v=$(systemd-detect-virt 2> /dev/null || true)
  echo "${v:-none}"
}
hw_batteries() {
  if _hw_fx; then _hw_read batteries; return; fi
  local d
  for d in /sys/class/power_supply/*; do
    [[ -r "$d/type" && "$(< "$d/type")" == Battery ]] && echo "${d##*/}"
  done
  return 0
}
hw_chassis() { if _hw_fx; then _hw_read chassis; else cat /sys/class/dmi/id/chassis_type 2> /dev/null || true; fi; }
hw_nvidia_loaded_version() {
  if _hw_fx; then _hw_read nvidia_version; else cat /sys/module/nvidia/version 2> /dev/null || true; fi
}
hw_monitors_json() {
  if _hw_fx; then _hw_read monitors; return; fi
  [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl > /dev/null && hyprctl monitors all -j 2> /dev/null || true
}

# GPUs as "vendor device_id" lines (vendor: intel|amd|nvidia|virtual|other), display classes only.
hw_gpus() {
  hw_lspci | grep -E '\[(0300|0302|0380)\]' | while IFS= read -r line; do
    local ids vendor dev
    ids=$(grep -oE '\[[0-9a-f]{4}:[0-9a-f]{4}\]' <<< "$line" | tail -n1 | tr -d '[]')
    [[ -n "$ids" ]] || continue
    vendor=${ids%%:*} dev=${ids##*:}
    case "$vendor" in
      8086) echo "intel $dev" ;;
      1002) echo "amd $dev" ;;
      10de) echo "nvidia $dev" ;;
      1af4 | 1234 | 15ad | 1b36 | 80ee) echo "virtual $dev" ;;
      *) echo "other $dev" ;;
    esac
  done
}

# NVIDIA generation from the PCI device id (not the marketing name). Coarse ranges,
# cross-checked with the Arch wiki driver table: Turing starts at 0x1e00 (TU116 at 0x2180).
#   kepler -> nvidia-470xx (AUR, unsupported) | maxwell-pascal-volta -> nvidia-580xx (AUR)
#   turing+ -> open kernel modules (official repos)
hw_nvidia_family() {
  local d=$((16#$1))
  if ((d >= 0x1e00)); then echo turing+
  elif ((d >= 0x1340)); then echo maxwell-pascal-volta
  elif ((d >= 0x0fc0)); then echo kepler
  else echo pre-kepler; fi
}

# Driver recommendation for the NVIDIA GPU. Prints KEY=VALUE lines.
hw_nvidia_plan() {
  local dev=$1 fam kernel headers module_pkg loaded userspace
  fam=$(hw_nvidia_family "$dev")
  kernel=$(hw_kernel)
  case "$kernel" in
    *-zen*) headers=linux-zen-headers ;;
    *-lts*) headers=linux-lts-headers ;;
    *-hardened*) headers=linux-hardened-headers ;;
    *-arch*) headers=linux-headers ;;
    *) headers=unknown ;;
  esac
  case "$fam" in
    turing+)
      case "$kernel" in
        *-arch*) module_pkg=nvidia-open ;;
        *-lts*) module_pkg=nvidia-open-lts ;;
        *) module_pkg=nvidia-open-dkms ;;
      esac ;;
    maxwell-pascal-volta) module_pkg=nvidia-580xx-dkms ;;
    kepler) module_pkg=nvidia-470xx-dkms ;;
    *) module_pkg=none ;;
  esac
  loaded=$(hw_nvidia_loaded_version)
  userspace=$(hw_pkg_version nvidia-utils)
  [[ -z "$userspace" ]] && userspace=$(hw_pkg_version nvidia-utils-tkg)
  echo "nvidia_family=$fam"
  echo "nvidia_module_pkg=$module_pkg"
  [[ "$module_pkg" == *dkms* ]] && echo "nvidia_headers=$headers"
  echo "nvidia_loaded=${loaded:-none}"
  echo "nvidia_userspace=${userspace:-none}"
  # A working, matching driver is never replaced.
  if [[ -n "$loaded" && -n "$userspace" && "${userspace%%-*}" == "$loaded" ]]; then
    echo "nvidia_action=keep"
  elif [[ -n "$loaded" || -n "$userspace" ]]; then
    echo "nvidia_action=review"   # mismatch: reboot pending or broken install; never auto-fixed
  elif [[ "$fam" == turing+ ]]; then
    echo "nvidia_action=install"
  else
    echo "nvidia_action=manual"   # AUR legacy branch: documented, not automated
  fi
}

# Full report as KEY=VALUE lines. Machine identifiers (serials, UUIDs, MACs) are never read.
hw_report() {
  local gpus n_intel=0 n_amd=0 n_nv=0 n_virt=0 v d bats chassis form virt
  gpus=$(hw_gpus)
  while read -r v d; do
    case "$v" in intel) n_intel=$((n_intel + 1)) ;; amd) n_amd=$((n_amd + 1)) ;; nvidia) n_nv=$((n_nv + 1)) ;; virtual) n_virt=$((n_virt + 1)) ;; esac
  done <<< "$gpus"
  virt=$(hw_virt); virt=${virt:-none}
  bats=$(hw_batteries | grep -c . || true)
  chassis=$(hw_chassis)
  form=desktop
  case "$chassis" in 8 | 9 | 10 | 14 | 30 | 31 | 32) form=laptop ;; esac
  ((bats > 0)) && form=laptop
  [[ "$virt" != none ]] && form=virtual
  echo "cpu_vendor=$(hw_cpu_vendor)"
  echo "kernel=$(hw_kernel)"
  echo "virt=$virt"
  echo "form_factor=$form"
  echo "batteries=$bats"
  echo "gpu_intel=$n_intel"
  echo "gpu_amd=$n_amd"
  echo "gpu_nvidia=$n_nv"
  echo "gpu_virtual=$n_virt"
  local topo=none
  if ((n_nv > 0 && (n_intel + n_amd) > 0)); then topo=hybrid-$([[ $n_intel -gt 0 ]] && echo intel || echo amd)-nvidia
  elif ((n_nv > 0)); then topo=nvidia
  elif ((n_amd > 0 && n_intel > 0)); then topo=intel-amd
  elif ((n_amd > 0)); then topo=amd
  elif ((n_intel > 0)); then topo=intel
  elif ((n_virt > 0)); then topo=virtual
  fi
  echo "gpu_topology=$topo"
  if ((n_nv > 0)); then
    hw_nvidia_plan "$(awk '$1=="nvidia"{print $2; exit}' <<< "$gpus")"
  fi
}

# Driver/userspace packages to propose (official repos only; AUR legacy is reported, not added).
hw_driver_packages() {
  local report=$1 pkgs=() ucode
  local get; get() { sed -n "s/^$1=//p" <<< "$report"; }
  [[ "$(get gpu_intel)" != 0 ]] && pkgs+=(mesa vulkan-intel intel-media-driver)
  [[ "$(get gpu_amd)" != 0 ]] && pkgs+=(mesa vulkan-radeon)
  [[ "$(get gpu_virtual)" != 0 ]] && pkgs+=(mesa)
  if [[ "$(get gpu_nvidia)" != 0 && "$(get nvidia_action)" == install ]]; then
    pkgs+=("$(get nvidia_module_pkg)" nvidia-utils libva-nvidia-driver egl-wayland)
    [[ -n "$(get nvidia_headers)" && "$(get nvidia_headers)" != unknown ]] && pkgs+=("$(get nvidia_headers)")
    [[ "$(get gpu_topology)" == hybrid-* ]] && pkgs+=(nvidia-prime)
  fi
  ucode=''
  [[ "$(get virt)" == none ]] && case "$(get cpu_vendor)" in intel) ucode=intel-ucode ;; amd) ucode=amd-ucode ;; esac
  printf '%s\n' "${pkgs[@]}" | awk 'NF && !s[$0]++'
  [[ -n "$ucode" ]] && echo "ucode:$ucode"   # proposed separately: it needs a bootloader entry
  return 0
}
