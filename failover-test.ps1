# Kills the primary database at Site A, measures how long until Site B takes over,
# proves the new primary accepts writes, then rebuilds Site A as a replica.
# Run: powershell -ExecutionPolicy Bypass -File .\failover-test.ps1
Set-Location "$PSScriptRoot\vagrant"

function Role($vm) {
    $out = vagrant ssh $vm -c "cd /tmp && sudo -u postgres psql -Atc 'select pg_is_in_recovery()'" 2>$null | Out-String
    return ($out -split "`n" | Where-Object { $_.Trim() } | Select-Object -Last 1).Trim()
}

Write-Host "Checking roles (f = primary, t = replica) ..."
$a = Role 'app-a'
$b = Role 'app-b'
Write-Host "app-a: $a   app-b: $b"
if ($a -ne 'f' -or $b -ne 't') {
    Write-Host "This test expects app-a = primary and app-b = replica. Run rebuild.ps1 first." -ForegroundColor Yellow
    exit 1
}

Write-Host "`nSTOPPING the primary database on app-a ..." -ForegroundColor Red
$sw = [System.Diagnostics.Stopwatch]::StartNew()
vagrant ssh app-a -c "sudo systemctl stop postgresql@14-main" | Out-Null

$promoted = $false
for ($i = 0; $i -lt 60; $i++) {
    if ((Role 'app-b') -eq 'f') { $promoted = $true; break }
    Start-Sleep -Seconds 1
}
$sw.Stop()

if (-not $promoted) { Write-Host "app-b was not promoted within 60 seconds." -ForegroundColor Red; exit 1 }
Write-Host ("`nFAILOVER COMPLETE in about {0:N0} seconds (includes polling overhead)" -f $sw.Elapsed.TotalSeconds) -ForegroundColor Green

Write-Host "`nWriting a product through Site B's load balancer:"
vagrant ssh app-b -c "curl -s 'http://10.2.0.254/add?name=failover-test' | grep -o 'Added[^<]*'"

Write-Host "`nFailover log written by the watcher:"
Get-Content "$PSScriptRoot\vagrant\logs\failover.log" -ErrorAction SilentlyContinue

Write-Host "`nRebuilding app-a as a replica of app-b ..."
vagrant ssh app-a -c "sudo bash /vagrant/scripts/rejoin-replica.sh 10.2.0.11"
Write-Host "Replication status on app-b (expect 10.1.0.11|streaming):"
vagrant ssh app-b -c "cd /tmp && sudo -u postgres psql -Atc 'select client_addr, state from pg_stat_replication'"
Write-Host "`nDone. app-b is now the primary and app-a the replica." -ForegroundColor Green
