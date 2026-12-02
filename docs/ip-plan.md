\# IP Plan



| Item | IP |

|---|---|

| Site A LAN | 10.1.0.0/24 |

| router-a | 10.1.0.254 (LAN), 192.168.100.11 (transit) |

| app-a | 10.1.0.11 |

| client | 10.1.0.10 |

| Site B LAN | 10.2.0.0/24 |

| router-b | 10.2.0.254 (LAN), 192.168.100.12 (transit) |

| app-b | 10.2.0.11 |

| WireGuard tunnel | 10.200.0.1 (router-a), 10.200.0.2 (router-b) |

