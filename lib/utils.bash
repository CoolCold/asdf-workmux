#!/usr/bin/env bash

GH_REPO="https://github.com/raine/workmux"
# First release that ships prebuilt binaries
# shellcheck disable=SC2034 # used by bin/list-all
MIN_BINARY_VERSION="0.1.64"

curl_opts=(-fsSL)
if [ -n "${GITHUB_API_TOKEN:-}" ]; then
	curl_opts=("${curl_opts[@]}" -H "Authorization: token $GITHUB_API_TOKEN")
fi

# stolen from https://github.com/rbenv/ruby-build/pull/631/files#diff-fdcfb8a18714b33b07529b7d02b54f1dR942
sort_versions() {
	sed 'h; s/[+-]/./g; s/.p\([[:digit:]]\)/.z\1/; s/$/.z/; G; s/\n/ /' |
		LC_ALL=C sort -t. -k 1,1 -k 2,2n -k 3,3n -k 4,4n -k 5,5n | awk '{print $2}'
}

list_github_tags() {
	git ls-remote --tags --refs "$GH_REPO" |
		grep -o 'refs/tags/.*' | cut -d/ -f3- |
		sed 's/^v//'
}

# verify_sha256 <file> <checksum-file>: checksum file is "<hash>  <name>"
verify_sha256() {
	local file="$1" sum_file="$2" expected actual
	expected="$(awk '{print $1; exit}' "$sum_file")"
	if command -v sha256sum >/dev/null 2>&1; then
		actual="$(sha256sum "$file" | awk '{print $1}')"
	else
		actual="$(shasum -a 256 "$file" | awk '{print $1}')"
	fi
	if [ -z "$expected" ] || [ "$expected" != "$actual" ]; then
		echo "Checksum mismatch for $(basename "$file"): expected '${expected}', got '${actual}'" >&2
		return 1
	fi
}

get_arch() {
	local arch
	arch=$(uname -m | tr '[:upper:]' '[:lower:]')
	case "$arch" in
	x86_64) echo "amd64" ;;
	aarch64) echo "arm64" ;;
	*) echo "$arch" ;;
	esac
}

get_platform() {
	uname | tr '[:upper:]' '[:lower:]'
}

get_download_url() {
	local version="$1"
	local platform arch
	platform=$(get_platform)
	arch=$(get_arch)

	case "$version" in
	v*) ;;
	*) version="v${version}" ;;
	esac

	echo "${GH_REPO}/releases/download/${version}/workmux-${platform}-${arch}.tar.gz"
}
