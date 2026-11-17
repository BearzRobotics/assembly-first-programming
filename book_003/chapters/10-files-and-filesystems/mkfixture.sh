#!/bin/sh
# Build the directory tree the chapter explores (out/tree). Modes are set explicitly so that the umask of the caller does not matter.
set -e
rm -rf out/tree
mkdir -p out/tree/notes out/tree/sticky
umask 022
printf 'hello, tree\n' > out/tree/README        ; chmod 644 out/tree/README
printf '#!/bin/sh\n' > out/tree/run.sh          ; chmod 755 out/tree/run.sh
printf 'k\n' > out/tree/secret                  ; chmod 600 out/tree/secret
printf 'alpha\n' > out/tree/notes/a.txt         ; chmod 644 out/tree/notes/a.txt
printf 'bravo bravo\n' > out/tree/notes/b.txt   ; chmod 644 out/tree/notes/b.txt
printf 'dot\n' > out/tree/.hidden               ; chmod 644 out/tree/.hidden
chmod 755 out/tree/notes ; chmod 1777 out/tree/sticky
ln -s README out/tree/link
ln -s nowhere out/tree/dangling
ln -s .. out/tree/notes/up          # a link that points back up the tree: a cycle for a walker that follows links
ln out/tree/README out/tree/README.hard   # a second name for the same file: link count 2
