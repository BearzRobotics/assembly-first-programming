#!/bin/bash
# bisect_demo.sh [DIR] - make a throw-away repository of twelve commits in which commit BUG_AT (default 8) broke a calculation, and let `git bisect run`
# find it with a test script. Nothing in the project's own repository is touched. Prints the commits, the search and the answer.
d=${1:-$(mktemp -d)}
mkdir -p "$d" && cd "$d" || exit 2
git init -q -b main . && git config user.name "Book Author" && git config user.email "book@example.invalid"
subjects=("add the program" "print a usage line" "accept a limit argument" "add the test script" "write the README" "tidy the output"
          "handle limit 0" "speed up the loop" "add a --version flag" "document --version" "rename a variable" "bump the version")
write_app() {   # write_app STEP: the sum of squares 1..N; from step BUG_AT (default 8) on the loop condition is "<" instead of "<="
  local cmp='<='; [ "$1" -ge "${BUG_AT:-8}" ] && cmp='<'
  cat > app.sh <<EOF
#!/bin/bash
# step $1: prints the sum of the squares of 1..\$1
n=\${1:-10}; total=0
for ((i = 1; i $cmp n; i++)); do total=\$((total + i * i)); done
echo \$total
EOF
  chmod +x app.sh
}
trail=$(mktemp)
cat > check.sh <<EOF
#!/bin/bash
# exit 0 when the program is right: the sum of the squares of 1..10 is 385. (It also notes which commit it ran on.)
git log -1 --format=%s | cut -c6-7 >> $trail
[ "\$(./app.sh 10)" = 385 ]
EOF
chmod +x check.sh
for i in $(seq 1 12); do
  write_app "$i"
  echo "notes for step $i" >> NOTES
  git add -A >/dev/null
  GIT_AUTHOR_DATE="2026-01-$(printf %02d "$i")T12:00:00" GIT_COMMITTER_DATE="2026-01-$(printf %02d "$i")T12:00:00" \
    git commit -q -m "step $(printf %02d "$i"): ${subjects[$((i - 1))]}"
done
echo "commits: $(git rev-list --count HEAD); newest passes the test: $(./check.sh && echo yes || echo no)"
git bisect start HEAD "$(git rev-list --max-parents=0 HEAD)" >/dev/null
log=$(git bisect run ./check.sh 2>&1)
echo "commits tested by the bisect: $(echo "$log" | grep -c '^running')"
echo "in this order: $(tail -n +2 "$trail" | tr '\n' ' ')"
hash=$(echo "$log" | grep 'is the first bad commit' | awk '{print $1}')
echo "first bad commit: $(git show -s --format=%s "$hash")"
git bisect reset >/dev/null 2>&1
