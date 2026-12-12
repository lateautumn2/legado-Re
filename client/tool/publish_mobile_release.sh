#!/usr/bin/env bash
set -euo pipefail

tag=${1:?Expected release tag}
assets=${2:?Expected release asset directory}
[[ "$tag" =~ ^[0-9]+\.[0-9]{2}\.[0-9]{6}$ ]]
tag_ref="refs/tags/$tag"
refs=$(git ls-remote --exit-code origin "$tag_ref" "$tag_ref^{}")
tag_commit=$(awk -v ref="$tag_ref" '
  $2 == ref { direct = $1 }
  $2 == (ref "^{}") { peeled = $1 }
  END { print (peeled != "" ? peeled : direct) }
' <<< "$refs")
if [[ "$tag_commit" != "$(git rev-parse HEAD)" ]]; then
  echo 'The existing tag no longer points to the built commit.' >&2
  exit 1
fi

files=()
for suffix in android-arm64.apk ios-arm64-unsigned.ipa windows-x64.zip; do
  file="$assets/Reading-Re-$tag-$suffix"
  if [ -s "$file" ]; then files+=("$file"); fi
done
if [[ ${#files[@]} -eq 0 ]]; then
  echo 'No verified release packages to publish.' >&2
  exit 1
fi

if existing=$(gh release view "$tag" --json assets,isDraft); then
  jq -e '.isDraft == false' <<< "$existing" >/dev/null
  for file in "${files[@]}"; do
    if jq -e --arg name "${file##*/}" 'any(.assets[]; .name == $name and (.state | ascii_downcase) == "uploaded" and .size > 0)' <<< "$existing" >/dev/null; then
      printf 'Already published: %s\n' "${file##*/}"
    else
      gh release upload "$tag" "$file"
    fi
  done
else
  notes=(--generate-notes)
  if [ -s "release-notes/$tag.md" ]; then
    notes=(--notes-file "release-notes/$tag.md")
  fi
  gh release create "$tag" "${files[@]}" --verify-tag --target "$tag_commit" \
    --title "阅读 Re $tag" "${notes[@]}"
fi
