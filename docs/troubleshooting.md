# Nuri — Troubleshooting Guide

## 1. Perbedaan Host Uji vs Target Kanonis

Target kanonis Nuri ([architecture.md](./architecture.md)) adalah `Artix Linux + dinit + turnstile + seatd + zzz + connman + ly + opendoas`.
Namun skrip runtime mendukung auto-detect + fallback aman untuk host yang masih memakai `elogind` (`loginctl`), `NetworkManager` (`nmcli`), dan `sudo`:

| Area | Target Kanonis | Fallback Aman |
|---|---|---|
| Suspend | `zzz` | `loginctl suspend` (bila `elogind` aktif) |
| Network | `connmanctl` | `nmcli` (bila aktif) |
| Elevasi | `doas -n` (`opendoas`) | `sudo -n` (non-interactive saja) |

Jalankan `./scripts/system/nuri-doctor` untuk melihat stack yang terdeteksi secara read-only.

## 2. `nuri-power` Suspend Gagal / Non-Interactive Auth

- `nuri-power` **tidak pernah** menunggu prompt password agar `wlogout` tidak menggantung.
- Pemeriksaan elevasi dilakukan langsung pada perintah target (`doas -n -- /path/to/zzz` atau `sudo -n -- /path/to/zzz`), **bukan** `doas -n true`.
- Jika memakai `opendoas`, pastikan aturan di `/etc/doas.conf` secara eksplisit mengizinkan binary `zzz` (misalnya `permit nopass :wheel as root cmd /usr/bin/zzz`).
- `nuri-power suspend` juga **wajib** menemukan dan menjalankan `swaylock -f` sebelum suspend; jika `swaylock` tidak terpasang atau gagal start, suspend dibatalkan dengan notifikasi.

## 3. Verifikasi `wallust.toml` Saat `wallust` Terpasang

Pada lingkungan planning saat ini, `wallust` belum terpasang sehingga Nuri memakai static fallback **Nuri Pastel** (`themes/nuri-pastel/palettes/{dark,light}/`). Setelah `wallust` terpasang, verifikasi hal berikut di [wallust.toml](../config/wallust/wallust.toml) dan [nuri-theme](../scripts/theming/nuri-theme):
- Nama field `check_contrast = true` dan `palette = "dark16"` / `"light16"` didukung versi `wallust` Anda.
- Syntax filter template `{{color2 | strip}}` (pada `swaylock-colors` dan `foot-colors.ini`) menghasilkan hex 6 digit tanpa `#`.
- Flag pemanggilan `wallust run -s -q -C <tmp_cfg> <wallpaper>` cocok dengan versi `wallust --help`.

## 4. GPU & Nvidia (Tanpa Hardcode Global)

- AMD (`amdgpu`/RADV) dan Intel (`i915`/`xe`) berjalan native Wayland + VA-API tanpa variabel environment tambahan.
- Untuk GPU **Nvidia (proprietary)**, jangan menaruh env vars di config bersama repo. Salin [local.kdl.example](../config/niri/local.kdl.example) ke `local.kdl` dan aktifkan override yang relevan (mis. `__GLX_VENDOR_LIBRARY_NAME`, `LIBVA_DRIVER_NAME`) hanya pada mesin tersebut.

## 5. Konflik `tlp` vs `power-profiles-daemon`

- Aktifkan **satu saja** manajer daya sistem. Mengaktifkan `tlp` bersamaan dengan `power-profiles-daemon` atau `auto-cpufreq` dapat saling menimpa pengaturan governor/EPP.
- `./scripts/system/nuri-doctor` mendeteksi konflik ini secara read-only.

## 6. Kepemilikan Proses `pipewire` & `wireplumber`

- Pada setup target `dinit` + `turnstile`, `pipewire` dan `wireplumber` dimiliki **user service `dinit`** (tidak di-spawn di `autostart.kdl`).
- Pada host yang masih memakai `elogind` tanpa `turnstile`, pastikan ada satu pemilik tunggal (misalnya sesi login atau launcher user Anda) dan tidak ada proses ganda. Cek dengan `./scripts/system/nuri-doctor` atau `./scripts/system/nuri-mem`.

## 7. Quirk `niri 26.04` & `swaylock` Standar

- **`natural-scroll`:** pada `niri 26.04`, `natural-scroll` adalah *bare flag* (menulis `natural-scroll false` menyebabkan error parse KDL). Untuk mematikan, hapus/komentari barisnya.
- **`load-config-file`:** pada `niri 26.04`, gunakan `spawn "nuri" "msg" "action" "load-config-file"` di dalam `binds {}`, bukan keyword `load-config-file;` langsung.
- **`include optional=true`:** didukung di `niri 26.04`, tetapi file yang hilang memicu `WARN`. Runtime staging Nuri selalu menyediakan stub `local.kdl` & symlink `colors.kdl` agar `niri validate` lulus dengan **0 error, 0 warning**.
- **`swaylock` standar:** jangan menambahkan opsi khusus `swaylock-effects` (`effect-blur`, `--clock`, `fade-in`, `grace=`).
