#!/bin/bash
# Shared build logic for scripts/build-docker-images.sh,
# scripts/build-podman-images.sh, and scripts/build-local-ai-images.sh.
# Not meant to be run directly.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# dir: leaf directory a README's build command would cd into (used as the
#   default Dockerfile location and, for simple leaves, the build context).
# tag: image tag to apply.
# dockerfile/context: overridden for local-ai/opencode, which builds from its
#   parent directory so both engines can share one entrypoint.sh (see
#   local-ai/opencode/*/README.md).
# Docker cannot remap the host user at container start, so the image's agent
# user is created with the invoking human's uid/gid. On Linux, sudo is often
# the only way to open the Docker socket; inside that script id -u is 0, and
# useradd refuses a second uid 0. SUDO_UID/SUDO_GID are the human who typed
# sudo. Without sudo (macOS Docker Desktop, or a user who can open the socket),
# those variables are unset and id -u is already the right id.
resolve_docker_host_ids() {
  if [ -n "${SUDO_UID:-}" ] && [ -n "${SUDO_GID:-}" ]; then
    docker_user_id="$SUDO_UID"
    docker_group_id="$SUDO_GID"
  else
    docker_user_id="$(id -u)"
    docker_group_id="$(id -g)"
  fi
  if [ "$docker_user_id" -eq 0 ]; then
    echo >&2 "ERROR: refusing to bake uid 0 into a Docker image."
    echo >&2 "The container user must be the human who owns the project files."
    echo >&2 "Run this script as that user, or with sudo from that user so SUDO_UID is set."
    exit 1
  fi
}

build() {
  local engine="$1" dir="$2" tag="$3"
  local dockerfile="${4:-$dir/Dockerfile}" context="${5:-$dir}"
  echo "==> [$engine] building $tag (--no-cache)"
  if [ "$engine" = "docker" ]; then
    resolve_docker_host_ids
    docker build --no-cache \
      --build-arg USER_ID="$docker_user_id" \
      --build-arg GROUP_ID="$docker_group_id" \
      -f "$dockerfile" -t "$tag" "$context"
  else
    podman build --no-cache -f "$dockerfile" -t "$tag" "$context"
  fi
}

# Cloud agents only. OpenCode is build_local_ai_images.
build_cloud_images() {
  local engine="$1"
  if [ "$engine" = "docker" ]; then
    build docker "$root/docker/claude-code" "cca-claude-code"
    build docker "$root/docker/openai-codex" "cca-openai-codex"
    build docker "$root/docker/grok-build" "cca-grok-build"
  elif [ "$engine" = "podman" ]; then
    build podman "$root/podman/claude-code" "localhost/cca-claude-code:latest"
    build podman "$root/podman/openai-codex" "localhost/cca-openai-codex:latest"
    build podman "$root/podman/grok-build" "localhost/cca-grok-build:latest"
  else
    echo >&2 "ERROR: unknown engine '$engine'"
    exit 1
  fi
  echo "==> [$engine] cloud images rebuilt"
}

# OpenCode on every engine that is actually installed. A missing engine is
# skipped; a failed build of an installed engine still aborts (set -e).
build_local_ai_images() {
  local built=0
  if command -v docker >/dev/null 2>&1; then
    build docker "$root/local-ai/opencode/docker" "cca-opencode" \
      "$root/local-ai/opencode/docker/Dockerfile" "$root/local-ai/opencode"
    built=1
  else
    echo "==> [docker] not on PATH, skipping local OpenCode image"
  fi
  if command -v podman >/dev/null 2>&1; then
    build podman "$root/local-ai/opencode/podman" "localhost/cca-opencode:latest" \
      "$root/local-ai/opencode/podman/Dockerfile" "$root/local-ai/opencode"
    built=1
  else
    echo "==> [podman] not on PATH, skipping local OpenCode image"
  fi
  if [ "$built" -eq 0 ]; then
    echo >&2 "ERROR: neither docker nor podman is on PATH"
    exit 1
  fi
  echo "==> [local-ai] images rebuilt for installed engines"
}
