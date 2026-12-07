#!/bin/bash
# PERSON B - automatic database failover.
# If THIS database is a replica and its peer stays unreachable, promote it.
# Usage: failover-watch.sh <peer-ip>
# Known limit (write it in your report): with only two sites there is no tie-breaker,
# so a cut tunnel could promote a replica while the primary is still alive (split brain).
PEER="$1"
LOG=/vagrant/logs/failover.log
FAILS=0
mkdir -p /vagrant/logs
cd /tmp
while true; do
  REC=$(sudo -u postgres psql -Atc "select pg_is_in_recovery()" 2>/dev/null)
  if [ "$REC" = "t" ]; then
    if pg_isready -q -h "$PEER" -p 5432 -t 2; then FAILS=0; else FAILS=$((FAILS+1)); fi
    if [ "$FAILS" -ge 3 ]; then
      echo "$(date +%H:%M:%S) peer $PEER unreachable - promoting $(hostname)" >> $LOG
      sudo -u postgres psql -Atc "select pg_promote()" >> $LOG 2>&1
      echo "$(date +%H:%M:%S) promotion requested" >> $LOG
      FAILS=0
    fi
  else
    FAILS=0
  fi
  sleep 2
done
