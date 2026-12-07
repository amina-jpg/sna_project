#!/bin/bash
# PERSON B - rebuild THIS node as a replica of another primary (used after a failover).
# Usage (inside the VM):  sudo bash /vagrant/scripts/rejoin-replica.sh <primary-ip>
set -e
PRIMARY="$1"
[ -n "$PRIMARY" ] || { echo "usage: rejoin-replica.sh <primary-ip>"; exit 1; }
cd /tmp
systemctl stop postgresql@14-main
find /var/lib/postgresql/14/main -mindepth 1 -delete
sudo -u postgres PGPASSWORD='LabRepl2026' pg_basebackup -h "$PRIMARY" -D /var/lib/postgresql/14/main -U replicator -R -X stream
systemctl start postgresql@14-main
systemctl restart lab-failover || true
systemctl restart lab-web || true
echo "== this node is now a replica of $PRIMARY"
