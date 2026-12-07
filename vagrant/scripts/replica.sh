#!/bin/bash
# PERSON B - builds app-b as a replica of app-a (needs the WireGuard tunnel to be up).
set -e
PRIMARY="10.1.0.11"

if [ -f /etc/lab-db-configured ]; then
  echo "== [app-b] database already configured - nothing to do"
  exit 0
fi

cd /tmp
echo "== [app-b] waiting for the primary database at $PRIMARY"
for i in $(seq 1 60); do
  pg_isready -q -h $PRIMARY -p 5432 && break
  sleep 2
done
pg_isready -h $PRIMARY -p 5432 || { echo "primary unreachable - is the tunnel up? (vagrant provision router-a router-b)"; exit 1; }

echo "== [app-b] copying the database from the primary"
systemctl stop postgresql@14-main
find /var/lib/postgresql/14/main -mindepth 1 -delete
sudo -u postgres PGPASSWORD='LabRepl2026' pg_basebackup -h $PRIMARY -D /var/lib/postgresql/14/main -U replicator -R -X stream
systemctl start postgresql@14-main
touch /etc/lab-db-configured

systemctl enable lab-failover >/dev/null 2>&1
systemctl restart lab-failover
systemctl restart lab-web
echo "== [app-b] replica ready"
