#! /usr/bin/env bash

SW=ovsbr0
NET=ovs-sw0

case "$1" in
on)
    sudo ovs-vsctl add-br $SW
    
    sudo ovs-vsctl show
    printf "\non\n"
    ;;
off)
    sudo ovs-vsctl del-br $SW

    sudo ovs-vsctl show
    ;;
ip) 
    set -e
    sudo ip addr add 10.0.0.1/24 dev ovsbr0
    sudo ip link set ovsbr0 up
    ;;
*)
    printf "on / off \n"
    exit 1
    ;;
esac