#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp update.sh "$work/"
mkdir "$work/ardia-bin"
cp ardia-bin/PKGBUILD "$work/ardia-bin/"
cd "$work"
cat > curl <<'MOCK'
#!/usr/bin/env bash
case "${!#}" in
	*/releases/latest) echo '{"tag_name":"v9.9.9"}' ;;
	*/Ardia-9.9.9-linux-x64.tar.xz.sha256) printf '%064d  Ardia-9.9.9-linux-x64.tar.xz\n' 1 ;;
	*/Ardia-9.9.9-linux-aarch64.tar.xz.sha256) printf '%064d  Ardia-9.9.9-linux-aarch64.tar.xz\n' 2 ;;
	*) exit 1 ;;
esac
MOCK
chmod +x curl
export PATH="$work:$PATH"
cp ardia-bin/PKGBUILD original
./update.sh
grep -Fxq $'\tpkgrel = 1' ardia-bin/.SRCINFO
grep -Fxq $'\tpkgver = 9.9.9' ardia-bin/.SRCINFO
grep -Fxq "$(printf '\tsha256sums_x86_64 = %064d' 1)" ardia-bin/.SRCINFO
for arch in x86_64 aarch64; do
	cp original ardia-bin/PKGBUILD
	if [[ $arch == x86_64 ]]; then
		sed -i 's/^sha256sums_x86_64=/sha256sums=/' ardia-bin/PKGBUILD
	else
		echo 'source_aarch64=("arm.tar.xz")' >> ardia-bin/PKGBUILD
	fi
	cp ardia-bin/PKGBUILD before
	if ./update.sh; then exit 1; fi
	cmp before ardia-bin/PKGBUILD
done
sed -i "s/^arch=.*/arch=('x86_64' 'aarch64')/" ardia-bin/PKGBUILD
printf "sha256sums_aarch64=('%064d')\n" 0 >> ardia-bin/PKGBUILD
./update.sh
grep -Fxq "$(printf '\tsha256sums_aarch64 = %064d' 2)" ardia-bin/.SRCINFO
grep -Fxq "$(printf '\tsha256sums_x86_64 = %064d' 1)" ardia-bin/.SRCINFO
