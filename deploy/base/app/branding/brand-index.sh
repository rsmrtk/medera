#!/bin/sh
# Copies the SPA to a writable volume and rebrands it; the signed upstream image stays unchanged.
set -eu
cp -R /usr/share/nginx/html/. /w/
cd /w
# shellcheck disable=SC2016 # $SPA_PATH is a literal placeholder that startup.sh fills in later
sed -i \
  -e 's#<title>OpenMRS</title>#<title>Medera</title>#' \
  -e 's#type="image/x-icon"#type="image/svg+xml"#' \
  -e 's#\$SPA_PATH/favicon\.ico#$SPA_PATH/branding/favicon.svg#' \
  -e 's#\$SPA_PATH/manifest\.[0-9a-f]*\.json#$SPA_PATH/branding/manifest.json#' \
  -e 's#content="\#005d5d"#content="\#2c3e8c"#' \
  -e 's#</head>#<style>[class*="poweredByTile"]{display:none!important}</style></head>#' index.html

# Name in texts, but not inside identifiers such as fetchOpenMRSForm; then the teal of the illustrations and the
# built-in logo sprites. The precompressed copies of a changed file are rebuilt.
logo=$(cat /branding/logo.svg)
white=$(cat /branding/logo-white.svg)
cat >/tmp/brand.sed <<SED
s/(^|[^A-Za-z])OpenMRS/\1Medera/g
s/#cee6e5/#d5daf0/gI
s/#7bbcb9/#7f8ccb/gI
s/#8abab8/#8f9bd2/gI
s/#d2e5e5/#dfe3f4/gI
s/#9acbca/#a3add9/gI
s/(--brand-01:|"Brand color #1":\{_default:")#005d5d/\1#2c3e8c/g
s/(--brand-02:|"Brand color #2":\{_default:")#004144/\1#1c2960/g
s/(--brand-03:|"Brand color #3":\{_default:"|solid |wrapper-color: )#007d79/\1#3d52b0/g
s~\("omrs-logo-(full|partial|icon)-(color|mono|grey)",[A-Za-z_\$]+\)~("omrs-logo-\1-\2",'$logo')~g
s~\("omrs-logo-white",'[^']*'\)~("omrs-logo-white",'$white')~g
SED
{
  grep -rlE 'OpenMRS([^a-z]|$)|"omrs-logo-white",' .
  grep -rliE '#(cee6e5|7bbcb9|8abab8|d2e5e5|9acbca)|brand-01:#005d5d|(solid |wrapper-color: )#007d79|"Brand color #1"' .
} | sort -u >/tmp/brand.files
while IFS= read -r f; do
  case "$f" in
    *.js | *.css | *.json) ;;
    *) continue ;;
  esac
  sed -E -i -f /tmp/brand.sed "$f"
  rm -f "$f.br"
  [ ! -f "$f.gz" ] || gzip -c "$f" >"$f.gz"
done </tmp/brand.files

# an upstream update may change these files: fail the rollout instead of shipping a half-branded page
for s in '<title>Medera</title>' 'branding/favicon.svg' 'branding/manifest.json' 'content="#2c3e8c"' 'poweredByTile'; do
  grep -qF "$s" index.html || { echo "FAIL: branding not applied: $s"; exit 1; }
done
for s in 'Medera will open automatically' '#7f8ccb' "\"omrs-logo-full-color\",'<svg" "\"omrs-logo-white\",'<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 352 96\""; do
  grep -rqF "$s" . || { echo "FAIL: branding not applied: $s"; exit 1; }
done
