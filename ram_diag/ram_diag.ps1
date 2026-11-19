<#
  ram_diag.ps1 - diagnostika vytazenia RAM (Windows 10/11, PowerShell 5.1+)

  Spustenie (idealne PowerShell "Spustit ako spravca"):
      powershell -ExecutionPolicy Bypass -File .\ram_diag.ps1

  Volitelne parametre:
      -Samples 12 -IntervalSec 10     (meranie v case, default 6 x 10 s = 1 min)
      -OutDir C:\Temp                 (kam ulozit log, default priecinok skriptu;
                                      ak tam nejde zapisovat, tak Plocha)

  Spustaj vtedy, ked je problem viditelny (RAM ~98 %) a bezia bezne aplikacie.
#>
param(
    [int]$Samples = 6,
    [int]$IntervalSec = 10,
    [string]$OutDir = ''
)

# Default: log vedla skriptu; ak sa tam neda zapisovat (alebo skript nebezi zo suboru), tak Plocha.
if (-not $OutDir) {
    $OutDir = $PSScriptRoot
    $ok = $false
    if ($OutDir) {
        try {
            $probe = Join-Path $OutDir ('.ram_diag_test_{0}.tmp' -f $PID)
            [IO.File]::WriteAllText($probe, 'x'); Remove-Item $probe -Force; $ok = $true
        } catch { }
    }
    if (-not $ok) { $OutDir = [Environment]::GetFolderPath('Desktop') }
}
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }

$stamp = Get-Date -Format 'yyyyMMdd_HHmm'
$log   = Join-Path $OutDir ("RAM_diag_{0}_{1}.txt" -f $env:COMPUTERNAME, $stamp)
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

function MB($bytes) { if ($null -eq $bytes) { return $null }; [math]::Round([double]$bytes / 1MB, 0) }

# Pamatove udaje: primarne z WMI perf triedy; ak chyba (poskodene perf countery -> "Invalid class"),
# zaloha cez Win32 API GetPerformanceInfo (funguje vzdy, nezavisi od jazyka Windows).
function Get-MemInfo {
    try {
        $m = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory -ErrorAction Stop
        if ($m) {
            return [pscustomobject]@{
                Zdroj = 'WMI perf'
                AvailMB = $m.AvailableMBytes; Commit = $m.CommittedBytes; CommitLimit = $m.CommitLimit
                CommitPct = $m.PercentCommittedBytesInUse; Cache = $m.CacheBytes
                Standby = [double]$m.StandbyCacheCoreBytes + $m.StandbyCacheNormalPriorityBytes + $m.StandbyCacheReserveBytes
                Modified = $m.ModifiedPageListBytes; FreeZero = $m.FreeAndZeroPageListBytes
                Paged = $m.PoolPagedBytes; NonPaged = $m.PoolNonpagedBytes
                PagesPs = $m.PagesPersec; PageReadsPs = $m.PageReadsPersec
            }
        }
    } catch { }
    if (-not ('RamDiagPerf' -as [type])) {
        Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class RamDiagPerf {
    [StructLayout(LayoutKind.Sequential)]
    public struct PI {
        public uint cb;
        public UIntPtr CommitTotal, CommitLimit, CommitPeak, PhysicalTotal, PhysicalAvailable,
                       SystemCache, KernelTotal, KernelPaged, KernelNonpaged, PageSize;
        public uint HandleCount, ProcessCount, ThreadCount;
    }
    [DllImport("psapi.dll", SetLastError = true)]
    static extern bool GetPerformanceInfo(out PI pi, uint cb);
    public static PI Get() {
        PI p;
        if (!GetPerformanceInfo(out p, (uint)Marshal.SizeOf(typeof(PI))))
            throw new System.ComponentModel.Win32Exception();
        return p;
    }
}
'@
    }
    $p  = [RamDiagPerf]::Get()
    $pg = [double]$p.PageSize.ToUInt64()
    $commit = $p.CommitTotal.ToUInt64() * $pg
    $limit  = $p.CommitLimit.ToUInt64() * $pg
    [pscustomobject]@{
        Zdroj = 'GetPerformanceInfo (WMI perf trieda nedostupna)'
        AvailMB = [math]::Round($p.PhysicalAvailable.ToUInt64() * $pg / 1MB, 0)
        Commit = $commit; CommitLimit = $limit
        CommitPct = [math]::Round(100 * $commit / $limit, 0)
        Cache = $p.SystemCache.ToUInt64() * $pg
        Standby = $null; Modified = $null; FreeZero = $null
        Paged = $p.KernelPaged.ToUInt64() * $pg; NonPaged = $p.KernelNonpaged.ToUInt64() * $pg
        PagesPs = 'n/a'; PageReadsPs = 'n/a'
    }
}

function Section {
    param([string]$Title, [scriptblock]$Body)
    Write-Host "-> $Title" -ForegroundColor Cyan
    "`r`n==================== $Title ====================" | Out-File -FilePath $log -Append -Encoding utf8
    $ErrorActionPreference = 'Stop'
    try {
        & $Body | Out-String -Width 300 | Out-File -FilePath $log -Append -Encoding utf8 -Width 300
    } catch {
        "CHYBA v sekcii: $($_.Exception.Message)" | Out-File -FilePath $log -Append -Encoding utf8
    }
}

"RAM diagnostika - $env:COMPUTERNAME - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') - spravca: $isAdmin" |
    Out-File -FilePath $log -Encoding utf8

# ---------------------------------------------------------------------------
Section 'SYSTEM' {
    $os   = Get-CimInstance Win32_OperatingSystem
    $cs   = Get-CimInstance Win32_ComputerSystem
    $bios = Get-CimInstance Win32_BIOS
    $cpu  = Get-CimInstance Win32_Processor | Select-Object -First 1
    [pscustomobject]@{
        Pocitac        = $env:COMPUTERNAME
        Vyrobca        = $cs.Manufacturer
        Model          = $cs.Model
        BIOS           = "$($bios.SMBIOSBIOSVersion) ($($bios.ReleaseDate))"
        OS             = "$($os.Caption) $($os.Version) build $($os.BuildNumber)"
        CPU            = $cpu.Name
        RAM_celkom_MB  = MB $cs.TotalPhysicalMemory
        RAM_volna_MB   = [math]::Round($os.FreePhysicalMemory / 1KB, 0)
        Posledny_start = $os.LastBootUpTime
        Uptime         = ((Get-Date) - $os.LastBootUpTime).ToString('d\d\ hh\h\ mm\m')
        Spravca        = $isAdmin
    } | Format-List
}

Section 'RAM MODULY A SLOTY' {
    Get-CimInstance Win32_PhysicalMemory |
        Select-Object BankLabel, DeviceLocator, Manufacturer, PartNumber,
            @{n='GB'; e={ $_.Capacity / 1GB }}, Speed, ConfiguredClockSpeed |
        Format-Table -AutoSize
    $arr = Get-CimInstance Win32_PhysicalMemoryArray
    $slots = ($arr | Measure-Object MemoryDevices -Sum).Sum
    $maxGB = [math]::Round((($arr | Measure-Object MaxCapacityEx -Sum).Sum) / 1MB, 0)
    "Pocet slotov: $slots   Max. kapacita podla SMBIOS: $maxGB GB"
}

Section 'PAMAT - SUHRN' {
    $m  = Get-MemInfo
    $mc = Get-Process -Name 'Memory Compression' -ErrorAction SilentlyContinue
    [pscustomobject]@{
        Zdroj_udajov         = $m.Zdroj
        Dostupne_MB          = $m.AvailMB
        Commit_MB            = MB $m.Commit
        Commit_limit_MB      = MB $m.CommitLimit
        Commit_pct           = $m.CommitPct
        Cache_MB             = MB $m.Cache
        Standby_MB           = if ($null -ne $m.Standby)  { MB $m.Standby }  else { 'n/a' }
        Modified_MB          = if ($null -ne $m.Modified) { MB $m.Modified } else { 'n/a' }
        Free_Zero_MB         = if ($null -ne $m.FreeZero) { MB $m.FreeZero } else { 'n/a' }
        Pool_Paged_MB        = MB $m.Paged
        Pool_NonPaged_MB     = MB $m.NonPaged
        Komprimovana_MB      = if ($mc) { MB $mc.WorkingSet64 } else { 'n/a' }
        Pages_za_s           = $m.PagesPs
        Page_reads_za_s      = $m.PageReadsPs
    } | Format-List
    if ($m.Zdroj -notlike 'WMI*') {
        "POZN.: Vykonnostne pocitadla Windows su poskodene/vypnute (Standby, Pages/s nedostupne)."
        "       Oprava (ako spravca): lodctr /R  a potom  winmgmt /resyncperf"
    }
}

Section "PRIEBEH V CASE ($Samples x $IntervalSec s)" {
    $rows = for ($i = 1; $i -le $Samples; $i++) {
        $m   = Get-MemInfo
        $top = Get-Process | Sort-Object PrivateMemorySize64 -Descending | Select-Object -First 1
        [pscustomobject]@{
            Cas          = Get-Date -Format 'HH:mm:ss'
            Dostupne_MB  = $m.AvailMB
            Commit_pct   = $m.CommitPct
            NonPaged_MB  = MB $m.NonPaged
            Paged_MB     = MB $m.Paged
            Pages_za_s   = $m.PagesPs
            Top_proces   = "$($top.Name) ($(MB $top.PrivateMemorySize64) MB)"
        }
        if ($i -lt $Samples) { Start-Sleep -Seconds $IntervalSec }
    }
    $rows | Format-Table -AutoSize
}

Section 'TOP 25 PROCESOV (Private bytes)' {
    Get-Process | Sort-Object PrivateMemorySize64 -Descending | Select-Object -First 25 Name, Id,
        @{n='Private_MB';    e={ MB $_.PrivateMemorySize64 }},
        @{n='WorkingSet_MB'; e={ MB $_.WorkingSet64 }},
        @{n='Handles';       e={ $_.HandleCount }},
        @{n='Start';         e={ try { $_.StartTime } catch { '' } }},
        Path |
        Format-Table -AutoSize
}

Section 'SUCTY PODLA NAZVU PROCESU (top 15)' {
    Get-Process | Group-Object Name | ForEach-Object {
        [pscustomobject]@{
            Name       = $_.Name
            Pocet      = $_.Count
            Private_MB = MB (($_.Group | Measure-Object PrivateMemorySize64 -Sum).Sum)
            WS_MB      = MB (($_.Group | Measure-Object WorkingSet64 -Sum).Sum)
        }
    } | Sort-Object Private_MB -Descending | Select-Object -First 15 | Format-Table -AutoSize
}

Section 'SVCHOST - NAJVACSIE A ICH SLUZBY' {
    $svc = Get-CimInstance Win32_Service -Filter "State='Running'"
    Get-Process svchost | Sort-Object PrivateMemorySize64 -Descending | Select-Object -First 8 | ForEach-Object {
        $id = $_.Id
        [pscustomobject]@{
            PID        = $id
            Private_MB = MB $_.PrivateMemorySize64
            Sluzby     = (($svc | Where-Object ProcessId -eq $id).Name -join ', ')
        }
    } | Format-Table -AutoSize -Wrap
    "Spolu beziacich sluzieb: $(($svc | Measure-Object).Count)"
}

Section 'VYBRANE SLUZBY' {
    Get-Service SysMain, WSearch, DiagTrack, wuauserv, BITS, WinDefend -ErrorAction SilentlyContinue |
        Select-Object Name, DisplayName, Status, StartType | Format-Table -AutoSize
}

Section 'PO SPUSTENI (Startup)' {
    Get-CimInstance Win32_StartupCommand | Select-Object Name, Command, Location, User | Format-Table -AutoSize -Wrap
}

Section 'NAPLANOVANE ULOHY PRI PRIHLASENI (mimo Microsoft)' {
    Get-ScheduledTask | Where-Object {
        $_.State -ne 'Disabled' -and $_.TaskPath -notlike '\Microsoft\*' -and
        ($_.Triggers | Where-Object { $_.CimClass.CimClassName -in 'MSFT_TaskLogonTrigger','MSFT_TaskBootTrigger' })
    } | Select-Object TaskPath, TaskName, State | Format-Table -AutoSize
}

Section 'STRANKOVACI SUBOR' {
    "Automaticky spravovany: $((Get-CimInstance Win32_ComputerSystem).AutomaticManagedPagefile)"
    "Hodnoty v MB:"
    Get-CimInstance Win32_PageFileUsage | Select-Object Name, AllocatedBaseSize, CurrentUsage, PeakUsage | Format-Table -AutoSize
    Get-CimInstance Win32_PageFileSetting | Select-Object Name, InitialSize, MaximumSize | Format-Table -AutoSize
}

Section 'DISKY' {
    Get-PhysicalDisk | Select-Object FriendlyName, MediaType, BusType,
        @{n='GB'; e={ [math]::Round($_.Size / 1GB) }}, HealthStatus | Format-Table -AutoSize
    Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Select-Object DeviceID,
        @{n='Velkost_GB'; e={ [math]::Round($_.Size / 1GB, 1) }},
        @{n='Volne_GB';   e={ [math]::Round($_.FreeSpace / 1GB, 1) }} | Format-Table -AutoSize
}

Section 'NASTAVENIA' {
    $hb = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name HiberbootEnabled -ErrorAction SilentlyContinue).HiberbootEnabled
    "Fast Startup (HiberbootEnabled): $hb   (1 = zapnute)"
}

Section 'ANTIVIRUS' {
    Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct |
        Select-Object displayName, pathToSignedProductExe, productState | Format-Table -AutoSize
}

Section 'SIETOVE OVLADACE (casty zdroj uniku NonPaged pool)' {
    Get-CimInstance Win32_PnPSignedDriver -Filter "DeviceClass='NET'" | Where-Object { $_.DeviceName } |
        Select-Object DeviceName, DriverVersion, DriverDate, Manufacturer | Format-Table -AutoSize
}

Section 'UDALOSTI NEDOSTATKU PAMATE (30 dni)' {
    $ev = Get-WinEvent -FilterHashtable @{ LogName='System'; ProviderName='Microsoft-Windows-Resource-Exhaustion-Detector'; StartTime=(Get-Date).AddDays(-30) } -ErrorAction SilentlyContinue
    if (-not $ev) { 'Ziadne.' } else {
        "Pocet: $(@($ev).Count)"
        $ev | Select-Object -First 5 TimeCreated, Id, Message | Format-List
    }
}

Section 'PADY APLIKACII (7 dni, Application Error 1000)' {
    $ev = Get-WinEvent -FilterHashtable @{ LogName='Application'; Id=1000; StartTime=(Get-Date).AddDays(-7) } -ErrorAction SilentlyContinue
    if (-not $ev) { 'Ziadne.' } else {
        $ev | ForEach-Object { $_.Properties[0].Value } | Group-Object | Sort-Object Count -Descending |
            Select-Object -First 10 Count, Name | Format-Table -AutoSize
    }
}

Section 'NAINSTALOVANE PROGRAMY' {
    $keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    Get-ItemProperty $keys -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -and -not $_.SystemComponent } |
        Sort-Object DisplayName -Unique |
        Select-Object DisplayName, DisplayVersion, Publisher, InstallDate | Format-Table -AutoSize
}

Write-Host "`nHotovo. Log: $log" -ForegroundColor Green
Start-Process explorer.exe -ArgumentList "/select,`"$log`""