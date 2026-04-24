#!/usr/bin/env bash
# hunt.sh installer — installs required and optional dependencies
set -euo pipefail

BANNER="
  ╦ ╦╦ ╦╔╗╔╔╦╗
  ╠═╣║ ║║║║ ║
  ╩ ╩╚═╝╝╚╝ ╩  Bug Bounty Hunter
  install.sh
"
echo "$BANNER"

REQUIRED="curl nmap jq git python3"
OPTIONAL_MSG="Optional tools for full functionality: httpx nuclei subfinder katana dalfox ffuf sqlmap gau waybackurls trufflehog amass"

if command -v apt-get &>/dev/null; then
    echo "[*] Detected apt (Debian/Ubuntu/Kali/Parrot)"
    sudo apt-get update -qq
    sudo apt-get install -y curl nmap jq git python3 python3-pip golang 2>/dev/null || true
    # ProjectDiscovery tools via go install
    go install github.com/projectdiscovery/httpx/cmd/httpx@latest 2>/dev/null || true
    go install github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest 2>/dev/null || true
    go install github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest 2>/dev/null || true
    go install github.com/projectdiscovery/katana/cmd/katana@latest 2>/dev/null || true
    go install github.com/projectdiscovery/dnsx/cmd/dnsx@latest 2>/dev/null || true
    go install github.com/hahwul/dalfox/v2@latest 2>/dev/null || true
    go install github.com/ffuf/ffuf/v2@latest 2>/dev/null || true
    pip3 install trufflehog 2>/dev/null || sudo snap install trufflehog 2>/dev/null || true
    go install github.com/lc/gau/v2/cmd/gau@latest 2>/dev/null || true
    go install github.com/tomnomnom/waybackurls@latest 2>/dev/null || true
    pip3 install sqlmap 2>/dev/null || true

elif command -v pacman &>/dev/null; then
    echo "[*] Detected pacman (Arch/BlackArch)"
    sudo pacman -Sy --noconfirm curl nmap jq git python go 2>/dev/null || true
    # BlackArch has most tools packaged
    sudo pacman -Sy --noconfirm httpx nuclei subfinder katana dalfox ffuf sqlmap 2>/dev/null || true
    go install github.com/trufflesecurity/trufflehog/v3@latest 2>/dev/null || true
    go install github.com/lc/gau/v2/cmd/gau@latest 2>/dev/null || true
    go install github.com/tomnomnom/waybackurls@latest 2>/dev/null || true

elif command -v dnf &>/dev/null; then
    echo "[*] Detected dnf (Fedora/RHEL)"
    sudo dnf install -y curl nmap jq git python3 golang 2>/dev/null || true
    go install github.com/projectdiscovery/httpx/cmd/httpx@latest 2>/dev/null || true
    go install github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest 2>/dev/null || true
    go install github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest 2>/dev/null || true
    go install github.com/projectdiscovery/katana/cmd/katana@latest 2>/dev/null || true
    go install github.com/hahwul/dalfox/v2@latest 2>/dev/null || true
    go install github.com/ffuf/ffuf/v2@latest 2>/dev/null || true
    go install github.com/trufflesecurity/trufflehog/v3@latest 2>/dev/null || true
    go install github.com/lc/gau/v2/cmd/gau@latest 2>/dev/null || true
    go install github.com/tomnomnom/waybackurls@latest 2>/dev/null || true
    pip3 install sqlmap 2>/dev/null || true

elif command -v brew &>/dev/null; then
    echo "[*] Detected Homebrew (macOS)"
    brew install curl nmap jq git python3 go 2>/dev/null || true
    brew tap projectdiscovery/tap 2>/dev/null || true
    brew install httpx nuclei subfinder katana dnsx 2>/dev/null || true
    go install github.com/hahwul/dalfox/v2@latest 2>/dev/null || true
    go install github.com/ffuf/ffuf/v2@latest 2>/dev/null || true
    go install github.com/trufflesecurity/trufflehog/v3@latest 2>/dev/null || true
    go install github.com/lc/gau/v2/cmd/gau@latest 2>/dev/null || true
    go install github.com/tomnomnom/waybackurls@latest 2>/dev/null || true
    pip3 install sqlmap 2>/dev/null || true

else
    echo "[!] Unknown package manager. Install manually: $REQUIRED"
    echo "[!] $OPTIONAL_MSG"
fi

# Ensure ~/go/bin is on PATH for go-installed tools
if [[ ":$PATH:" != *":$HOME/go/bin:"* ]]; then
    echo ""
    echo "[!] Add Go binaries to your PATH:"
    echo "    echo 'export PATH=\$PATH:\$HOME/go/bin' >> ~/.bashrc && source ~/.bashrc"
fi

# Install hunt.sh itself
INSTALL_DIR="/usr/local/share/hunt"
BIN="/usr/local/bin/hunt"
sudo mkdir -p "$INSTALL_DIR"
sudo cp -r . "$INSTALL_DIR/"
sudo ln -sf "$INSTALL_DIR/hunt.sh" "$BIN"
sudo chmod +x "$BIN" "$INSTALL_DIR/hunt.sh"

echo ""
echo "[+] Installed! Run with: hunt --help"
echo "[!] $OPTIONAL_MSG"
