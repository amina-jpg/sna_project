# SNA Project

Highly Available Multi-Site Web Hosting Platform



A two-site web platform that keeps serving users when a server, a load balancer or a database fails, and that is rebuilt entirely from code with one command.



Team

Person	Name	Responsibility

Person A	Amina	Network and load balancing: VMs and networks, routing, WireGuard tunnel, HAProxy, firewall on the routers, one-command rebuild

Person B	Sadeem	Application and database: web application, PostgreSQL primary and replica, automatic failover, firewall on the app servers



Repository: https://github.com/amina-jpg/sna\_project



1\. What it is



The project builds two small "offices" (Site A and Site B) joined by an encrypted tunnel. Each site has a router with a load balancer and an application server. A web application runs at both sites and a PostgreSQL database is replicated from one site to the other. If a web server, a load balancer or the primary database fails, the platform keeps serving users, and the whole lab can be destroyed and rebuilt from code with one command.



Layer	What we built	Tools

Sites	Site A (10.1.0.0/24) and Site B (10.2.0.0/24), each with a router and an application server	VMware Workstation, Vagrant, Ubuntu 22.04

Site-to-site link	Encrypted tunnel between the two routers (10.200.0.0/24)	WireGuard

Entry points	A load balancer on each router that health-checks both sites	HAProxy

Application	Web page showing the serving site, the database role and the products; writes always go to the primary	Python 3

Database	Primary at one site, streaming replica at the other	PostgreSQL 14

Failover	A watcher on each database node promotes the replica automatically when the primary is unreachable	Bash, systemd

Security	Firewall on all four machines	ufw

Automation	Everything above is created by scripts in this repository	Vagrant provisioners, PowerShell

2\. Architecture

&#x20;       SITE A (10.1.0.0/24)                         SITE B (10.2.0.0/24)

&#x20;  +----------------------------+              +----------------------------+

&#x20;  | router-a  10.1.0.254       |<= WireGuard =>| router-b  10.2.0.254      |

&#x20;  |  HAProxy :80               | 10.200.0.1/.2 |  HAProxy :80              |

&#x20;  | app-a     10.1.0.11        |              | app-b     10.2.0.11        |

&#x20;  |  web app :80               |              |  web app :80               |

&#x20;  |  PostgreSQL (primary)      |-replication->|  PostgreSQL (replica)      |

&#x20;  +----------------------------+              +----------------------------+

&#x20;       transit network between the routers: 192.168.100.0/24

IP plan

Machine	Role	Address

router-a	Site A router, WireGuard, HAProxy	10.1.0.254 (site), 192.168.100.11 (transit), 10.200.0.1 (tunnel)

router-b	Site B router, WireGuard, HAProxy	10.2.0.254 (site), 192.168.100.12 (transit), 10.200.0.2 (tunnel)

app-a	Site A web app and database (primary at the start)	10.1.0.11

app-b	Site B web app and database (replica at the start)	10.2.0.11



Each virtual machine also has a VMware NAT address (192.168.14.x) that Vagrant uses for management and package downloads.



3\. How it works

Routing and tunnel. Each application server sends traffic for the other site to its local router. The routers forward it through the WireGuard tunnel.

Load balancing. HAProxy on each router sends requests to both application servers and checks /health every 2 seconds. A server whose database is down is removed from rotation.

Replication. PostgreSQL streaming replication copies every change from the primary to the replica across the tunnel. The replica is read-only.

Writes. The web application writes to whichever database is the primary, even if the request reached the other site.

Failover. A watcher on each database node checks its peer every 2 seconds. If it is a replica and the peer is unreachable three times in a row, it promotes itself.

Rebuild. rebuild.ps1 runs Vagrant, which creates the machines and runs the scripts. The tunnel and the replica are second phases because they need the other side to exist first.

4\. Rebuild everything from code (one command)



Open PowerShell as administrator in the repository folder:



powershell -ExecutionPolicy Bypass -File .\\rebuild.ps1



The script destroys the old lab, creates the four machines, builds the tunnel and the database replica, runs checks and prints the total time.



Measured: 1,046 seconds (17.4 minutes) from nothing to a verified, working lab.



Requirements

Windows laptop with 8 GB RAM or more (the lab uses about 4 GB), virtualization enabled in the BIOS

VMware Workstation, Vagrant, the Vagrant VMware Utility and the vagrant-vmware-desktop plugin

Git

5\. Using the lab



All commands run in PowerShell from the vagrant folder (cd C:\\Users\\hp\\sna\_project\\vagrant).



What	Command

See the web page through Site A	vagrant ssh app-a -c "curl -s http://10.1.0.254/ | sed 's/<\[^>]\*>/ /g'"

Add a product	vagrant ssh app-a -c "curl -s http://10.1.0.254/add?name=demo | sed 's/<\[^>]\*>/ /g'"

Which database is the primary?	vagrant ssh app-a -c "cd /tmp \&\& sudo -u postgres psql -Atc 'select pg\_is\_in\_recovery()'" (f = primary, t = replica)

Log in to a machine	vagrant ssh app-a (type exit to leave)

Stop or start the lab	vagrant halt / vagrant up



The failover test and the recovery steps are in docs/runbook.md.



6\. Test results (summary)

Test	Result

Site-to-site connectivity through the tunnel	0% packet loss, handshake present

Load balancing across both sites	Requests alternate between SITE A and SITE B

Web server failure	All traffic served by the other site

Load balancer failure at Site A	Site B entrance keeps serving

Replication across sites	Data written at Site A appears at Site B

Replica is read-only	Writes are rejected on the replica

Automatic database failover	About 6 seconds from stopping the primary to promoting the replica; website stayed up

Recovery	Old primary rebuilt as a replica, streaming restored

Rebuild from code	17.4 minutes, all checks passed



Details and screenshots: docs/test-results.md.



7\. Repository layout

README.md                   this file

rebuild.ps1                 one-command rebuild, checks and timing                 (Amina)

failover-test.ps1           scripted failover test (the manual version in the runbook is the verified one)

vagrant/Vagrantfile         the four virtual machines                              (Amina)

vagrant/scripts/router.sh   routing, WireGuard, HAProxy, firewall                  (Amina)

vagrant/scripts/app.sh      web app, PostgreSQL primary, firewall                  (Sadeem)

vagrant/scripts/replica.sh  builds the database replica                            (Sadeem)

vagrant/scripts/web\_app.py  the web application                                    (Sadeem)

vagrant/scripts/failover-watch.sh   automatic failover                            (Sadeem)

vagrant/scripts/rejoin-replica.sh   rebuilds a node as a replica after a failover  (Sadeem)

docs/                       IP plan, test results, runbook, demo script, report outline

8\. Known limits

No tie-breaker. With two sites, a cut tunnel could make the replica promote itself while the primary is still alive (split brain). A third witness site, or a quorum tool such as Patroni with etcd, would prevent this.

Lab passwords are written in the scripts. A real deployment would keep them in a secrets vault.

Names are hosts-file entries, not a real DNS server.

Manual rejoin. After a failover the old primary must be rebuilt with rejoin-replica.sh using the IP of the node that is the primary now. It must never simply be restarted.

Not yet tested: a cut tunnel while both databases are alive, and stopping a whole site at once.

9\. Future work

A witness node or Patroni for safe automatic failover

Monitoring and alerts (for example Prometheus and Grafana)

Scheduled database backups with a tested restore

A third site and dynamic routing between sites

Secrets management and a real DNS service

