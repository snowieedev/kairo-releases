#!/usr/bin/env sh
set -eu

REPO="snowieedev/kairo-releases"
INSTALL_DIR="${KAIRO_INSTALL_DIR:-$HOME/.local/bin}"
BIN_PATH="$INSTALL_DIR/kairo"

log() {
  printf '%s\n' "$*"
}

fail() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

detect_os() {
  os="$(uname -s)"
  case "$os" in
    Darwin) echo "darwin" ;;
    Linux) echo "linux" ;;
    *) fail "Unsupported OS: $os (use install.ps1 on Windows)" ;;
  esac
}

detect_arch() {
  arch="$(uname -m)"
  case "$arch" in
    x86_64|amd64) echo "x64" ;;
    arm64|aarch64) echo "arm64" ;;
    *) fail "Unsupported CPU architecture: $arch" ;;
  esac
}

sha256_file() {
  file="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$file" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$file" | awk '{print $1}'
  else
    echo ""
  fi
}

add_to_path() {
  case ":$PATH:" in
    *":$INSTALL_DIR:"*) return 0 ;;
  esac

  export PATH="$INSTALL_DIR:$PATH"
  line="export PATH=\"$INSTALL_DIR:\$PATH\""

  for profile in "$HOME/.zshrc" "$HOME/.bashrc" "$HOME/.profile"; do
    if [ -f "$profile" ]; then
      if ! grep -F "$INSTALL_DIR" "$profile" >/dev/null 2>&1; then
        printf '\n# Added by Kairo installer\n%s\n' "$line" >> "$profile"
        log "Added $INSTALL_DIR to PATH in $profile"
      fi
    fi
  done

  if [ ! -f "$HOME/.zshrc" ] && [ ! -f "$HOME/.bashrc" ] && [ ! -f "$HOME/.profile" ]; then
    printf '\n# Added by Kairo installer\n%s\n' "$line" >> "$HOME/.profile"
    log "Added $INSTALL_DIR to PATH in $HOME/.profile"
  fi
}

main() {
  os="$(detect_os)"
  arch="$(detect_arch)"
  asset="kairo-$os-$arch"
  base_url="https://github.com/$REPO/releases/latest/download"
  asset_url="$base_url/$asset"
  sums_url="$base_url/SHA256SUMS"

  mkdir -p "$INSTALL_DIR"
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' EXIT

  log "Installing Kairo ($os/$arch) into $INSTALL_DIR..."

  curl -fsSL "$asset_url" -o "$tmp_dir/$asset" || fail "Failed to download $asset from $asset_url. Check https://github.com/$REPO/releases"

  if curl -fsSL "$sums_url" -o "$tmp_dir/SHA256SUMS" 2>/dev/null; then
    expected="$(grep -E "[[:space:]]$asset$" "$tmp_dir/SHA256SUMS" | awk '{print $1}' | head -n 1 || true)"
    if [ -n "$expected" ]; then
      actual="$(sha256_file "$tmp_dir/$asset")"
      if [ -n "$actual" ] && [ "$actual" != "$expected" ]; then
        fail "Checksum mismatch for $asset (expected $expected, got $actual)"
      fi
      log "Verified SHA256 checksum for $asset."
    fi
  fi

  mv "$tmp_dir/$asset" "$BIN_PATH"
  chmod +x "$BIN_PATH"

  add_to_path

  log ""
  log "Installed Kairo to $BIN_PATH"
  "$BIN_PATH" --version
  log "If 'kairo' is not found in your current shell, reopen your terminal or run:"
  log "  export PATH=\"$INSTALL_DIR:\$PATH\""
}

main "$@"
