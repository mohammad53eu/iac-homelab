#! /usr/bin/env bash

set -e
# mount point
mkdir -p /etc/frr-snapshot

# files for frr so it writes config to frr.conf instead of a file for each daemon
[ -f /etc/frr/vtysh.conf ] || echo "service integrated-vtysh-config" > /etc/frr/vtysh.conf
[ -f /etc/frr/frr.conf ]   || touch /etc/frr/frr.conf
chown frr:frr /etc/frr/vtysh.conf /etc/frr/frr.conf 

# nftables
[ -f /etc/frr/firewall.nft ] && nft -f /etc/frr/firewall.nft

# makes frr the container's main process
exec /usr/lib/frr/docker-start
