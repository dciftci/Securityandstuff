param(
    [int]$SleepSeconds = 600
)

$ErrorActionPreference = "Stop"

$workDir = Join-Path $env:TEMP "clr-artifact-trigger"
$srcPath = Join-Path $workDir "ClrArtifactTrigger.cs"
$exePath = Join-Path $workDir "ClrArtifactTrigger.exe"

New-Item -ItemType Directory -Force -Path $workDir | Out-Null

$source = @'
using System;
using System.Diagnostics;
using System.Threading;

public static class Program
{
    public static void Main(string[] args)
    {
        int sleepSeconds = 600;
        if (args.Length > 0)
        {
            int.TryParse(args[0], out sleepSeconds);
        }

        Console.WriteLine("PID=" + Process.GetCurrentProcess().Id);
        Console.WriteLine("CLR=" + Environment.Version);
        Console.WriteLine("COMPlus_ETWEnabled=" + (Environment.GetEnvironmentVariable("COMPlus_ETWEnabled") ?? "<unset>"));

        Thread.Sleep(TimeSpan.FromSeconds(sleepSeconds));
    }
}
'@

Set-Content -Path $srcPath -Value $source -Encoding ASCII

$cscCandidates = @(
    "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe",
    "$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe"
)

$csc = $cscCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $csc) {
    throw "csc.exe bulunamadi"
}

& $csc "/nologo" "/target:exe" "/out:$exePath" $srcPath

if ($LASTEXITCODE -ne 0) {
    throw "Derleme basarisiz"
}

$oldValue = $env:COMPlus_ETWEnabled

try {
    $env:COMPlus_ETWEnabled = "0"

    $proc = Start-Process -FilePath $exePath -ArgumentList $SleepSeconds -PassThru

    Write-Host "Started PID: $($proc.Id)"
    Write-Host "Process: $exePath"
    Write-Host "Velociraptor tarafinda ProcessRegex icin: ^ClrArtifactTrigger\.exe$"
    Write-Host "PidRegex icin: ^$($proc.Id)$"
}
finally {
    if ($null -eq $oldValue) {
        Remove-Item Env:COMPlus_ETWEnabled -ErrorAction SilentlyContinue
    }
    else {
        $env:COMPlus_ETWEnabled = $oldValue
    }
}
