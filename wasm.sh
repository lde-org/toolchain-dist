#!/usr/bin/env bash
# Makes the toolchain for WebAssembly out of a wasi-sdk release:
#   wasm.sh <linux|macos|windows> <x86-64|aarch64>
# Leaves toolchain-wasm-<os>-<arch>.tar.xz (.7z for Windows) in the current directory.
#
# What is left is a compiler and a linker. The C library comes with lde's
# LuaJIT dist for the web, which has the JavaScript that belongs to it.
set -euo pipefail

VERSION=35
os=$1 arch=$2
case $arch in
	x86-64) sdk_arch=x86_64 ;;
	aarch64) sdk_arch=arm64 ;;
	*) echo "unknown architecture $arch" >&2; exit 2 ;;
esac
name=wasi-sdk-$VERSION.0-$sdk_arch-$os

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fL --retry 3 -o "$work/sdk.tar.gz" \
	"https://github.com/WebAssembly/wasi-sdk/releases/download/wasi-sdk-$VERSION/$name.tar.gz"

exe=
[ "$os" = windows ] && exe=.exe
root=$work/toolchain
mkdir -p "$root/bin" "$work/sdk"
tar -xzf "$work/sdk.tar.gz" -C "$work/sdk" --strip-components=1
sdk=$work/sdk

# Copies, not links: clang and wasm-ld are links to programs of other names.
cp -L "$sdk/bin/clang$exe" "$sdk/bin/wasm-ld$exe" "$sdk/bin/llvm-ar$exe" "$root/bin/"

# The libraries they need, under the names they are asked for by.
mkdir "$root/lib"
case $os in
	linux)
		for file in "$sdk"/lib/lib{LLVM,clang-cpp,edit}.so.*; do
			[ -L "$file" ] || [ -f "$file" ] && cp -L "$file" "$root/lib/"
		done
		;;
	macos)
		for file in "$sdk"/lib/lib{LLVM,clang-cpp}*.dylib; do
			[ -f "$file" ] && cp -P "$file" "$root/lib/"
		done
		;;
	windows)
		find "$sdk/bin" -name '*.dll' ! -name 'liblldb*' ! -name 'python*' ! -name 'libclang.dll' \
			-exec cp {} "$root/bin/" \;
		;;
esac

# The headers of the compiler itself.
headers=$(echo "$sdk"/lib/clang/*/include)
mkdir -p "$root/lib/clang/$(basename "$(dirname "$headers")")"
cp -R "$headers" "$root/lib/clang/$(basename "$(dirname "$headers")")/include"

du -sh "$root"
output=$PWD/toolchain-wasm-$os-$arch
if [ "$os" = windows ]; then
	(cd "$work" && 7z a -t7z -mx=9 -ms=on "$output.7z" toolchain | tail -2)
else
	tar -C "$work" -cf - toolchain | xz -9e -T0 >"$output.tar.xz"
fi
ls -l "$output".*
