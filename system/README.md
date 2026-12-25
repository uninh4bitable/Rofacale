# What this laptop has outside of the home

`install.sh` and `deploy.sh` write only under `$HOME`. These files were put in place by hand, so without a copy here they
would be lost with the machine. The ones for the NVIDIA card are in `compositor/lilith/system/` ([LILITH.md](../docs/LILITH.md)),
the login screen in `greeter/` ([GREETER.md](../docs/GREETER.md)).

| file | goes to | for |
|---|---|---|
| `zram-generator.conf` | `/etc/systemd/` | swap in compressed memory; the kernel gets `zswap.enabled=0` |
| `99-redragon.rules` | `/etc/udev/rules.d/` | lets the user set up the Redragon device (USB vendor 3554) |
| `printer/printer-only.conf` | `/etc/systemd/system/cups.{service,socket,path}.d/` | CUPS runs only while a USB printer is plugged in |
| `printer/canon-g2010.usb-quirks` | `/usr/share/cups/usb/` | the printer repeats its status without end: print in one direction |
| `keyring/oo7-daemon.conf` | `~/.config/systemd/user/oo7-daemon.service.d/lilith.conf` | keyring, started only when a program asks for a secret |
| `keyring/org.freedesktop.secrets.service` | `~/.local/share/dbus-1/services/` | the same |

`/etc/environment` holds `XMODIFIERS=@im=fcitx`.

## Printer: Canon G2110

Packages: `./install.sh --with printer`. In `/etc/cups/cupsd.conf`, where either of the first two, set the other way, keeps CUPS
from ending when it is idle:

```
WebInterface No
PreserveJobFiles No
IdleExitTimeout 60
ErrorPolicy retry-job
MaxLogSize 1m
Browsing No
```

```bash
sudo ln -s /dev/null /etc/udev/rules.d/70-printers.rules    # the rule of system-config-printer disables the queue
sudo systemctl enable cups.socket cups.path
uri=$(lpinfo --include-schemes usb -v | awk '/Canon\/G2010/ { print $2; exit }')
sudo lpadmin -p Canon_G2010_Gutenprint -v "$uri" -m gutenprint.5.3://bjc-PIXMA-G2000/expert -E \
  -o printer-error-policy=retry-job -o printer-is-shared=false -o PageSize=Letter
sudo lpadmin -d Canon_G2010_Gutenprint
```

## Keyring

The key is sealed by the TPM of one installation, so it is not here and could not be used elsewhere. A new one:

```bash
systemd-ask-password -n | systemd-creds --user --name=oo7.keyring-encryption-password encrypt - \
  ~/.config/credstore.encrypted/oo7.keyring-encryption-password
```

## Discord with the theme

`config/discord` fits one pair of versions only: Discord 2.0.101652 in `~/.local/opt/discord-phoenix` and Sunbird
2026.12.21.2130-8e0c24c29 in `~/.local/share/sunbird`, with `auto_update=false` in its `launcher.conf`. Neither may be published
here: keep a copy of both directories.

## Not in this repository

Wallpapers (`~/.local/share/birthday/wallpapers`), the calendar (`~/.local/share/birthday/calendar.db`), logins, keys and
everything else that is personal.
