-- Nuri — Minimal opt-in Neovim configuration (no plugin manager bootstrap)
-- No network access or automatic downloads are triggered on startup.

vim.g.mapleader = " "
vim.g.maplocalleader = " "

local opt = vim.opt
opt.number = true
opt.relativenumber = true
opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
opt.smartindent = true
opt.wrap = false
opt.ignorecase = true
opt.smartcase = true
opt.termguicolors = true
opt.signcolumn = "yes"
opt.scrolloff = 6
opt.splitright = true
opt.splitbelow = true
opt.updatetime = 300
opt.undofile = true

-- Use Wayland clipboard when wl-copy is available.
if vim.fn.executable("wl-copy") == 1 and vim.fn.executable("wl-paste") == 1 then
    opt.clipboard = "unnamedplus"
end

-- Minimal keymaps
vim.keymap.set("n", "<Esc>", "<cmd>nohlsearch<CR>", { desc = "Clear search highlight" })
vim.keymap.set("n", "<leader>w", "<cmd>write<CR>", { desc = "Save file" })
vim.keymap.set("n", "<leader>q", "<cmd>quit<CR>", { desc = "Quit window" })
