#!/usr/bin/env bash
set -Eeuo pipefail

NS=team-db-isolated
HOST_IF=veth-team-host
NS_IF=veth-team-db
HOST_IP=10.200.1.1/24
NS_IP=10.200.1.2/24

ns_exists=0
host_if_exists=0
sudo ip netns list | awk '{print $1}' | grep -Fxq "$NS" && ns_exists=1
sudo ip link show "$HOST_IF" >/dev/null 2>&1 && host_if_exists=1

if (( ns_exists || host_if_exists )); then
    if (( ns_exists && host_if_exists )); then
        sudo ip netns exec "$NS" ping -c 2 10.200.1.1
        exit 0
    fi
    echo "[ERROR] Partial namespace demo state exists; inspect it before cleanup." >&2
    exit 1
fi

created=0
cleanup() {
    if (( created )); then
        sudo ip netns del "$NS" 2>/dev/null || true
        sudo ip link del "$HOST_IF" 2>/dev/null || true
    fi
}
trap cleanup ERR

sudo ip netns add "$NS"
created=1
sudo ip link add "$HOST_IF" type veth peer name "$NS_IF"
sudo ip link set "$NS_IF" netns "$NS"
sudo ip addr add "$HOST_IP" dev "$HOST_IF"
sudo ip link set "$HOST_IF" up
sudo ip netns exec "$NS" ip addr add "$NS_IP" dev "$NS_IF"
sudo ip netns exec "$NS" ip link set "$NS_IF" up
sudo ip netns exec "$NS" ip link set lo up
sudo ip netns exec "$NS" ping -c 2 10.200.1.1

trap - ERR
