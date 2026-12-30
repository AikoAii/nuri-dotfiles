# Nuri — Coexistence Guide (Isolated → Primary → Rollback)

> Panduan menguji Nuri secara aman berdampingan dengan setup compositor aktif (misalnya Hyprland / Nuroneko atau config Niri yang sudah ada).

## Peringatan Penting Sebelum Deploy

Jika `~/.config/niri` atau `~/.config/nuri` sudah ada dan **bukan** dikelola oleh Nuri:
- **Jangan** menjalankan `--primary` atau `--promote` sebelum memeriksa isinya lewat `./scripts/system/nuri-doctor`.
- Installer Nuri selalu membackup file/direktori/symlink non-Nuri ke `~/.local/state/nuri/backups/<timestamp>/` beserta `manifest.log` sebelum menggantinya.

## Alur Aman Bertahap

### 1. Uji Langsung dari Repo (0% menyentuh `~/.config/*`)
```sh
./scripts/session/nuri-isolated --dry-run
./scripts/session/nuri-isolated --dbus-isolated
```
- `XDG_STATE_HOME` dan `XDG_CACHE_HOME` dibuat otomatis di direktori `mktemp -d` (dihapus saat keluar).
- Stub `local.kdl` dan palet Nuri Pastel di-stage di `$XDG_CACHE_HOME/nuri/runtime/` sehingga repo tetap bersih.
- Jika `WAYLAND_DISPLAY` sudah aktif, `NURI_NESTED=1` diset otomatis.

### 2. Deploy Mode `isolated` (Hard Allowlist)
```sh
./install.sh --dry-run --isolated
./install.sh --isolated
```
- Hanya menulis/symlink ke `$XDG_CONFIG_HOME/nuri`, `$XDG_CACHE_HOME/nuri`, dan `$XDG_STATE_HOME/nuri`.
- `config/nvim/`, `config/lazygit/`, dan `xdg-desktop-portal/niri-portals.conf` **default OFF** (aktif hanya bila dipilih di wizard atau lewat `--with-nvim` / `--with-lazygit` / `--with-portal`).
- Tidak menyentuh `~/.config/niri`, `waybar`, `mako`, `rofi`, `fish`, atau service `dinit`.

### 3. Uji Sesi Penuh di TTY
Dari TTY terpisah (atau login display manager), jalankan:
```sh
NURI_MODE=isolated ./scripts/session/nuri-session
```
Pastikan tidak ada duplikasi daemon dan verifikasi RAM idle dengan `./scripts/system/nuri-mem`.

### 4. Promosi ke Mode `primary`
```sh
./install.sh --dry-run --promote
./install.sh --promote --with-cli
```
Tambahkan `--with-nvim`, `--with-lazygit`, atau `--with-portal` secara eksplisit hanya bila diinginkan. Service sistem `dinit` **tidak pernah** diubah otomatis.

### 5. Rollback Kapan Saja
```sh
./install.sh --rollback
# atau pilih timestamp manifest tertentu:
./install.sh --rollback 20261230-193000
```
Rollback memverifikasi seluruh path berada di bawah `$HOME`/`$XDG_*`, memulihkan file/symlink asli dari backup, dan menghapus hanya symlink yang dibuat oleh Nuri.

## Limitasi Mode *Nested*

Saat menjalankan `nuri-isolated` di dalam sesi Wayland host (misalnya Hyprland):
1. **Shortcut `Super` tertangkap compositor host:** keybind berbasis `Mod+...` (`Super`) ditangani oleh Hyprland terlebih dahulu kecuali memakai *inhibitor* atau menguji dari TTY standalone.
2. **Notifikasi & D-Bus sesi aktif:** secara default, mode *nested* tetap berbagi `DBUS_SESSION_BUS_ADDRESS` dengan sesi host sehingga notifikasi `notify-send` masih menuju daemon host (mis. `mako`/`swaync` aktif). Gunakan `./scripts/session/nuri-isolated --dbus-isolated` (membungkus dengan `dbus-run-session`) jika ingin mengisolasi bus D-Bus.
3. **`NURI_NESTED=1` melewati daemon global:** `nuri-run --autostart` sengaja tidak menyalakan `awww-daemon`, `waybar`, `mako`, `swayidle`, `polkit-gnome`, dan `cliphist` watcher agar tidak bentrok dengan sesi host.
4. **Aksi `nuri-theme` dalam mode nested:** `awww img`, reload `waybar`/`mako`, dan `gsettings` dilewati secara otomatis saat `NURI_NESTED=1`.
