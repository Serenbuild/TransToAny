#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
if [[ "$(uname)" == Darwin ]]; then
  prefix="$(brew --prefix libmtp)"
  export C_INCLUDE_PATH="$prefix/include"
  export LIBRARY_PATH="$prefix/lib"
fi
cargo test --locked
cargo build --locked --release
swiftc -frontend -parse App/*.swift
clang -Wall -Wextra -Werror -c Native/usb.c -o .build/usb.o
clang -c Tests/Device.c -o .build/mock.o
swiftc -swift-version 5 -typecheck -import-objc-header Native/TransToAny.h App/Bridge.swift App/Workspace.swift
common=(-swift-version 5 -import-objc-header Native/TransToAny.h App/Bridge.swift .build/usb.o target/release/libtranstoany.a)
swiftc "${common[@]}" .build/mock.o Tests/Integration.swift -o .build/integration
.build/integration
swiftc "${common[@]}" -L"$LIBRARY_PATH" -lmtp Tests/Probe.swift -o .build/probe
if [[ "${1:-}" == --probe ]]; then .build/probe; fi
