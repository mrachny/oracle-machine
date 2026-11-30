PRIV_KEY=$(cat  ssh-private-key-2026-11-13.key)
PUB_KEY=$(cat ssh-public-key-2026-11-13.key.pub)

bw get template item | jq \
--arg priv "$PRIV_KEY" \
--arg pub "$PUB_KEY" \
'.type = 2 | .name = "oracle-key" | .fields = [{"name": "Private Key", "value": $priv, "type": 1}, {"name": "Public Key", "value": $pub, "type": 0}]' | \
bw encode | bw create item
