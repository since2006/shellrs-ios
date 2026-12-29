#!/bin/sh
# Builds the ShellRS core from a checkout of shell-rs and puts it where the
# ShellRSCore package looks for it: the xcframework and its Swift interface,
# neither of which is committed. Then writes the list of open-source
# licenses again (ShellRS/About/Licenses.json, committed: a change in the
# core's dependencies shows in its diff).
#
#   SHELLRS_DIR  the shell-rs checkout, ../shell-rs unless set
#
# Packages/ShellRSCore/core-revision names the shell-rs commit this app goes
# with. A checkout at another commit, or with changes to its crates, is
# built all the same, with a warning.
#
# Needs Xcode and both iOS targets on the Rust toolchain used by shell-rs.
set -eu
cd "$(dirname "$0")/.."
package="$PWD/Packages/ShellRSCore"
shellrs=$(cd "${SHELLRS_DIR:-../shell-rs}" && pwd)

revision=$(git -C "$shellrs" rev-parse HEAD)
expected=$(cat "$package/core-revision")
if [ "$revision" != "$expected" ]; then
    echo "warning: shell-rs is at $revision; this app goes with $expected" >&2
fi
if [ -n "$(git -C "$shellrs" status --porcelain -- crates Cargo.lock)" ]; then
    echo "warning: shell-rs has changes not committed" >&2
fi

# build-ios.sh runs Cargo in shell-rs, where rust-toolchain.toml can
# select a different toolchain from the one in this directory.
if command -v rustup >/dev/null 2>&1; then
    targets="aarch64-apple-ios aarch64-apple-ios-sim"
    installed=$(cd "$shellrs" && rustup target list --installed)
    for target in $targets; do
        if ! printf '%s\n' "$installed" | grep -Fxq "$target"; then
            toolchain=$(cd "$shellrs" && rustup show active-toolchain)
            echo "error: Rust toolchain ${toolchain%% *} is missing $target" >&2
            echo "  rustup target add --toolchain ${toolchain%% *} $targets" >&2
            exit 1
        fi
    done
fi

IPHONEOS_DEPLOYMENT_TARGET=17.0 "$shellrs/scripts/build-ios.sh"

built="$shellrs/target/mobile/ios"
rm -rf "$package/ShellRSCore.xcframework"
cp -R "$built/ShellRSCore.xcframework" "$package/"
# Not in git when nothing has been built yet, as in a fresh clone.
mkdir -p "$package/Sources/ShellRSCore"
cp "$built/Sources/ShellRSCore.swift" "$package/Sources/ShellRSCore/"
echo "The core is in $package"

# The licenses of what the core links, for 设置 › 开源许可.
SHELLRS_DIR="$shellrs" python3 scripts/licenses.py
