#!/bin/sh
# Rebrands the pages that the OpenMRS server renders itself: setup progress, database update and startup errors.
# Templates come from the war in the signed image; the changed copies go to /w/brand, and Tomcat serves
# them in front of the originals (PreResources in context.xml). The image and the war stay unchanged.
set -eu
src=/tmp/brand-src
out=/w/brand
filter=org/openmrs/web/filter
mkdir -p "$src" "$out/classes" "$out/images"
cd "$src"
jar xf /openmrs/distribution/openmrs_core/openmrs.war WEB-INF/lib
for j in WEB-INF/lib/openmrs-web-[0-9]*.jar; do
  (cd "$out/classes" && jar xf "$src/$j" "$filter/footer.vm" "$filter/initialization" "$filter/update" "$filter/startuperror")
done
rm -rf "$src"
cd "$out/classes"
find org -type f ! -name '*.vm' -delete

# The copyright line stays: it belongs to OpenMRS
find org -name '*.vm' -exec sed -i \
  -e '/&copy; OpenMRS/!s/OpenMRS White Logo/Medera/g' \
  -e '/&copy; OpenMRS/!s/OpenMRS Logo/Medera/g' \
  -e '/&copy; OpenMRS/!s/OpenMRS/Medera/g' \
  -e 's/&copy; OpenMRS/Built with OpenMRS. \&copy; OpenMRS/' \
  -e 's#images/openmrs_logo_white\.gif#images/medera-mark.svg#g' \
  -e 's#images/openmrslogo\.png#images/medera-logo.svg#g' \
  -e 's/#246[bB]63/#2c3e8c/g' \
  -e 's/#[fF]26522/#2c3e8c/g' \
  -e 's/#5[bB]57[aA]6/#1c2960/g' \
  -e 's/#0083a3/#2c3e8c/g' \
  -e 's/#00a3c4/#3d52b0/g' \
  -e 's/#ecf3f7/#f4f4f4/g' \
  -e 's/min-width: 930px;/flex: 1;/' \
  -e 's/margin-right: 600px;//' \
  -e 's#</head>#<style>.logo-section img { height: 72px; } .ui-progressbar { border-color: \#3d52b0 !important; } .ui-progressbar .ui-widget-header { background: \#3d52b0 !important; border-color: \#3d52b0 !important; }</style></head>#' {} +
# Translated texts live in a jar that wins over our copy, so the name is replaced where a template prints them
find org -name '*.vm' -exec sed -E -i \
  -e 's/\$l10n\.get\("install\.header\.caption"\)\.insert\([^)]*\)/Medera setup/' \
  -e 's/\$l10n\.get\(([^()]|\([^()]*\))*\)(\.insert\(([^()]|\([^()]*\))*\))?/&.toString().replace("OpenMRS", "Medera")/g' {} +

cp /branding/favicon.svg "$out/images/medera-mark.svg"
cp /branding/logo.svg "$out/images/medera-logo.svg"
for f in openmrs-favicon.ico openmrs-favicon.png openmrs_logo_white.gif; do cp /branding/mark.png "$out/images/$f"; done

sed -i 's#^</Context>#<Resources><PreResources className="org.apache.catalina.webresources.DirResourceSet" base="/usr/local/tomcat/brand/classes" webAppMount="/WEB-INF/classes"/><PreResources className="org.apache.catalina.webresources.DirResourceSet" base="/usr/local/tomcat/brand/images" webAppMount="/images"/></Resources></Context>#' /w/conf/context.xml

# an upstream update may change these files: fail the rollout instead of shipping a half-branded page
check() { grep -qF "$1" "$2" || { echo "FAIL: branding not applied: $1 in $2"; exit 1; }; }
for d in initialization update startuperror; do
  check images/medera-mark.svg "$filter/$d/header.vm"
  check 'color: #2c3e8c' "$filter/$d/header.vm"
done
check images/medera-logo.svg "$filter/footer.vm"
check 'Medera setup' "$filter/initialization/header.vm"
# shellcheck disable=SC2016 # Velocity code, not shell
check '$task.displayText()).toString().replace("OpenMRS", "Medera")' "$filter/initialization/progress.vm"
check brand/classes /w/conf/context.xml
