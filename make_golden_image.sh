#! /usr/bin/env bash

BASE=https://repo.almalinux.org/almalinux/10/cloud/x86_64/images


(
    set -e
    IMG=alma10-golden-20261209.qcow2
    if [[ ! -d "image" ]]; then 
        echo "no dir, creating..."
        mkdir -p "image"
    else
        echo "exists"
    fi
    
    cd image/
    
    # installing the cloud image & checksum
    curl -O $BASE/AlmaLinux-10-GenericCloud-10.3-20261207.0.x86_64.qcow2
    curl -O $BASE/CHECKSUM

    sha256sum -c CHECKSUM --ignore-missing

    cp AlmaLinux-10-GenericCloud-10.3-20261207.0.x86_64.qcow2 "$IMG"

    # updating & installing additonal packages
    virt-customize -a "$IMG" \
      --update \
      --install policycoreutils-python-utils,chrony,nano,lsof,bind-utils,mtr,iperf3,sysstat,nmap-ncat,firewalld \
      --run-command 'systemctl enable chronyd firewalld sysstat' \
      --selinux-relabel

    # sealing again, removing machine-id, etc.
    virt-sysprep -a "$IMG" \
      --operations machine-id,ssh-hostkeys,logfiles,tmp-files,dhcp-client-state,package-manager-cache
)

echo "worked"