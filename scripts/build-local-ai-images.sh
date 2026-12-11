#!/bin/bash
# Rebuilds local OpenCode images from scratch (--no-cache) for every engine
# on PATH. Skips an engine that is not installed. Fails if neither docker nor
# podman is on PATH, or if a build for an installed engine fails.
# sudo is only for the Docker socket. The Docker image user is SUDO_UID.
# Build the Podman image without sudo so it lands in your user image store.
set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_build-common.sh"

build_local_ai_images
