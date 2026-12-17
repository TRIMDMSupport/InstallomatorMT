openjdk27)
    name="OpenJDK 27"
    type="tbz"

    # Architektúra kezelése
    if [[ $(arch) == "arm64" ]]; then
        archTag="macos-aarch64"
    else
        archTag="macos-x64"
    fi

    # Legfrissebb letöltési link és verzió lekérdezése
    downloadURL=$(curl -fsSL "https://jdk.java.net/27/" | grep -oE "https://download\.java\.net/java/[^\"']*${archTag}_bin\.tar\.gz" | head -1)
    archiveName="$(basename "$downloadURL")"
    appNewVersion=$(echo "$downloadURL" | sed -E 's/.*openjdk-([0-9a-zA-Z.+]+)_macos-.*/\1/')

    targetDir="/Library/Java/JavaVirtualMachines"
    jdkFolderName="jdk-${appNewVersion}.jdk"

    # A trükk: Az appName-t a java binárisra állítjuk.
    # Így a tar kibontja a tar.gz-t, az spctl pedig ELFOGADJA a binárist
    # anélkül, hogy "not an app" hibával kilépne!
    appName="${jdkFolderName}/Contents/Home/bin/java"
    expectedTeamID="VB5E2TV963"

    # Helyi verzió ellenőrzése
    appCustomVersion() {
        local infoPlist="${targetDir}/${jdkFolderName}/Contents/Info.plist"
        if [[ -f "$infoPlist" ]]; then
            /usr/bin/defaults read "$infoPlist" CFBundleShortVersionString 2>/dev/null
        fi
    }

    # Az ellenőrzés után átmásoljuk a teljes .jdk könyvtárat a rendszerszintű helyére
    postinstall() {
        printlog "Telepítés a célkönyvtárba: ${targetDir}/${jdkFolderName}"
        mkdir -p "$targetDir"
        ditto "${tmpDir}/${jdkFolderName}" "${targetDir}/${jdkFolderName}"
        xattr -dr com.apple.quarantine "${targetDir}/${jdkFolderName}" 2>/dev/null || true
    }

    blockingProcesses=(
        "java"
    )
    ;;
