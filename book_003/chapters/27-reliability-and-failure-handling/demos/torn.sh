. demos/lib.sh
rm -f out/torn.kv
run $KV put out/torn.kv alpha one
run $KV put out/torn.kv beta two --crash-after-bytes 10
run $KV recover out/torn.kv
run $KV recover out/torn.kv
run $KV dump out/torn.kv
