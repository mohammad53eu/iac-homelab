#! /usr/bin/env bash

BASE=https://repo.almalinux.org/almalinux/10/cloud/x86_64/images

# installing the cloud image & checksum check
curl --output-dir image/ -O $BASE/AlmaLinux-10-GenericCloud-10.3-20261207.0.x86_64.qcow2
curl --output-dir image/ -O $BASE/CHECKSUM
sha256sum -c CHECKSUM --ignore-missing
