#!/bin/sh
set -eu

. /opt/jmeter-toolchain.env

rm -f /etc/apt/sources.list /etc/apt/sources.list.d/*
cat > /etc/apt/sources.list <<EOF
deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/$DEBIAN_SNAPSHOT/ bookworm main
deb [check-valid-until=no] http://snapshot.debian.org/archive/debian-security/$DEBIAN_SNAPSHOT/ bookworm-security main
EOF
apt-get update
apt-get install -y --no-install-recommends \
    wget ca-certificates openjdk-17-jre-headless \
    chromium chromium-driver ${CHROME_FOR_TESTING_VERSION:+unzip}
rm -rf /var/lib/apt/lists/*

downloads=$(mktemp -d)
trap 'rm -rf "$downloads"' EXIT
cd "$downloads"

# Chrome for Testing uses the browser runtime libraries installed with Debian Chromium.
if [ -n "${CHROME_FOR_TESTING_VERSION:-}" ]; then
    mkdir -p /opt/chrome-for-testing
    browser_url="https://storage.googleapis.com/chrome-for-testing-public/$CHROME_FOR_TESTING_VERSION/linux64"
    for package in chrome chromedriver; do
        wget -nv "$browser_url/$package-linux64.zip"
        unzip -q "$package-linux64.zip" -d /opt/chrome-for-testing
    done
    ln -sf /opt/chrome-for-testing/chromedriver-linux64/chromedriver /usr/bin/chromedriver
fi

archive="apache-jmeter-$JMETER_VERSION.tgz"
wget -nv "$JMETER_DOWNLOAD_BASE/$archive"
printf '%s  %s\n' "$JMETER_SHA512" "$archive" | sha512sum -c -
mkdir -p "$JMETER_HOME"
tar xzf "$archive" --strip-components=1 -C "$JMETER_HOME"

download_jar() {
    wget -nv "https://repo.maven.apache.org/maven2/$1/$2/$3/$2-$3.jar" -O "$4"
}

manager="$JMETER_HOME/lib/ext/jmeter-plugins-manager.jar"
cmdrunner="$JMETER_HOME/lib/cmdrunner-$JMETER_CMDRUNNER_VERSION.jar"
download_jar kg/apc jmeter-plugins-manager "$JMETER_PLUGINS_MANAGER_VERSION" "$manager"
download_jar kg/apc cmdrunner "$JMETER_CMDRUNNER_VERSION" "$cmdrunner"
java -cp "$manager:$cmdrunner" org.jmeterplugins.repository.PluginManagerCMDInstaller
PluginsManagerCMD.sh install "jpgc-webdriver=$JMETER_WEBDRIVER_VERSION"
test -f "$JMETER_HOME/lib/ext/jmeter-plugins-webdriver-$JMETER_WEBDRIVER_VERSION.jar"

# Replace Selenium bundled by the plugin with the release paired with the browser.
rm -f "$JMETER_HOME"/lib/selenium-*.jar
for jar in selenium-api selenium-chrome-driver selenium-chromium-driver \
           selenium-edge-driver selenium-firefox-driver selenium-ie-driver \
           selenium-http selenium-json selenium-manager selenium-os \
           selenium-remote-driver selenium-support "selenium-devtools-v$CHROMIUM_MAJOR"; do
    download_jar org/seleniumhq/selenium "$jar" "$SELENIUM_VERSION" "$JMETER_HOME/lib/$jar-$SELENIUM_VERSION.jar"
done
