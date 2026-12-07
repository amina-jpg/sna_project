\# Test Results



| # | Test | Action | Result |

|---|---|---|---|

| 1 | Web server failure | Stopped nginx on app-a | All traffic served by Site B |

| 2 | Load balancer failure | Stopped HAProxy on router-a | Site B entrance (10.2.0.254) still served both sites |

| 3 | Replication | Wrote 2 rows on app-a | Rows appeared on app-b through the WireGuard tunnel |

| 4 | Replica is read-only | Insert on app-b | Rejected (read-only transaction) |

| 5 | Database failover | Stopped PostgreSQL on app-a, ran pg\_promote() on app-b | app-b accepted writes; website stayed up |

| 6 | Recovery | Rebuilt app-a as replica of app-b | Streaming restored, no split brain |



Failover time (manual): to be measured

Failover time (automatic): to be measured

