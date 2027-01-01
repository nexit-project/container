#!/bin/sh

set -eu

ROOT_DIR=$(git rev-parse --show-toplevel)
cd "$ROOT_DIR"

REMOTE=${APPLE_REMOTE:-apple}
REF=${APPLE_REF:-main}
CHECK_ONLY=false

case "${1:-}" in
    "" )
        ;;
    "--check" )
        CHECK_ONLY=true
        ;;
    "--help"|"-h")
        echo "Usage: scripts/sync-apple.sh [--check]"
        echo "Environment: APPLE_REMOTE (default: apple), APPLE_REF (default: main)"
        exit 0
        ;;
    * )
        echo "Unknown argument: $1" >&2
        echo "Usage: scripts/sync-apple.sh [--check]" >&2
        exit 2
        ;;
esac

if ! git rev-parse --git-dir >/dev/null 2>&1; then
    echo "sync-apple.sh must be run inside a git repository" >&2
    exit 2
fi

if ! git remote get-url "$REMOTE" >/dev/null 2>&1; then
    git remote add "$REMOTE" https://github.com/apple/container.git
fi

git fetch "$REMOTE" "$REF"

if git merge-base --is-ancestor HEAD FETCH_HEAD; then
    echo "The FreeBSD branch already contains all commits from $REMOTE/$REF."
    exit 0
fi

if [ "$CHECK_ONLY" = "true" ]; then
    echo "Apple upstream has new commits. Run scripts/sync-apple.sh to merge them."
    exit 3
fi

if [ -n "$(git status --porcelain)" ]; then
    echo "The worktree is dirty. Commit or stash local changes before syncing Apple upstream." >&2
    exit 2
fi

git merge --no-edit FETCH_HEAD
