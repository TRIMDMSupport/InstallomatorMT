openjdk27)
    name="OpenJDK 27"
    type="tbz"

    # Architektúra kiválasztása (Apple Silicon vs Intel)
    if [[ $(arch) == "arm64" ]]; then
        archTag="macos-aarch64"
    else
        archTag="macos-x64"
    fi

    # Legfrissebb letöltési link és verziószám dinamikus lekérdezése
    downloadURL=$(curl -fsSL "https://jdk.java.net/27/" | grep -oE "https://download\.java\.net/java/[^\"']*${archTag}_bin\.tar\.gz" | head -1)
    archiveName="$(basename "$downloadURL")"
    appNewVersion=$(echo "$downloadURL" | sed -E 's/.*openjdk-([0-9a-zA-Z.+]+)_macos-.*/\1/')

    # Célkönyvtár és a dinamikus JDK bundle név (pl. jdk-27.0.1.1.jdk)
    targetDir="/Library/Java/JavaVirtualMachines"
    appName="jdk-${appNewVersion}.jdk"

    # Verziólekérdezés: ellenőrzi, hogy ez a konkrét verzió telepítve van-e már
    appCustomVersion() {
        local infoPlist="${targetDir}/${appName}/Contents/Info.plist"
        if [[ -f "$infoPlist" ]]; then
            /usr/bin/defaults read "$infoPlist" CFBundleShortVersionString 2>/dev/null
        fi
    }

    # Oracle Developer ID Team azonosító
    expectedTeamID="VB5E2TV963"

    blockingProcesses=(
        "java"
    )
    ;;
