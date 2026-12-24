# Where the shell comes from

Birthday began as a copy of the `shell/` directory of
[Mugen Shell](https://github.com/tmy7533018/mugen-shell) (MIT, © 2026 tmy7533018) at commit
`ae5ca0b84ee0be704e93c9ba3ca991a2527ad77f` (2026-11-13). Since D57 (2026-12-22) it goes its own way:
nothing is merged from there any more and no package of Mugen Shell is built or needed. Since D58
(2026-12-23) none of its QML is left either: the shell is a Rust program written anew. The MIT notice stays in
[THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md), because the scripts are still derived from it.

| Part | Here | Was |
|---|---|---|
| The shell | `native/birthday-shell/` (Rust) | upstream `shell/` (QML), until D58 |
| Its scripts, settings and wallpaper shaders | `config/birthday/shell/` | upstream `shell/scripts`, `shell/assets`, changed since |
| Calendar events, reminders, album art trimming | `native/birthdayctl/` (Rust) | package `mugen-ai` (Go); same database, written anew |
| Password check of the lock | `config/birthday/shell/pam/unlock` | `/etc/pam.d/mugen-lock` |
| User units | `config/systemd/user/birthday*` | package `mugen-shell` |
| Palette templates | `config/matugen/` | package `mugen-shell` |
| zsh snippet | `config/zsh/birthday.zsh` | `/usr/share/mugen-shell/zsh/` |

What is gone: the assistant, the weather, everything about Hyprland, glass, blur and glow, the icons,
the audio spectrum, and the look itself. What each
feature does is in [FEATURES.md](FEATURES.md), why it was chosen in [DECISIONS.md](DECISIONS.md).

To see the origin, or the QML shell as it was committed last:

```bash
git clone https://github.com/tmy7533018/mugen-shell.git /tmp/mugen && git -C /tmp/mugen checkout ae5ca0b8
git ls-tree -r --name-only 2a39c66 config/quickshell/mugen-shell
git show 2a39c66:docs/UPSTREAM.md   # the old list, file by file
```
