#!/usr/bin/env bash
set -Eeuo pipefail

NS="db-isolated"

# Bersihkan sisa percobaan sebelumnya agar skrip idempoten
if ip netns list | grep -qw "$NS"; then
  sudo ip netns del "$NS"
fi
sudo ip link del veth-host 2>/dev/null || true

sudo ip netns add "$NS"
sudo ip link add veth-host type veth peer name veth-db
sudo ip link set veth-db netns "$NS"

sudo ip addr add 10.200.1.1/24 dev veth-host
sudo ip link set veth-host up

sudo ip netns exec "$NS" ip addr add 10.200.1.2/24 dev veth-db
sudo ip netns exec "$NS" ip link set veth-db up
sudo ip netns exec "$NS" ip link set lo up

# Bukti konektivitas lewat kabel virtual
sudo ip netns exec "$NS" ping -c 2 10.200.1.1