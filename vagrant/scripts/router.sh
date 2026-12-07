#!/bin/bash
# PERSON A - router setup: forwarding, WireGuard, HAProxy, firewall.
# Usage: router.sh a|b   (safe to run again)
set -e
SITE="$1"
export DEBIAN_FRONTEND=noninteractive

if [ "$SITE" = "a" ]; then
  WG_ADDR="10.200.0.1/24"; PEER_SITE="b"; PEER_ENDPOINT="192.168.100.12"
  PEER_WG="10.200.0.2/32"; PEER_NET="10.2.0.0/24"
  LOCAL_APP="10.1.0.11";   REMOTE_APP="10.2.0.11"
else
  WG_ADDR="10.200.0.2/24"; PEER_SITE="a"; PEER_ENDPOINT="192.168.100.11"
  PEER_WG="10.200.0.1/32"; PEER_NET="10.1.0.0/24"
  LOCAL_APP="10.2.0.11";   REMOTE_APP="10.1.0.11"
fi

echo "== [router-$SITE] installing packages"
apt-get update -qq
apt-get install -y -qq wireguard haproxy ufw

echo "== [router-$SITE] enabling IP forwarding"
echo "net.ipv4.ip_forward=1" > /etc/sysctl.d/99-forward.conf
sysctl -q -w net.ipv4.ip_forward=1

echo "== [router-$SITE] WireGuard keys"
mkdir -p /etc/wireguard /vagrant/secrets
if [ ! -f /etc/wireguard/private.key ]; then
  (umask 077; wg genkey | tee /etc/wireguard/private.key | wg pubkey > /etc/wireguard/public.key)
fi
cp /etc/wireguard/public.key /vagrant/secrets/router-$SITE.pub

PEER_PUB_FILE="/vagrant/secrets/router-$PEER_SITE.pub"
if [ -f "$PEER_PUB_FILE" ]; then
  echo "== [router-$SITE] writing tunnel config"
  PRIV=$(cat /etc/wireguard/private.key)
  PEER_PUB=$(cat "$PEER_PUB_FILE")
  cat > /etc/wireguard/wg0.conf <<EOF
[Interface]
Address = $WG_ADDR
ListenPort = 51820
PrivateKey = $PRIV

[Peer]
PublicKey = $PEER_PUB
Endpoint = $PEER_ENDPOINT:51820
AllowedIPs = $PEER_WG, $PEER_NET
PersistentKeepalive = 25
EOF
  chmod 600 /etc/wireguard/wg0.conf
  systemctl enable wg-quick@wg0 >/dev/null 2>&1
  systemctl restart wg-quick@wg0
else
  echo "== [router-$SITE] peer key not available yet - it is picked up by: vagrant provision router-a router-b"
fi

echo "== [router-$SITE] HAProxy load balancer"
cat > /etc/haproxy/haproxy.cfg <<EOF
global
    log /dev/log local0
    maxconn 2000
    user haproxy
    group haproxy
    daemon

defaults
    log global
    mode http
    option httplog
    timeout connect 3s
    timeout client 30s
    timeout server 30s

frontend web
    bind *:80
    default_backend apps

backend apps
    balance roundrobin
    option httpchk GET /health
    http-check expect status 200
    server app-$SITE $LOCAL_APP:80 check inter 2s fall 2 rise 2
    server app-$PEER_SITE $REMOTE_APP:80 check inter 2s fall 2 rise 2
EOF
haproxy -c -q -f /etc/haproxy/haproxy.cfg
systemctl enable haproxy >/dev/null 2>&1
systemctl restart haproxy

echo "== [router-$SITE] firewall"
ufw --force reset >/dev/null
ufw default deny incoming >/dev/null
ufw default allow outgoing >/dev/null
ufw default allow routed >/dev/null
ufw allow 22/tcp >/dev/null
ufw allow 51820/udp >/dev/null
ufw allow from 10.0.0.0/8 to any port 80 proto tcp >/dev/null
ufw allow in on wg0 >/dev/null
ufw --force enable >/dev/null

echo "== [router-$SITE] done"
