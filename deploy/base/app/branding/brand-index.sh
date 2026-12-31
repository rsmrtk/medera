#!/bin/sh
# Copies the SPA to a writable volume and rebrands index.html; the signed upstream image stays unchanged.
set -eu
cp -R /usr/share/nginx/html/. /w/
# shellcheck disable=SC2016 # $SPA_PATH is a literal placeholder that startup.sh fills in later
sed -i \
  -e 's#<title>OpenMRS</title>#<title>Medera</title>#' \
  -e 's#type="image/x-icon"#type="image/svg+xml"#' \
  -e 's#\$SPA_PATH/favicon\.ico#$SPA_PATH/branding/favicon.svg#' \
  -e 's#\$SPA_PATH/manifest\.[0-9a-f]*\.json#$SPA_PATH/branding/manifest.json#' \
  -e 's#content="\#005d5d"#content="\#2c3e8c"#' /w/index.html
# an upstream update may change index.html: fail the rollout instead of shipping a half-branded page
for s in '<title>Medera</title>' 'branding/favicon.svg' 'branding/manifest.json' 'content="#2c3e8c"'; do
  grep -qF "$s" /w/index.html || { echo "FAIL: branding not applied: $s"; exit 1; }
done
