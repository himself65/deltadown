#!/usr/bin/env bash
set -euo pipefail
version=$1
work=$2
source_file=$3
host="$(dirname "$0")/host.cpp"
cd "$work"
# Verify the public release archives before using either executable.
curl -fsSL --retry 2 "https://repo.maven.apache.org/maven2/com/facebook/hermes/hermes-ios/$version/hermes-ios-$version-hermes-ios-release.tar.gz" -o vm.tgz
curl -fsSL --retry 2 "https://registry.npmjs.org/hermes-compiler/-/hermes-compiler-$version.tgz" -o compiler.tgz
echo '4e137490ffdf5b145bd629c5cabdfe9aee54573308d7c357bc3300ac78d64507  vm.tgz' | shasum -a 256 -c - >&2
[[ "$(openssl dgst -sha512 -binary compiler.tgz | openssl base64 -A)" == '4Gze+pGTGTUBRmnv6LtdOMo6ZzMMh3hEkvDiWzvuNL5LM0EO5YGhr8xh3fRjFaEqReUwEGjJGcGgEPFe9+E6Gw==' ]]
tar xzf vm.tgz
tar xzf compiler.tgz package/hermesc/osx-bin/hermesc
sdk="$work/destroot"
framework="$sdk/Library/Frameworks/macosx"
xcrun --sdk macosx clang++ -std=c++20 -O2 -I"$sdk/include" -F"$framework" -framework hermesvm \
  -Wl,-rpath,"$framework" "$host" -o host
package/hermesc/osx-bin/hermesc -O -Xes6-block-scoping -emit-binary -out suite.hbc "$source_file" >&2
./host suite.hbc
