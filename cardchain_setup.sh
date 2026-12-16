#!/bin/bash
# ==========================================================
#  Cardchain cardtestnet-15 Otomatik Kurulum Scripti
#  Hazirlayan: OshVanK
# ==========================================================

set -e

# ---------------- Sabitler ----------------
CHAIN_ID="cardtestnet-15"
RELEASE_TAG="v0.19.0-rc2"
RELEASE_URL="https://github.com/DecentralCardGame/Cardchain/releases/download/${RELEASE_TAG}"
BINARY_URL="${RELEASE_URL}/cardchaind"
GENESIS_URL="${RELEASE_URL}/genesis.json.gz"
GENESIS_SHA256="45ee3da72e1c1b256ef1dc821587acdb8e88e159f6e927ebc52ab064f4cedfaf"
PEERS="6755d28bfae049f260da2c390063736953f4af83@152.53.103.89:32056,c828613196178f13c80f56502b126f52c3ac92d7@45.136.28.158:26656"
SEEDS=""
GO_VERSION="1.24.5"
DENOM="ubpf"
NODE_HOME="$HOME/.cardchaind"
BIN_DIR="$HOME/go/bin"
BIN="$BIN_DIR/cardchaind"

# ---------------- Renkler ----------------
RED='\033[1;31m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
BLUE='\033[1;34m'
PURPLE='\033[1;35m'
CYAN='\033[1;36m'
WHITE='\033[1;37m'
NC='\033[0m'

print_logo() {
    clear
    echo
    echo -e "${CYAN}    ___       _     __     __          _  __${NC}"
    echo -e "${CYAN}   / _ \\ ___ | |__  \\ \\   / /_ _ _ __ | |/ /${NC}"
    echo -e "${BLUE}  | | | / __|| '_ \\  \\ \\ / / _\` | '_ \\| ' / ${NC}"
    echo -e "${PURPLE}  | |_| \\__ \\| | | |  \\ V / (_| | | | | . \\ ${NC}"
    echo -e "${PURPLE}   \\___/|___/|_| |_|   \\_/ \\__,_|_| |_|_|\\_\\${NC}"
    echo
    echo -e "${YELLOW}=============================================================${NC}"
    echo -e "${WHITE}        Cardchain ${CHAIN_ID} Testnet Kurulum Scripti${NC}"
    echo -e "${WHITE}                    Hazirlayan: OshVanK${NC}"
    echo -e "${YELLOW}=============================================================${NC}"
    echo
}

step()  { echo -e "\n${GREEN}[ADIM]${NC} ${WHITE}$1${NC}"; }
info()  { echo -e "${BLUE}[BILGI]${NC} $1"; }
warn()  { echo -e "${YELLOW}[UYARI]${NC} $1"; }
fail()  { echo -e "${RED}[HATA]${NC} $1"; exit 1; }

# ---------------- Kullanici girisi ----------------
get_user_input() {
    step "Kurulum bilgileri"

    while true; do
        read -rp "$(echo -e "${CYAN}Moniker (node) adinizi girin: ${NC}")" MONIKER
        [[ -n "$MONIKER" ]] && break
        warn "Moniker bos olamaz."
    done

    read -rp "$(echo -e "${CYAN}Cuzdan adinizi girin [varsayilan: ${MONIKER}]: ${NC}")" WALLET
    WALLET=${WALLET:-$MONIKER}

    while true; do
        read -rp "$(echo -e "${CYAN}Port on eki girin (10-64 arasi, ornek 31): ${NC}")" PORT
        if ! [[ "$PORT" =~ ^[0-9]{2}$ ]] || (( PORT < 10 || PORT > 64 )); then
            warn "Gecersiz port. 10 ile 64 arasinda iki haneli bir sayi girin."
            continue
        fi
        if ss -tln 2>/dev/null | grep -qE ":${PORT}(656|657|658|060|317|090|091)\b"; then
            warn "${PORT} on ekli portlar baska bir uygulama tarafindan kullaniliyor."
            local free=""
            for p in $(seq 10 64); do
                ss -tln | grep -qE ":${p}(656|657|658|060|317|090|091)\b" || free="$free $p"
            done
            info "Bos on ekler:${free}"
            continue
        fi
        break
    done

    echo
    info "Moniker : ${WHITE}${MONIKER}${NC}"
    info "Cuzdan  : ${WHITE}${WALLET}${NC}"
    info "Port    : ${WHITE}${PORT}${NC}  (RPC: ${PORT}657, P2P: ${PORT}656)"
    info "Chain ID: ${WHITE}${CHAIN_ID}${NC}"
    echo
    read -rp "$(echo -e "${YELLOW}Bilgiler dogru mu? [e/h]: ${NC}")" confirm
    [[ "$confirm" =~ ^[eEyY]$ ]] || fail "Kurulum iptal edildi."
}

# ---------------- Paketler ----------------
install_dependencies() {
    step "Gerekli paketler kontrol ediliyor"
    local packages="curl git wget htop tmux build-essential jq make lz4 gcc unzip"
    local missing=""
    for p in $packages; do
        if ! dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed"; then
            missing="$missing $p"
        fi
    done

    if [[ -n "$missing" ]]; then
        info "Eksik paketler yukleniyor:${missing}"
        sudo apt update
        sudo apt install -y $missing
    else
        info "Tum paketler zaten yuklu, atlaniyor."
    fi
}

# ---------------- Go ----------------
install_go() {
    step "Go kontrol ediliyor (gerekli: ${GO_VERSION} veya ustu)"
    export PATH=$PATH:/usr/local/go/bin:$BIN_DIR

    if command -v go &>/dev/null; then
        local current
        current=$(go version | grep -oP 'go\K[0-9]+\.[0-9]+(\.[0-9]+)?')
        if [[ "$(printf '%s\n%s\n' "$GO_VERSION" "$current" | sort -V | head -1)" == "$GO_VERSION" ]]; then
            info "Go ${current} yuklu, atlaniyor."
            return
        fi
        warn "Go ${current} eski, ${GO_VERSION} yukleniyor."
    else
        info "Go yuklu degil, ${GO_VERSION} yukleniyor."
    fi

    cd "$HOME"
    wget -q --show-progress "https://go.dev/dl/go${GO_VERSION}.linux-amd64.tar.gz"
    sudo rm -rf /usr/local/go
    sudo tar -C /usr/local -xzf "go${GO_VERSION}.linux-amd64.tar.gz"
    rm -f "go${GO_VERSION}.linux-amd64.tar.gz"

    touch "$HOME/.bash_profile"
    grep -q "/usr/local/go/bin" "$HOME/.bash_profile" || \
        echo 'export PATH=$PATH:/usr/local/go/bin:$HOME/go/bin' >> "$HOME/.bash_profile"

    info "Kuruldu: $(go version)"
}

# ---------------- Eski kurulumu yedekle ----------------
backup_old_installation() {
    step "Eski node durduruluyor ve yedekleniyor"
    sudo systemctl stop cardchaind 2>/dev/null || true
    sudo systemctl disable cardchaind 2>/dev/null || true

    if [[ -d "$NODE_HOME" ]]; then
        BACKUP_DIR="$HOME/.cardchaind_backup_$(date +%Y%m%d_%H%M%S)"
        mv "$NODE_HOME" "$BACKUP_DIR"
        info "Eski klasor yedeklendi: ${WHITE}${BACKUP_DIR}${NC}"
    else
        BACKUP_DIR=""
        info "Eski kurulum bulunamadi."
    fi

    # v0.19+ varsayilan klasoru ~/.cardchain; gercek bir klasorse yedekle
    if [[ -d "$HOME/.cardchain" && ! -L "$HOME/.cardchain" ]]; then
        mv "$HOME/.cardchain" "$HOME/.cardchain_backup_$(date +%Y%m%d_%H%M%S)"
        info "~/.cardchain klasoru de yedeklendi."
    fi
}

# v0.19+ surumunde varsayilan klasor ~/.cardchain oldu. Komutlarin (status, keys, tx)
# --home vermeden dogru klasoru bulmasi icin kisayol olusturulur.
link_default_home() {
    ln -sfn "$NODE_HOME" "$HOME/.cardchain"
    info "Kisayol olusturuldu: ~/.cardchain -> ~/.cardchaind"
}

# ---------------- Degiskenler ----------------
set_variables() {
    step "Ortam degiskenleri ayarlaniyor"
    touch "$HOME/.bash_profile"
    sed -i '/^export WALLET=/d;/^export MONIKER=/d;/^export CARDCHAIN_/d' "$HOME/.bash_profile"
    {
        echo "export WALLET=\"$WALLET\""
        echo "export MONIKER=\"$MONIKER\""
        echo "export CARDCHAIN_CHAIN_ID=\"$CHAIN_ID\""
        echo "export CARDCHAIN_PORT=\"$PORT\""
    } >> "$HOME/.bash_profile"
    export WALLET MONIKER CARDCHAIN_CHAIN_ID="$CHAIN_ID" CARDCHAIN_PORT="$PORT"
    info "Degiskenler ~/.bash_profile dosyasina yazildi."
}

# ---------------- Binary ----------------
build_from_source() {
    warn "Hazir binary kullanilamadi, kaynak koddan derleniyor (birkac dakika surebilir)..."
    cd "$HOME"
    rm -rf Cardchain
    git clone https://github.com/DecentralCardGame/Cardchain
    cd Cardchain
    git checkout "$RELEASE_TAG"
    make install
    cd "$HOME"
}

install_binary() {
    step "cardchaind ${RELEASE_TAG} kuruluyor"
    mkdir -p "$BIN_DIR"
    local tmp="/tmp/cardchaind.$$"

    if wget -q --show-progress -O "$tmp" "$BINARY_URL" && \
       [[ "$(head -c 4 "$tmp" | tail -c 3)" == "ELF" ]]; then
        chmod +x "$tmp"
        if "$tmp" version &>/dev/null; then
            mv "$tmp" "$BIN"
        else
            rm -f "$tmp"
            build_from_source
        fi
    else
        rm -f "$tmp"
        build_from_source
    fi

    [[ -x "$BIN" ]] || fail "cardchaind kurulamadi."
    info "Versiyon: ${WHITE}$("$BIN" version 2>&1)${NC}"
}

# ---------------- Init ----------------
init_node() {
    step "Node baslatiliyor (init)"
    "$BIN" init "$MONIKER" --chain-id "$CHAIN_ID" --home "$NODE_HOME" >/dev/null 2>&1
    link_default_home

    local client="$NODE_HOME/config/client.toml"
    if [[ -f "$client" ]]; then
        sed -i "s|^chain-id *=.*|chain-id = \"$CHAIN_ID\"|" "$client"
        sed -i "s|^keyring-backend *=.*|keyring-backend = \"os\"|" "$client"
        sed -i "s|^node *=.*|node = \"tcp://localhost:${PORT}657\"|" "$client"
    fi

    # Eski cuzdan anahtarlarini yeni klasore geri tasi (cuzdanlar yeni zincirde de gecerli)
    if [[ -n "$BACKUP_DIR" ]]; then
        for k in keyring-file keyring-test keyring-os; do
            if [[ -d "$BACKUP_DIR/$k" ]]; then
                cp -r "$BACKUP_DIR/$k" "$NODE_HOME/"
                info "Eski cuzdan anahtarlari tasindi: $k"
            fi
        done
    fi
}

# ---------------- Genesis + Peer ----------------
setup_genesis_and_peers() {
    step "Genesis indiriliyor ve dogrulaniyor"
    wget -q --show-progress -O /tmp/genesis.json.gz "$GENESIS_URL" || fail "Genesis indirilemedi."
    gunzip -c /tmp/genesis.json.gz > "$NODE_HOME/config/genesis.json"
    rm -f /tmp/genesis.json.gz

    local sum
    sum=$(sha256sum "$NODE_HOME/config/genesis.json" | awk '{print $1}')
    if [[ "$sum" != "$GENESIS_SHA256" ]]; then
        fail "Genesis SHA-256 eslesmiyor! Beklenen: $GENESIS_SHA256 / Gelen: $sum"
    fi
    info "Genesis dogrulandi (SHA-256 OK)."

    step "Peer ayarlari"
    sed -i -e "s|^seeds *=.*|seeds = \"$SEEDS\"|" \
           -e "s|^persistent_peers *=.*|persistent_peers = \"$PEERS\"|" \
           "$NODE_HOME/config/config.toml"
    info "Peer'ler eklendi."
}

# ---------------- Portlar ----------------
configure_ports() {
    step "Portlar ayarlaniyor (on ek: ${PORT})"
    sed -i.bak -e "s%:1317%:${PORT}317%g;
s%:8080%:${PORT}080%g;
s%:9090%:${PORT}090%g;
s%:9091%:${PORT}091%g;
s%:8545%:${PORT}545%g;
s%:8546%:${PORT}546%g;
s%:6065%:${PORT}065%g" "$NODE_HOME/config/app.toml"

    local ext_ip
    ext_ip=$(wget -qO- eth0.me || curl -s ifconfig.me || echo "")

    sed -i.bak -e "s%:26658%:${PORT}658%g;
s%:26657%:${PORT}657%g;
s%:6060%:${PORT}060%g;
s%:26656%:${PORT}656%g;
s%:26660%:${PORT}660%g" "$NODE_HOME/config/config.toml"

    if [[ -n "$ext_ip" ]]; then
        sed -i "s%^external_address *=.*%external_address = \"${ext_ip}:${PORT}656\"%" "$NODE_HOME/config/config.toml"
        info "Dis adres: ${ext_ip}:${PORT}656"
    fi
}

# ---------------- Pruning / Gas ----------------
configure_app() {
    step "Pruning, gas ve diger ayarlar"
    local app="$NODE_HOME/config/app.toml"
    local cfg="$NODE_HOME/config/config.toml"
    sed -i -e "s/^pruning *=.*/pruning = \"custom\"/" "$app"
    sed -i -e "s/^pruning-keep-recent *=.*/pruning-keep-recent = \"100\"/" "$app"
    sed -i -e "s/^pruning-interval *=.*/pruning-interval = \"50\"/" "$app"
    sed -i "s|^minimum-gas-prices *=.*|minimum-gas-prices = \"0${DENOM}\"|" "$app"
    sed -i -e "s/^prometheus *=.*/prometheus = true/" "$cfg"
    sed -i -e "s/^indexer *=.*/indexer = \"null\"/" "$cfg"
    info "Ayarlar tamam."
}

# ---------------- Servis ----------------
create_service() {
    step "Systemd servisi olusturuluyor"
    sudo tee /etc/systemd/system/cardchaind.service > /dev/null <<EOF
[Unit]
Description=Cardchain node (${CHAIN_ID})
After=network-online.target

[Service]
User=$USER
WorkingDirectory=$NODE_HOME
ExecStart=$BIN start --home $NODE_HOME --minimum-gas-prices 0${DENOM}
Restart=on-failure
RestartSec=5
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF
    sudo systemctl daemon-reload
    sudo systemctl enable cardchaind >/dev/null 2>&1
    sudo systemctl restart cardchaind
    sleep 3
    if systemctl is-active --quiet cardchaind; then
        info "Servis calisiyor."
    else
        warn "Servis baslamadi. Loglara bakin: sudo journalctl -u cardchaind -fo cat"
    fi
}

# ---------------- Bitis ----------------
finish() {
    echo
    echo -e "${GREEN}=============================================================${NC}"
    echo -e "${WHITE}             KURULUM BASARIYLA TAMAMLANDI!${NC}"
    echo -e "${GREEN}=============================================================${NC}"
    echo
    echo -e "${CYAN}Faydali komutlar:${NC}"
    echo -e "  ${YELLOW}Loglar       :${NC} sudo journalctl -u cardchaind -fo cat"
    echo -e "  ${YELLOW}Servis durumu:${NC} sudo systemctl status cardchaind"
    echo -e "  ${YELLOW}Sync durumu  :${NC} cardchaind status 2>&1 | jq '.sync_info // .SyncInfo'"
    echo
    echo -e "${CYAN}Cuzdan:${NC}"
    echo -e "  ${YELLOW}Listele      :${NC} cardchaind keys list"
    echo -e "  ${YELLOW}Iceri aktar  :${NC} cardchaind keys add $WALLET --recover"
    echo -e "  ${YELLOW}Yeni olustur :${NC} cardchaind keys add $WALLET"
    echo
    echo -e "${CYAN}Sync tamamlaninca (catching_up: false) validator olusturma:${NC}"
    echo -e "  ${YELLOW}README'deki 'Validator olusturma' bolumune bakin.${NC}"
    echo
    [[ -n "$BACKUP_DIR" ]] && echo -e "${PURPLE}Eski cardtestnet-14 klasorunuz: ${BACKUP_DIR}${NC}\n"
}

main() {
    print_logo
    get_user_input
    install_dependencies
    install_go
    backup_old_installation
    set_variables
    install_binary
    init_node
    setup_genesis_and_peers
    configure_ports
    configure_app
    create_service
    finish
}

main
