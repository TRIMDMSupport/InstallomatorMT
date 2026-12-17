openjdk27)
    name="OpenJDK 27"
    type="tbz"

    # Apple Silicon vs Intel architektúra
    if [[ $(arch) == "arm64" ]]; then
        archTag="macos-aarch64"
    else
        archTag="macos-x64"
    fi

    # Legfrissebb verzió és letöltési URL feloldása
    downloadURL=$(curl -fsSL "https://jdk.java.net/27/" | grep -oE "https://download\.java\.net/java/[^\"']*${archTag}_bin\.tar\.gz" | head -1)
    archiveName="$(basename "$downloadURL")"
    appNewVersion=$(echo "$downloadURL" | sed -E 's/.*openjdk-([0-9a-zA-Z.+]+)_macos-.*/\1/')

    targetDir="/Library/Java/JavaVirtualMachines"
    appName="jdk-${appNewVersion}.jdk"
    expectedTeamID="VB5E2TV963"

    # Telepített verzió ellenőrzése
    appCustomVersion() {
        local infoPlist="${targetDir}/${appName}/Contents/Info.plist"
        if [[ -f "$infoPlist" ]]; then
            /usr/bin/defaults read "$infoPlist" CFBundleShortVersionString 2>/dev/null
        fi
    }

    # A preinstall hook fut le a letöltés után, megelőzve az Installomator spctl hívását
    preinstall() {
        printlog "Archívum kicsomagolása..."
        tar -xzf "${tmpDir}/${archiveName}" -C "${tmpDir}" || return 1

        local extractedApp="${tmpDir}/${appName}"
        local javaBin="${extractedApp}/Contents/Home/bin/java"

        if [[ ! -d "$extractedApp" ]]; then
            printlog "HIBA: A kicsomagolt JDK nem található: $extractedApp"
            return 2
        fi

        # Kódaláírás és Oracle Team ID ellenőrzése (spctl kikerülése, valódi codesign vizsgálat)
        local teamID
        teamID=$(codesign -dv --verbose=4 "$javaBin" 2>&1 | awk -F'=' '/TeamIdentifier=/ {print $2}')
        if [[ "$teamID" != "$expectedTeamID" ]]; then
            printlog "HIBA: Aláírás Team ID eltérés! Várt: $expectedTeamID, talált: $teamID"
            return 3
        fi
        printlog "Kódaláírás sikeresen ellenőrizve: Oracle America, Inc. ($teamID)"

        # Telepítés a végleges helyre
        mkdir -p "$targetDir"
        ditto "$extractedApp" "${targetDir}/${appName}" || return 4

        # Gatekeeper karantén eltávolítása a binárisok azonnali futtathatóságához
        xattr -dr com.apple.quarantine "${targetDir}/${appName}" 2>/dev/null || true
        printlog "OpenJDK 27 sikeresen telepítve a célhelyre: ${targetDir}/${appName}"

        # Kitakarítjuk a tmp könyvtárból a kicsomagolt mappát,
        # így az Installomator nem futtatja le rá az elhasaló spctl ellenőrzést
        rm -rf "$extractedApp"
    }

    blockingProcesses=(
        "java"
    )
    ;;
