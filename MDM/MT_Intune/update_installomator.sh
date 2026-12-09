rm -rf /usr/local/Installomator/Installomator.sh
    if ! curl -L -# --show-error 'https://raw.githubusercontent.com/TRIMDMSupport/InstallomatorMT/refs/heads/newLabels/build/Installomator.sh' -o '/usr/local/Installomator/Installomator.sh' ; then
        log_error "Cannot download Installomator script."
    else
        chmod 755 /usr/local/Installomator/Installomator.sh
    fi