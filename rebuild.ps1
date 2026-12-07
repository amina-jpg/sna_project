# Destroys the lab and rebuilds EVERYTHING from code, then checks it and prints the total time.
# Run from the repo folder in PowerShell (as Administrator):
#   powershell -ExecutionPolicy Bypass -File .\rebuild.ps1
$ErrorActionPreference = "Continue"
Set-Location "$PSScriptRoot\vagrant"
$sw = [System.Diagnostics.Stopwatch]::StartNew()

function Step($msg) {
    Write-Host ""
    Write-Host ("=== {0}  (elapsed {1}s) ===" -f $msg, [int]$sw.Elapsed.TotalSeconds) -ForegroundColor Cyan
}

Step "1/5 Destroying the old lab"
vagrant destroy -f
Remove-Item -Recurse -Force secrets, logs -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force secrets, logs | Out-Null

Step "2/5 Creating the 4 VMs (routers, then app servers)"
vagrant up --provider vmware_desktop

Step "3/5 Connecting the two sites (WireGuard)"
vagrant provision router-a router-b

Step "4/5 Building the database replica at Site B"
vagrant provision app-b --provision-with replica

Step "5/5 Checking everything"
Write-Host "Tunnel handshake (seconds since epoch, 0 = none):"
vagrant ssh router-a -c "sudo wg show wg0 latest-handshakes"
Write-Host "Site A to Site B ping:"
vagrant ssh app-a -c "ping -c 2 -W 2 10.2.0.11"
Write-Host "Database replication (expect 10.2.0.11|streaming):"
vagrant ssh app-a -c "cd /tmp && sudo -u postgres psql -Atc 'select client_addr, state from pg_stat_replication'"
Write-Host "Load balancer at Site A (expect SITE A and SITE B):"
vagrant ssh app-a -c "for i in 1 2 3 4; do curl -s http://10.1.0.254/ | grep -o 'SITE [AB]' | head -1; done"

$sw.Stop()
Write-Host ""
Write-Host ("TOTAL REBUILD TIME: {0:N0} seconds ({1:N1} minutes)" -f $sw.Elapsed.TotalSeconds, $sw.Elapsed.TotalMinutes) -ForegroundColor Green
