#!/usr/bin/env bash

# -e => errexit, exits on command error.
# -u => nounset, incorrect variable, etc.
# -o pipefail => returns exit code of the rightmost command that failed.
set -euo pipefail

#checks sudo, errors if not
[[ $EUID -eq 0 ]] || { echo "error: run with sudo" >&2; exit 1; }

# even though 99% of time values wont be changed from defaults,
# having them like this is better to write and read the script
CONTAINER="${1:-frr}"
OVS_BRIDGE="${2:-ovsbr0}"
OVS_ENDPOINT="${3:-ovsrtr0}"
ENDPOINT_NAME_ON_HOST="${4:-veth0}"
ENDPOINT_NAME_ON_CONTAINER="${5:-eth0}"

# check these work in the first place
ovs-vsctl show >/dev/null
docker exec "$CONTAINER" ip link show lo >/dev/null

# these 2 functions for more checks
must_not_exist() {
    local what=$1; shift
    if "$@" &>/dev/null; then
        echo "error: $what already exists" >&2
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
must_not_exist "OVS port $OVS_ENDPOINT" \
    ovs-vsctl list port $OVS_ENDPOINT
    
must_not_exist "Host interface $OVS_ENDPOINT" \
    ip link show dev "$OVS_ENDPOINT"
    
must_not_exist "Host interface $ENDPOINT_NAME_ON_HOST" \
    ip link show dev "$ENDPOINT_NAME_ON_HOST"
    
must_not_exist "Container interface $ENDPOINT_NAME_ON_CONTAINER" \
    docker exec "$CONTAINER" ip link show dev "$ENDPOINT_NAME_ON_CONTAINER"
###


# get the process of the container
pid=$(docker inspect -f '{{.State.Pid}}' "$CONTAINER")

# veth pair
ip link add "$OVS_ENDPOINT" type veth peer name "$ENDPOINT_NAME_ON_HOST"
echo "created veth pair: $OVS_ENDPOINT -- $ENDPOINT_NAME_ON_HOST"

# add the switch end and set status to up
ovs-vsctl add-port "$OVS_BRIDGE" "$OVS_ENDPOINT"
ip link set "$OVS_ENDPOINT" up
echo "added $OVS_ENDPOINT end to $OVS_BRIDGE"

# send the other endpoint to the container
ip link set "$ENDPOINT_NAME_ON_HOST" netns "$pid"
echo "sent $ENDPOINT_NAME_ON_HOST to container $CONTAINER"

# rename the container's end and set status to up. I might 
# just add the status to vtysh instead but i need to test 
# it saving config for non existing interface in frr.conf first


# adding the vlans as interfaces inside the container,
# their config should be saved in frr.conf and loaded 
# once the interface gets created
docker exec -i "$CONTAINER" sh -s -- \
    "$ENDPOINT_NAME_ON_HOST" "$ENDPOINT_NAME_ON_CONTAINER" << 'EOF'
set -euo pipefail
ip link set "$1" name "$2"

ip link add link "$2" name "$2".10 type vlan id 10
ip link add link "$2" name "$2".20 type vlan id 20
ip link add link "$2" name "$2".30 type vlan id 30
ip link add link "$2" name "$2".40 type vlan id 40

ip link set "$2" up
ip link set "$2".10 up
ip link set "$2".20 up
ip link set "$2".30 up
ip link set "$2".40 up

EOF
echo "added $ENDPOINT_NAME_ON_HOST and changed its name to $ENDPOINT_NAME_ON_CONTAINER"
echo "vlans configured too"

echo "done..."
