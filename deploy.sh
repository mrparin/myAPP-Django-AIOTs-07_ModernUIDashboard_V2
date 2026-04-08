#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BRANCH="${1:-}"

log() {
    printf '\n[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

fail() {
    printf '\n[ERROR] %s\n' "$*" >&2
    exit 1
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || fail "Required command not found: $1"
}

require_command git
require_command docker

cd "$PROJECT_DIR"

if [ ! -f "docker-compose.yml" ]; then
    fail "docker-compose.yml not found in $PROJECT_DIR"
fi

if [ ! -f ".env" ]; then
    fail ".env not found in $PROJECT_DIR. Create it from .env.example before deploying."
fi

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    fail "This directory is not a git repository: $PROJECT_DIR"
fi

if ! git diff --quiet || ! git diff --cached --quiet; then
    fail "Working tree has uncommitted changes. Commit or stash them before deploy."
fi

CURRENT_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
TARGET_BRANCH="${BRANCH:-$CURRENT_BRANCH}"

log "Project directory: $PROJECT_DIR"
log "Deploy branch: $TARGET_BRANCH"

log "Fetching latest refs"
git fetch --all --prune

if [ "$CURRENT_BRANCH" != "$TARGET_BRANCH" ]; then
    log "Switching branch from $CURRENT_BRANCH to $TARGET_BRANCH"
    git checkout "$TARGET_BRANCH"
fi

log "Pulling latest code"
git pull origin "$TARGET_BRANCH"

log "Building and starting containers"
docker compose up -d --build --remove-orphans

log "Current container status"
docker compose ps

log "Recent web logs"
docker compose logs --tail=40 web || true

log "Recent worker logs"
docker compose logs --tail=40 worker || true

log "Deploy completed"
