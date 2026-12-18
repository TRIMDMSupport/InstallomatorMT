libericajdk25)
    name="Liberica JDK 25"
    type="pkgInDmg"
    packageID="com.bell-sw.liberica.jdk25"
    downloadURL="https://download.bell-sw.com/java/25.0.5.1+5/bellsoft-jdk25.0.5.1+5-macos-aarch64.dmg"
    appNewVersion="25.0.5.1"
    expectedTeamID="8LBATW8FZA"
    blockingProcesses=( NONE )
    appCustomVersion() {
        if [[ -d "/Library/Java/JavaVirtualMachines/liberica-jdk-25.jdk" ]]; then
            defaults read "/Library/Java/JavaVirtualMachines/liberica-jdk-25.jdk/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null
        fi
    }
    ;;
