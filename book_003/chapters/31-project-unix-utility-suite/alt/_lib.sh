# alt/_lib.sh: an independent implementation of the suite's interface on top of GNU coreutils and grep. It exists to prove that
# accept.py judges an implementation by its behaviour (this one is a shell script that runs other programs), and to check the
# acceptance tests against a program the specification's author did not write.
# wrap NAME REAL ARG...: run REAL, rename it in the error messages, give the usage errors status 2.
wrap() {
    local name=$1 real=$2 tmp st
    shift 2
    for a in "$@"; do
        [ "$a" = "--" ] && break
        if [ "$a" = "--help" ]; then echo "Usage: $name [OPTION]..."; exit 0; fi
    done
    tmp=$(mktemp)
    if [ "$name" = zwc ]; then
        "$real" "$@" 2>"$tmp" | sed -e 's/^ *//' -e 's/  */ /g'   # counts without padding
        st=${PIPESTATUS[0]}
    else
        "$real" "$@" 2>"$tmp"
        st=$?
    fi
    sed -e "s/^$real: /$name: /" -e "s/'$real --help'/'$name --help'/" "$tmp" >&2
    if grep -q -e 'invalid option' -e 'unrecognized option' -e 'requires an argument' -e "doesn't allow" -e 'invalid number' "$tmp"; then st=2; fi
    rm -f "$tmp"
    exit $st
}
