#!/bin/bash

# =========================================================================
#  INSTALLOMATOR + SWIFT DIALOG INTUNE WRAPPER SCRIPT
#  Optimalizált, tiszta logolású, vállalati környezetre felkészített verzió
# =========================================================================

# PATH deklaráció
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

# --- 1. TISZTA ÉS OLVASHATÓ LOGOLÁS (ANSI kódok nélkül az Intune konzolhoz) ---
# Az Intune konzol nem tudja értelmezni az ANSI színkódokat (pl. \033[0;32m), 
# így azok korábban olvashatatlan karakterláncként jelentek meg a riportokban.
log_format()  { printf "[%s] [%-7s] %s\n" "$(date '+%Y-%m-%d %H:%M:%S')" "$1" "$2"; }
log_info()    { log_format "INFO" "$1"; }
log_success() { log_format "SUCCESS" "$1"; }
log_warn()    { log_format "WARN" "$1" >&2; }
log_error()   { log_format "ERROR" "$1" >&2; exit 1; }

# --- 2. CAFFEINE ÉS KILÉPÉSKEZELÉS TRAP HASZNÁLATÁVAL (Alváspreventálás) ---
# Megakadályozzuk, hogy a gép elaludjon a telepítés közben. 
# A 'trap' garantálja, hogy a háttérben futó caffeinate folyamat MINDEN kilépési ágon 
# (sikeres futás, hiba vagy megszakítás esetén is) leálljon, megelőzve az elárvult folyamatokat.
/usr/bin/caffeinate -d -i -m -u &
CAFFEINE_PID=$!

cleanup() {
    local exit_code=$?
    if [[ -n "$CAFFEINE_PID" ]] && kill -0 "$CAFFEINE_PID" 2>/dev/null; then
        log_info "Stopping caffeinate process ($CAFFEINE_PID)..."
        kill "$CAFFEINE_PID"
    fi
    exit $exit_code
}
trap cleanup EXIT INT TERM

# --- Paraméterek és útvonalak ---
LOGO="microsoft"
item="$1"

if [[ -z "$item" ]]; then
    log_error "Nem lett szoftver label megadva első paraméterként!"
fi

# Átmeneti és konfigurációs fájlok (Nincs szükség sudo-ra, mert az Intune rootként futtatja)
Installed_file="/usr/local/Installomator/installed/${item}"
rm -f "$Installed_file"
mkdir -p "/usr/local/Installomator/installed"
touch "$Installed_file"
echo "https://raw.githubusercontent.com/TRIMDMSupport/InstallomatorMT/refs/heads/newLabels/MDM/MT_Intune/Icons/${item}.png" > "$Installed_file"

log_info "[LOG-BEGIN] $item"

icon="https://raw.githubusercontent.com/TRIMDMSupport/InstallomatorMT/refs/heads/newLabels/MDM/MT_Intune/Icons/${item}.png"
dialog_command_file="/var/tmp/dialog.log"
dialogApp="/Library/Application Support/Dialog/Dialog.app"
dockutil="/usr/local/bin/dockutil"
destFile="/usr/local/Installomator/Installomator.sh"

GITHUB_RAW_URL="https://raw.githubusercontent.com/TRIMDMSupport/InstallomatorMT/refs/heads/newLabels/fragments/labels/${item}.sh"

# --- Segédfüggvények ---
dialogUpdate() {
    local dcommand="$1"
    if [[ -n $dialog_command_file ]]; then
        echo "$dcommand" >> "$dialog_command_file"
        log_info "Dialog: $dcommand"
    fi
}

# --- Frissített kimenet-ellenőrző függvény (új regex szűréssel) ---
checkCmdOutput () {
    local checkOutput="$1"
    local exitStatus
    exitStatus="$(echo "${checkOutput}" | grep --binary-files=text -i "exit" | tail -1 | sed -E 's/.*exit code ([0-9]).*/\1/g' || true)"
    
    if [[ -z "$exitStatus" ]]; then
        if echo "${checkOutput}" | grep -q "All done!"; then
            exitStatus=0
        else
            exitStatus=1
        fi
    fi

    if [[ ${exitStatus} -eq 0 ]]; then
        log_success "${item} sikeresen telepítve."
        local selectedOutput
        # ÚJ REGEX: Kiszűri a REQ, ERROR és WARN sorokat az új [LEVEL  ] formátum szerint
        selectedOutput="$(echo "${checkOutput}" | grep --binary-files=text -E "\[(REQ|ERROR|WARN)\s*\]" || true)"
        if [[ -n "$selectedOutput" ]]; then
            echo "$selectedOutput"
        fi
    else
        log_error "HIBA a(z) ${item} telepítése során. Exit kód: ${exitStatus}\n${checkOutput}"
    fi
}

process_content() {
    local content="$1"
    local app_new_version_value=""

    local app_version_line
    app_version_line=$(echo "$content" | grep 'appNewVersion=' | head -n 1 | sed -E 's/.*appNewVersion=(.*)/\1/')
    if [[ -z "$app_version_line" ]]; then
        log_warn "Nem található 'appNewVersion=' sor a GitHub sablonban."
        return 1
    fi

    app_version_line=$(echo "$app_version_line" | sed -E 's/^"|"$//g')

    if [[ "$app_version_line" =~ ^\$\(.*\)$ ]]; then
        local command_to_run
        command_to_run=$(echo "$app_version_line" | sed -E 's/^\$\((.*)\)$/\1/')
        app_new_version_value=$(eval "$command_to_run" 2>/dev/null)
        if [ $? -ne 0 ]; then
            log_warn "Nem sikerült végrehajtani a verzió-lekérdező parancsot: '$command_to_run'"
            return 1
        fi
    else
        app_new_version_value="$app_version_line"
    fi

    echo "$app_new_version_value"
    return 0
}

# --- GitHub verzió ellenőrzése hibatűréssel ---
file_content=$(curl -fsL --connect-timeout 10 "$GITHUB_RAW_URL")
if [[ -n "$file_content" ]]; then
    app_version=$(process_content "$file_content" 2>/dev/null || echo "")
else
    log_warn "Nem sikerült elérni a GitHub-ot a verzió előzetes ellenőrzéséhez. Folytatás verziószám nélkül."
    app_version=""
fi

# --- Bejelentkezett felhasználó ellenőrzése ---
currentUser=$(stat -f "%Su" /dev/console)
if [[ -z "$currentUser" || "$currentUser" == "loginwindow" || "$currentUser" == "_mbsetupuser" || "$currentUser" == "root" ]]; then
    log_error "Nincs aktív GUI felhasználó bejelentkezve ($currentUser). A telepítés megszakítva."
fi

# UID és Home mappa kinyerése a dockutil-hoz
uid=$(id -u "$currentUser")
userHome=$(dscl . -read "/users/${currentUser}" NFSHomeDirectory | awk '{print $2}')

# Installomator meglétének ellenőrzése
if [[ ! -e "${destFile}" ]]; then
    log_error "Az Installomator nem található a megadott útvonalon: ${destFile}"
fi

# Új verzió ellenőrzése
output=$("$destFile" "$item" "LOGGING=INFO" "CHECK_VERSION=1")
if echo "$output" | grep -q "no newer version"; then
    log_success "A szoftver ($item) már a legfrissebb verzió. Nincs teendő."
    exit 0
fi

installomatorOptions="LOGGING=DEBUG BLOCKING_PROCESS_ACTION=prompt_user_loop DIALOG_CMD_FILE=${dialog_command_file}"
installomatorVersion="$(${destFile} version | cut -d "." -f1 || true)"

# --- UI és SwiftDialog előkészítése ---
if [[ $installomatorVersion -lt 10 ]] || [[ $(sw_vers -buildVersion | cut -c1-2) -lt 20 ]]; then
    log_info "A SwiftDialog nem támogatott (régi Installomator vagy régi macOS verzió). Értesítések használata."
    installomatorNotify="NOTIFY=all"
else
    installomatorNotify="NOTIFY=silent"
    
    # Swift Dialog automatikus telepítése, ha hiányzik
    if [[ ! -d $dialogApp ]]; then
        log_warn "SwiftDialog nem található. Telepítés indítása az Installomator segítségével..."
        cmdOutput="$(${destFile} dialog LOGO=$LOGO BLOCKING_PROCESS_ACTION=ignore LOGGING=REQ NOTIFY=silent || true)"
        checkCmdOutput "${cmdOutput}"
    fi

    itemName=$(${destFile} "${item}" RETURN_LABEL_NAME=1 LOGGING=REQ INSTALL=force | tail -1 || true)
    if [[ "$itemName" != "#" && -n "$itemName" ]]; then
        message="Installing ${itemName} ${app_version} …"
    else
        message="Installing ${item} ${app_version} …"
    fi
    log_info "Célszoftver: $item ($itemName)"

    # Ikon ellenőrzése és hibatűrése (Modern regex-alapú vizsgálat)
    if [[ "$icon" =~ ^https?:// ]]; then
        if ! curl -sfL --output /dev/null -r 0-0 "${icon}" ; then
            log_warn "Az online ikon nem érhető el: ${icon}. Alapértelmezett ikon használata."
            icon=""
        fi
    elif [[ "$icon" =~ ^/ ]]; then
        if [[ ! -e "${icon}" ]]; then
            log_warn "A helyi ikonfájl nem létezik: ${icon}."
            icon=""
        fi
    else
        icon=""
    fi

    # Ha nincs megadva vagy nem elérhető az ikon, megpróbáljuk kinyerni az appból
    if [[ -z "$icon" ]]; then
        appPath=$(mdfind "kind:application AND name:$itemName" | head -1 || true)
        if [[ -d "$appPath" ]]; then
            appIcon=$(defaults read "${appPath}/Contents/Info.plist" CFBundleIconFile || true)
            if [[ ! "$appIcon" =~ \.icns$ ]]; then
                appIcon="${appIcon}.icns"
            fi
            icon="${appPath}/Contents/Resources/${appIcon}"
        fi
        
        # Fallback rendszer-ikonok keresése a LOGO változó alapján
        if [[ ! -f "${icon}" ]]; then
            case $LOGO in
                appstore)  LOGO_PATH="/System/Applications/App Store.app/Contents/Resources/AppIcon.icns" ;;
                jamf)      LOGO_PATH="/Library/Application Support/JAMF/Jamf.app/Contents/Resources/AppIcon.icns" ;;
                mosyleb)   LOGO_PATH="/Applications/Self-Service.app/Contents/Resources/AppIcon.icns" ;;
                mosylem)   LOGO_PATH="/Applications/Manager.app/Contents/Resources/AppIcon.icns" ;;
                addigy)    LOGO_PATH="/Library/Addigy/macmanage/MacManage.app/Contents/Resources/atom.icns" ;;
                microsoft) LOGO_PATH="/Library/Intune/Microsoft Intune Agent.app/Contents/Resources/AppIcon.icns" ;;
                ws1)       LOGO_PATH="/Applications/Workspace ONE Intelligent Hub.app/Contents/Resources/AppIcon.icns" ;;
                kandji)    LOGO_PATH="/Applications/Kandji Self Service.app/Contents/Resources/AppIcon.icns" ;;
                filewave)  LOGO_PATH="/usr/local/sbin/FileWave.app/Contents/Resources/fwGUI.app/Contents/Resources/kiosk.icns" ;;
                *)         LOGO_PATH="" ;;
            esac

            if [[ ! -e "${LOGO_PATH}" ]]; then
                LOGO_PATH="/System/Applications/App Store.app/Contents/Resources/AppIcon.icns"
            fi
            icon="${LOGO_PATH}"
        fi
    fi
    log_info "Alkalmazott ikon útvonal: ${icon}"

    # Első kijelzőkép elindítása a háttérben
    open -a "$dialogApp" --args \
        --title none \
        --icon "$icon" \
        --message "$message" \
        --ontop \
        --progress 100 \
        --position bottomright \
        --mini \
        --commandfile "$dialog_command_file"

    sleep 0.2
fi

# --- Telepítés végrehajtása ---
cmdOutput="$(${destFile} ${item} LOGO=$LOGO ${installomatorOptions} ${installomatorNotify} || true)"
checkCmdOutput "${cmdOutput}"

# --- Dock-hoz adás biztonságos végrehajtása (DOCKUTIL) ---
if [[ "$addToDock" -eq 1 ]]; then
    dialogUpdate "progresstext: Adding to Dock"
    if [[ ! -x "$dockutil" ]]; then
        log_warn "A dockutil nem található. Telepítés indítása az Installomator segítségével..."
        cmdOutput="$(${destFile} dockutil LOGO=$LOGO BLOCKING_PROCESS_ACTION=ignore LOGGING=REQ NOTIFY=silent || true)"
        checkCmdOutput "${cmdOutput}"
    fi

    # Vállalati best-practice: a dockutil-t MINDIG a bejelentkezett user nevében futtatjuk, 
    # hogy elkerüljük a plist fájlok root általi zárolását és a CFPreferences cache-elési hibáit.
    if [[ -x "$dockutil" && -d "$appPath" ]]; then
        log_info "Alkalmazás hozzáadása a Dock-hoz: $appPath"
        sudo -u "$currentUser" "$dockutil" --add "$appPath" --replacing "$itemName" 2>/dev/null || \
        sudo -u "$currentUser" "$dockutil" --add "$appPath" 2>/dev/null
        sleep 1
    else
        log_warn "A szoftver hozzáadása a Dock-hoz meghiúsult (hiányzó appPath vagy dockutil)."
    fi
else
    log_info "Szoftver Dock-hoz adása kikapcsolva."
fi

# --- Befejezés ---
if [[ $installomatorVersion -ge 10 && $(sw_vers -buildVersion | cut -c1-2) -ge 20 ]]; then
    dialogUpdate "progress: complete"
    dialogUpdate "progresstext: Done"
    sleep 0.5
    dialogUpdate "quit:"
    sleep 0.5
fi

log_success "[LOG-END]"
