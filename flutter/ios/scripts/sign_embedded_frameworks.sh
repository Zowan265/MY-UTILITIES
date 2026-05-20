#!/bin/bash
# Re-sign embedded frameworks (e.g. objective_c from Dart native assets) for device install.
set -euo pipefail

if [ -z "${EXPANDED_CODE_SIGN_IDENTITY:-}" ] || [ "${EXPANDED_CODE_SIGN_IDENTITY}" = "-" ]; then
  echo "warning: No code sign identity; skipping embedded framework signing."
  exit 0
fi

FRAMEWORKS_DIR="${TARGET_BUILD_DIR}/${WRAPPER_NAME}/Frameworks"
if [ ! -d "${FRAMEWORKS_DIR}" ]; then
  exit 0
fi

echo "Signing embedded frameworks in ${FRAMEWORKS_DIR}"

find "${FRAMEWORKS_DIR}" -depth -type d -name '*.framework' | while read -r framework; do
  echo "  codesign ${framework}"
  /usr/bin/codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY}" \
    --preserve-metadata=identifier,entitlements,flags \
    --timestamp=none \
    "${framework}"
done
