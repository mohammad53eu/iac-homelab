#! /usr/bin/env bash

BASE=https://repo.almalinux.org/almalinux/10/cloud/x86_64/images


(
    set -euo pipefail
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

    # libvirt takes ownership of the image once a VM uses it, so cp can't
    # overwrite it. rm works because we own the directory.
    rm -f "$IMG"
    cp AlmaLinux-10-GenericCloud-10.3-20261207.0.x86_64.qcow2 "$IMG"

    # updating & installing additonal packages.
    # SELinux: the files --update/--install write have no labels. libguestfs
    # can only relabel if the host has setfiles (Arch doesn't), otherwise it
    # just touches /.autorelabel, and an unlabeled systemd freezes at boot
    # before that relabel can run. so we run the guest's own setfiles as the
    # last step, and --no-selinux-relabel stops /.autorelabel being created.
    virt-customize -a "$IMG" \
      --update \
      --install policycoreutils-python-utils,chrony,nano,lsof,bind-utils,mtr,iperf3,sysstat,nmap-ncat,firewalld \
      --run-command 'systemctl enable chronyd firewalld sysstat' \
      --run-command 'setfiles -F -m -e /proc -e /sys -e /dev -e /run /etc/selinux/targeted/contexts/files/file_contexts /' \
      --no-selinux-relabel

    # sealing again, removing machine-id, etc.
    virt-sysprep -a "$IMG" \
      --operations machine-id,ssh-hostkeys,logfiles,tmp-files,dhcp-client-state,package-manager-cache \
      --no-selinux-relabel

    # fail here instead of at VM boot if systemd ended up unlabeled
    label=$(guestfish --ro -a "$IMG" -i lgetxattr /usr/lib/systemd/systemd security.selinux | tr -d '\0')
    [[ "$label" == *init_exec_t* ]] || { echo "error: systemd SELinux label is '$label'" >&2; exit 1; }
    echo "SELinux labels ok: $label"
) || { echo "failed" >&2; exit 1; }

echo "worked"
