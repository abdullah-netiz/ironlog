#!/usr/bin/env bash
# Creates the private key that signs the Android app, once.
# Android only installs an update over an existing copy when both were signed
# with the same key, so keep a copy of both files somewhere safe.
set -euo pipefail
cd "$(dirname "$0")/../android"

if [[ -e key.properties || -e ironlog-release.jks ]]; then
  echo "A signing key already exists in android/. Nothing was changed."
  exit 0
fi

umask 077
KEYSTORE_PASSWORD="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9')"
export KEYSTORE_PASSWORD
keytool -genkeypair -keystore ironlog-release.jks -storetype PKCS12 \
  -alias ironlog -keyalg RSA -keysize 4096 -validity 10950 \
  -dname "CN=IRONLOG" -storepass:env KEYSTORE_PASSWORD -keypass:env KEYSTORE_PASSWORD
cat > key.properties <<EOF
storeFile=ironlog-release.jks
storePassword=$KEYSTORE_PASSWORD
keyAlias=ironlog
keyPassword=$KEYSTORE_PASSWORD
EOF
echo "Created android/ironlog-release.jks and android/key.properties."
echo "Back up both files. Without them you cannot update an installed app."
