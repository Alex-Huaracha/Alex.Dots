#!/bin/bash

# ============================================
# Alex.Dots - Symlink configs into place
# ============================================
# Links every config in this repo to where its app expects it.
# Idempotent: existing files are backed up with a timestamp first.
# Usage: ./link.sh [--dry-run]
#   --dry-run  Print what would change without touching anything
# ============================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m'

info()    { echo -e "${BLUE}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[OK]${NC} $1"; }
warn()    { echo -e "${YELLOW}[WARN]${NC} $1"; }
error()   { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }
dry()     { echo -e "${YELLOW}[DRY]${NC} $1"; }

# ============================================
# Parse flags
# ============================================
DRY_RUN=false
for arg in "$@"; do
    case "$arg" in
        --dry-run|-n) DRY_RUN=true ;;
        -h|--help)    echo "Usage: ./link.sh [--dry-run]"; exit 0 ;;
        *)            error "Unknown option: $arg" ;;
    esac
done

# ============================================
# Where this repo lives
# ============================================
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ============================================
# Detect OS (paths differ across platforms)
# ============================================
detect_os() {
    if [[ "$OSTYPE" == "darwin"* ]]; then
        OS="macos"
    elif [[ "$OSTYPE" == "linux-gnu"* ]]; then
        if grep -qi microsoft /proc/version 2>/dev/null; then
            OS="wsl"
        else
            OS="linux"
        fi
    else
        error "Unsupported OS: $OSTYPE"
    fi
    info "Detected OS: $OS"
}

# ============================================
# Link a source in this repo to a target path
#   - already a symlink to src    -> skip
#   - symlink pointing elsewhere  -> warn with its old target, replace
#   - real file/dir               -> back up with a timestamp, replace
# ============================================
link() {
    local src="$1"
    local dst="$2"

    if [[ -L "$dst" ]]; then
        local current
        current="$(readlink "$dst")"
        if [[ "$current" == "$src" ]]; then
            success "Already linked: $dst"
            return
        fi
        warn "$dst pointed to $current (replacing)"
        if $DRY_RUN; then
            dry "Remove symlink $dst"
        else
            rm "$dst"
        fi
    elif [[ -e "$dst" ]]; then
        local backup="${dst}.backup.$(date +%Y%m%d%H%M%S)"
        if $DRY_RUN; then
            dry "Back up $dst -> $backup"
        else
            warn "Backing up $dst -> $backup"
            mv "$dst" "$backup"
        fi
    fi

    if $DRY_RUN; then
        dry "Link $dst -> $src"
    else
        mkdir -p "$(dirname "$dst")"
        ln -s "$src" "$dst"
        success "Linked $dst"
    fi
}

# ============================================
# Create all symlinks
# ============================================
create_symlinks() {
    info "Linking configs..."

    link "$DOTFILES_DIR/config/zsh/.zshrc"                  "$HOME/.zshrc"
    link "$DOTFILES_DIR/config/starship/starship.toml"      "$HOME/.config/starship.toml"
    link "$DOTFILES_DIR/config/git/.gitconfig.local"        "$HOME/.gitconfig.local"
    link "$DOTFILES_DIR/config/nvim"                        "$HOME/.config/nvim"
    link "$DOTFILES_DIR/config/tmux/tmux.conf"              "$HOME/.config/tmux/tmux.conf"
    link "$DOTFILES_DIR/config/tmux/keybindings.conf"       "$HOME/.config/tmux/keybindings.conf"

    # lazygit uses a different path on macOS
    if [[ "$OS" == "macos" ]]; then
        link "$DOTFILES_DIR/config/lazygit/config.yml" "$HOME/Library/Application Support/lazygit/config.yml"
    else
        link "$DOTFILES_DIR/config/lazygit/config.yml" "$HOME/.config/lazygit/config.yml"
    fi

    # ghostty: macOS only
    if [[ "$OS" == "macos" ]]; then
        link "$DOTFILES_DIR/config/ghostty/config" "$HOME/.config/ghostty/config"
    fi

    # zed: same path on macOS and Linux
    link "$DOTFILES_DIR/config/zed/settings.json" "$HOME/.config/zed/settings.json"

    # herdr: same path on macOS and Linux
    link "$DOTFILES_DIR/config/herdr/config.toml" "$HOME/.config/herdr/config.toml"

    # Claude Code — only statusline.sh; settings.json and CLAUDE.md are
    # owned by gentle-ai and live in ~/.claude, not here.
    link "$DOTFILES_DIR/config/claude-code/statusline.sh"  "$HOME/.claude/statusline.sh"
}

# ============================================
# Make sure ~/.gitconfig pulls in the tracked .gitconfig.local
# (your name/email stay in ~/.gitconfig, untracked)
# ============================================
link_git_include() {
    if [[ -f "$HOME/.gitconfig" ]] && grep -q "gitconfig.local" "$HOME/.gitconfig"; then
        success "~/.gitconfig already includes .gitconfig.local"
    elif $DRY_RUN; then
        dry "Add .gitconfig.local include to ~/.gitconfig"
    else
        printf '[include]\n    path = ~/.gitconfig.local\n' >> "$HOME/.gitconfig"
        success "Added .gitconfig.local include to ~/.gitconfig"
    fi
}

# ============================================
# Create an empty ~/.zshrc.local if missing.
# ~/.zshrc is a symlink into this repo, so anything an installer
# (nvm, bun, conda, ...) appends to it lands in the repo. Machine-specific
# lines belong in ~/.zshrc.local instead, which .zshrc sources at the end.
# ============================================
ensure_zshrc_local() {
    local f="$HOME/.zshrc.local"
    if [[ -e "$f" ]]; then
        success "~/.zshrc.local exists"
    elif $DRY_RUN; then
        dry "Create $f"
    else
        cat > "$f" <<'EOF'
# ~/.zshrc.local — machine-specific config (not tracked in Alex.Dots).
# Sourced at the end of ~/.zshrc. If an installer appends lines to
# ~/.zshrc (a symlink into the repo), move them here.
EOF
        success "Created ~/.zshrc.local"
    fi
}

main() {
    $DRY_RUN && info "Dry run: nothing will be changed"
    detect_os
    create_symlinks
    link_git_include
    ensure_zshrc_local
    echo ""
    if $DRY_RUN; then
        success "Dry run complete. Run without --dry-run to apply."
    else
        success "Done. Restart your terminal to apply."
    fi
}

main
