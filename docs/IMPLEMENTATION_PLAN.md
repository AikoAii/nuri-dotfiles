# Nuri — Implementation Plan

> Rencana implementasi bertahap untuk dotfiles **Nuri** (compositor **Niri** Wayland pada **Artix Linux + `dinit`**).
> Acuan arsitektur kanonis: [architecture.md](./architecture.md). Referensi perilaku/estetika (read-only): `Nuroneko` (tidak masuk repo Git).
>
> Status dokumen: **Approved** — siap masuk Phase 1 setelah konfirmasi pengguna.

---

## 1. Prinsip & Keputusan yang Disetujui

### 1.1 Constraint Wajib
- **Anti-hardcode & portabilitas:** dilarang menulis path absolut user, nama output monitor (`eDP-1`, `HDMI-A-1`), nama device input, interface jaringan, card audio, atau driver GPU spesifik. Gunakan `$HOME`, `$XDG_CONFIG_HOME`, `$XDG_CACHE_HOME`, `$XDG_STATE_HOME`, auto-detection, atau stub override lokal.
- **Isolasi testing & perlindungan `~/.config`:** seluruh pengujian awal wajib berjalan di direktori sementara (`mktemp -d` untuk `XDG_CONFIG_HOME`, `XDG_STATE_HOME`, `XDG_CACHE_HOME`) tanpa menyentuh `~/.config/nuri` maupun `~/.config/niri` yang sudah ada hingga pengguna menjalankan mode *deploy* eksplisit.
- **Keamanan script & `dinit`:** seluruh skrip memakai `set -Eeuo pipefail` (atau `set -euo pipefail`), quoting aman, validasi dependensi, dan idempoten. Dilarang menulis mentah ke `/sys/power/state` atau sysfs sensitif, dilarang mengubah service `dinit` otomatis tanpa konfirmasi eksplisit, dan dilarang memanggil `sudo`/`doas` diam-diam atau menggantung di runtime.
- **Target RAM idle:** `< 1 GB` total `used` (~180–400 MB PSS userspace + compositor), diukur lewat *cold login* dan `nuri-mem`.

### 1.2 Keputusan Arsitektur Terkonfirmasi
1. **Stack Session, Power & Network (Auto-detect + Fallback Aman):**
   - Target kanonis tetap mengikuti `docs/architecture.md`: `turnstile` + `seatd` + `zzz` + `connman` + `ly` + `doas`.
   - Skrip runtime melakukan auto-detection dengan fallback aman agar langsung bisa diuji di host yang masih memakai `elogind` / `NetworkManager` / `sudo`:
     - Suspend: `zzz` → `loginctl suspend` (hanya bila `elogind` aktif) → notifikasi `mako` & exit non-zero.
     - Network: `connmanctl` → `nmcli` (bila aktif).
     - Elevasi: `doas -n` → `sudo -n` (non-interactive saja di jalur runtime).
   - `nuri-power`: **tidak boleh** menggantung menunggu prompt password saat dipanggil dari `wlogout`; wajib menjalankan `swaylock -f` (fork/daemonize aman) dan memastikan proses locker aktif sebelum suspend.
2. **Keybinding `Super + Tab`, `Super + O`, dan Screen Recording:**
   - `Super + Tab` → `toggle-overview` (Niri overview).
   - `Super + O` → OCR opsional (`grim` + `slurp` + `tesseract` → `wl-copy`), graceful fallback notifikasi bila dependensi belum terpasang.
   - `wl-screenrec` (opsional) → dapat dipicu lewat `nuri-menu` atau keybind non-konflik `Super + Alt + R` (toggle start/stop).
3. **Cakupan `config/nvim/` & `config/lazygit/`:**
   - Config minimal/ringan saja (tanpa menyalin tumpukan plugin berat dari `Nuroneko`).
   - Status **opt-in (default off)** di wizard installer.
4. **Resolusi Path Dinamis (Anti-Hardcode `~`):**
   - Di `config/niri/config.kdl` dan `config/mako/config`, **hindari** `include` yang di-hardcode ke `~/.cache/nuri/...`, karena ekspansi tilde (`~`) tidak mengikuti override `$XDG_CACHE_HOME` saat pengujian isolated/temp.
   - Solusi: `nuri-run` dan `nuri-isolated` merender/menyiapkan file entry runtime atau menyuntikkan path absolut hasil resolusi `${XDG_CACHE_HOME:-$HOME/.cache}/nuri/theme/...` secara konsisten (mis. config wrapper di direktori runtime sementara atau argumen `-c` / symlink internal di `$NURI_RUNTIME_DIR`).
5. **Keamanan `local.kdl` (Override Lokal Opsional):**
   - Saat Phase 2, verifikasi apakah `niri 26.04` mendukung *optional include* untuk `local.kdl`.
   - Apa pun dukungannya, `nuri-isolated` dan installer wajib menjamin stub `local.kdl` kosong aman tersedia bila file belum ada sehingga `niri validate -c` tidak gagal.

---

## 2. Audit Referensi (`Nuroneko` → `Nuri`)

| Layer | Nuroneko (Hyprland) | Nuri (Niri + Artix `dinit`) | Strategi |
|---|---|---|---|
| **Compositor** | `hyprland` (Lua modular) | `niri` (KDL modular) | Adaptasi native (scrollable-tiling, overview, screenshot bawaan) |
| **Idle & Lock** | `hypridle` + `hyprlock` | `swayidle` + `swaylock` | Ganti padanan Wayland ringan |
| **Color Picker** | `hyprpicker` | Dihapus dari core (opsional `niri msg pick-color`) | Disederhanakan |
| **Status Bar** | `waybar` (`hyprland/*`, `cava`, `sysinfo` Rust) | `waybar` (`niri/*`, built-in `cpu`/`memory`/`temperature`) | Adaptasi; hapus `cava` bar & polling `1s` |
| **Launcher & Menu** | `rofi` + `rofi-menu` + `rofimoji` | `rofi` (Wayland) + `nuri-menu` | Adopsi + adaptasi; `rofimoji` opsional |
| **Notifikasi & OSD** | `mako` + `swaync` | `mako` saja (sekaligus OSD volume/brightness) | Disederhanakan (single daemon) |
| **Wallpaper & Tema** | `awww` + ImageMagick + Rust `wallpaper-theme` | `awww` + `nuri-theme` + `wallust` (fallback Nuri Pastel) | Adaptasi; pisah template & cache output |
| **Power Menu** | `wlogout` → `loginctl` langsung | `wlogout` → `nuri-power` | Adaptasi keamanan (`swaylock -f`, no hang, no raw sysfs) |
| **Screenshot & OCR** | `grim` + `slurp` + `satty` + `tesseract` + `hyprctl` | Built-in Niri (`screenshot*`) + wrapper OCR opsional | Native-first; hapus ketergantungan `hyprctl` |
| **Clipboard** | `wl-clipboard` + `cliphist` | `wl-clipboard` + `cliphist` (limit entri & ukuran gambar) | Adopsi langsung |
| **Audio & Backlight** | `pipewire`, `wireplumber`, `pwvucontrol`, `sys-level` | `pipewire`, `wireplumber`, `playerctl`, `wiremix`, `nuri-level` | Adaptasi; baca sysfs read-only, tulis via `brightnessctl` |
| **Network & BT** | `NetworkManager` + tray applets + `hyprctl` popup | `connmanctl` (fallback `nmcli`) + `bluetoothctl` + Rofi | Adaptasi; hapus `hyprctl` popup & tray applet berat |
| **Power Profile** | `power-profile` (menulis `/sys/.../cpufreq` langsung) | Status read-only + `tlp` (dilarang tulis sysfs mentah) | Disederhanakan & diamankan |
| **Rust Helpers** | `packages/nuroneko-desktop/` | Dihapus (diganti `wallust`, built-in Waybar, Bash) | Tanpa dependensi toolchain `rust`/`cargo` |
| **CLI / TUI** | `kitty`, `fish`, `starship`, `yazi`, `nvim`, `tmux`, `btop`, `cava`, `fastfetch` | `foot`, `fish`, `starship`, `yazi`, `htop`, `lazygit`, `gh`, `wiremix`, `cliamp`, `nvim` (minimal opt-in) | Ramping & modular |
| **Display & Session** | `sddm` + NuroPix + `elogind` | Target kanonis `ly` + `turnstile` + `seatd` (deteksi fallback `elogind`) | Ganti padanan |
| **Portal** | `xdg-desktop-portal-hyprland` + `-gtk` | `xdg-desktop-portal-gnome` + `-gtk` (`niri-portals.conf`, D-Bus on-demand) | Ganti padanan |
| **Tray Automount** | `udiskie --tray` | Dihapus dari default (opsional) | Hemat RAM idle |
| **Audit & Doctor** | — | `nuri-mem` (PSS) + `nuri-doctor` | Baru |

### Temuan Anti-Hardcode pada Referensi yang Wajib Diperbaiki
- `environment.lua`: hardcode `cursor_theme = "arisu"` → variabel terpusat (default `Bibata-Modern-*` / fallback sistem).
- `rofi/config.rasi`: hardcode `icon-theme: "Papirus"` → default `Tela-circle-green` / fallback.
- `waybar/config.jsonc`: hardcode warna kalender, polling `1s` traffic, fallback `kitty` → tematik/netral, hemat polling, default `foot`.
- `mako/config`: `include=~/.config/mako/colors` → resolusi path via wrapper/env (mengikuti `$XDG_CACHE_HOME`).
- `screenshot` & `net-ctl`: hapus ketergantungan `hyprctl`.
- `autostart.sh`: pecah tegas sesuai *single lifecycle ownership* (`dinit` vs Niri `spawn-at-startup`).
- `fish/config.fish`: bersihkan dari plugin berat (`pokemon.fish`, `forgit`, dll.) dan hardcode `~/.cargo/bin`.

---

## 3. Struktur Direktori Target

Selaras dengan bagian 9 [architecture.md](./architecture.md):

```text
nuri-dotfiles/
├── README.md
├── LICENSE
├── install.sh                         # Pure Bash entrypoint (Interactive Wizard + CLI flags)
├── installer/
│   ├── lib/
│   │   ├── ui.sh                      # ANSI logger, ask_yn, menu_select, menu_multi_toggle, run_cmd
│   │   ├── wizard.sh                  # Alur interaktif Step 0–8 & ringkasan rencana
│   │   ├── checks.sh                  # Pre-flight Artix/dinit, deteksi compositor lama/konflik, doas/sudo
│   │   ├── packages.sh                # Parser *.list (pacman --needed & AUR opsional terpisah)
│   │   ├── deploy.sh                  # Isolated/Primary/Promote, allowlist keras, backup manifest & rollback
│   │   ├── services.sh                # Helper dinit system/user (opt-in eksplisit)
│   │   └── verify.sh                  # bash -n, niri validate -c, cek executable & binary
│   └── packages/
│       ├── core-repo.list
│       ├── cli-tui-repo.list
│       └── external-aur.list
├── config/
│   ├── niri/                          # config.kdl, input.kdl, layout.kdl, keybinds.kdl, rules.kdl, autostart.kdl, local.kdl.example
│   ├── waybar/                        # config.jsonc, style.css
│   ├── rofi/                          # config.rasi, themes/
│   ├── mako/                          # config (tanpa hardcode ~/.cache)
│   ├── swaylock/                      # config
│   ├── swayidle/                      # config
│   ├── wlogout/                       # layout, style.css
│   ├── foot/                          # foot.ini
│   ├── fish/                          # config.fish (ringan)
│   ├── starship/                      # starship.toml
│   ├── yazi/                          # yazi.toml, keymap.toml
│   ├── nvim/                          # minimal/ringan, opt-in default off
│   ├── lazygit/                       # minimal/ringan, opt-in default off
│   ├── xdg-desktop-portal/            # niri-portals.conf (opt-in di isolated)
│   └── wallust/                       # wallust.toml, templates/
├── themes/
│   └── nuri-pastel/
│       ├── palettes/{dark,light}/     # Static fallback identik output Wallust
│       ├── gtk/
│       └── kvantum/
├── scripts/
│   ├── lib/common.sh                  # mode.env, XDG resolver, notify, JSON escape, flock
│   ├── session/                       # nuri-run, nuri-session, nuri-isolated
│   ├── theming/                       # nuri-theme (apply/mode/reset/restore)
│   ├── power/                         # nuri-power (lock/suspend/logout/reboot/poweroff)
│   ├── audio/                         # nuri-level (wpctl + brightnessctl + OSD mako)
│   ├── network/                       # nuri-net (connmanctl -> nmcli fallback + Rofi)
│   ├── bluetooth/                     # nuri-bt (bluetoothctl + Rofi)
│   └── system/                        # nuri-bar, nuri-menu, nuri-mem, nuri-doctor
├── assets/{wallpapers,branding}/
└── docs/
    ├── architecture.md
    ├── IMPLEMENTATION_PLAN.md
    ├── keybindings.md
    ├── coexistence.md
    ├── troubleshooting.md
    └── benchmarks.md
```

---

## 4. Mapping Keybindings (Niri Scrollable-Tiling)

| Aksi | Keybind Nuri | Aksi Niri / Perintah |
|---|---|---|
| Terminal | `Super + Return` | `nuri-run foot` |
| App Launcher / Quick Menu | `Super + D` / `Super + Shift + D` | `rofi -show drun` / `nuri-menu` |
| Terminal File Manager | `Super + E` | `foot -e yazi` |
| System Monitor | `Ctrl + Shift + Esc` | `foot -e htop` |
| Audio Mixer TUI | `Super + Shift + A` | `foot -e wiremix` (fallback notify/alsamixer) |
| Wi-Fi / Bluetooth Menu | `Super + Alt + W` / `B` | `nuri-net menu` / `nuri-bt menu` |
| Tutup Window | `Super + Q` | `close-window` |
| Overview | `Super + Tab` | `toggle-overview` |
| OCR Region (opsional) | `Super + O` | `nuri-menu ocr` (graceful fallback bila `tesseract` tidak ada) |
| Screen Record (opsional) | `Super + Alt + R` | `nuri-menu record` (`wl-screenrec` toggle) |
| Fokus Kolom/Window | `Super + Arrows` / `H,J,K,L` | `focus-column-left/right`, `focus-window-up/down` |
| Pindah Kolom/Window | `Super + Shift + Arrows` / `H,J,K,L` | `move-column-left/right`, `move-window-up/down` |
| Awal/Akhir Strip | `Super + Home` / `End` | `focus-column-first` / `focus-column-last` |
| Consume / Expel | `Super + BracketLeft/Right` | `consume-or-expel-window-left/right` |
| Lebar / Tinggi Preset | `Super + R` / `Shift + R`, `-` / `=` | `switch-preset-column-width`, `set-column-width`, `switch-preset-window-height` |
| Maximize Kolom / Fullscreen | `Super + F` / `Alt + Return` | `maximize-column` / `fullscreen-window` |
| Toggle Floating / Switch Focus | `Super + Space` / `Shift + Space` | `toggle-window-floating` / `switch-focus-between-floating-and-tiling` |
| Center Kolom | `Super + C` | `center-column` |
| Workspace Atas/Bawah | `Super + Page_Up/Down` & `Ctrl + ↑/↓` | `focus-workspace-up/down` |
| Workspace `1–9` | `Super + [1–9]` (`Shift` = move) | `focus-workspace` / `move-column-to-workspace` |
| Pindah Kolom ke WS Atas/Bawah | `Super + Ctrl + Shift + ↑/↓` | `move-column-to-workspace-up/down` |
| Screenshot (native Niri) | `Print` / `Shift+Print` / `Ctrl+Print` | `screenshot` / `screenshot-screen` / `screenshot-window` |
| Clipboard History / Clear | `Super + V` / `Shift + V` | `nuri-menu clip` / `clip-clear` |
| Wallpaper Select / Random | `Super + W` / `Shift + W` | `nuri-theme` + Rofi |
| Notifikasi Panel / Dismiss / DND | `Super + N` / `Ctrl + N` / `Ctrl+Shift+N` | `makoctl` |
| Keybinds Cheatsheet | `Super + /` | `nuri-menu keybinds` |
| Power Menu / Lock | `Super + Esc` / `Super + Shift + L` | `wlogout` / `nuri-power lock` |
| Reload Config / Restart Bar | `Super + Ctrl + R` / `Shift + B` | `load-config-file` / restart `waybar` |
| Exit Niri | `Super + Ctrl + Shift + E` | `quit` |
| Shortcut Inhibit (Gaming) | `Super + F12` | `toggle-keyboard-shortcuts-inhibit` |
| Media / Vol / Mic / Brightness | `XF86*` (`allow-when-locked=true`) | `nuri-level` & `playerctl` |

---

## 5. Checklist Dependensi & Environment (Artix Linux + `dinit`)

- **`core-repo.list` (resmi):** `niri`, `waybar`, `rofi`, `mako`, `swaylock`, `swayidle`, `wlogout`, `awww`, `wl-clipboard`, `cliphist`, `brightnessctl`, `playerctl`, `grim`, `slurp`, `satty`, `jq`, `xdg-desktop-portal`, `xdg-desktop-portal-gtk`, `xdg-desktop-portal-gnome`, `gnome-keyring`, `polkit-gnome`, `pipewire`, `pipewire-pulse`, `wireplumber`, `bluez`, `bluez-utils`, `tlp`, `libnotify`, `ttf-jetbrains-mono-nerd`, `ttf-ibm-plex`, `tela-circle-icon-theme-green`, `qt6-wayland`, `qt5-wayland` (+ opsional `kvantum`, dan paket migrasi `primary`: `ly`, `turnstile`, `connman`, `seatd` beserta `*-dinit`).
- **`cli-tui-repo.list` (resmi, modular):** `foot`, `fish`, `starship`, `yazi`, `neovim`, `lazygit`, `github-cli`, `htop`, `wiremix`, `git`, `ouch`, `file`, `fd`, `ripgrep`, `fzf`, `bat`, `zoxide`, `ffmpeg`, `poppler`, `tesseract`, `tesseract-data-eng`, `tesseract-data-ind`.
- **`external-aur.list` (terpisah, non-blocking):** `wallust`, `bibata-cursor-theme`, `cliamp`, `wl-screenrec`.
- **Kompatibilitas GPU (anti-hardcode):**
  - AMD (`amdgpu`/RADV) & Intel (`i915`/`xe`): native Wayland & VA-API tanpa env khusus; backlight via auto-detection `/sys/class/backlight/*` (override `NURI_BACKLIGHT_DEVICE`).
  - Nvidia (proprietary): tidak mengunci `GBM_BACKEND`/`LIBVA_DRIVER_NAME` secara global; dokumentasikan opsi override di `local.kdl.example` & `docs/troubleshooting.md`.

### Snapshot Ketersediaan Host Saat Planning (Read-only)
- **Terpasang:** `niri 26.04`, `Waybar v0.16.0`, `mako`, `rofi`, `swaylock`, `swayidle`, `wlogout`, `foot`, `fish`, `starship`, `yazi`, `nvim`, `lazygit`, `gh`, `cliamp`, `htop`, `awww`, `wl-screenrec`, `brightnessctl`, `wpctl`, `playerctl`, `cliphist`, `wl-clipboard`, `grim`, `slurp`, `satty`, `tesseract`, `loginctl`, `sudo`, `seatd`, `bluetoothctl`, `nmcli`, `jq`.
- **Belum terpasang:** `wallust`, `wiremix`, `zzz`, `doas`, `ly`, `turnstiled`, `connmanctl`.
- **Catatan host:** `~/.config/niri` dan `~/.config/nuri` sudah ada — seluruh uji awal wajib memakai `mktemp -d`.

---

## 6. Roadmap Implementasi & Rencana Commit Bertahap

> **Aturan Git:** selalu `git add <path-eksplisit>` (dilarang `git add .` / `-A`), pastikan `Nuroneko/` tidak muncul di `git status`, gunakan Conventional Commits, dan **jangan `git push`** tanpa instruksi eksplisit.

### Phase 1 — Fondasi, Dispatcher & Power Safety
- **File:** `scripts/lib/common.sh`, `scripts/session/{nuri-run,nuri-session,nuri-isolated}`, `scripts/power/nuri-power`.
- **Definition of Done:**
  - Lulus `bash -n` (dan `shellcheck` jika terpasang).
  - Resolusi `$XDG_CONFIG_HOME`, `$XDG_CACHE_HOME`, `$XDG_STATE_HOME` terpusat tanpa hardcode `~`.
  - `nuri-isolated` mendukung mode `mktemp -d` dan `NURI_NESTED=1` (tanpa menggandakan daemon).
  - `nuri-power` menjalankan `swaylock -f` sebelum suspend, auto-detect `zzz` → `loginctl`, elevasi `doas -n` → `sudo -n` (tidak pernah hang menunggu password), tanpa raw `/sys/power/state`.
- **Uji terisolasi:** jalankan dry-run & unit check dengan `HOME=$(mktemp -d)` + `XDG_*` sementara.
- **Saran commit:**
  - `feat(scripts): add common helpers and nuri-run dispatcher`
  - `feat(power): add safe nuri-power wrapper with fallback detection`

### Phase 2 — Niri Core & Desktop Shell
- **File:** `config/niri/*.kdl` (termasuk `local.kdl.example`), `config/{waybar,rofi,mako,swaylock,swayidle,wlogout}/*`, `config/xdg-desktop-portal/niri-portals.conf`, `scripts/audio/nuri-level`, `scripts/network/nuri-net`, `scripts/bluetooth/nuri-bt`, `scripts/system/{nuri-bar,nuri-menu}`.
- **Definition of Done:**
  - Verifikasi dukungan optional include di `niri 26.04`; `nuri-isolated` menjamin stub `local.kdl` kosong aman jika belum ada.
  - Tidak ada hardcode `~/.cache/nuri/...` di `config/niri/config.kdl` maupun `config/mako/config` — path cache theme diresolve lewat wrapper/env.
  - `niri validate -c <resolved-config>` lulus tanpa error.
  - `nuri-net` mendukung auto-detect `connmanctl` → `nmcli`.
  - `nuri-menu` menyediakan slot `ocr` (`Super + O`, fallback aman bila `tesseract` absen) dan `record` (`Super + Alt + R`, `wl-screenrec` opsional).
- **Uji terisolasi:** jalankan `niri-isolated` (mode *nested*) dengan `XDG_*` di `mktemp -d` tanpa menyentuh `~/.config/nuri` atau `~/.config/niri`.
- **Saran commit:**
  - `feat(niri): add modular kdl config and keybindings`
  - `feat(shell): add waybar, mako, rofi, lock, idle and wlogout configs`
  - `feat(scripts): add audio, network, bluetooth and menu helpers`

### Phase 3 — Theming Nuri Pastel, Wallust & CLI/TUI
- **File:** `themes/nuri-pastel/**`, `config/wallust/**`, `scripts/theming/nuri-theme`, `config/{foot,fish,starship,yazi}/*`, serta stub minimal opt-in `config/{nvim,lazygit}/*`.
- **Definition of Done:**
  - Static fallback `dark` & `light` memiliki nama file dan variabel identik dengan output Wallust.
  - `nuri-theme` memakai `flock` + atomic write (`mktemp` + `mv`) dan `reset` tetap sukses tanpa `wallust`.
  - `foot`, `fish`, `starship`, `yazi` dapat diuji lewat flag/env lokal tanpa menyentuh `~/.config` aktif.
  - `config/nvim/` & `config/lazygit/` ramping, opt-in (default off di wizard).
- **Uji terisolasi:** jalankan `nuri-theme reset` dan `mode light|dark` ke `XDG_CACHE_HOME` sementara; jalankan `foot -c`, `STARSHIP_CONFIG`, `YAZI_CONFIG_HOME` dari terminal nested.
- **Saran commit:**
  - `feat(theme): add nuri-pastel fallback palettes and wallust templates`
  - `feat(scripts): add atomic nuri-theme pipeline`
  - `feat(cli): add lightweight foot, fish, starship, yazi and opt-in tui configs`

### Phase 4 — Pure Bash Installer, Audit Tools & Dokumentasi
- **File:** `install.sh`, `installer/lib/*.sh`, `installer/packages/*.list`, `scripts/system/{nuri-mem,nuri-doctor}`, `docs/{keybindings,coexistence,troubleshooting,benchmarks}.md`.
- **Definition of Done:**
  - Pure Bash (`bash >= 4.0`) + coreutils standar (tanpa `gum`/`dialog`/`fzf`/`jq`/Python).
  - Wizard Step 0–8 berfungsi di TTY; non-TTY tanpa flag wajib keluar bersih dengan pesan bantuan.
  - Hard allowlist di mode `isolated`, backup `manifest.log` (`LINK_NEW`, `LINK_REPL`, `FILE_REPL`), idempoten, dan `--rollback`.
  - **`nuri-doctor`** memeriksa:
    - Kepemilikan proses `pipewire` & `wireplumber` (tidak berasumsi user service `dinit` aktif pada host `elogind`).
    - Konflik `tlp` vs `power-profiles-daemon` (dan `auto-cpufreq`).
    - Ketersediaan backend fallback (`zzz`/`loginctl`, `connmanctl`/`nmcli`, `doas`/`sudo`, `wallust`, `tesseract`, `wl-screenrec`).
    - Status env GPU & dependensi portal.
  - **`docs/coexistence.md`** wajib mendokumentasikan limitasi uji *nested*:
    - Shortcut `Super` tertangkap oleh compositor host.
    - Notifikasi di mode *nested* tetap memakai daemon D-Bus sesi aktif kecuali dijalankan melalui `dbus-run-session`.
- **Uji terisolasi:** uji `./install.sh --dry-run --isolated`, lalu full lifecycle `isolated → promote → rerun (idempotent) → rollback` di `HOME=$(mktemp -d)`.
- **Saran commit:**
  - `feat(installer): add pure bash wizard, package lists and rollback engine`
  - `feat(system): add nuri-mem and nuri-doctor audit tools`
  - `docs: add keybindings, coexistence, troubleshooting and benchmark guides`
