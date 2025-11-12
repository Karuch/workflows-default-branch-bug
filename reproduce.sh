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
ZERO_COUNT=0

for i in $(seq 1 10); do
  REPO_NAME="workflows-default-branch-bug-test-${i}"
  FULL_REPO="${USERNAME}/${REPO_NAME}"
  echo "🔹 Test #${i}: creating ${FULL_REPO}"

  # ✅ Create repo (non-interactive)
  gh repo create "${FULL_REPO}" --public >/dev/null 2>&1

  # Initialize and push from ./src to provided branch
  (
    cd "${SRC_DIR}"
    git init -b "${BRANCH_NAME}" >/dev/null 2>&1
    git remote add origin "git@github.com:${FULL_REPO}.git" >/dev/null 2>&1
    git add . >/dev/null 2>&1
    git commit -m "Initial commit" >/dev/null 2>&1
    git push -u origin "${BRANCH_NAME}" >/dev/null 2>&1
    rm -rf ./.git
  )

  sleep 20

  echo "Workflows detected for ${FULL_REPO}:"

  # Get workflow count safely
  COUNT=$(gh workflow list -R "${FULL_REPO}" --json name --jq 'length' 2>/dev/null || true)
  COUNT=${COUNT:-0}

  # Print names (if any)
  NAMES=$(gh workflow list -R "${FULL_REPO}" --json name --jq 'map("- " + .name) | join("\n")' 2>/dev/null || true)
  echo "Total workflows: ${COUNT}"
  if [ -n "${NAMES}" ]; then
    echo "${NAMES}"
  fi

  # Counters
  if [ "${COUNT}" -eq 1 ]; then
    ONE_COUNT=$((ONE_COUNT + 1))
  elif [ "${COUNT}" -eq 0 ]; then
    ZERO_COUNT=$((ZERO_COUNT + 1))
  fi

  echo "Deleting ${FULL_REPO}..."
  gh repo delete "${FULL_REPO}" --yes >/dev/null 2>&1
  echo "---------------------------------------------"
done

echo "🧾 Test summary:"
echo "Total tests: 5"
echo "Cases where only 1 workflow appeared: ${ONE_COUNT}"
echo "Cases where 0 workflows appeared: ${ZERO_COUNT}"
echo "---------------------------------------------"
