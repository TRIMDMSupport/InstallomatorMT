openjdk27)
    name="OpenJDK 27"
    type="archive"

    # Architektúra kiválasztása (Apple Silicon vs Intel)
    if [[ $(arch) == "arm64" ]]; then
        archTag="macos-aarch64"
    else
        archTag="macos-x64"
    fi

    # Legfrissebb letöltési link és verziószám dinamikus meghatározása
    downloadURL=$(curl -fsSL "https://jdk.java.net/27/" | grep -oE "https://download\.java\.net/java/[^\"']*${archTag}_bin\.tar\.gz" | head -1)
    archiveName="$(basename "$downloadURL")"
    appNewVersion=$(echo "$downloadURL" | sed -E 's/.*openjdk-([0-9a-zA-Z.+]+)_macos-.*/\1/')

    # Célhely és mappa
    targetDir="/Library/Java/JavaVirtualMachines"
    appName="jdk-${appNewVersion}.jdk"

    # Az archive típusnál a CLIInstallerben adjuk meg a hitelesítendő binárist!
    CLIInstaller="${appName}/Contents/Home/bin/java"
    expectedTeamID="VB5E2TV963"

    # Verzió lekérdezése a célkönyvtárból
    appCustomVersion() {
        local infoPlist="${targetDir}/${appName}/Contents/Info.plist"
        if [[ -f "$infoPlist" ]]; then
            /usr/bin/defaults read "$infoPlist" CFBundleShortVersionString 2>/dev/null
        fi
    }

    blockingProcesses=(
        "java"
    )
    ;;
