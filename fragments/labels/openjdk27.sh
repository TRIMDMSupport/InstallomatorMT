openjdk27)
    name="OpenJDK 27"
    type="tar"

    # Architektúra kezelése
    if [[ $(arch) == "arm64" ]]; then
        archTag="macos-aarch64"
    else
        archTag="macos-x64"
    fi

    # Legfrissebb letöltési link és verziószám
    downloadURL=$(curl -fsSL "https://jdk.java.net/27/" | grep -oE "https://download\.java\.net/java/[^\"']*${archTag}_bin\.tar\.gz" | head -1)
    archiveName="$(basename "$downloadURL")"
    appNewVersion=$(echo "$downloadURL" | sed -E 's/.*openjdk-([0-9a-zA-Z.+]+)_macos-.*/\1/')

    targetDir="/Library/Java/JavaVirtualMachines"
    appName="jdk-${appNewVersion}.jdk"
    expectedTeamID="VB5E2TV963"

    # Egyedi verzióellenőrzés a célhelyen
    appCustomVersion() {
        local infoPlist="${targetDir}/${appName}/Contents/Info.plist"
        if [[ -f "$infoPlist" ]]; then
            /usr/bin/defaults read "$infoPlist" CFBundleShortVersionString 2>/dev/null
        fi
    }

    # Kicsomagolás, kódaláírás ellenőrzése és telepítés
    installerTool() {
        # 1. Kicsomagolás
        tar -xzf "${tmpDir}/${archiveName}" -C "${tmpDir}" || return 1

        local extractedApp="${tmpDir}/${appName}"
        if [[ ! -d "$extractedApp" ]]; then
            printlog "Nem található a kibontott JDK: $extractedApp"
            return 2
        fi

        # 2. Aláírás és Team ID ellenőrzése a binárison (spctl kikerülése)
        local javaBin="${extractedApp}/Contents/Home/bin/java"
        local signingTeamID
        signingTeamID=$(codesign -dv --verbose=4 "$javaBin" 2>&1 | awk -F'=' '/TeamIdentifier=/ {print $2}')

        if [[ "$signingTeamID" != "$expectedTeamID" ]]; then
            printlog "HIBA: A kódaláírás Team ID nem egyezik! Várt: $expectedTeamID, talált: $signingTeamID"
            return 3
        fi
        printlog "Sikeres aláírás-ellenőrzés: Oracle America, Inc. ($signingTeamID)"

        # 3. Telepítés a végleges helyre
        mkdir -p "$targetDir"
        ditto "$extractedApp" "${targetDir}/${appName}" || return 4

        # 4. Quarantine flag eltávolítása, hogy ne akadjon meg Gatekeeperen
        xattr -dr com.apple.quarantine "${targetDir}/${appName}" 2>/dev/null || true
    }

    blockingProcesses=(
        "java"
    )
    ;;
