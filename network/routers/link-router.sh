#!/usr/bin/env bash

# -e => errexit, exits on command error.
# -u => nounset, incorrect variable, etc.
# -o pipefail => returns exit code of the rightmost command that failed.
set -euo pipefail

#checks sudo, errors if not
[[ $EUID -eq 0 ]] || { echo "error: run with sudo" >&2; exit 1; }

# usage: script.sh [args...]       => creates the links
#        script.sh down [args...]  => removes them (also cleans a half-failed run)
ACTION="up"
if [[ "${1:-}" == "down" ]]; then
    ACTION="down"
    shift
fi

# even though 99% of time values wont be changed from defaults,
# having them like this is better to write and read the script
CONTAINER="${1:-frr}"
OVS_BRIDGE="${2:-ovsbr0}"

# OVS - ROUTER
OVS_RTR_EPOINT_HOST_SIDE="${3:-ovsrtr0}"
OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST="${4:-veth0}"
OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_RTR="${5:-eth0}"

# WAN - ROUTER
WAN_RTR_EPOINT_HOST_SIDE="${6:-"wan-rtr0"}"
WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST="${7:-veth1}"
WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_RTR="${8:-eth1}"

WAN_RTR_EPOINT_HOST_SIDE_IP="${9:-10.255.255.1/30}"
WAN_RTR_EPOINT_RTR_SIDE_IP="${10:-10.255.255.2/30}"

WAN_RTR_EPOINT_RTR_SIDE_IP_ROUTE="${11:-10.10.0.0/16}"
WAN_RTR_EPOINT_HOST_SIDE_IP_MASQUERADE="${12:-10.10.50.0/24}"

# the host's interface that reaches the internet
WAN_HOST_UPLINK="${13:-wlo1}"

# forwarding rules for DOCKER-USER: lab => internet, and only replies back.
# docker can set the FORWARD policy to drop, so we dont rely on it being accept
FWD_OUT=(-i "$WAN_RTR_EPOINT_HOST_SIDE" -o "$WAN_HOST_UPLINK" -j ACCEPT)
FWD_IN=(-i "$WAN_HOST_UPLINK" -o "$WAN_RTR_EPOINT_HOST_SIDE"
    -m conntrack --ctstate "ESTABLISHED,RELATED" -j ACCEPT)

### down: works even if the container is stopped or gone
if [[ "$ACTION" == "down" ]]; then
    # the port stays in OVS after its interface is gone, so it needs its own delete
    ovs-vsctl --if-exists del-port "$OVS_RTR_EPOINT_HOST_SIDE"

    # deleting one end deletes the other, with its vlans, addresses and routes
    for link in "$OVS_RTR_EPOINT_HOST_SIDE" "$WAN_RTR_EPOINT_HOST_SIDE"; do
        if ip link show dev "$link" &>/dev/null; then
            ip link del "$link"
        fi
    done

    # add first so the delete doesn't fail if the table isn't there
    nft add table ip vmnat
    nft delete table ip vmnat

    if iptables -C DOCKER-USER "${FWD_OUT[@]}" &>/dev/null; then
        iptables -D DOCKER-USER "${FWD_OUT[@]}"
    fi
    if iptables -C DOCKER-USER "${FWD_IN[@]}" &>/dev/null; then
        iptables -D DOCKER-USER "${FWD_IN[@]}"
    fi

    echo "links and host rules removed"
    exit 0
fi
###

# check these work in the first place
ovs-vsctl show >/dev/null
docker exec "$CONTAINER" ip link show lo >/dev/null

# these 2 functions for more checks
must_not_exist() {
    local what=$1; shift
    if "$@" &>/dev/null; then
        echo "error: $what already exists" >&2
        echo "if its left from an old run: sudo $0 down" >&2
        exit 1
    fi
}

must_exist() {
    local what=$1; shift
    if ! "$@" &> /dev/null; then
        echo "error: $what doesn't exist" >&2
        exit 1
    fi
}

### must exist check
must_exist "OVS bridge $OVS_BRIDGE" \
    ovs-vsctl list bridge "$OVS_BRIDGE"
    
must_exist "Docker container $CONTAINER" \
    docker container inspect "$CONTAINER"
###

### must not exist check
must_not_exist "OVS port $OVS_RTR_EPOINT_HOST_SIDE" \
    ovs-vsctl list port "$OVS_RTR_EPOINT_HOST_SIDE"
    
must_not_exist "Host interface $OVS_RTR_EPOINT_HOST_SIDE" \
    ip link show dev "$OVS_RTR_EPOINT_HOST_SIDE"
    
must_not_exist "Host interface $OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST" \
    ip link show dev "$OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST"
    
must_not_exist "Host interface $WAN_RTR_EPOINT_HOST_SIDE" \
    ip link show dev "$WAN_RTR_EPOINT_HOST_SIDE"

must_not_exist "Host interface $WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST" \
    ip link show dev "$WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST"

must_not_exist "Container interface $OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST" \
    docker exec "$CONTAINER" ip link show dev "$OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST"
    
must_not_exist "Container interface $OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_RTR" \
    docker exec "$CONTAINER" ip link show dev "$OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_RTR"

must_not_exist "Container interface $WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST" \
    docker exec "$CONTAINER" ip link show dev "$WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST"
    
must_not_exist "Container interface $WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_RTR" \
    docker exec "$CONTAINER" ip link show dev "$WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_RTR"
###

# get the process of the container
pid=$(docker inspect -f '{{.State.Pid}}' "$CONTAINER")

### create veth pair

# OVS - ROUTER
ip link add "$OVS_RTR_EPOINT_HOST_SIDE" type veth peer name "$OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST"
echo "created veth pair: $OVS_RTR_EPOINT_HOST_SIDE -- $OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST"

# WAN - ROUTER
ip link add "$WAN_RTR_EPOINT_HOST_SIDE" type veth peer name "$WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST"
echo "created veth pair: $WAN_RTR_EPOINT_HOST_SIDE -- $WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST"
###

# add the switch end and set its status to up
ovs-vsctl add-port "$OVS_BRIDGE" "$OVS_RTR_EPOINT_HOST_SIDE"
ip link set "$OVS_RTR_EPOINT_HOST_SIDE" up
echo "added $OVS_RTR_EPOINT_HOST_SIDE end to $OVS_BRIDGE"

# setting WAN - ROUTER host side interface to up,
# adding ip address, route (via the router's ip, %/* removes the /30)
ip link set "$WAN_RTR_EPOINT_HOST_SIDE" up
ip addr add "$WAN_RTR_EPOINT_HOST_SIDE_IP" dev "$WAN_RTR_EPOINT_HOST_SIDE"
ip route add "$WAN_RTR_EPOINT_RTR_SIDE_IP_ROUTE" via "${WAN_RTR_EPOINT_RTR_SIDE_IP%/*}" \
    dev "$WAN_RTR_EPOINT_HOST_SIDE"

# firewall NAT, flush so reruns don't duplicate the rule
nft add table ip vmnat
nft add chain ip vmnat postrouting '{ type nat hook postrouting priority srcnat; }'
nft flush chain ip vmnat postrouting
nft add rule ip vmnat postrouting ip saddr "$WAN_RTR_EPOINT_HOST_SIDE_IP_MASQUERADE" \
    oifname "$WAN_HOST_UPLINK" masquerade

# firewall forwarding, -C checks if the rule exists so reruns don't duplicate it
iptables -C DOCKER-USER "${FWD_OUT[@]}" 2>/dev/null || iptables -I DOCKER-USER "${FWD_OUT[@]}"
iptables -C DOCKER-USER "${FWD_IN[@]}" 2>/dev/null || iptables -I DOCKER-USER "${FWD_IN[@]}"
echo "added NAT and forwarding rules: $WAN_RTR_EPOINT_HOST_SIDE -- $WAN_HOST_UPLINK"

### send the router ends to the container

# OVS - ROUTER
ip link set "$OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST" netns "$pid"
echo "sent $OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST to container $CONTAINER"

# WAN - ROUTER
ip link set "$WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST" netns "$pid"
echo "sent $WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST to container $CONTAINER"

# rename the container's end and adding the vlans as 
# inside the container. their config should be saved
# in frr.conf and loaded once the interface gets created.
docker exec -i "$CONTAINER" sh -s -- \
    "$OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST" "$OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_RTR" \
    "$WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST" "$WAN_RTR_EPOINT_RTR_SIDE_NAME_ON_RTR" \
    << 'EOF'

set -euo pipefail

ip link set "$1" name "$2"
ip link set "$3" name "$4"

ip link add link "$2" name "$2".10 type vlan id 10
ip link add link "$2" name "$2".20 type vlan id 20
ip link add link "$2" name "$2".30 type vlan id 30
ip link add link "$2" name "$2".40 type vlan id 40
ip link add link "$2" name "$2".50 type vlan id 50

ip link set "$2" up
ip link set "$2".10 up
ip link set "$2".20 up
ip link set "$2".30 up
ip link set "$2".40 up
ip link set "$2".50 up
ip link set "$4" up

EOF
echo "added $OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_HOST and changed its name to $OVS_RTR_EPOINT_RTR_SIDE_NAME_ON_RTR"
echo "vlans configured too"

echo "done..."
