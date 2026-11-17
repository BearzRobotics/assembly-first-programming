#!/bin/sh
# a tiny site: out/site/pub is what the server may serve; out/site/secret.txt is not for the public
set -e
rm -rf out/site
mkdir -p out/site/pub/a
echo "welcome to the public page" > out/site/pub/index.txt
echo "the admin password is swordfish" > out/site/secret.txt
ln -s ../secret.txt out/site/pub/link.txt
