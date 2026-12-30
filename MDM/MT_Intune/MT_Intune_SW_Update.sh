#!/bin/bash

# --- Célkönyvtárak és útvonalak ---
INSTALLOMATOR_DIR="/usr/local/Installomator"
INSTALLED_DIR="$INSTALLOMATOR_DIR/installed"
VFA_SCRIPT="$INSTALLOMATOR_DIR/MT_Intune_VFA.sh"
INSTALLOMATOR_SCRIPT="$INSTALLOMATOR_DIR/Installomator.sh"

# --- Segédfüggvények (Intune-barát tiszta logolás, ANSI kódok és 'echo -e' nélkül) ---
log_format()  { printf "[%s] [%-7s] %s\n" "$(date '+%Y-%m-%d %H:%M:%S')" "$1" "$2"; }
log_info()    { log_format "INFO" "$1"; }
log_success() { log_format "SUCCESS" "$1"; }
log_warn()    { log_format "WARN" "$1" >&2; }
log_error()   { log_format "ERROR" "$1" >&2; exit 1; }

# --- 1. Hálózat és DNS ellenőrzése (Max 30 másodpercig vár az internetkapcsolatra) ---
check_network() {
    local count=0
    while ! curl -s -I --connect-timeout 5 "https://raw.githubusercontent.com" >/dev/null; do
        if [ $count -ge 6 ]; then
            log_error "Nincs internetkapcsolat vagy a GitHub nem érhető el. Kilépés."
        fi
        log_warn "A hálózati kapcsolat még nem épült fel, várakozás... (5s)"
        sleep 5
        ((count++))
    done
}

# --- 2. Bejelentkezett felhasználó ellenőrzése (Root session hiba kivédése) ---
check_user() {
    local current_user
    current_user=$(scutil <<< "show State:/Users/ConsoleUser" | awk '/Name :/ { print $3 }')
    
    if [[ -z "$current_user" || "$current_user" == "loginwindow" || "$current_user" == "root" || "$current_user" == "_mbsetupuser" ]]; then
        log_warn "Nincs aktív bejelentkezett felhasználó (aktuális: $current_user). Csak háttér-telepítés lehetséges."
        export SYSTEMOWNER=1
    fi
}

# --- 3. Intelligens ETag-alapú letöltés (GitHub CDN kompatibilis cache ellenőrzés) ---
download_etag_check() {
    local local_file="$1"
    local url="$2"
    local etag_file="${local_file}.etag"
    local remote_etag
    
    # Csak a HTTP fejlécet kérjük le (HEAD kérés, rendkívül gyors, < 1 KB sávszélesség)
    # A tr és sed megtisztítja az ETag hash-t a sallangoktól (pl. weak ETag "W/", idézőjelek, whitespace)
    remote_etag=$(curl -s -L -I --connect-timeout 10 "$url" | grep -i "^etag:" | tr -d '\r\n"' | sed 's/[Ee][Tt][Aa][Gg]://g' | sed 's/[Ww]\///g' | xargs)

    # Ha hálózati hiba miatt nem sikerült lekérni a távoli ETag-et, de a helyi fájl már megvan, használjuk azt
    if [ -z "$remote_etag" ]; then
        if [ -f "$local_file" ]; then
            log_warn "Nem sikerült lekérni a távoli ETag-et ($(basename "$local_file")). A meglévő helyi fájlt használom."
            return
        fi
        
        # Ha a helyi fájl sincs meg, akkor megpróbáljuk teljesen letölteni
        log_warn "Távoli ETag sikertelen és a helyi fájl hiányzik. Teljes letöltés indítása..."
        if curl -s -L -f --connect-timeout 15 "$url" -o "$local_file"; then
            chmod 755 "$local_file"
            log_success "Sikeresen letöltve: $(basename "$local_file")"
        else
            log_error "Nem sikerült letölteni az állományt: $url"
        fi
        return
    fi

    # Ha megvan a helyi fájl és a hozzá tartozó .etag fájl is, összehasonlítjuk őket
    if [ -f "$local_file" ] && [ -f "$etag_file" ]; then
        local local_etag
        local_etag=$(cat "$etag_file")

        if [ "$remote_etag" == "$local_etag" ]; then
            log_info "A helyi fájl naprakész: $(basename "$local_file")"
            return
        fi
    fi

    # Ha eltér az ETag, vagy hiányzik valami -> Letöltés .tmp-be, majd csere
    log_info "Új verzió észlelve vagy a helyi fájl hiányzik: $(basename "$local_file"). Letöltés..."
    local temp_file="${local_file}.tmp"
    if curl -s -L -f --connect-timeout 15 "$url" -o "$temp_file"; then
        mv "$temp_file" "$local_file"
        chmod 755 "$local_file"
        echo "$remote_etag" > "$etag_file"
        log_success "Sikeresen frissítve: $(basename "$local_file")"
    else
        rm -f "$temp_file"
        log_error "Hiba a letöltés során: $url"
    fi
}

# --- Fő folyamat végrehajtása ---

check_network
check_user

# Alapkönyvtár létrehozása és a scriptek frissítése ETag ellenőrzéssel
mkdir -p "$INSTALLOMATOR_DIR"
download_etag_check "$VFA_SCRIPT" "https://raw.githubusercontent.com/TRIMDMSupport/InstallomatorMT/refs/heads/newLabels/MDM/MT_Intune/MT_Intune_VFA.sh"
download_etag_check "$INSTALLOMATOR_SCRIPT" "https://raw.githubusercontent.com/TRIMDMSupport/InstallomatorMT/refs/heads/newLabels/build/Installomator.sh"

# Telepített label-ök mappájának ellenőrzése
if [ ! -d "$INSTALLED_DIR" ]; then
    log_info "A megadott mappa nem létezik vagy üres: $INSTALLED_DIR"
    exit 0
fi

# Iterálás a telepített szoftverek fájljain
for FILE in "$INSTALLED_DIR"/*; do
    # Globbing kezelés üres könyvtár esetére
    [ -e "$FILE" ] || continue
    
    if [ -f "$FILE" ]; then
        FILENAME=$(basename "$FILE")

        if [[ ! "$FILENAME" =~ _local ]]; then
            log_info "Feldolgozandó szoftver: $FILENAME"
            # Meghívjuk a frissített VFA MDM scriptet
            "$VFA_SCRIPT" "$FILENAME" "https://raw.githubusercontent.com/TRIMDMSupport/InstallomatorMT/refs/heads/newLabels/MDM/MT_Intune/Icons/${FILENAME}.png"
        else
            log_info "Szoftver kihagyása (_local jelölő): $FILENAME"
        fi
    fi
done

log_success "Minden feladat sikeresen végrehajtva."
