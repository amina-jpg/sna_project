#!/bin/bash
# PERSON B - application server: web app, PostgreSQL, failover watcher, firewall.
# Usage: app.sh a|b   (safe to run again)
# Site a builds the primary database. Site b is finished by replica.sh once the tunnel is up.
set -e
SITE="$1"
export DEBIAN_FRONTEND=noninteractive

if [ "$SITE" = "a" ]; then
  GW="10.1.0.254"; PEER_IP="10.2.0.11"
else
  GW="10.2.0.254"; PEER_IP="10.1.0.11"
fi

echo "== [app-$SITE] route to the other site (via local router)"
cat > /etc/systemd/system/lab-route.service <<EOF
[Unit]
Description=Route to other sites via the local router
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/sbin/ip route replace 10.0.0.0/8 via $GW

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now lab-route.service >/dev/null 2>&1

grep -q "# lab-hosts" /etc/hosts || cat >> /etc/hosts <<EOF
# lab-hosts
10.1.0.254 router-a
10.2.0.254 router-b
10.1.0.11 app-a
10.2.0.11 app-b
EOF

echo "== [app-$SITE] installing packages"
apt-get update -qq
apt-get install -y -qq postgresql python3-psycopg2
systemctl disable --now nginx >/dev/null 2>&1 || true

PGCONF=/etc/postgresql/14/main/postgresql.conf
HBA=/etc/postgresql/14/main/pg_hba.conf

echo "== [app-$SITE] PostgreSQL network settings"
sed -i "s/^#\?listen_addresses.*/listen_addresses = '*'/" $PGCONF
grep -q "# lab-rules" $HBA || cat >> $HBA <<EOF
# lab-rules
host replication replicator 10.0.0.0/8 scram-sha-256
host all appuser 10.0.0.0/8 scram-sha-256
host all appuser 127.0.0.1/32 scram-sha-256
EOF

cd /tmp
if [ "$SITE" = "a" ] && [ ! -f /etc/lab-db-configured ]; then
  echo "== [app-a] building the primary database"
  systemctl restart postgresql@14-main
  sudo -u postgres psql -c "CREATE ROLE replicator WITH REPLICATION LOGIN PASSWORD 'LabRepl2026';"
  sudo -u postgres psql -c "CREATE ROLE appuser WITH LOGIN PASSWORD 'LabApp2026';"
  sudo -u postgres psql -c "CREATE DATABASE shop OWNER appuser;"
  sudo -u postgres psql -d shop -c "create table products(id serial primary key, name text); insert into products(name) values ('laptop'),('phone'); grant all on products to appuser; grant usage, select on sequence products_id_seq to appuser;"
  touch /etc/lab-db-configured
fi

echo "== [app-$SITE] web application and failover watcher"
mkdir -p /opt/lab /vagrant/logs
install -m 755 /vagrant/scripts/web_app.py /opt/lab/web_app.py
install -m 755 /vagrant/scripts/failover-watch.sh /opt/lab/failover-watch.sh

cat > /etc/systemd/system/lab-web.service <<EOF
[Unit]
Description=Lab web application
After=network-online.target postgresql.service

[Service]
Environment=SITE=$SITE
Environment=PEER_IP=$PEER_IP
ExecStart=/usr/bin/python3 /opt/lab/web_app.py
Restart=always

[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/lab-failover.service <<EOF
[Unit]
Description=Automatic database failover watcher
After=postgresql.service

[Service]
ExecStart=/opt/lab/failover-watch.sh $PEER_IP
Restart=always

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable lab-web >/dev/null 2>&1
systemctl restart lab-web
if [ "$SITE" = "a" ]; then
  systemctl enable lab-failover >/dev/null 2>&1
  systemctl restart lab-failover
fi

echo "== [app-$SITE] firewall"
ufw --force reset >/dev/null
ufw default deny incoming >/dev/null
ufw default allow outgoing >/dev/null
ufw allow 22/tcp >/dev/null
ufw allow from 10.0.0.0/8 to any port 80 proto tcp >/dev/null
ufw allow from 10.0.0.0/8 to any port 5432 proto tcp >/dev/null
ufw --force enable >/dev/null

echo "== [app-$SITE] done"
