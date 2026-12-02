#!/usr/bin/env bash
# Generate the Xcode project, injecting settings from the git-ignored .env file.
# (Editing the built app afterwards would invalidate its code signature, so this happens up front.)
set -euo pipefail
cd "$(dirname "$0")/.."

# value of KEY from .env, without surrounding quotes; never executes the file
get() { [[ -f .env ]] && grep -E "^$1=" .env | head -1 | cut -d= -f2- | sed -E "s/^['\"]//; s/['\"]\$//" || true; }

# an APP_CONTACT already set in the environment wins over .env
export APP_CONTACT="${APP_CONTACT:-$(get APP_CONTACT)}"
xcodegen generate -q
