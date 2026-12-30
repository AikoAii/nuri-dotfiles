# Nuri — Keybindings Reference

> Referensi ini sinkron dengan [keybinds.kdl](../config/niri/keybinds.kdl).
> Di dalam sesi Niri, cheatsheet dinamis juga dapat dibuka kapan saja dengan **`Super + /`** (`nuri-menu keybinds`).
>
> Catatan: di config KDL Niri, `Mod` = `Super` (pada sesi standalone) atau `Alt` saat diuji *nested* di bawah compositor lain.

## Aplikasi & CLI/TUI

| Keybind | Aksi | Perintah |
|---|---|---|
| `Super + Return` | Terminal (`foot` / `$TERMINAL`) | `nuri-menu terminal` |
| `Super + D` | App Launcher (`rofi`) | `nuri-menu apps` |
| `Super + Shift + D` | Quick Menu Hub | `nuri-menu hub` |
| `Super + E` | File Manager TUI (`yazi`) | `nuri-menu fm` |
| `Ctrl + Shift + Esc` | System Monitor (`htop`) | `nuri-menu monitor` |
| `Super + Shift + A` | Audio Mixer TUI (`wiremix`, fallback `alsamixer`) | `nuri-menu audio` |
| `Super + Alt + W` | Network Menu (`connmanctl` → `nmcli` fallback) | `nuri-net menu` |
| `Super + Alt + B` | Bluetooth Menu (`bluetoothctl`) | `nuri-bt menu` |

## Overview & Window Lifecycle

| Keybind | Aksi |
|---|---|
| `Super + Tab` | Toggle Niri Overview (`toggle-overview`) |
| `Super + Q` | Close Window (`close-window`) |
| `Super + F` | Maximize Column (`maximize-column`) |
| `Alt + Return` | Fullscreen Window (`fullscreen-window`) |
| `Super + Space` | Toggle Floating (`toggle-window-floating`) |
| `Super + Shift + Space` | Switch Focus Tile ↔ Float |
| `Super + C` | Center Column (`center-column`) |

## Navigasi, Move & Scrollable Strip

| Keybind | Aksi |
|---|---|
| `Super + ← / →` atau `H / L` | Fokus kolom kiri / kanan |
| `Super + ↑ / ↓` atau `K / J` | Fokus window atas / bawah |
| `Super + Home / End` | Fokus kolom pertama / terakhir |
| `Super + Shift + ← / →` atau `Shift + H` | Pindah kolom kiri / kanan |
| `Super + Shift + ↑ / ↓` atau `Shift + K / J` | Pindah window atas / bawah |
| `Super + [` / `]` | Consume / Expel window ke/dari kolom kiri/kanan |
| `Super + R` | Cycle column width preset (`33%` / `50%` / `66%`) |
| `Super + Shift + R` | Cycle window height preset (`50%` / `100%`) |
| `Super + -` / `=` | Perkecil / perbesar lebar kolom `10%` |
| `Super + Shift + -` / `=` | Perkecil / perbesar tinggi window `10%` |

## Workspaces

| Keybind | Aksi |
|---|---|
| `Super + Page_Down / Page_Up` | Workspace bawah / atas |
| `Super + Ctrl + ↓ / ↑` | Workspace bawah / atas |
| `Super + Ctrl + Shift + ↓ / ↑` | Pindah kolom ke workspace bawah / atas |
| `Super + Mouse Scroll ↓ / ↑` | Workspace bawah / atas (`cooldown-ms=150`) |
| `Super + [1–9]` | Pindah ke workspace `1–9` |
| `Super + Shift + [1–9]` | Pindah kolom ke workspace `1–9` |

## Screenshot, OCR & Screen Recording

| Keybind | Aksi | Keterangan |
|---|---|---|
| `Print` | Screenshot Region | Native Niri (`screenshot`) |
| `Shift + Print` | Screenshot Screen | Native Niri (`screenshot-screen`) |
| `Ctrl + Print` | Screenshot Window | Native Niri (`screenshot-window`) |
| `Super + O` | OCR Region (opsional) | `nuri-menu ocr` (`grim` + `slurp` + `tesseract`, fallback aman bila tidak lengkap) |
| `Super + Alt + R` | Toggle Screen Record (opsional) | `nuri-menu record` (`wl-screenrec`, disimpan di `~/Videos/Recordings/`) |

## Clipboard, Wallpaper & Notifikasi

| Keybind | Aksi |
|---|---|
| `Super + V` | Clipboard History (`nuri-menu clip`) |
| `Super + Shift + V` | Clear Clipboard dengan konfirmasi (`nuri-menu clip-clear`) |
| `Super + W` | Wallpaper Selector (`nuri-menu wallpaper` → `nuri-theme apply`) |
| `Super + Shift + W` | Random Wallpaper (`nuri-menu wallpaper-random`) |
| `Super + N` | Restore Notification History (`nuri-bar dnd panel`) |
| `Super + Ctrl + N` | Dismiss All Notifications (`nuri-bar dnd dismiss`) |
| `Super + Ctrl + Shift + N` | Toggle Do Not Disturb (`nuri-bar dnd toggle`) |

## Sesi, Daya & Bantuan

| Keybind | Aksi |
|---|---|
| `Super + /` | Buka Keybinds Cheatsheet (`nuri-menu keybinds`) |
| `Super + Esc` | Power Menu (`wlogout` → `nuri-power`) |
| `Super + Shift + L` | Lock Screen (`nuri-power lock`) |
| `Super + Ctrl + R` | Reload Niri Config (`niri msg action load-config-file`) |
| `Super + Shift + B` | Restart Waybar (`nuri-bar restart`) |
| `Super + Ctrl + Shift + E` | Exit Niri (`quit`) |
| `Super + F12` | Toggle Keyboard Shortcuts Inhibit (`allow-inhibiting=false`) |

## Tombol Hardware & Media (`allow-when-locked=true`)

| Tombol | Aksi |
|---|---|
| `XF86AudioRaiseVolume` / `LowerVolume` / `Mute` | `nuri-level vol-up / vol-down / vol-mute` |
| `XF86AudioMicMute` | `nuri-level mic-mute` |
| `XF86MonBrightnessUp` / `Down` | `nuri-level bri-up / bri-down` |
| `XF86AudioPlay` / `Pause` / `Next` / `Prev` | `playerctl play-pause / next / previous` |
