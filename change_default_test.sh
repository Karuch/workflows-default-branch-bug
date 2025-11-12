#!/usr/bin/env bash
set -euo pipefail

# Usage:
#   ./reproduce.sh <username_or_org> [branch_name]
# Example:
#   ./reproduce.sh Karuch dev

USERNAME="${1:?Usage: $0 <username_or_org> [branch_name]}"
BRANCH_NAME="${2:-dev}"
SRC_DIR="./src"

if [ ! -d "${SRC_DIR}" ]; then
  echo "❌ Error: ${SRC_DIR} directory not found."
  exit 1
fi

echo "However, you should see that some of the tests are showing only one workflow."
echo "Using branch: ${BRANCH_NAME}"
echo "---------------------------------------------"

ONE_COUNT=0

for i in $(seq 1 10); do
  REPO_NAME="workflows-default-branch-bug-test-${i}"
  FULL_REPO="${USERNAME}/${REPO_NAME}"
  echo "🔹 Test #${i}: creating ${FULL_REPO}"

  # Create repo non-interactively; if it exists, delete and recreate
  if ! gh repo create "${FULL_REPO}" --public --confirm >/dev/null 2>&1; then
    echo "ℹ️ Repo likely exists or creation failed; attempting delete then recreate..."
    gh repo delete "${FULL_REPO}" --yes >/dev/null 2>&1 || true
    gh repo create "${FULL_REPO}" --public --confirm >/dev/null 2>&1
  fi

  # (Re)init a clean git repo in ./src and push
  (
    cd "${SRC_DIR}"

    # Ensure we start clean
    if [ -d .git ]; then
      rm -rf .git
    fi

    git init -b "${BRANCH_NAME}" >/dev/null 2>&1
    git remote add origin "git@github.com:${FULL_REPO}.git" >/dev/null 2>&1
    git add . >/dev/null 2>&1
    git commit -m "Initial commit" >/dev/null 2>&1
    git push -u origin "${BRANCH_NAME}" >/dev/null 2>&1
  )

  # Give GitHub a moment to index workflows
  sleep 20

  echo "Workflows detected for ${FULL_REPO}:"

  COUNT=$(gh workflow list -R "${FULL_REPO}" --json name --jq 'length' 2>/dev/null || true)
  COUNT=${COUNT:-0}
  if ! [[ "$COUNT" =~ ^[0-9]+$ ]]; then
    COUNT=0
  fi

  NAMES=$(gh workflow list -R "${FULL_REPO}" --json name --jq 'map("- " + .name) | join("\n")' 2>/dev/null || echo "")

  echo "Total workflows: ${COUNT}"
  if [ -n "${NAMES}" ]; then
    echo "${NAMES}"
  fi

  if [ "${COUNT}" -eq 1 ]; then
    echo "⚠️ only one workflow detected — stopping further tests."
    echo "current default branch is:"
    gh repo view "${FULL_REPO}" --json defaultBranchRef --jq '.defaultBranchRef.name'

    echo 'creating another branch named "test" and set it to default...'
    (
      cd "${SRC_DIR}"
      git checkout -b test >/dev/null 2>&1
      git push -u origin test >/dev/null 2>&1
    )

    gh api -X PATCH "repos/${FULL_REPO}" -f default_branch=test >/dev/null 2>&1

    echo 'if you see "test", it means default branch changed successfully:'
    gh repo view "${FULL_REPO}" --json defaultBranchRef --jq '.defaultBranchRef.name'

    # Re-fetch workflows after default change
    NEW_COUNT=$(gh workflow list -R "${FULL_REPO}" --json name --jq 'length' 2>/dev/null || true)
    NEW_COUNT=${NEW_COUNT:-0}
    if ! [[ "$NEW_COUNT" =~ ^[0-9]+$ ]]; then
      NEW_COUNT=0
    fi

    NEW_NAMES=$(gh workflow list -R "${FULL_REPO}" --json name --jq 'map("- " + .name) | join("\n")' 2>/dev/null || echo "")
    echo "Total workflows (after default change): ${NEW_COUNT}"
    if [ -n "${NEW_NAMES}" ]; then
      echo "${NEW_NAMES}"
    fi

    # Cleanup
    rm -rf "${SRC_DIR}/.git"
    echo "Deleting ${FULL_REPO}..."
    gh repo delete "${FULL_REPO}" --yes >/dev/null 2>&1
    echo "---------------------------------------------"
    break
  fi

  echo "Deleting ${FULL_REPO}..."
  rm -rf "${SRC_DIR}/.git"
  gh repo delete "${FULL_REPO}" --yes >/dev/null 2>&1
  echo "---------------------------------------------"
done
