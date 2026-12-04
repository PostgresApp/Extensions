#!/bin/zsh

set -e

EXTENSION_NAME=pldebugger
EXTENSION_REPO_URL=https://github.com/EnterpriseDB/pldebugger
EXTENSION_VERSION=1.11 # https://github.com/EnterpriseDB/pldebugger/releases
EXTENSION_BUILD= #use '+n' if a extension versison is re-released
PG_MAJOR_VERSION=19
PREFIX=/Applications/Postgres.app/Contents/Versions/$PG_MAJOR_VERSION
DESTDIR=$PWD/Build
INSTALL_ROOT=$PWD/Build/$PREFIX
BUILD_TIMESTAMP=$(date  +"%Y-%m-%d %H:%M:%S")
SDK_VERSION=$(readlink $(xcode-select -p)/SDKs/MacOSX.sdk)
PG_VERSION=$($PREFIX/bin/pg_config --version)

# download and extract extension to address_standardizer-$EXTENSION_VERSION
echo
echo 
echo "Downloading Extension Sources..."
echo
mkdir -p Build
curl -L $EXTENSION_REPO_URL/archive/refs/tags/v$EXTENSION_VERSION.tar.gz | tar x --cd Build

# build and install the extension
echo
echo 
echo "Building Extension..."
echo
USE_PGXS=1 make -C Build/$EXTENSION_NAME-$EXTENSION_VERSION install PG_CONFIG=$PREFIX/bin/pg_config DESTDIR="$DESTDIR"

# codesign libraries
codesign --sign "Developer ID Application" --timestamp "$INSTALL_ROOT"/lib/postgresql/*.dylib

# Build Installer Package
echo
echo 
echo "Creating Installer Package..."
echo
mkdir -p Build/Resources
for file in Resources/*.html distribution.xml readme.txt
do
	sed -e "s|@EXTENSION_NAME@|${EXTENSION_NAME}|g" \
		-e "s|@EXTENSION_REPO_URL@|${EXTENSION_REPO_URL}|g" \
		-e "s|@EXTENSION_VERSION@|${EXTENSION_VERSION}|g" \
		-e "s|@EXTENSION_BUILD@|${EXTENSION_BUILD}|g" \
		-e "s|@PG_MAJOR_VERSION@|${PG_MAJOR_VERSION}|g" \
		-e "s|@PG_VERSION@|${PG_VERSION}|g" \
		-e "s|@BUILD_TIMESTAMP@|${BUILD_TIMESTAMP}|g" \
		-e "s|@SDK_VERSION@|${SDK_VERSION}|g" \
		$file > Build/$file
done

grep -q '^## Licence' Build/$EXTENSION_NAME-$EXTENSION_VERSION/README-$EXTENSION_NAME.md || { echo "Licence section not found"; exit 1; }
sed -n '/^## Licence/,/^## /p' Build/$EXTENSION_NAME-$EXTENSION_VERSION/README-$EXTENSION_NAME.md | sed '$d' >Build/Resources/license.txt
cp Build/Resources/license.txt Build/readme.txt "$INSTALL_ROOT"
pkgbuild --root "$INSTALL_ROOT" --install-location /Library/Application\ Support/Postgres/Extensions/$PG_MAJOR_VERSION/$EXTENSION_NAME --identifier com.postgresapp.extension.$PG_MAJOR_VERSION.$EXTENSION_NAME$EXTENSION_BUILD --sign "Developer ID Installer" --scripts Scripts $EXTENSION_NAME-$PG_MAJOR_VERSION.pkg
productbuild --distribution Build/distribution.xml --resources Build/Resources --sign "Developer ID Installer" $EXTENSION_NAME-pg$PG_MAJOR_VERSION-$EXTENSION_VERSION$EXTENSION_BUILD.pkg
rm $EXTENSION_NAME-$PG_MAJOR_VERSION.pkg

# Notarize installer package
echo
echo 
echo "Notarizing package..."
echo
xcrun notarytool submit $EXTENSION_NAME-pg$PG_MAJOR_VERSION-$EXTENSION_VERSION$EXTENSION_BUILD.pkg --keychain-profile postgresapp --wait
xcrun stapler staple $EXTENSION_NAME-pg$PG_MAJOR_VERSION-$EXTENSION_VERSION$EXTENSION_BUILD.pkg

echo
echo
echo "Done."
echo