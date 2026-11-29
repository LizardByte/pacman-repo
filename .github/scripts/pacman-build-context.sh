#!/usr/bin/env bash
set -euo pipefail

recipes=$1
architecture=$2
shift 2
targets=("$@")
export LC_ALL=C
shopt -s nullglob
metadata=("$recipes"/*/.SRCINFO)
if (( ${#metadata[@]} == 0 )); then
    printf 'No .SRCINFO files found under %s\n' "$recipes" >&2
    exit 1
fi

dependencies=$(awk -v arch="$architecture" '
    function package_name(requirement) {
        sub(/[<=>].*$/, "", requirement)
        return requirement
    }

    $2 != "=" { next }
    $1 == "pkgname" || $1 == "provides" || $1 == "provides_" arch {
        local_packages[package_name($3)] = 1
    }
    $1 ~ /^(depends|makedepends|checkdepends)$/ ||
            $1 ~ "^(depends|makedepends|checkdepends)_" arch "$" {
        requirements[$3] = 1
    }
    END {
        for (requirement in requirements)
            if (!(package_name(requirement) in local_packages))
                print requirement
    }
' "${metadata[@]}" | sort)

while IFS= read -r dependency; do
    if [[ -n $dependency ]]; then
        targets+=("$dependency")
    fi
done <<< "$dependencies"

# Resolve the whole dependency tree, including libraries already installed in the CI image.
database=$(mktemp -d)
trap 'rm -rf -- "$database"' EXIT
sync_database=$(pacman-conf DBPath)
ln -s -- "$sync_database/sync" "$database/sync"
pacman --dbpath "$database" --sync --print-format '%n %v' --quiet --noconfirm -- "${targets[@]}" | sort -u
