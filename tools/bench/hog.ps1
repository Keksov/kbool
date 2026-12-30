# temporary: every 10 s the processes that took more than 40 % of a core since the last look, and the whole load
$p = @{}
$t0 = Get-Date
while ($true) {
  $now = Get-Date; $n = @{}; $sum = 0.0
  foreach ($q in Get-Process) {
    try { $c = $q.TotalProcessorTime.TotalSeconds } catch { continue }
    if ($null -eq $c) { continue }
    $n[$q.Id] = $c
    if ($p.ContainsKey($q.Id)) { $d = $c - $p[$q.Id] } else { $d = $c }
    if ($d -gt 0) { $sum += $d }
    if ($d -gt 4) {
      $cl = (Get-CimInstance Win32_Process -Filter "ProcessId=$($q.Id)" -ErrorAction SilentlyContinue).CommandLine
      if ($cl -and $cl.Length -gt 160) { $cl = $cl.Substring(0,160) }
      "{0:HH:mm:ss} HOG {1} {2} +{3:n1}s of {4:n0} total threads {5} {6}" -f $now, $q.Id, $q.ProcessName, $d, $c, $q.Threads.Count, $cl
    }
  }
  "{0:HH:mm:ss} load {1:n1}s processes {2}" -f $now, $sum, $n.Count
  $p = $n
  Start-Sleep -Seconds 10
}
