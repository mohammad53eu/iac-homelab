#! /usr/bin/env bash

SW=ovsbr0
NET=ovs-sw0

case "$1" in
on)
    sudo ovs-vsctl add-br $SW
    virsh -c qemu:///system net-define network/ovs-network.xml
    virsh -c qemu:///system net-start $NET
    virsh -c qemu:///system net-autostart $NET
    sudo ovs-vsctl show
    printf "\non\n"
    ;;
off)
    sudo ovs-vsctl del-br $SW
    virsh -c qemu:///system net-destroy $NET
    virsh -c qemu:///system net-undefine $NET
    sudo ovs-vsctl show
    ;;
*)
    printf "on / off \n"
    exit 1
    ;;
esac