#!/usr/bin/env bash
set -euo pipefail
base=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
compiler=${GO_BIN:-go}
mkdir -p -- "$base/bin"
cd -- "$base/source"
export CGO_ENABLED=0 GOWORK=off GOPROXY=off GOTOOLCHAIN=local
"$compiler" test ./...
for arch in amd64 arm64; do
  GOOS=linux GOARCH=$arch "$compiler" build -trimpath -buildvcs=false -ldflags='-s -w' -o "$base/bin/hcr-turbo-linux-$arch" ./cmd/hcr-server
done
cd -- "$base/bin"
sha256sum hcr-turbo-linux-amd64 hcr-turbo-linux-arm64 > SHA256SUMS
