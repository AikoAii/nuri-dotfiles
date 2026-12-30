# Nuri — Architecture

> **Nuri** adalah repository dotfiles dan konfigurasi desktop Wayland berbasis **Niri** untuk **Artix Linux + Dinit**. Fokusnya murni pada **compositor, desktop shell, skrip sistem, dynamic theming Wallust (Nuri Pastel), serta tooling CLI/TUI**—tanpa memaksakan aplikasi GUI harian.
>
> **Target utama:**
> - **Ringan & fungsional:** idle resident RAM **< 1 GB** (target realistis: ~450–750 MB total `used`, ~180–400 MB PSS userspace + compositor).
> - **Aman diuji berdampingan:** mode **Isolated** (tidak menyentuh dotfiles compositor lain seperti Hyprland) dan mode **Primary** (layout XDG standar untuk pemakaian utama & user lain), dihubungkan lewat `--promote`.
> - **Pure Bash & Interactive Installer:** wizard interaktif di terminal tanpa dependensi TUI eksternal, dilengkapi flag CLI, simulasi `--dry-run`, backup manifest, dan `--rollback`.
>
> Status dokumen: revisi arsitektur per 29 Desember 2026.

---

## 1. Tujuan, Ruang Lingkup, dan Prinsip

### Termasuk dalam Nuri (*In Scope*)
- Konfigurasi compositor Niri dan desktop shell Wayland.
- Integrasi session Artix Linux + Dinit + Turnstile + `seatd`.
- Skrip session, daya, jaringan, Bluetooth, audio, audit memori, dan dynamic theming Wallust.
- Konfigurasi terminal, shell, dan alat bantu **CLI/TUI** secara modular (bisa dipilih per modul).

### Di Luar Ruang Lingkup (*Out of Scope*)
- Aplikasi GUI harian: browser, file manager GUI, video player GUI, editor/IDE GUI, serta viewer gambar/PDF GUI. Pengguna bebas memilih dan mengelola aplikasi tersebut secara terpisah.

### Prinsip Desain
1. **Lightweight & functional:** hindari daemon latar belakang yang tidak perlu dan polling status bar agresif, namun pertahankan fitur esensial (notifikasi, clipboard, screencasting, power menu, dynamic theming).
2. **Wayland-first & native:** gunakan fitur bawaan Niri (screenshot, output config, keybind) sebelum menambah utilitas tambahan.
3. **Single lifecycle ownership:** satu daemon hanya dimiliki satu mekanisme startup.
4. **Coexistence first:** satu sumber konfigurasi melayani mode **Isolated** maupun **Primary** tanpa duplikasi file dan tanpa path personal yang di-hardcode.
5. **Non-systemd clean:** seluruh service dan aksi daya kompatibel dengan Artix + Dinit + Turnstile + `seatd` (tanpa asumsi `systemctl` atau `loginctl`).
6. **Zero-bloat & reversible:** installer murni Bash + coreutils standar, selalu membackup sebelum menimpa, dan dapat dipulihkan dengan `--rollback`.

---

## 2. Target Platform

| Area | Pilihan |
|---|---|
| Distribusi utama | Artix Linux |
| Init system | Dinit (system & user services) |
| Display manager | Ly (TUI) |
| Session & seat | Turnstile + `seatd` |
| Compositor | Niri (divalidasi pada v26.04) |
| Session entry point | `niri-session` (wrapper memuat env & mode aktif) |
| Profil uji referensi | Laptop AMD Ryzen 5 3500U, Radeon Vega Mobile (`amdgpu` / RADV), 8 GB RAM, NVMe SSD |

> Konfigurasi tidak mengunci username, hostname, resolusi monitor, maupun driver GPU tertentu agar portabel untuk pengguna lain.

---

## 3. Strategi Dual-Mode: Isolated vs Primary

Satu folder sumber `config/` dipakai untuk dua skenario instalasi sehingga aman diuji di samping compositor aktif (misalnya Hyprland) sekaligus rapi ketika dijadikan setup utama atau dipakai user lain:

| Aspek | Mode `isolated` (Uji / Co-exist) | Mode `primary` (Utama / User Lain) |
|---|---|---|
| Target symlink/copy | Hanya `~/.config/nuri → <repo>/config` | Layout XDG standar `~/.config/<app> → <repo>/config/<app>` |
| Dampak ke `~/.config/` lama | **Nol** — tidak menyentuh `waybar`, `mako`, `rofi`, `fish`, `nvim`, dll. | Di-backup lalu diganti per modul yang dipilih |
| Perubahan service Dinit / Ly | **Nonaktif otomatis** (default aman) | Opsional per pilihan user |
| Portal config | `~/.config/xdg-desktop-portal/niri-portals.conf` *(opsional, opt-in)* | `~/.config/xdg-desktop-portal/niri-portals.conf` |
| Entry session | Wrapper / entry uji `nuri-isolated` | Session utama Niri di Ly |
| Variabel `XDG_CONFIG_HOME` | **Tidak diubah global** | Standar XDG |
| File state mode | `~/.local/state/nuri/mode.env` (`NURI_MODE=isolated`) | `~/.local/state/nuri/mode.env` (`NURI_MODE=primary`) |

### Dispatcher Tunggal (`scripts/session/nuri-run`)

Semua pemanggilan komponen shell pada `config/niri/config.kdl` dan skrip internal melewati `nuri-run` yang membaca `~/.local/state/nuri/mode.env`:

```text
mode.env
 ├─ NURI_MODE=isolated → NURI_CONFIG_ROOT="$HOME/.config/nuri"
 └─ NURI_MODE=primary  → NURI_CONFIG_ROOT="$HOME/.config"
```

Pemetaan path eksplisit:
- `niri -c "$NURI_CONFIG_ROOT/niri/config.kdl"`
- `waybar -c "$NURI_CONFIG_ROOT/waybar/config.jsonc" -s "$NURI_CONFIG_ROOT/waybar/style.css"`
- `mako -c "$NURI_CONFIG_ROOT/mako/config"`
- `rofi -config "$NURI_CONFIG_ROOT/rofi/config.rasi"`
- `swaylock -C "$NURI_CONFIG_ROOT/swaylock/config"`
- `swayidle -C "$NURI_CONFIG_ROOT/swayidle/config"`
- `wlogout -l "$NURI_CONFIG_ROOT/wlogout/layout" -C "$NURI_CONFIG_ROOT/wlogout/style.css"`
- `foot -c "$NURI_CONFIG_ROOT/foot/foot.ini"`

Untuk tool CLI/TUI pada mode `isolated`, config bawaan user (`~/.config/fish`, `~/.config/yazi`, `~/.config/nvim`, `~/.config/starship.toml`) tidak disentuh. Pengujian dilakukan secara lokal melalui env standar (`STARSHIP_CONFIG`, `YAZI_CONFIG_HOME`, `NVIM_APPNAME`) dari dalam terminal Niri bila diinginkan. Prefix nama `niri-portals.conf` memastikan konfigurasi portal hanya aktif saat `XDG_CURRENT_DESKTOP=niri` dan tidak mengganggu Hyprland.

### Tiga Zona XDG (Repo Git Selalu Bersih)

| Zona | Path | Isi |
|---|---|---|
| Sumber (versioned) | `~/nuri/` (atau direktori clone pilihan user) | Dotfiles, template Wallust, skrip, installer, aset |
| State runtime | `~/.local/state/nuri/` | `mode.env`, `theme.state`, log installer, backup & `manifest.log` |
| Generated cache | `~/.cache/nuri/theme/` | Warna hasil generate Wallust atau salinan static fallback |

### Alur Transisi Aman

```text
1. ./install.sh                   → Wizard interaktif (otomatis merekomendasikan Isolated
                                    bila terdeteksi compositor aktif seperti Hyprland)
2. Uji session, keybind, Wallust, daya, dan idle RAM < 1 GB
3. ./install.sh --promote         → Backup config lama, pindah ke symlink XDG standar,
   (atau pilih menu Promote)        ubah mode.env → primary, tawarkan service Dinit
4. ./install.sh --rollback        → Pulihkan state sebelumnya kapan saja jika perlu
```

---

## 4. Arsitektur Session & Kepemilikan Proses

### Alur Boot ke Session (Mode `primary`)

```text
Artix Boot
 └─ Dinit (system)
     ├─ seatd
     ├─ turnstiled
     ├─ dbus (system)
     ├─ connmand / bluetoothd (opsional) / tlp
     └─ ly
         └─ PAM login
             └─ Dinit (user instance)
                 ├─ dbus (user session bus)
                 ├─ pipewire + wireplumber
                 └─ niri-session (memuat mode.env & env sesi)
                     └─ niri-run niri
                         ├─ export env ke D-Bus (WAYLAND_DISPLAY, XDG_CURRENT_DESKTOP=niri, dll.)
                         ├─ awww-daemon
                         ├─ niri-run waybar
                         ├─ niri-run mako
                         ├─ niri-run swayidle
                         ├─ polkit agent (1 instance)
                         └─ wl-paste --watch cliphist store
```

> Pada mode `isolated`, session dijalankan via `nuri-isolated` tanpa mengambil alih `ly` dan tanpa menggandakan daemon Dinit/audio yang sudah aktif.

### Matriks Kepemilikan Proses (*Single Ownership*)

| Proses / Layanan | Pemilik Lifecycle | Mode | Catatan |
|---|---|---|---|
| `seatd`, `turnstiled`, `dbus` (system), `ly`, `connmand`, `tlp` | Dinit system | Always-on | Dikelola pada mode `primary` atau opt-in eksplisit |
| `bluetoothd` | Dinit system | Opsional | Aktifkan hanya jika Bluetooth dipakai rutin |
| `dbus` (user), `pipewire`, `wireplumber` | Dinit user | Session-long | Dilarang duplikasi di `spawn-at-startup` Niri |
| `gnome-keyring-daemon` | Dinit user / PAM | Session-long | Secret Service tanpa GUI Seahorse |
| `xdg-desktop-portal` + `-gtk` + `-gnome` | D-Bus activation | **On-demand** | Jangan di-spawn saat login agar idle RAM rendah |
| `awww-daemon`, `waybar`, `mako`, `swayidle`, `cliphist` watcher | Niri `spawn-at-startup` | Session-long | Terikat ke `WAYLAND_DISPLAY` |
| Polkit agent (`polkit-gnome` default) | Niri `spawn-at-startup` | Session-long | 1 instance; berbagi `libgtk-3` dengan Waybar |
| `swaylock`, `rofi`, `wlogout`, `foot`, `yazi`, `wl-screenrec` | Keybind / user | **On-demand** | 0 MB resident saat idle |

---

## 5. Katalog Komponen (Dotfiles + CLI/TUI Only)

### 5.1 Core Compositor, Shell & Session (`core-repo.list`)

| Fungsi | Komponen | Catatan |
|---|---|---|
| Compositor | `niri` | Screenshot & output configuration bawaan |
| Display manager | `ly` | TUI ringan |
| Session & seat | `turnstile`, `seatd` | Tanpa `elogind` |
| Status bar | `waybar` | Polling hemat, reload via `USR2` |
| Launcher | `rofi` (Wayland) | Menu aplikasi, jaringan, Bluetooth, clipboard |
| Notifikasi & OSD | `mako` | Sekaligus menggantikan OSD terpisah (volume/brightness) |
| Wallpaper | `awww` | Gambar statis resolusi layar |
| Idle & lock | `swayidle`, `swaylock` | Trigger lock sebelum suspend |
| Power menu | `wlogout` | Memanggil wrapper `nuri-power` |
| Clipboard | `wl-clipboard`, `cliphist` | Dibatasi jumlah & ukuran entri gambar |
| Audio | `pipewire`, `wireplumber`, `playerctl` | Kontrol cepat via `wpctl`; protokol MPRIS via D-Bus |
| Network & BT | `connman`, `bluez` | Integrasi menu Rofi (`bluetoothctl`); BT opsional |
| Daya & layar | `tlp`, `brightnessctl` | Hindari konflik dengan `power-profiles-daemon` |
| Portal & auth | `xdg-desktop-portal`, `-gtk`, `-gnome`, `gnome-keyring` | `niri-portals.conf`: FileChooser → `gtk`, ScreenCast → `gnome` |
| Polkit agent | `polkit-gnome` *(default ringan)* | Alternatif Qt: `lxqt-policykit` |
| Dynamic theming | `wallust` | Generator palet Nuri Pastel |
| Screen recording | `wl-screenrec` | CLI ringan dengan encoder VA-API |

### 5.2 Lingkungan CLI & TUI (`cli-tui-repo.list`)

Seluruh modul CLI/TUI bersifat opsional dan dapat di-toggle di wizard installer maupun via `--skip`:

| Fungsi | Komponen |
|---|---|
| Terminal | `foot` (on-demand; `--server` opsional bila membuka banyak jendela) |
| Shell & prompt | `fish`, `starship` |
| File manager (TUI) | `yazi` |
| Editor (TUI) | `neovim` |
| Version control & TUI | `git`, `lazygit`, `github-cli` (`gh`) |
| Volume mixer (TUI) | `wiremix` *(repo resmi `extra`; alternatif bila perlu: `ncpamixer`)* |
| Music player (CLI) | `cliamp` |
| System monitor (TUI) | `htop` *(+ `nuri-mem` untuk audit PSS)* |
| Arsip & utilitas inti | `ouch`, `file`, `jq`, `fd`, `ripgrep`, `fzf` |
| Preview & utilitas tambahan | `ffmpeg`, `poppler`, `bat`, `zoxide` *(opsional untuk preview Yazi)* |

### 5.3 Pemisahan Sumber Paket

- `installer/packages/core-repo.list` — paket resmi Artix/Arch untuk compositor, desktop shell, `awww`, `wlogout`, `xdg-desktop-portal-gnome`, serta default icon `tela-circle-icon-theme-green` (paket `turnstile`, `ly`, `connman`, dan `seatd` ditandai opsional / tahap migrasi `primary`).
- `installer/packages/cli-tui-repo.list` — paket resmi Artix/Arch untuk workflow CLI/TUI (termasuk `wiremix` dari repo `extra`).
- `installer/packages/external-aur.list` — paket yang bergantung pada AUR (`yay`/`paru`) atau repo non-standar (`wallust`, `cliamp`, `wl-screenrec`, `bibata-cursor-theme`); selalu ditangani terpisah agar kegagalan AUR tidak mematahkan instalasi utama.

---

## 6. Target Idle Resident RAM (< 1 GB) & Audit

| Kelompok Proses | Estimasi Tipikal (PSS) | Strategi Optimasi |
|---|---|---|
| Base OS & Dinit system services | ~25–55 MB | Matikan daemon tak terpakai (mis. `bluetoothd`) |
| `pipewire` + `wireplumber` | ~15–35 MB | Single ownership Dinit user |
| `niri` | ~60–120 MB | Hindari efek visual berat saat RAM terbatas |
| `waybar` | ~25–55 MB | Event-driven (`signal`) atau interval 5–30 detik (hindari loop `1s`) |
| `awww-daemon` | ~15–45 MB | Gambar statis native resolusi (hindari GIF besar / 4K) |
| `mako` + `swayidle` + `cliphist` + `keyring` | ~15–40 MB | Batasi jumlah/ukuran gambar di `cliphist` |
| `polkit-gnome` | ~10–20 MB | Berbagi `libgtk-3` dengan Waybar & portal GTK |
| `xdg-desktop-portal*` (standby) | ~15–30 MB | D-Bus activation on-demand |
| **Total Userspace + Compositor** | **~180–400 MB** | — |
| **Total `free -h` (`used` + kernel/slab/`amdgpu`)** | **~450–750 MB** | Headroom **250–550 MB** di bawah batas 1 GB |

### Metodologi Ukur

1. Lakukan **cold login** (tanpa membuka aplikasi tambahan), tunggu 30–60 detik.
2. Catat `free -h` (kolom `used` dan `available`).
3. Jalankan `scripts/system/nuri-mem` untuk membaca **PSS** dari `/proc/<pid>/smaps_rollup` agar shared library GTK/Mesa/Wayland tidak terhitung ganda seperti pada kolom `RSS`.
4. Verifikasi tidak ada proses duplikat dan `xdg-desktop-portal-gnome` belum aktif sebelum screencasting dipakai.

---

## 7. Dynamic Theming: Nuri Pastel + Wallust

### Identitas Visual & Guardrail

| Elemen | Pilihan |
|---|---|
| Tema dasar | **Nuri Pastel** (`light` & `dark`) |
| Palet warna | Leaf green, mint, teal, sky blue, butter yellow, soft coral, netral lembut |
| Dynamic generator | **Wallust** |
| GTK & Qt *(styling ringan)* | Custom Nuri GTK CSS + Kvantum Nuri |
| Icon / Cursor / Font | Tela / Bibata Modern *(fallback permanen; Nuri Cursor rencana terpisah)* / IBM Plex Sans + JetBrainsMono Nerd Font |

**Aturan guardrail:**
- **Surface & teks stabil:** background utama, surface, border netral, dan warna teks tidak berubah ekstrem mengikuti wallpaper; pengecekan kontras (`check_contrast`) diaktifkan.
- **Accent dinamis:** warna aksen, border aktif, dan highlight Waybar mengambil palet lembut dari Wallust (disesuaikan dengan opsi palette versi `wallust` terpasang).
- **Aset konsisten:** icon Tela, cursor Bibata Modern, dan font tidak diganti otomatis saat mengganti wallpaper.

### Pipeline `scripts/theming/nuri-theme`

- `nuri-theme apply <wallpaper>` — ganti wallpaper, generate palet Wallust, dan hot-reload shell.
- `nuri-theme mode light|dark` — ubah polarity, simpan state, lalu render ulang.
- `nuri-theme reset` — salin static fallback Nuri Pastel ke `~/.cache/nuri/theme/` lalu reload.
- `nuri-theme restore` — terapkan ulang state terakhir saat login.

```text
nuri-theme apply <wallpaper>
 ├─ 1. Validasi gambar & ambil lock (flock)
 ├─ 2. Simpan state ke ~/.local/state/nuri/theme.state
 ├─ 3. Update wallpaper via awww img
 ├─ 4. Jalankan wallust memakai config & template di $NURI_CONFIG_ROOT/wallust/
 │      └─ tulis output secara atomik (temp file + mv) ke ~/.cache/nuri/theme/
 └─ 5. Hot-reload target aktif tanpa restart session
```

### Matriks Output & Reload

| Target | File Output (`~/.cache/nuri/theme/`) | Mekanisme Reload |
|---|---|---|
| Niri | `niri-colors.kdl` | `include` dari `config.kdl` + `niri msg action load-config-file` |
| Waybar | `waybar-colors.css` | `@import` + `pkill -USR2 waybar` |
| Mako | `mako-colors` | `makoctl reload` |
| Foot | `foot-colors.ini` | Instance baru otomatis; terminal aktif opsional via escape sequence |
| Rofi / Swaylock / Wlogout | `rofi-colors.rasi`, `swaylock-colors`, `wlogout-colors.css` | Dibaca otomatis saat dibuka (on-demand) |
| Fish / Starship / Yazi | `fish-colors.fish`, `starship-colors.toml`, `yazi-colors.toml` | Otomatis pada sesi/prompt baru |
| GTK3 / GTK4 / Qt | `nuri-gtk.css` + flag color-scheme | Berlaku pada jendela aplikasi baru |

> `themes/nuri-pastel/palettes/{light,dark}/` menyimpan static fallback dengan **nama file & variabel identik** sehingga `nuri-theme reset` atau instalasi tanpa `wallust` tetap berjalan utuh.

---

## 8. Arsitektur Pure Bash & Interactive Installer

Installer (`install.sh` + modul `installer/lib/*.sh`) ditulis **100% pure Bash** (`bash >= 4.0`) + coreutils standar (`mkdir`, `ln`, `cp`, `mv`, `rm`, `readlink`, `date`, `tee`, `awk`, `sed`, `grep`). **Tidak ada** dependensi `gum`, `dialog`, `whiptail`, `fzf`, `jq`, ataupun Python.

### 8.1 Dua Mode Pengoperasian

- **Interactive Wizard *(default saat dijalankan tanpa argumen di TTY)*:** panduan langkah demi langkah dengan menu bernomor dan checklist toggle untuk pengguna baru maupun pengguna harian.
- **CLI / Non-interactive Flags:** jalur cepat untuk otomatisasi, pengujian berulang, dan integrasi skrip (`--dry-run`, `--yes`, `--isolated`, `--promote`, `--rollback`, dll.). Jika `stdin` bukan TTY dan flag wajib tidak diberikan, installer berhenti bersih dengan pesan bantuan.

### 8.2 Alur Interactive Wizard (Step 0–8)

```text
Step 0: Pre-flight Scan (otomatis)
   ├─ Cek Artix Linux & dinitctl (peringatan ramah jika distro/init berbeda)
   ├─ Cek compositor aktif / dotfiles lama (mis. ~/.config/hypr, ~/.config/waybar)
   ├─ Cek paket konflik (elogind, power-profiles-daemon, auto-cpufreq, notif daemon lain)
   ├─ Cek elevasi tersedia (doas diprioritaskan, lalu sudo) & helper AUR (opsional)
   └─ Cek status instalasi Nuri sebelumnya (~/.local/state/nuri/mode.env)

Step 1: Pilih Aksi Utama
   [1] Install Nuri baru
   [2] Promote instalasi Isolated → Primary   (tampil aktif jika mode.env = isolated)
   [3] Re-apply / Sinkronkan symlink & fallback theme
   [4] Verify / Audit instalasi (syntax, config, binary)
   [5] Rollback dari backup sebelumnya
   [6] Keluar

Step 2: Pilih Mode Penempatan
   [1] Isolated  ← otomatis diberi label [DIREKOMENDASIKAN] bila terdeteksi Hyprland/WM lain
       (hanya menulis ke ~/.config/nuri, tanpa menyentuh config lama & tanpa ubah service)
   [2] Primary   ← layout XDG standar ~/.config/<app> (untuk setup utama / user lain)

Step 3: Strategi File
   [1] Symlink (default — mudah update lewat git pull)
   [2] Copy    (mandiri — perubahan di repo tidak langsung mengubah config aktif)

Step 4: Checklist Modul (interactive toggle [x] / [ ])
   Core Shell : [x] niri  [x] waybar  [x] rofi  [x] mako  [x] swaylock
                [x] swayidle  [x] wlogout  [x] wallust  [ ] niri-portals.conf*
   CLI / TUI  : [x] foot  [x] fish  [x] starship  [x] yazi  [ ] nvim  [ ] lazygit
   Default    : Palette awal → [1] Dark (Nuri Pastel)  [2] Light (Nuri Pastel)
   (*pada mode Isolated bersifat opt-in eksplisit)

Step 5: Instalasi Paket (opsional)
   [1] Repo resmi: Core + CLI/TUI terpilih (pacman --needed)
   [2] Repo resmi: Core saja
   [3] Lewati (dotfiles only)
   └─ Bila memilih [1]/[2] & external-aur.list berisi item:
      tanyakan terpisah [y/N] agar gagal AUR tidak membatalkan instalasi utama.

Step 6: Service Dinit (terkunci aman pada mode Isolated)
   └─ Hanya muncul di mode Primary (atau jika --with-services):
      checklist toggle untuk pipewire, wireplumber, connmand, bluetoothd, tlp,
      seatd, turnstiled, dan ly (disertai peringatan jika ada service konflik).

Step 7: Ringkasan Rencana & Konfirmasi
   ├─ Cetak ringkasan mode, strategi, modul aktif/di-skip, paket, service, & folder backup
   └─ Pilih: [y] Jalankan  [d] Dry-run preview  [b] Ulangi pilihan  [n] Batal

Step 8: Eksekusi, Validasi & Laporan
   ├─ [1/5] Backup file terdampak + tulis manifest.log
   ├─ [2/5] Pasang paket (jika dipilih)
   ├─ [3/5] Deploy symlink/copy secara idempotent + tulis mode.env + static fallback
   ├─ [4/5] Aktifkan service Dinit terpilih (jika dipilih)
   ├─ [5/5] Verifikasi (bash -n, niri validate -c <path>, cek executable scripts/)
   └─ Tampilkan cara uji berikutnya (Isolated: perintah nuri-isolated) & cara rollback
```

### 8.3 Primitif Pure Bash UI (`installer/lib/ui.sh`)

Seluruh tampilan interaktif dibangun dari fungsi kecil yang mudah dibaca dan diaudit:

| Fungsi | Tugas |
|---|---|
| `log_info` / `log_ok` / `log_warn` / `log_err` | Output ANSI konsisten (`[INFO]`, `[OK]`, `[WARN]`, `[ERR]`); otomatis tanpa warna bila bukan TTY atau `NO_COLOR` diset |
| `step_banner` | Header tahap bernomor (`[2/8] Mode Penempatan`) |
| `ask_yn` | Prompt `y/N` atau `Y/n` dengan validasi ulang bila input tidak valid |
| `menu_select` | Menu pilihan tunggal bernomor lewat `read -rp` (mendukung default `Enter` & opsi kembali `b`) |
| `menu_multi_toggle` | Checklist interaktif berbasis array Bash: ketik nomor (atau rentang seperti `1 3 5`) untuk toggle `[x]`/`[ ]`, `a` pilih semua, `n` kosongkan, `Enter` lanjut, `q` batal |
| `run_cmd` | Eksekutor tunggal untuk menghormati `--dry-run` (mencetak `[DRY-RUN] ...` alih-alih mengeksekusi) dan mencatat setiap aksi ke log |

### 8.4 Interface CLI Flags

```text
./install.sh [OPTIONS]
  (tanpa argumen di TTY)    Jalankan Interactive Wizard
  --isolated                Mode isolated (~/.config/nuri, default --no-services)
  --primary                 Mode primary (layout XDG standar ~/.config/<app>)
  --promote                 Promosikan instalasi isolated menjadi primary
  --skip <mod1,mod2>        Lewati modul tertentu (mis. nvim,fish,yazi,lazygit)
  --only <mod1,mod2>        Hanya pasang modul tertentu
  --palette dark|light      Set mode fallback awal Nuri Pastel (default: dark)
  --mode link|copy          Symlink ke repo atau salin file (default: link)
  --packages all|core|none  Pilihan instalasi paket repo resmi
  --no-services             Lewati seluruh perubahan service Dinit & Ly
  --with-services           Izinkan setup service Dinit (eksplisit)
  --dry-run                 Simulasi penuh tanpa mengubah disk/paket/service
  --yes                     Non-interaktif (ikuti default aman tanpa prompt)
  --verify                  Jalankan audit config, syntax script, dan binary
  --rollback [timestamp]    Pulihkan file dari manifest backup
  --no-color                Matikan warna ANSI pada output
  --help                    Tampilkan bantuan penggunaan
```

### 8.5 Kontrak Keamanan, Backup & Rollback

1. **Non-root guard:** menolak dieksekusi langsung sebagai `root` (`EUID == 0`); elevasi (`doas` lalu fallback `sudo`) hanya dipanggil pada perintah paket dan system service spesifik.
2. **Hard allowlist di mode `isolated`:** fungsi deploy menolak menulis di luar `~/.config/nuri`, `~/.cache/nuri`, `~/.local/state/nuri`, serta (bila user secara eksplisit mengaktifkan) `~/.config/xdg-desktop-portal/niri-portals.conf`.
3. **Strict error handling & cleanup:** `set -Eeuo pipefail`, `trap` pada `EXIT`/`INT`/`TERM` agar menekan `Ctrl+C` di tengah menu atau eksekusi tidak meninggalkan file sementara atau output terminal rusak.
4. **Backup atomik & `manifest.log`:** sebelum menimpa path apa pun, catat aksi ke `~/.local/state/nuri/backups/<timestamp>/manifest.log` dengan format:
   - `LINK_NEW|<dst>|NONE` (path baru dibuat → saat rollback cukup dihapus)
   - `LINK_REPL|<dst>|<old_symlink_target>` (symlink lama → dipulihkan ke target semula)
   - `FILE_REPL|<dst>|<backup_rel_path>` (file/direktori reguler → dipindahkan ke backup lalu dikembalikan)
5. **Idempotent:** bila symlink sudah mengarah ke sumber yang sama (dicek via `readlink`), langkah dilewati tanpa membuat backup duplikat.
6. **Rollback terbalik:** `--rollback [timestamp]` membaca `manifest.log` secara urutan terbalik (bila tanpa argumen di TTY, wizard menampilkan daftar timestamp backup untuk dipilih).
7. **Logging penuh:** seluruh langkah terekam di `~/.local/state/nuri/install-<timestamp>.log` (kecuali saat `--dry-run`).

---

## 9. Struktur Direktori

```text
nuri/
├── README.md
├── LICENSE
├── install.sh                         # Pure Bash entrypoint (Interactive + CLI flags)
│
├── installer/
│   ├── lib/
│   │   ├── ui.sh                      # ANSI logger, menu_select, menu_multi_toggle, run_cmd
│   │   ├── wizard.sh                  # Alur interaktif Step 0–8 & ringkasan rencana
│   │   ├── checks.sh                  # Pre-flight, deteksi Hyprland/konflik, doas/sudo
│   │   ├── packages.sh                # Parser *.list (pacman & optional external/AUR)
│   │   ├── deploy.sh                  # Isolated/Primary/Promote, allowlist, backup & rollback
│   │   ├── services.sh                # Integrasi Dinit system/user
│   │   └── verify.sh                  # niri validate, bash -n, audit executable & binary
│   └── packages/
│       ├── core-repo.list
│       ├── cli-tui-repo.list
│       └── external-aur.list
│
├── config/                            # Single source of truth
│   ├── niri/
│   ├── waybar/
│   ├── rofi/
│   ├── mako/
│   ├── swaylock/
│   ├── swayidle/
│   ├── wlogout/
│   ├── foot/
│   ├── fish/
│   ├── starship/
│   ├── yazi/
│   ├── nvim/                          # Opsional (bisa di-toggle / --skip nvim)
│   ├── lazygit/                       # Opsional
│   ├── xdg-desktop-portal/            # niri-portals.conf
│   └── wallust/
│       ├── wallust.toml
│       └── templates/
│
├── themes/
│   └── nuri-pastel/
│       ├── palettes/
│       │   ├── dark/                  # Static fallback identik output Wallust
│       │   └── light/
│       ├── gtk/
│       └── kvantum/
│
├── scripts/
│   ├── session/                       # nuri-session, nuri-run, nuri-isolated
│   ├── theming/                       # nuri-theme (apply/mode/reset/restore)
│   ├── power/                         # nuri-power (lock/suspend/reboot/poweroff)
│   ├── audio/
│   ├── network/                       # ConnMan + Rofi
│   ├── bluetooth/                     # BlueZ + Rofi
│   └── system/                        # nuri-mem (audit PSS), nuri-doctor
│
├── assets/
│   ├── wallpapers/
│   └── branding/
│
└── docs/
    ├── architecture.md                # Dokumen arsitektur kanonis
    ├── IMPLEMENTATION_PLAN.md
    ├── keybindings.md
    ├── coexistence.md                 # Panduan uji Isolated → Promote ke Primary
    ├── troubleshooting.md
    └── benchmarks.md                  # Catatan hasil ukur idle RAM
```

---

## 10. Aturan Integrasi & Anti-Footgun

- **Wrapper daya `nuri-power` wajib dipakai oleh `wlogout` dan `swayidle`:** memanggil `swaylock` sebelum `suspend`, lalu deteksi berjenjang: `zzz` (prioritas non-systemd) → `loginctl suspend` (hanya jika `elogind` tersedia) → notifikasi `mako` & exit non-zero bila tidak ada handler aman (dilarang menulis `/sys/power/state` mentah secara diam-diam). Aksi `poweroff`/`reboot` dijalankan lewat izin eksplisit `doas`/`sudo`.
- **Isolasi portal:** `niri-portals.conf` mengarahkan FileChooser ke `gtk` dan ScreenCast ke `gnome`; pastikan `DBUS_SESSION_BUS_ADDRESS`, `XDG_RUNTIME_DIR`, `WAYLAND_DISPLAY`, dan `XDG_CURRENT_DESKTOP=niri` diekspor sebelum portal aktif.
- **Pisahkan config & generated file:** template Wallust berada di `config/wallust/templates/`, sedangkan file hasil generate berada di `~/.cache/nuri/theme/`.
- **Jaga `cliphist` ramping:** batasi jumlah entri dan ukuran gambar agar RAM dan cache tidak membengkak.
- **Satu sumber `TLP`:** pastikan tidak ada `power-profiles-daemon` atau `auto-cpufreq` aktif bersamaan.
- **Jangan abaikan kegagalan parsial:** installer melaporkan status tiap modul dan paket dengan jelas (terutama paket `external-aur.list`) tanpa menghapus konfigurasi yang sudah berhasil dipasang.

---

## 11. Checklist Validasi Implementasi

1. **Interactive wizard & non-TTY safety:** uji `./install.sh` di TTY (termasuk tombol `b` kembali, toggle checklist, `d` dry-run, dan `Ctrl+C`), lalu uji pemanggilan non-TTY tanpa flag wajib serta dengan `--yes`.
2. **Coexistence & hard allowlist:** uji `./install.sh --dry-run --isolated` lalu `--isolated` di samping setup Hyprland aktif; pastikan tidak ada perubahan di luar allowlist `~/.config/nuri`, `~/.cache/nuri`, dan `~/.local/state/nuri` (serta `niri-portals.conf` hanya bila diaktifkan).
3. **Promosi & rollback:** uji `--promote` di akun/home uji, jalankan dua kali untuk verifikasi idempotensi, lalu uji `--rollback` untuk memastikan `LINK_NEW`, `LINK_REPL`, dan `FILE_REPL` pulih sempurna.
4. **Session & daya tanpa `login1`:** uji login → logout → re-login via Ly + Turnstile + `seatd` + Dinit user services, serta `lock`, lid-close, `suspend`, `reboot`, dan `poweroff` via `nuri-power` + `wlogout`.
5. **Portal & VA-API:** uji screencasting (`xdg-desktop-portal-gnome`), file chooser (`gtk`), dan `wl-screenrec` (VA-API); pastikan portal hanya berjalan saat dibutuhkan.
6. **Wallust & fallback:** verifikasi flag config & template pada versi `wallust` terpasang, uji wallpaper gelap, terang, dan sangat jenuh, serta pastikan `nuri-theme reset` mengembalikan Nuri Pastel penuh.
7. **Audit RAM < 1 GB:** lakukan *cold login* idle 60 detik, catat `free -h` dan `nuri-mem` (PSS), lalu simpan hasilnya di `docs/benchmarks.md`.