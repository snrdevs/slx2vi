# slx2vi: pushes the compiled model over TCP to "S2LV Fetch Model.vi", which listens on the cRIO.
# Protocol: 16-digit zero-padded length + RemotePath (UTF-8), then 16-digit length + file bytes.
# Retries the connection until TimeoutSec, so it can be started before the VI runs on the cRIO.
param([Parameter(Mandatory=$true)][string]$File, [Parameter(Mandatory=$true)][string]$TargetIP,
      [Parameter(Mandatory=$true)][string]$RemotePath, [int]$Port = 50777, [int]$TimeoutSec = 180)
$bytes = [System.IO.File]::ReadAllBytes($File)
$pathBytes = [System.Text.Encoding]::UTF8.GetBytes($RemotePath)
$deadline = (Get-Date).AddSeconds($TimeoutSec)
while ($true) {
    try {
        $client = [System.Net.Sockets.TcpClient]::new()
        $client.Connect($TargetIP, $Port)
        break
    } catch {
        if ((Get-Date) -gt $deadline) { Write-Output "TIMEOUT"; exit 2 }
        Start-Sleep -Milliseconds 500
    }
}
$stream = $client.GetStream()
$enc = [System.Text.Encoding]::ASCII
foreach ($part in @($pathBytes, $bytes)) {
    $hdr = $enc.GetBytes($part.Length.ToString('D16'))
    $stream.Write($hdr, 0, $hdr.Length)
    $stream.Write($part, 0, $part.Length)
}
$stream.Flush()
Start-Sleep -Milliseconds 1000
$client.Close()
Write-Output "SENT $($bytes.Length) -> $RemotePath"
