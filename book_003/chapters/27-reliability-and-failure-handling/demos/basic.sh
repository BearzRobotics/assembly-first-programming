. demos/lib.sh
rm -f out/basic.kv
run $KV put out/basic.kv name widget
run $KV put out/basic.kv size 42
run $KV put out/basic.kv name gadget
run $KV del out/basic.kv size
run $KV dump out/basic.kv
run $KV recover out/basic.kv
echo '$ xxd out/basic.kv'
xxd out/basic.kv
