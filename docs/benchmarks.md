# Nuri — Idle RAM Benchmarks

> Dokumen ini mencatat hasil pengukuran **cold-login idle RAM** terhadap target **`< 1024 MiB`** (`< 1 GB`).
> Semua nilai di bawah masih berstatus **Pending measurement** — dilarang mengisi angka perkiraan atau mengarang hasil uji.

## Metodologi Pengukuran

1. Login ke sesi **standalone Nuri** (mode `isolated` atau `primary`, bukan *nested* di bawah Hyprland) tanpa membuka aplikasi tambahan.
2. Tunggu **30–60 detik** hingga seluruh daemon `spawn-at-startup` stabil.
3. Catat keluaran `free -h` (kolom `used` dan `available`).
4. Jalankan audit PSS userspace:
   ```sh
   ./scripts/system/nuri-mem
   ./scripts/system/nuri-mem --json
   ```
5. Pastikan tidak ada proses duplikat (`pipewire`, `wireplumber`, `mako`, `waybar`) dan periksa apakah `xdg-desktop-portal-gnome` masih standby/belum aktif sebelum screencasting.

## Profil Perangkat & Session

| Parameter | Nilai |
|---|---|
| Tanggal pengukuran | Pending measurement |
| Distribusi / Kernel | Pending measurement |
| Init / Session stack | Pending measurement |
| Versi `niri` / `waybar` | Pending measurement |
| Mode deploy (`isolated` / `primary`) | Pending measurement |
| GPU / Driver | Pending measurement |
| Total RAM | Pending measurement |

## Ringkasan Pengukuran

| Metrik | Target | Hasil Terukur |
|---|---|---|
| `free -h` (`used`) | `< 1024 MiB` | Pending measurement |
| `free -h` (`available`) | — | Pending measurement |
| Total tracked PSS (`nuri-mem`) | `< 1024 MiB` (estimasi arsitektur: ~180–400 MiB) | Pending measurement |

## Rincian PSS per Komponen (`nuri-mem`)

| Komponen | Jumlah Proses | PSS (MiB) |
|---|---|---|
| `niri` | Pending | Pending measurement |
| `waybar` | Pending | Pending measurement |
| `awww-daemon` | Pending | Pending measurement |
| `mako` | Pending | Pending measurement |
| `swayidle` | Pending | Pending measurement |
| `wl-paste` / `cliphist` | Pending | Pending measurement |
| `polkit-gnome` | Pending | Pending measurement |
| `gnome-keyring-daemon` | Pending | Pending measurement |
| `pipewire` / `wireplumber` | Pending | Pending measurement |
| `xdg-desktop-portal*` | Pending | Pending measurement |
