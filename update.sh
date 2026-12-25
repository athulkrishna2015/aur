#!/usr/bin/env bash
# Bump all *-bin packages to the latest GitHub release.
# Usage: ./update.sh [--push]
#   --push  also commit + push each changed package to AUR (needs SSH key).
set -euo pipefail

cd "$(dirname "$0")"
PUSH=0
[[ "${1:-}" == "--push" ]] && PUSH=1

failed=()

for dir in *-bin; do
	[[ -d "$dir" ]] || continue
	# Packages marked .no-autoupdate are maintained manually (e.g. third-party
	# upstreams that do not follow the storytold/* release conventions).
	[[ -f "$dir/.no-autoupdate" ]] && continue
	pkgfile="$dir/PKGBUILD"
	_pkgname="${dir%-bin}"
	# Release artifacts can be named after the binary rather than the repo
	# (e.g. craft-launcher ships artcraft-launcher-*). PKGBUILD declares _distname
	# to override; it defaults to the repo name.
	_distname=$(grep -E '^_distname=' "$pkgfile" | cut -d= -f2- | tr -d "'\"" || true)
	_distname="${_distname:-$_pkgname}"
	# Release tags normally start with v. Packages can override the prefix
	# (e.g. ArtCraft tags artcraft-v0.41.1).
	_tag_prefix=$(grep -E '^_tag_prefix=' "$pkgfile" | cut -d= -f2- | tr -d "'\"" || true)
	_tag_prefix="${_tag_prefix:-v}"
	# Allow non-storytold upstreams via _upstream_url in PKGBUILD.
	_upstream_url=$(grep -E '^_upstream_url=' "$pkgfile" | cut -d= -f2- | tr -d "'\"") || true
	url="${_upstream_url:-https://github.com/storytold/$_pkgname}"
	# Most releases publish SHA256SUMS.txt; a few publish SHA256SUMS instead.
	_sums_file=$(grep -E '^_sums_file=' "$pkgfile" | cut -d= -f2- | tr -d "'\"") || true
	_sums_file="${_sums_file:-SHA256SUMS.txt}"
	# Some releases use non-default arch labels/extensions (e.g. Ardia: x64 + .tar.xz).
	_linux_arch_x86_64=$(grep -E '^_linux_arch_x86_64=' "$pkgfile" | cut -d= -f2- | tr -d "'\"" || true)
	_linux_arch_x86_64="${_linux_arch_x86_64:-x86_64}"
	_linux_arch_aarch64=$(grep -E '^_linux_arch_aarch64=' "$pkgfile" | cut -d= -f2- | tr -d "'\"" || true)
	_linux_arch_aarch64="${_linux_arch_aarch64:-aarch64}"
	_asset_ext=$(grep -E '^_asset_ext=' "$pkgfile" | cut -d= -f2- | tr -d "'\"" || true)
	_asset_ext="${_asset_ext:-tar.gz}"
	# Extract owner/repo for the GitHub API from the URL.
	_api_path="${url#https://github.com/}"

	# Authenticate GitHub API calls when a token is available. Unauthenticated
	# requests are capped at 60/hour per IP and GitHub-hosted runners share IPs,
	# so CI intermittently gets 403s without this.
	api_args=(--retry 3 --retry-delay 5 -H "Accept: application/vnd.github+json")
	if [[ -n "${GITHUB_TOKEN:-}" ]]; then
		api_args+=(-H "Authorization: Bearer $GITHUB_TOKEN")
	fi

	release_json=$(curl -fsSL "${api_args[@]}" \
		"https://api.github.com/repos/$_api_path/releases/latest") \
		|| { echo "$dir: GitHub API request failed (rate limited? set GITHUB_TOKEN)" >&2; failed+=("$dir"); continue; }
	tag=$(python3 -c 'import sys,json; print(json.load(sys.stdin)["tag_name"])' <<<"$release_json") \
		|| { echo "$dir: could not parse latest release tag" >&2; failed+=("$dir"); continue; }
	latest="${tag#"$_tag_prefix"}"
	current=$(grep -E '^pkgver=' "$pkgfile" | cut -d= -f2)
	pkgrel=$(grep -E '^pkgrel=' "$pkgfile" | cut -d= -f2)

	if [[ "$latest" == "$current" ]]; then
		printf '%s: up to date (%s)\n' "$dir" "$current"
	else
		printf '%s: %s -> %s\n' "$dir" "$current" "$latest"
		sums=$(curl -fsSL --retry 5 --retry-delay 5 --retry-all-errors \
			"$url/releases/download/$tag/$_sums_file" 2>/dev/null || true)
		asset_name() {
			local a="$_linux_arch_x86_64"
			[[ "$1" == "aarch64" ]] && a="$_linux_arch_aarch64"
			printf '%s-%s-linux-%s.%s' "$_distname" "$latest" "$a" "$_asset_ext"
		}
		getsum() {
			local name s
			name=$(asset_name "$1")
			s=$(grep -E "  ${name}$" <<<"$sums" | awk '{print $1}' || true)
			if [[ -n "$s" ]]; then printf '%s' "$s"; return; fi
			# Fallback: per-asset .sha256 file (e.g. Ardia publishes Ardia-<ver>-linux-x64.tar.xz.sha256)
			curl -fsSL --retry 5 --retry-delay 5 --retry-all-errors \
				"$url/releases/download/$tag/${name}.sha256" 2>/dev/null | awk '{print $1}' || true
		}
		# Stage the edit on a copy and verify every architecture's digest
		# rewrote before replacing the recipe, so a missing sha256sums
		# variable can never leave pkgver bumped with a stale hash (the
		# ardia-bin 0.2.52 failure). Common (arch-independent) sources and
		# their sha256sums are left untouched.
		update_package() (
			cd "$dir" || return 1
			local recipe arch sha
			recipe=$(mktemp .update.XXXXXXXX) || return 1
			trap 'rm -f "$recipe" "$recipe.SRCINFO"' EXIT
			sed -e "s/^pkgver=.*/pkgver=$latest/" -e 's/^pkgrel=.*/pkgrel=1/' PKGBUILD > "$recipe" || return 1
			for arch in x86_64 aarch64; do
				if ! grep -q "^source_$arch=" "$recipe"; then
					[[ $arch == aarch64 ]] && continue
					echo "$dir: missing source_$arch" >&2
					return 1
				fi
				sha=$(getsum "$arch") || return 1
				if ! [[ $sha =~ ^[0-9a-fA-F]{64}$ ]]; then
					echo "$dir: missing or invalid $arch checksum" >&2
					return 1
				fi
				sed -i "s/^sha256sums_$arch=.*/sha256sums_$arch=('$sha')/" "$recipe" || return 1
				if ! grep -Fxq "sha256sums_$arch=('$sha')" "$recipe"; then
					echo "$dir: failed to rewrite sha256sums_$arch" >&2
					return 1
				fi
			done
			makepkg -p "$recipe" --printsrcinfo > "$recipe.SRCINFO" || return 1
			chmod 644 "$recipe" && mv "$recipe" PKGBUILD && mv "$recipe.SRCINFO" .SRCINFO
		)
		if ! update_package; then
			failed+=("$dir")
			continue
		fi
	fi

	if (( PUSH )); then
		# Avoid rapid-fire SSH sessions to AUR from the same CI runner IP.
		# A small jittered delay between repos reduces chance of the AUR
		# SSH daemon dropping connections.
		sleep "${AUR_CLONE_DELAY:-2}.$((RANDOM % 90 + 10))"
		work=$(mktemp -d)
		clone_ok=0
		for attempt in 1 2 3; do
			if git clone -q "ssh://aur@aur.archlinux.org/$dir.git" "$work/$dir" 2>/tmp/clone-err; then
				clone_ok=1
				break
			fi
			# Exponential backoff: 5s, 10s, 15s after attempts 1 and 2.
			[[ $attempt -lt 3 ]] && sleep $((attempt * 5))
		done
		if (( ! clone_ok )); then
			# A new package base has no AUR repo to clone. AUR creates it on
			# first push, so initialize a local repo instead of failing.
			if grep -qi 'not found' /tmp/clone-err; then
				printf '%s: new AUR package base; initializing locally\n' "$dir"
				git init -q "$work/$dir"
				git -C "$work/$dir" remote add origin "ssh://aur@aur.archlinux.org/$dir.git"
			else
				echo "$dir: AUR clone failed: $(cat /tmp/clone-err)" >&2
				rm -rf "$work"
				failed+=("$dir")
				continue
			fi
		fi
		# Copy PKGBUILD, .SRCINFO and any extra source files (icons, patches, ...)
		# so the AUR hook finds every file referenced by source=/source_<arch>=.
		cp "$dir/PKGBUILD" "$dir/.SRCINFO" "$work/$dir/"
		for extra in "$dir"/*; do
			[[ -f "$extra" ]] || continue
			case "$(basename "$extra")" in
				PKGBUILD|.SRCINFO) continue ;;
				*.tar.gz|*.tar.zst|*.tar.xz|*.pkg.tar.*) continue ;;
			esac
			cp "$extra" "$work/$dir/"
		done
		git -C "$work/$dir" add -A
		if git -C "$work/$dir" diff --cached --quiet; then
			rm -rf "$work"
			printf '%s: AUR already has %s-%s; no push needed\n' "$dir" "$latest" "$pkgrel"
			continue
		fi
		# Re-read pkgrel after any sed bump above so the message matches.
		pkgrel=$(grep -E '^pkgrel=' "$pkgfile" | cut -d= -f2)
		git -C "$work/$dir" -c user.name="${GIT_AUTHOR_NAME:-aur}" -c user.email="${GIT_AUTHOR_EMAIL:-aur@localhost}" \
			commit -qm "Update to $latest-$pkgrel"
		for attempt in 1 2 3; do
			if git -C "$work/$dir" push -q; then
				break
			fi
			[[ $attempt -lt 3 ]] && sleep $((attempt * 5))
		done || { echo "$dir: AUR push failed" >&2; failed+=("$dir"); }
		rm -rf "$work"
		printf '%s: pushed %s-%s to AUR\n' "$dir" "$latest" "$pkgrel"
	fi
done

if (( ${#failed[@]} )); then
	echo "FAILED packages: ${failed[*]}" >&2
	exit 1
fi
