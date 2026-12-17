openjdk27)
    name="OpenJDK 27"
    type="zip"

    # Architektúra kiválasztása (Apple Silicon vs Intel)
    if [[ $(arch) == "arm64" ]]; then
        archTag="macos-aarch64"
    else
        archTag="macos-x64"
    fi

    # Legfrissebb letöltési link és verziószám meghatározása
    downloadURL=$(curl -fsSL "https://jdk.java.net/27/" | grep -oE "https://download\.java\.net/java/[^\"']*${archTag}_bin\.tar\.gz" | head -1)
    archiveName="$(basename "$downloadURL")"
    appNewVersion=$(echo "$downloadURL" | sed -E 's/.*openjdk-([0-9a-zA-Z.+]+)_macos-.*/\1/')

    targetDir="/Library/Java/JavaVirtualMachines"
    appName="jdk-${appNewVersion}.jdk"

    # Kötelező az Installomator számára
    expectedTeamID="VB5E2TV963"

    # Verziólekérdezés a célhelyről
    appCustomVersion() {
        local infoPlist="${targetDir}/${appName}/Contents/Info.plist"
        if [[ -f "$infoPlist" ]]; then
            /usr/bin/defaults read "$infoPlist" CFBundleShortVersionString 2>/dev/null
        fi
    }

    # Kicsomagolás, hitelesítés és mozgatás
    installerTool() {
        # 1. Kicsomagoljuk a tar.gz archívumot
        tar -xzf "${tmpDir}/${archiveName}" -C "${tmpDir}" || return 1

        local extractedApp="${tmpDir}/${appName}"
        local javaBin="${extractedApp}/Contents/Home/bin/java"

        if [[ ! -d "$extractedApp" ]]; then
            printlog "HIBA: A kicsomagolt mappa nem található: $extractedApp"
            return 2
        fi

        # 2. Oracle Developer ID Team ellenőrzése a binárison (codesign segítségével)
        local currentTeamID
        currentTeamID=$(codesign -dv --verbose=4 "$javaBin" 2>&1 | awk -F'=' '/TeamIdentifier=/ {print $2}')

        if [[ "$currentTeamID" != "$expectedTeamID" ]]; then
            printlog "HIBA: A Team ID nem egyezik! Várt: $expectedTeamID, talált: $currentTeamID"
            return 3
        fi
        printlog "Hitelesítve: Oracle America, Inc. ($currentTeamID)"

        # 3. Telepítés a végleges helyre
        mkdir -p "$targetDir"
        ditto "$extractedApp" "${targetDir}/${appName}" || return 4

        # 4. Karantén flag eltávolítása, hogy a Gatekeeper ne blokkolja terminálból
        xattr -dr com.apple.quarantine "${targetDir}/${appName}" 2>/dev/null || true
    }

    blockingProcesses=(
        "java"
    )
    ;;
