# Alex.Dots

Personal config files for macOS and Linux/WSL. Just configs — one script to symlink them into place.

## What's included

| Tool | Description |
|------|-------------|
| Zsh | Shell config (`.zshrc`) |
| Starship | Cross-shell prompt |
| Neovim | LazyVim-based config |
| Tmux | Terminal multiplexer (prefix: `Ctrl+a`) |
| Ghostty | Terminal emulator (macOS) |
| Zed | Code editor (`settings.json`, overrides only) |
| Herdr | Terminal workspace for AI agents (prefix: `Ctrl+Space`) |
| Lazygit | Git TUI |
| Git | Shared settings (`.gitconfig.local`) |
| Claude Code | `statusline.sh` (settings + instructions are managed by gentle-ai) |

## Usage

```bash
git clone https://github.com/<your-user>/Alex.Dots.git
cd Alex.Dots
./link.sh --dry-run   # preview what would change
./link.sh             # apply
```

`link.sh` symlinks every config to where its app expects it (`~/.zshrc`, `~/.config/nvim/`, etc.). It only creates symlinks — it does not install packages, plugins, or runtimes. Existing files are backed up with a timestamp before linking; a symlink pointing somewhere else is reported (with its old target) before being replaced. Targets already linked are left alone, so you can re-run it anytime.

The tools themselves (zsh, neovim, tmux, starship, lazygit, …) you install however you like on each machine.

## Machine-specific shell config

`~/.zshrc` is a symlink into this repo, so when an installer (nvm, bun, conda, …) appends lines to it, they land in the repo as uncommitted changes. Move those lines to `~/.zshrc.local` (untracked, sourced at the end of `.zshrc`). `link.sh` creates an empty one if it does not exist.

## Structure

```
config/
  zsh/          # .zshrc
  starship/     # starship.toml
  nvim/         # LazyVim config (plugins, keymaps, options)
  tmux/         # tmux.conf + keybindings.conf
  ghostty/      # config (macOS)
  zed/          # settings.json
  herdr/        # config.toml
  lazygit/      # config.yml
  git/          # .gitconfig.local
  claude-code/  # statusline.sh
link.sh         # symlinks configs into place
```

## Git config

Your name/email live in `~/.gitconfig` (untracked, per-machine). `link.sh` makes sure it includes the tracked `~/.gitconfig.local`, which holds the shared settings (editor, merge style, push behavior, colors). Personal info never enters the repo.

Set your identity once per machine:

```bash
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
```

## Adding a new config

1. Create `config/<tool>/` with your config files.
2. Add a `link` line in `create_symlinks()` in `link.sh`.
