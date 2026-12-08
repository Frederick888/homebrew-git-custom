#!/usr/bin/env bash

set -eo pipefail
shopt -s inherit_errexit

function cleanup()
{
  rm -rf ./homebrew-core
  # Restore depends_on bash
  awk '{ print } /^  depends_on "pkgconf" => :build$/ { print "  depends_on \"bash\"" }' ./Formula/g/git-custom.rb >./Formula/g/git-custom.rb.tmp
  mv ./Formula/g/git-custom.rb.tmp ./Formula/g/git-custom.rb
}

trap cleanup EXIT

clone_from='Tue Jul 01 00:00:00 2025 +0000'
last_commit="$(cat ./homebrew_core_commit)"
declare -a commits

REACHED_LAST_COMMIT=0
git clone --shallow-since="$clone_from" https://github.com/Homebrew/homebrew-core.git
while read -r commit
do
  if [[ $REACHED_LAST_COMMIT -gt 0 ]] || [[ "$commit" == "$last_commit" ]]
  then
    REACHED_LAST_COMMIT=1
    continue
  fi
  commits=("$commit" "${commits[@]}")
done < <(
  # shellcheck disable=SC2312
  git -C ./homebrew-core log --format='%H' -- ./Formula/git.rb ./Formula/g/git.rb
)

printf 'Applying commits %s\n' "${commits[*]}"

# Remove depends_on bash, which stops some depends_on patches from being applied
grep -v -x -F '  depends_on "bash"' ./Formula/g/git-custom.rb >./Formula/g/git-custom.rb.tmp
mv ./Formula/g/git-custom.rb.tmp ./Formula/g/git-custom.rb

for commit in "${commits[@]}"
do
  if grep "^$commit" ./homebrew_core_ignored_commits
  then
    printf 'Ignoring commit %s as it was found in homebrew_core_ignored_commits\n' "$commit"
    continue
  fi
  if [[ "$(git -C ./homebrew-core show --no-patch --format='%s' "$commit" || true)" == *'update'*'bottle'* ]]
  then
    printf 'Ignoring commit %s as it appears to be a bottle update\n' "$commit"
    continue
  fi
  if git -C ./homebrew-core show "$commit" -- ./Formula/git.rb ./Formula/g/git.rb | sed 's/git.rb/git-custom.rb/g' | git apply -C1
  then
    printf '%s\n' "$commit" | tee ./homebrew_core_commit
  else
    printf 'Failed to apply %s\n' "$commit"
    exit 0
  fi
done
