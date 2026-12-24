#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
if ! xcode-select -p >/dev/null 2>&1; then
  echo "请运行 xcode-select --install，安装完成后再试。"
  exit 1
fi
if ! command -v brew >/dev/null; then
  echo "构建需要 Homebrew，请先从 https://brew.sh 安装。"
  exit 1
fi
packages=()
if ! command -v cargo >/dev/null; then packages+=(rust); fi
if ! brew list --versions libmtp >/dev/null 2>&1; then packages+=(libmtp); fi
if (( ${#packages[@]} )); then
  echo "需要通过 Homebrew 安装构建依赖：${packages[*]}"
  read -r -p "继续？[y/N] " answer
  [[ "$answer" == y || "$answer" == Y ]] || exit 1
  brew install "${packages[@]}"
fi
bash Scripts/build.sh
open -R "dist/TransToAny.dmg"
