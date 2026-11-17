#!/bin/bash
# newproject.sh NAME [DIR] - create a new Zig systems project from this chapter's template (default DIR: ./NAME).
set -e
name=${1:?usage: newproject.sh NAME [DIR]}
dir=${2:-$name}
here=$(cd "$(dirname "$0")" && pwd)
[[ $name =~ ^[a-z][a-z0-9_]*$ ]] || { echo "NAME must be lower-case letters, digits and underscores"; exit 2; }
[ -e "$dir" ] && { echo "$dir exists"; exit 2; }
mkdir -p "$dir"
cp -r "$here/template/." "$dir/"
find "$dir" -type f \( -name '*.zig' -o -name '*.md' \) -exec sed -i "s/@NAME@/$name/g" {} +
echo "created $dir"
