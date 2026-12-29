# Mock Veeam PowerShell cmdlets returning fake objects (offline tests of Get-VBRTopology.ps1 only)
function New-Obj([hashtable]$h, [hashtable]$methods = @{}) {
    $o = [pscustomobject]$h
    foreach ($k in $methods.Keys) { $o | Add-Member -MemberType ScriptMethod -Name $k -Value $methods[$k] }
    $o
}
$G = @{}; function gid($k) { if (-not $G[$k]) { $G[$k] = [guid]::NewGuid() }; $G[$k] }
$H = @{}
foreach ($s in @(
    @("vbr","vbr01.corp.local","Local"), @("vc","vcsa01.corp.local","VC"), @("hv1","hv01.corp.local","HvServer"),
    @("hvc","hvclu01.corp.local","HvCluster"), @("px1","vbrpx01.corp.local","Windows"), @("px2","vbrpx02.corp.local","Linux"),
    @("repo1","repo01.corp.local","Windows"), @("lhr1","lhr01.corp.local","Linux"), @("lhr2","lhr02.corp.local","Linux"),
    @("tape","tape01.corp.local","Windows"), @("old","oldsrv.corp.local","Windows"), @("abr1","abr01.corp.local","Linux"))) {
    $H[$s[0]] = New-Obj @{ Id = (gid $s[0]); Name = $s[1]; Type = $s[2]; Description = ""; IsUnavailable = $false }
}
# vbrpx02 is unavailable: its proxies show as Offline (the REST mock's proxies/states says the same)
$H.px2.IsUnavailable = $true
# vSphere version strings, as Get-VBRServer returns them in Info.Info (two ESXi versions -> mixed-version warning)
$H.vc | Add-Member Info ([pscustomobject]@{ Info = "VMware vCenter Server 8.0.3 build-24322831" })
foreach ($s in @(@("esx1", "esx01.corp.local", "8.0.3 build-24280767"), @("esx2", "esx02.corp.local", "7.0.3 build-21930508"))) {
    $H[$s[0]] = New-Obj @{ Id = (gid $s[0]); Name = $s[1]; Type = "ESXi"; Description = ""; IsUnavailable = $false
        Info = [pscustomobject]@{ Info = "VMware ESXi $($s[2])" } }
}
# Plug-in platforms: the platform ID is only in the physical host name
foreach ($s in @(@("pve", "pve01.corp.local", "01208ee8-47fe-4ea8-8727-5115874da1ad"), @("pve2", "pve02.corp.local", "01208ee8-47fe-4ea8-8727-5115874da1ad"),
                 @("pve3", "pve11.corp.local", "01208ee8-47fe-4ea8-8727-5115874da1ad"),
                 @("ahv", "ahv01.corp.local", "799a5a3e-ae1e-4eaf-86eb-8a9acc2670e2"),
                 @("vme", "VMECluster", "2d470d24-b6bb-4fa3-b7ff-f0fc1137ca52"), @("ext", "other01.corp.local", "00000000-1111-2222-3333-444444444444"))) {
    $phys = "ExternalInfrastructureOfServer_$(gid ($s[0] + 'p'))_platform_$($s[2])"
    $H[$s[0]] = New-Obj @{ Id = (gid $s[0]); Name = $s[1]; Type = "ExternalInfrastructureServer"; Description = ""; IsUnavailable = $false
        Info = [pscustomobject]@{ Info = "" } } @{ GetPhysicalHost = [scriptblock]::Create("[pscustomobject]@{ Name = '$phys' }") }
}
# MOCK_SESSION_HOST: the host the session is connected to (e.g. a short name or an IP), as in the Toolkit window
function Get-VBRServerSession { [pscustomobject]@{ Server = $(if ($env:MOCK_SESSION_HOST) { $env:MOCK_SESSION_HOST } else { "localhost" }) } }
function Get-VBRBackupServerInfo { [pscustomobject]@{ Build = [version]"12.3.1.1139" } }
function Get-VBRServer { $H.Values }
function Get-VBRViProxy {
    New-Obj @{ Id = (gid "vpx1"); Name = "vbrpx01.corp.local"; Host = $H.px1; IsDisabled = $false; Options = [pscustomobject]@{ TransportMode = "HotAdd"; MaxTasksCount = 8 } }
    New-Obj @{ Id = (gid "vpx2"); Name = "vbrpx02.corp.local"; Host = $H.px2; IsDisabled = $false; Options = [pscustomobject]@{ TransportMode = "Network"; MaxTasksCount = 4 } }
}
function Get-VBRHvProxy { New-Obj @{ Id = (gid "hvp"); Name = "hv01.corp.local"; Host = $H.hv1; Type = "OnHost"; MaxTasksCount = 4 } }
# General-purpose proxy: named after its server (the REST API calls it "Backup Proxy")
function Get-VBRNASProxyServer { New-Obj @{ Id = (gid "gpx"); Server = $H.repo1; ConcurrentTaskNumber = 4 } }
function Get-VBRWANAccelerator { }
function cont($t, $f) { New-Obj @{} @{ GetContainer = [scriptblock]::Create("[pscustomobject]@{ CachedTotalSpace = [pscustomobject]@{ InGigabytes = $t }; CachedFreeSpace = [pscustomobject]@{ InGigabytes = $f } }") } }
function Get-VBRBackupRepository([switch]$ScaleOut) {
    if ($ScaleOut) {
        return New-Obj @{ Id = (gid "sobr"); Name = "SOBR-Immutable"; EnableCapacityTier = $true
            Extent = @([pscustomobject]@{ Repository = $global:R2 }, [pscustomobject]@{ Repository = $global:R3 })
            CapacityExtent = [pscustomobject]@{ Repository = $global:R4 } }
    }
    $global:R1 = New-Obj @{ Id = (gid "r1"); Name = "Repo01-ReFS"; Type = "WinLocal"; HostId = (gid "repo1"); FriendlyPath = "E:\Backups" } @{ GetContainer = { [pscustomobject]@{ CachedTotalSpace = [pscustomobject]@{ InGigabytes = 40000 }; CachedFreeSpace = [pscustomobject]@{ InGigabytes = 12000 } } } }
    $global:R2 = New-Obj @{ Id = (gid "r2"); Name = "LHR01"; Type = "LinuxHardened"; HostId = (gid "lhr1"); FriendlyPath = "/mnt/veeam" } @{ GetContainer = { [pscustomobject]@{ CachedTotalSpace = [pscustomobject]@{ InGigabytes = 100000 }; CachedFreeSpace = [pscustomobject]@{ InGigabytes = 61000 } } } }
    $global:R3 = New-Obj @{ Id = (gid "r3"); Name = "LHR02"; Type = "LinuxHardened"; HostId = (gid "lhr2"); FriendlyPath = "/mnt/veeam" }
    # Dedup appliance that lets VBR pick the gateway: no host of its own, Host is the backup server and
    # GetActualGateways() returns every server that could be a gateway (as in the lab)
    $global:R5 = New-Obj @{ Id = (gid "r5"); Name = "DataDomain01"; Type = "DDBoost"; HostId = [guid]::Empty; Host = $H.vbr
        GatewayAutoDetect = $true; FriendlyPath = "ddboost://dd01.corp.local:Repository@/" } @{
        GetActualGateways = { [pscustomobject]@{ Name = "vbr01.corp.local" }; [pscustomobject]@{ Name = "repo01.corp.local" } }
        GetContainer = { [pscustomobject]@{ CachedTotalSpace = [pscustomobject]@{ InGigabytes = 800 }; CachedFreeSpace = [pscustomobject]@{ InGigabytes = 60 } } } }   # 92 % full: red, warning
    # Dedup appliance with a selected gateway: GetActualGateways() returns it
    $global:R6 = New-Obj @{ Id = (gid "r6"); Name = "StoreOnce01"; Type = "HPStoreOnceIntegration"; HostId = [guid]::Empty; Host = $H.vbr
        GatewayAutoDetect = $false; FriendlyPath = "storeonce://so01.corp.local:Catalyst01@/" } @{
        GetActualGateways = { [pscustomobject]@{ Name = "repo01.corp.local" } }
        GetContainer = { [pscustomobject]@{ CachedTotalSpace = [pscustomobject]@{ InGigabytes = 1000 }; CachedFreeSpace = [pscustomobject]@{ InGigabytes = 170 } } } }   # 83 % full: orange
    $global:R1; $global:R4; $global:R5; $global:R6   # like VBR v12+: SOBR extents (R2, R3) are not returned; object storage (R4) is
}
$global:R4 = New-Obj @{ Id = (gid "r4"); Name = "Wasabi-Offsite"; Type = "WasabiCloud"; BucketName = "veeam-offsite"
    ConnectionType = "Gateway"; GatewayServer = @([pscustomobject]@{ Name = "repo01.corp.local" }) } @{
    GetActualGateways = { [pscustomobject]@{ Name = "repo01.corp.local" } } }
function Get-VBRObjectStorageRepository { $global:R4 }
# No Host, as in the lab: the managed server of the same name must not be listed again
function Get-VBRTapeServer { New-Obj @{ Id = (gid "tapesrv"); Name = "tape01.corp.local" } }
function Get-VBRTapeLibrary {
    New-Obj @{ Id = (gid "tlib"); Name = "HPE MSL3040"; Model = "MSL G3 Series"; TapeServerId = (gid "tapesrv"); Type = "Automated"
        State = "Online"; Slots = 40; Drives = @("Tape0", "Tape1") }
}
# Object: the source jobs (Backup to tape) or file shares (File to tape)
function Get-VBRTapeJob {
    New-Obj @{ Id = (gid "tj1"); Name = "Weekly-to-Tape"; Type = "BackupToTape"; Enabled = $true; LastResult = "Success"; Target = [pscustomobject]@{ Name = "GFS Media Pool" }; Object = @($J2) }
    New-Obj @{ Id = (gid "tj2"); Name = "Shares-to-Tape"; Type = "FileToTape"; Enabled = $false; LastResult = "Success"; Target = [pscustomobject]@{ Name = "Media Pool" }
        Object = @([pscustomobject]@{ Path = "\\nas01.corp.local\projects"; Server = "\\nas01.corp.local\projects(6f1c0e2a-1b2c-4d5e-8f90-a1b2c3d4e5f6)" }) }
}
# Virtual lab on esx01; Server prints as "<name>(<id>)" in the real module
function Get-VBRVirtualLab { New-Obj @{ Id = (gid "vlab"); Name = "Lab01"; Platform = "VMWare"; Server = $H.esx1 } }
function Get-VBRCloudProvider {
    New-Obj @{ Id = (gid "ccp"); DNSName = "cc.provider.example"; Port = 6180; Description = "Offsite backups"
        Resources = @([pscustomobject]@{ RepositoryName = "Cloud-Repo-01" }) }
}
$PG1 = New-Obj @{ Id = (gid "pg1"); Name = "Physical Windows Servers"; Container = [pscustomobject]@{ Type = "IndividualComputers" } }
$PG2 = New-Obj @{ Id = (gid "pg2"); Name = "Linux AD OU"; Container = [pscustomobject]@{ Type = "ADObjects" } }
function Get-VBRProtectionGroup { $PG1; $PG2 }
# A computer added to an agent job on its own, by IP address: only its restore points have the host name
$C1 = New-Obj @{ Id = (gid "c1"); Name = "192.0.2.51"; Type = "Computer"; IPAddress = "192.0.2.51"; ProtectionGroupId = (gid "pg1")
    BiosUuid = [guid]"4c4c4544-0042-3110-8030-b4c04f4d3132" }
# A failover cluster added on its own: also a "Computer", told apart by its job's Type (FailoverCluster)
$C2 = New-Obj @{ Id = (gid "c2"); Name = "wfc01.corp.local"; Type = "Computer"; IPAddress = "192.0.2.60"; ProtectionGroupId = (gid "pg1")
    BiosUuid = [guid]"22222222-2222-2222-2222-222222222222"; OperatingSystem = "Unknown" }
function Get-VBRDiscoveredComputer($ProtectionGroup) { 1..3 }
function job($k, $name, $type, $plat, $repoKey, $proxies, $auto, $hosts) {
    $px = $proxies
    New-Obj @{ Id = (gid $k); Name = $name; JobType = $type; BackupPlatform = [pscustomobject]@{ Platform = $plat }; TypeToString = "$plat $type"
        IsScheduleEnabled = $true; Info = [pscustomobject]@{ TargetRepositoryId = (gid $repoKey) }
        Options = [pscustomobject]@{ JobOptions = [pscustomobject]@{ SourceProxyAutoDetect = $auto } }; _hosts = $hosts } @{
        GetProxy = [scriptblock]::Create("@(" + (($px | ForEach-Object { "[pscustomobject]@{Id=[guid]'$(gid $_)'}" }) -join ",") + ")") }
}
$J1 = job "j1" "VMware-Prod-Daily" "Backup" "EVmware" "sobr" @("vpx1","vpx2") $false @("vcsa01.corp.local")
$J2 = job "j2" "VMware-Dev" "Backup" "EVmware" "r1" @() $true @("vcsa01.corp.local")
$J3 = job "j3" "HyperV-Daily" "Backup" "EHyperV" "r1" @() $true @("hv01.corp.local","hvclu01.corp.local")
# TypeToString as VBR shows it
$J1.TypeToString = "VMware Backup"; $J2.TypeToString = "VMware Backup"; $J3.TypeToString = "Hyper-V Backup"
# Plug-in jobs: the platform is only in TypeToString. Proxmox names its cluster, not a registered host.
$J4 = job "j4" "AHV-Daily" "VmbApiPolicyTempJob" "" "r1" @() $true @("ahv01.corp.local"); $J4.TypeToString = "Nutanix AHV Backup"
$J5 = job "j5" "Proxmox-Daily" "VmbApiPolicyTempJob" "" "r1" @() $true @("pveclu01"); $J5.TypeToString = "Proxmox Backup"
$J6 = job "j6" "VME-Daily" "VmbApiPolicyTempJob" "" "r1" @() $true @("VMECluster"); $J6.TypeToString = "HPE Morpheus VME Backup"
# Replica: the metadata repository is the target repository id; the replica goes to esx02
$J7 = job "j7" "VMware-Replica-DR" "Replica" "EVmware" "r1" @() $true @("vcsa01.corp.local"); $J7.TypeToString = "VMware Replication"
$J7.Info | Add-Member TargetHostId (gid "esx2")
# Hyper-V replica without off-host proxies: host to host (on-host proxies), not through the VMware proxies
$J8 = job "j8" "HyperV-Replica-DR" "Replica" "EHyperV" "r1" @() $true @("hv01.corp.local"); $J8.TypeToString = "Hyper-V Replication"
$J8.Info | Add-Member TargetHostId (gid "hvc")
# Proxmox VE replica: JobType Replica, TypeToString "Proxmox " (trailing space); the source host is "proxmox",
# not a registered host; the target is a registered Proxmox VE host
$J9 = job "j9" "Proxmox-Replica-DR" "Replica" "" "r1" @() $true @("proxmox"); $J9.TypeToString = "Proxmox "
$J9.Info | Add-Member TargetHostId (gid "pve2")
# Retention and encryption (Options.BackupStorageOptions), as in sample_raw.json. Plug-in jobs have none there.
function bso($job, $type, $n, $enc) {
    $job.Options | Add-Member BackupStorageOptions ([pscustomobject]@{ RetentionType = $type; RetainCycles = $(if ($type -eq "Cycles") { $n } else { 7 })
        RetainDaysToKeep = $(if ($type -eq "Days") { $n } else { 7 }); StorageEncryptionEnabled = $enc })
    # As on v13: every job has an unused file share retention default
    $job.Options | Add-Member NasBackupRetentionPolicy ([pscustomobject]@{ ShortTermRetention = 28; ShortTermRetentionUnit = "Day" })
}
bso $J1 "Cycles" 14 $true; bso $J2 "Days" 7 $false; bso $J3 "Days" 30 $false; bso $J7 "Cycles" 7 $false; bso $J8 "Cycles" 7 $false
# GFS (Options.GfsPolicy, as on v13): VMware-Prod-Daily keeps 4 weekly, 12 monthly and 3 yearly backups; VMware-Dev has it off
function gfs($job, $on, $w, $m, $y) {
    $part = { param($n) [pscustomobject]@{ IsEnabled = ($n -gt 0); KeepBackupsForNumberOfWeeks = [math]::Max($n, 1)
        KeepBackupsForNumberOfMonths = [math]::Max($n, 1); KeepBackupsForNumberOfYears = [math]::Max($n, 1) } }
    $job.Options | Add-Member GfsPolicy ([pscustomobject]@{ IsEnabled = $on
        Model = [pscustomobject]@{ Weekly = (& $part $w); Monthly = (& $part $m); Yearly = (& $part $y) } })
}
gfs $J1 $true 4 12 3; gfs $J2 $false 0 0 0
# Get-VBRJob also returns backup copy jobs (JobType SimpleBackupCopyPolicy, the same Id as Get-VBRBackupCopyJob).
# ABR-to-Repo01 has GFS off with weekly / monthly / yearly still ticked: only this object has the switch
$J10 = job "c2" "ABR-to-Repo01" "SimpleBackupCopyPolicy" "" "r1" @() $true @(); $J10.TypeToString = "Backup Copy"
$J10 | Add-Member _objs @()
gfs $J10 $false 1 1 1
# Last sessions (FindLastSession() on Get-VBRJob objects; session cmdlets for the others), as in sample_raw.json
function lastsess($job, $time, $result) {
    $job | Add-Member -Force -MemberType ScriptMethod -Name FindLastSession -Value ([scriptblock]::Create("[pscustomobject]@{ CreationTime = [datetime]'$time'; Result = '$result' }"))
}
lastsess $J1 "2026-10-27 22:00" "Success"; lastsess $J2 "2026-10-27 23:00" "Warning"; lastsess $J3 "2026-10-27 21:00" "Failed"; lastsess $J4 "2026-10-27 01:00" "Success"
function Get-VBRComputerBackupJobSession {
    [pscustomobject]@{ JobId = (gid "a1"); CreationTime = [datetime]"2026-10-27 20:00"; Result = "Success"; State = "Stopped" }
    [pscustomobject]@{ JobId = (gid "a2"); CreationTime = [datetime]"2026-10-28 01:00"; Result = "None"; State = "Working" }   # still running
}
function Get-VBRNASBackupJobSession { [pscustomobject]@{ JobId = (gid "n1"); CreationTime = [datetime]"2026-10-27 19:00"; Result = "Success" } }
function Get-VBRSureBackupSession { [pscustomobject]@{ JobId = (gid "sb1"); CreationTime = [datetime]"2026-10-26 08:00"; Result = "Success" } }
# Tape jobs and the configuration backup: Get-VBRSession -Job (Shares-to-Tape never ran: no session,
# although Get-VBRTapeJob says LastResult = Success, as on a real server)
function Get-VBRSession($Job) {
    switch ("$($Job.Name)") {
        "Weekly-to-Tape" {
            [pscustomobject]@{ CreationTime = [datetime]"2026-10-25 06:00"; Result = "Success"; State = "Stopped" }
            [pscustomobject]@{ CreationTime = [datetime]"2026-10-18 06:00"; Result = "Warning"; State = "Stopped" }
        }
        "Backup Configuration Job" { [pscustomobject]@{ CreationTime = [datetime]"2026-10-27 10:00"; Result = "Success"; State = "Stopped" } }
    }
}
function Get-VBRJob { $J1; $J2; $J3; $J4; $J5; $J6; $J7; $J8; $J9; $J10 }
# Job objects as Get-VBRJobObject returns them. Plug-in objects have no Location, only Object.Host.
function jo($name, $disp, $loc, $hostName, $excl = $false, $size = "") {
    [pscustomobject]@{ Name = $name; Type = $(if ($excl) { "Exclude" } else { "Include" }); Location = $loc; TypeDisplayName = $disp
        ApproxSizeString = $size; Object = [pscustomobject]@{ Host = [pscustomobject]@{ Name = $hostName } } }
}
$vc = "vcsa01.corp.local"
$J1 | Add-Member _objs @((jo "Prod-Cluster" "Cluster" "$vc\DC01\Prod-Cluster" $vc $false "1.2 TB"),
    (jo "SQL-Servers" "Folder" "$vc\DC01\vm\SQL-Servers" $vc $false "640 GB"), (jo "test-sql01" "Virtual Machine" "$vc\DC01\vm\SQL-Servers\test-sql01" $vc $true "80 GB"))
$J2 | Add-Member _objs @((jo "Dev" "Resource Pool" "$vc\DC01\Prod-Cluster\Dev" $vc $false "300 GB"))
$J3 | Add-Member _objs @((jo "app01" "Virtual Machine" "hv01.corp.local" "hv01.corp.local" $false "60 GB"), (jo "hvclu01.corp.local" "Cluster" "hvclu01.corp.local" "hvclu01.corp.local" $false "420 GB"))
$J4 | Add-Member _objs @((jo "web01" "Virtual Machine" "" "ahv01.corp.local" $false "0 B"), (jo "web02" "Virtual Machine" "" "ahv01.corp.local" $false "0 B"))
$J5 | Add-Member _objs @((jo "pve-vm01" "Virtual Machine" "" "pveclu01" $false "0 B"))
$J6 | Add-Member _objs @((jo "vme-app01" "Virtual Machine" "" "VMECluster" $false "0 B"))
# ExtendedChild: a VM VBR expanded itself (not set in the job), not listed in the report
$J7 | Add-Member _objs @((jo "app-sql01" "Virtual Machine" "$vc\DC01\vm\app-sql01" $vc $false "120 GB"),
    ([pscustomobject]@{ Name = "app-sql02"; Type = "ExtendedChild"; Location = "$vc\DC01\vm\app-sql02"; TypeDisplayName = "Virtual Machine" }))
$J8 | Add-Member _objs @((jo "app01" "Virtual Machine" "hv01.corp.local" "hv01.corp.local" $false "0 B"))
# app-sql01 grew since it was added to the job: ApproxSizeString keeps 120 GB, the inventory (Find-VBRViEntity) has
# 130 GB used, 8 GB of it the swap file of the running VM, so the job wizard shows 122 GB
$J7._objs[0].Object | Add-Member ViType "VirtualMachine"; $J7._objs[0].Object | Add-Member HostId "vc1"
$J7._objs[0].Object | Add-Member ObjectId "vm-101"
$J9 | Add-Member _objs @((jo "a1b2c3d4-0000-4000-8000-000000000001:101" "Virtual Machine" "" "proxmox" $false "0 B"))
function Get-VBRJobObject($Job) { $Job._objs }
function Get-VBRComputerBackupJob {
    New-Obj @{ Id = (gid "a1"); Name = "Agent-Windows"; Type = "Server"; OSPlatform = "Windows"; Mode = "ManagedByBackupServer"; JobEnabled = $true; BackupRepository = $global:R1; BackupObject = @($PG1, $C1)
        RetentionType = "RestoreDays"; RetentionPolicy = 14; StorageOptions = [pscustomobject]@{ EncryptionEnabled = $false } }
    New-Obj @{ Id = (gid "a4"); Name = "Agent-Cluster"; Type = "FailoverCluster"; OSPlatform = "Windows"; Mode = "ManagedByBackupServer"; JobEnabled = $true; BackupRepository = $global:R1; BackupObject = @($C2)
        RetentionType = "RestoreDays"; RetentionPolicy = 7; StorageOptions = [pscustomobject]@{ EncryptionEnabled = $false } }
    New-Obj @{ Id = (gid "a2"); Name = "Agent-Linux"; Type = "Server"; OSPlatform = "Linux"; Mode = "ManagedByBackupServer"; JobEnabled = $true; BackupRepository = (New-Obj @{ Id = (gid "sobr") }); BackupObject = @($PG2)
        RetentionType = "RestoreDays"; RetentionPolicy = 14; StorageOptions = [pscustomobject]@{ EncryptionEnabled = $false } }
    # A policy the agent manages: the repository is in DestinationOptions, BackupRepository is empty
    New-Obj @{ Id = (gid "a3"); Name = "Agent-Unix"; Type = "Server"; OSPlatform = "Unix"; Mode = "ManagedByAgent"; JobEnabled = $true; BackupRepository = $null
        DestinationOptions = [pscustomobject]@{ DestinationType = "BackupRepository"; BackupRepository = $global:R1 }; BackupObject = @($PG2)
        RetentionType = "RestoreDays"; RetentionPolicy = 7; StorageOptions = [pscustomobject]@{ EncryptionEnabled = $false } }
}
function Get-VBRBackupCopyJob {
    New-Obj @{ Id = (gid "c1"); Name = "Copy-to-Wasabi"; Mode = "Periodic"; JobEnabled = $true; BackupJob = @($J2); TargetRepository = $global:R4
        RetentionType = "Days"; RetentionNumber = 30; StorageOptions = [pscustomobject]@{ EncryptionEnabled = $true }
        # GFS as v13 shows it (VBRComputerGFSOptions): 6 monthly backups
        GFSOptions = [pscustomobject]@{ WeeklyGFSEnabled = $false; WeeklyOptions = [pscustomobject]@{ RetentionPeriod = 1 }
            MonthlyGFSEnabled = $true; MonthlyOptions = [pscustomobject]@{ RetentionPeriod = 6 }
            YearlyGFSEnabled = $false; YearlyOptions = [pscustomobject]@{ RetentionPeriod = 1 } } }
    # From an Application Backup Repository (the source is a repository, not a job)
    New-Obj @{ Id = (gid "c2"); Name = "ABR-to-Repo01"; Mode = "Immediate"; JobEnabled = $true; BackupJob = @()
        SourceRepository = (New-Obj @{ Id = (gid "abrvirtual"); Name = "Application Backup Repository"; Type = "AbrVirtual" })
        TargetRepository = $global:R1; RetentionType = "Days"; RetentionNumber = 7; StorageOptions = [pscustomobject]@{ EncryptionEnabled = $false }
        # GFS off, but GFSOptions keeps the ticks (as in the lab); Get-VBRJob's Options.GfsPolicy.IsEnabled is False
        GFSOptions = [pscustomobject]@{ WeeklyGFSEnabled = $true; WeeklyOptions = [pscustomobject]@{ RetentionPeriod = 1 }
            MonthlyGFSEnabled = $true; MonthlyOptions = [pscustomobject]@{ RetentionPeriod = 1 }
            YearlyGFSEnabled = $true; YearlyOptions = [pscustomobject]@{ RetentionPeriod = 1 } } }
}
# Application Backup Repository (v13); Server prints as "name(id)" like the real object
$global:ABR = New-Obj @{ Id = (gid "abr"); Name = "Application Backup Repository"; ZFSPool = "veeam-stg-abr01"
    MountPath = "Application_Backup_Repository"; RetentionDays = 2; Description = ""; Server = $H["abr1"] }
function Get-VBRApplicationBackupRepository { $global:ABR }
function Get-VBREntraIDTenantBackupJob { New-Obj @{ Id = (gid "e1"); Name = "EntraID-Tenant"; JobEnabled = $true
    RetentionType = "RestoreDays"; RetentionPolicy = 7; EncryptionOptions = $false; Tenant = [pscustomobject]@{ Name = "corp.onmicrosoft.com" } } }
# A content scan (no virtual lab, linked jobs) and a SureBackup job with a virtual lab and an application group
function Get-VBRSureBackupJob {
    New-Obj @{ Id = (gid "sb1"); Name = "SureBackup-Prod"; IsEnabled = $false; LinkedJob = @([pscustomobject]@{ Job = $J1 }) }
    New-Obj @{ Id = (gid "sb2"); Name = "SureBackup-AppGroup"; IsEnabled = $true; LinkedJob = @()
        VirtualLab = [pscustomobject]@{ Name = "Lab01" }
        ApplicationGroup = [pscustomobject]@{ Name = "DC-AppGroup"; VM = @([pscustomobject]@{ Name = "dc01" }, [pscustomobject]@{ Name = "dc02" }) } }
}
# The share's or account's managed server (its Name is the job object's location)
if (-not ("Mock.VBRNASSMBServer" -as [type])) { Add-Type -TypeDefinition "namespace Mock { public class VBRNASSMBServer { public string Name; } public class VBRAmazonS3ObjectStorageServer { public string Name; } }" }
function Get-VBRNASBackupJob {
    New-Obj @{ Id = (gid "n1"); Name = "NAS-Shares"; JobEnabled = $true; ShortTermBackupRepository = $global:R1; LongTermBackupRepository = $global:R4; ShortTermRetentionPeriod = 28; ShortTermRetentionType = "Daily"; StorageOptions = [pscustomobject]@{ EncryptionEnabled = $false }
        BackupObject = @([pscustomobject]@{ Path = "\\nas01.corp.local\projects"; Server = (New-Object Mock.VBRNASSMBServer -Property @{ Name = "\\nas01.corp.local\projects" })
                                            InclusionMask = @("*.docx", "*.xlsx"); ExclusionMask = @("\.snapshot", "*.tmp") }) }
    # Object storage: Path is the folder only, the bucket is separate (shown as "<bucket>/<folder>")
    New-Obj @{ Id = (gid "n2"); Name = "Bucket-Backup"; JobEnabled = $true; ShortTermBackupRepository = $global:R1; ShortTermRetentionPeriod = 28; ShortTermRetentionType = "Daily"; StorageOptions = [pscustomobject]@{ EncryptionEnabled = $false }
        BackupObject = @([pscustomobject]@{ Path = "/Backup/data/"; Container = [pscustomobject]@{ Name = "veeam-bucket" }
                                            Server = (New-Object Mock.VBRAmazonS3ObjectStorageServer -Property @{ Name = "Amazon S3" }) }) }
    # A Veeam Vault archive repository: no repository cmdlet returns it, only the job does
    New-Obj @{ Id = (gid "n5"); Name = "NAS-Archive"; JobEnabled = $true; ShortTermRetentionPeriod = 180; ShortTermRetentionType = "Daily"
        ShortTermBackupRepository = [pscustomobject]@{ Id = (gid "arch1"); Name = "Vault-Archive"; Group = "ArchiveRepository"; Type = "VeeamVaultAzureArchive"; Description = "" }
        StorageOptions = [pscustomobject]@{ EncryptionEnabled = $true }
        BackupObject = @([pscustomobject]@{ Path = "\\nas01.corp.local\archive"; Server = (New-Object Mock.VBRNASSMBServer -Property @{ Name = "\\nas01.corp.local\archive" }) }) }
}
# v13 Get-VBRUnstructuredBackupJob also returns Entra ID audit log backups and file backup copies
function Get-VBRUnstructuredBackupJob { Get-VBRNASBackupJob; Get-VBREntraIDLogsBackupJob; Get-VBRNASBackupCopyJob }
# File share / Entra ID log backups (Get-VBRBackup does not return them): only Id, Name, JobId, CreationTime and a few
# more, as on v13.2; their restore points name the share or tenant (ServerName). NAS-Shares has a job (its repository
# comes from it); the tenant log backup has none (imported: its repository comes from CBackup::Get below).
# CreationTime is not the console's time
function Get-VBRUnstructuredBackup {
    [pscustomobject]@{ Id = (gid "bnas"); Name = "NAS-Shares"; JobId = (gid "n1"); CreationTime = [datetime]"2026-07-01 09:00"; IsEncrypted = $false }
    [pscustomobject]@{ Id = (gid "bentra"); Name = "Entra ID Log Backup"; JobId = [guid]::Empty; CreationTime = [datetime]"2026-09-18 02:00"; IsEncrypted = $false }
}
# The core backup of the same Id ([Veeam.Backup.Core.CBackup]::Get) holds the repository and the imported / exported
# flags: the Entra ID log backup without a job is imported, on Repo01-ReFS
if (-not ('Veeam.Backup.Core.CBackup' -as [type])) {
    Add-Type -TypeDefinition @"
namespace Veeam.Backup.Core {
    public class CBackup {
        public static System.Collections.Generic.Dictionary<System.Guid, object> Store = new System.Collections.Generic.Dictionary<System.Guid, object>();
        public static object Get(System.Guid id) { object b; return Store.TryGetValue(id, out b) ? b : null; }
    }
}
"@
}
[Veeam.Backup.Core.CBackup]::Store[(gid "bentra")] = [pscustomobject]@{ Id = (gid "bentra"); RepositoryId = (gid "r1"); IsImported = $true; IsExported = $false }
function Get-VBRUnstructuredBackupRestorePoint($Backup) {
    $pt = { param($srv, $t) [pscustomobject]@{ Id = [guid]::NewGuid(); ServerName = $srv; BackupId = $Backup.Id; CreationTime = [datetime]$t; IsComplete = $true } }
    if ($Backup.Id -eq (gid "bnas")) { & $pt "\\fs01\projects" "2026-10-26 19:00"; & $pt "\\fs01\projects" "2026-10-27 19:00"; & $pt "\\fs01\home" "2026-10-27 19:05" }
    if ($Backup.Id -eq (gid "bentra")) { & $pt "corp.onmicrosoft.com" "2026-07-31 05:56" }
}
function Get-VBREntraIDLogsBackupJob { New-Obj @{ Id = (gid "e2"); Name = "EntraID-AuditLogs"; JobEnabled = $true; ShortTermBackupRepository = $global:R1
    ShortTermRetentionPeriod = 28; ShortTermRetentionType = "Daily"; StorageOptions = [pscustomobject]@{ EncryptionEnabled = $false }
    BackupObject = [pscustomobject]@{ Tenant = [pscustomobject]@{ Name = "corp.onmicrosoft.com" } } } }
function Get-VBRNASBackupCopyJob {
    New-Obj @{ Id = (gid "n4"); Name = "NAS-Shares-Copy"; JobEnabled = $true; LinkedJobIds = @([guid](gid "n1"))   # as on v13: the source job's ID only
        TargetRepositoryId = $global:R4.Id; JobType = "NasBackupCopy"   # as on v13: the ID only
        # As on v13: the retention is in NasBackupRetentionPolicy, BackupStorageOptions keeps an unused 7-day default
        Options = [pscustomobject]@{
            NasBackupRetentionPolicy = [pscustomobject]@{ UseSpecificRetentionPolicy = $false; ShortTermRetention = 28; ShortTermRetentionUnit = "Day" }
            BackupStorageOptions = [pscustomobject]@{ RetentionType = "Days"; RetainCycles = 7; RetainDaysToKeep = 7; StorageEncryptionEnabled = $false } } }
}
# A CDP proxy, a CDP policy (sql01 on esx01 -> esx02) and the configuration backup
function Get-VBRCDPProxy { New-Obj @{ Id = (gid "cdp1"); Name = "vbrpx02.corp.local"; ServerId = (gid "px2"); CachePath = "/var/lib/veeam/veeam-cdp"; CacheSize = 100; CacheSizeUnit = "GB"; IsEnabled = $true; Description = "" } }
function Get-VBRCDPPolicy {
    New-Obj @{ Id = (gid "cdpp1"); Name = "CDP-SQL"; IsEnabled = $true; Entity = [pscustomobject]@{ Name = "app-sql01"; Host = $H.esx1 }
        Server = $H.esx2; MetadataRepository = $global:R1 }
}
function Get-VBRvCDReplicaJob { }
# Application plug-in jobs: one VBR manages (Microsoft SQL Server availability group) with its per-server job, one the
# SAP backint plug-in manages; its newest session is Idle (the console: status Idle, no last result)
function Get-VBRApplicationBackupJob {
    New-Obj @{ Id = (gid "app1"); Name = "SQL-AG-Plugin"; ApplicationType = "MSSQL"; BackupObject = "AG01"; BackupRepository = $global:R1
        RetentionPolicy = 7; ScheduleEnabled = $true }
}
function Get-VBRPluginJob {
    New-Obj @{ Id = (gid "plug1"); Name = "sap01 SAP backint backup (Repo01-ReFS)"; PluginType = "SAP"; Type = "Backup"
        LastRun = [datetime]"2026-10-27 20:15"; LastResult = "Success"; LastState = "Stopped"; TargetRepositoryId = (gid "r1"); IsEnabled = $true }
    # The per-server job VBR creates for the SQL-AG-Plugin policy: no retention or encryption of its own (n/a, policyChild)
    New-Obj @{ Id = (gid "plugchild"); Name = "SQL-AG-Plugin\sqlnode01 Microsoft SQL backup (Repo01-ReFS)"; PluginType = "MSSQLPlugin"; Type = "Backup"
        LastRun = [datetime]"2026-10-27 21:00"; LastResult = "Success"; LastState = "Stopped"; TargetRepositoryId = (gid "r1"); IsEnabled = $true }
}
function Get-VBRApplicationBackupJobSession {
    [pscustomobject]@{ JobId = (gid "app1"); CreationTime = [datetime]"2026-10-27 21:10"; Result = "None"; State = "Idle" }
    [pscustomobject]@{ JobId = (gid "app1"); CreationTime = [datetime]"2026-10-27 21:00"; Result = "Success"; State = "Stopped" }
}
function Get-VBRConfigurationBackupJob { New-Obj @{ Name = "Backup Configuration Job"; Enabled = $true; Repository = $global:R1; EncryptionOptions = $true; RestorePointsToKeep = 10; LastResult = "Success" } }
# Backups and restore points (one backup file per restore point), matching sample_raw.json "backupFiles".
# app-sql01 has a point from an older chain (another object in VBR, same VM name: its own row)
function rpoint($name, $time, $gb, $obj = $name) {
    # The restore point is 2 minutes after its backup file was created (as in VBR)
    New-Obj @{ Id = [guid]::NewGuid(); Name = $name; ObjectId = (gid "obj-$obj"); CreationTime = ([datetime]$time).AddMinutes(2) } @{ GetStorage = [scriptblock]::Create("[pscustomobject]@{ Id = [guid]::NewGuid(); CreationTime = [datetime]'$time'; Stats = [pscustomobject]@{ BackupSize = [int64]$gb * 1GB } }") }
}
$global:RPs = @{
    "j1" = @((rpoint "app-sql01" "2026-10-20 22:00" 5 "app-sql01-old"), (rpoint "app-sql01" "2026-10-25 22:00" 120), (rpoint "app-sql01" "2026-10-26 22:00" 8), (rpoint "app-sql01" "2026-10-27 22:00" 8), (rpoint "app-web01" "2026-10-25 22:00" 40), (rpoint "app-web01" "2026-10-26 22:00" 3), (rpoint "app-web01" "2026-10-27 22:00" 3))
    "j2" = @((rpoint "dev01" "2026-10-26 23:00" 30), (rpoint "dev01" "2026-10-27 23:00" 2))
}
# Plug-in platform backup (j4): per-VM child backups and their backup files, read with internal methods
# GetObjectOibsAll() gives the child's first restore point: its time (an hour before its file's, as VBR can keep it) is
# the console's creation time, and it is corrupted, so its file (StorageId) is not counted: web01 shows 2, as in Python
$global:AhvChild = New-Obj @{ Id = (gid "bj4c"); Name = "web01 Backup"; JobId = (gid "j4"); JobType = "VmbApiPolicyTempJob" } @{
    GetObjectOibsAll = { @([pscustomobject]@{ Id = (gid "ahvoib1"); CreationTime = [datetime]"2026-10-25 00:00"; IsCorrupted = $true; StorageId = (gid "ahvf1") }) } }
# Backup files of application plug-in and transaction log backups (one file per restore point)
function pfile($time, $gb) { [pscustomobject]@{ Id = [guid]::NewGuid(); CreationTime = [datetime]$time; Stats = [pscustomobject]@{ BackupSize = [int64]$gb * 1GB } } }
$global:SapPlugFiles = @((pfile "2026-10-26 20:15" 30), (pfile "2026-10-27 20:15" 2))
# The core jobs behind plug-in backups (GetJob()): their BackupStorageOptions hold retention and encryption. A job VBR
# manages is the parent of the job its backup names.
$global:AppParentJob = New-Obj @{ Id = (gid "app1"); Name = "SQL-AG-Plugin"
    BackupStorageOptions = [pscustomobject]@{ RetentionType = "Days"; RetainDaysToKeep = 7; RetainCycles = 14; StorageEncryptionEnabled = $false } }
$global:AppChildJob = New-Obj @{ Id = (gid "appchild"); Name = "SQL-AG-Plugin - sqlnode01" } @{ GetParentJob = { $global:AppParentJob } }
$global:SapPlugJob = New-Obj @{ Id = (gid "plug1"); Name = "sap01 SAP backint backup (Repo01-ReFS)"
    BackupStorageOptions = [pscustomobject]@{ RetentionType = "Cycles"; RetainDaysToKeep = 7; RetainCycles = 14; StorageEncryptionEnabled = $false } }
$global:SqlPlugFiles = @((pfile "2026-10-25 21:00" 12), (pfile "2026-10-26 21:00" 1), (pfile "2026-10-27 21:00" 1))
# One log restore point per database and log backup: 2 databases x 3 log backups, one corrupted (not counted)
# The newest log point is later than the newest log file was created (a file takes a day of log backups)
$global:SqlLogOibs = @(foreach ($db in "db1", "db2") { foreach ($i in 1..3) { [pscustomobject]@{ Id = [guid]::NewGuid(); GuestDatabaseId = (gid $db)
    IsCorrupted = ($db -eq "db2" -and $i -eq 3); CreationTime = ([datetime]"2026-10-27 23:30").AddMinutes(15 * $i) } } })
$global:SqlLogFiles = @((pfile "2026-10-27 22:30" 1), (pfile "2026-10-27 23:00" 1), (pfile "2026-10-27 23:30" 1))
# Agent backup of Agent-Windows: Name is the IP address the computer was added as, DisplayName its host name
function agentpoint($time, $gb, $corrupted = $false) {
    $p = rpoint "192.0.2.51" $time $gb "win-app01"
    $p | Add-Member IsCorrupted $corrupted
    $p | Add-Member DisplayName "win-app01"; $p | Add-Member InsideDir "11111111-2222-4333-8444-555555555555 (4c4c4544-0042-3110-8030-b4c04f4d3132_66666666-7777-4888-9999-aaaaaaaaaaaa)"
    $p
}
# The newest point is corrupted: not counted, as in the console, but its time and file are
$global:RPs["a1"] = @((agentpoint "2026-10-26 20:00" 60), (agentpoint "2026-10-27 20:00" 4), (agentpoint "2026-10-28 20:00" 1 $true))
$global:RPs["bimp"] = @((rpoint "legacy01" "2026-03-02 22:00" 25), (rpoint "legacy01" "2026-03-03 22:00" 2))
# Agent-Unix (a Solaris agent east of the backup server): its files carry the agent's time zone, 3 hours after their
# restore points; the creation time is the oldest restore point's, 2026-10-26 01:02
$global:RPs["a3"] = @("2026-10-26 01:00", "2026-10-27 01:00" | ForEach-Object {
    $p = rpoint "sol01" ([datetime]$_).AddHours(3).ToString("yyyy-MM-dd HH:mm") 6; $p.CreationTime = ([datetime]$_).AddMinutes(2); $p })
# A backup exported from a restore point (IsExported): the console's Exported type
$global:RPs["bexp"] = @((rpoint "app01" "2026-10-08 22:10" 18))
function ahvfile($time, $gb) { [pscustomobject]@{ Id = [guid]::NewGuid(); BackupId = (gid "bj4c"); CreationTime = [datetime]$time; Stats = [pscustomobject]@{ BackupSize = [int64]$gb * 1GB } } }
$global:AhvFiles = @(((ahvfile "2026-10-25 01:00" 20) | ForEach-Object { $_.Id = (gid "ahvf1"); $_ }), (ahvfile "2026-10-26 01:00" 1), (ahvfile "2026-10-27 01:00" 1))
# j1 also has a per-machine child backup that returns the same restore points (counted once); an old
# backup without a job in the report fails and is not reported. Like VBR, Get-VBRRestorePoint refuses
# plug-in platform backups
function Get-VBRBackup {
    New-Obj @{ Id = (gid "bj1"); JobId = (gid "j1"); Name = "VMware-Prod-Daily"; JobType = "Backup"; Platform = "EVmware"; RepositoryId = (gid "sobr"); CreationTime = [datetime]"2026-06-01 22:00" }
    New-Obj @{ Id = (gid "bj2"); JobId = (gid "j2"); Name = "VMware-Dev"; JobType = "Backup"; Platform = "EVmware"; RepositoryId = (gid "r1"); CreationTime = [datetime]"2026-07-01 23:00" }
    New-Obj @{ Id = (gid "bj1c"); JobId = (gid "j1"); Name = "VMware-Prod-Daily (child)"; JobType = "Backup"; Platform = "EVmware"; RepositoryId = (gid "sobr") }
    New-Obj @{ Id = (gid "bj4"); JobId = (gid "j4"); Name = "AHV-Daily"; JobType = "VmbApiPolicyTempJob"; Platform = "ECustomPlatform"
        PlatformId = [guid]"799a5a3e-ae1e-4eaf-86eb-8a9acc2670e2"; RepositoryId = (gid "r1"); CreationTime = [datetime]"2026-08-01 01:00" } @{
        FindChildBackups = { @($global:AhvChild) }; GetAllChildrenStorages = { $global:AhvFiles } }
    $global:AhvChild
    New-Obj @{ Id = (gid "bold"); JobId = (gid "oldjob"); Name = "Old-Backup"; JobType = "Backup"; Platform = "EVmware"; RepositoryId = (gid "r1"); CreationTime = [datetime]"2025-01-15 22:00" }
    # Application plug-in backup of SQL-AG-Plugin (its JobId is the plug-in's own job, not the VBR job), a SQL Server
    # transaction log backup of VMware-Prod-Daily, and a backup imported from another backup server
    New-Obj @{ Id = (gid "bplug"); JobId = (gid "appchild"); Name = "SQL-AG-Plugin\sqlnode01 Microsoft SQL backup (Repo01-ReFS)"; JobType = "MSSQLPluginBackup"
        Platform = "ECustomPlatform"; PlatformId = [guid]"0151f286-a73f-4158-9e14-b64716033a46"; TypeToString = "Microsoft SQL Server Backup"
        RepositoryId = (gid "r1"); CreationTime = [datetime]"2026-10-25 21:00" } @{ GetAllChildrenStorages = { $global:SqlPlugFiles }; GetJob = { $global:AppChildJob }
        # The oib's CreationTime is in UTC with Kind Unspecified: 21:10 local time on any machine
        GetObjectOibsAll = { @([pscustomobject]@{ Name = "SQL-AG-Plugin - SQLNODE01"
            CreationTime = [datetime]::SpecifyKind(([datetime]"2026-10-27 21:10").ToUniversalTime(), [DateTimeKind]::Unspecified) }) } }
    # A backup of the job the SAP backint plug-in manages: its job keeps restore points, not days
    New-Obj @{ Id = (gid "bsap"); JobId = (gid "plug1"); Name = "sap01 SAP backint backup (Repo01-ReFS)"; JobType = "SapHanaBackintBackup"
        Platform = "ECustomPlatform"; PlatformId = [guid]"dc839fc9-92ea-444d-9553-fe2bf52da678"; TypeToString = "SAP Backup"
        RepositoryId = (gid "r1"); CreationTime = [datetime]"2026-10-26 20:15" } @{ GetAllChildrenStorages = { $global:SapPlugFiles }; GetJob = { $global:SapPlugJob } }
    New-Obj @{ Id = (gid "blog"); JobId = (gid "logjob"); Name = "VMware-Prod-Daily SQL Server Transaction Log Backup"; JobType = "SqlLogBackup"
        Platform = "EVmware"; TypeToString = "VMware SQL Log Backup"; RepositoryId = (gid "sobr") } @{ GetAllChildrenStorages = { $global:SqlLogFiles }
        GetDbSqlOibs = { $global:SqlLogOibs } }
    New-Obj @{ Id = (gid "bagent"); JobId = (gid "a1"); Name = "Agent-Windows"; JobType = "EpAgentBackup"; Platform = "EEndPoint"
        TypeToString = "Windows Agent Backup"; RepositoryId = (gid "r1"); CreationTime = [datetime]"2026-10-26 20:00" }
    New-Obj @{ Id = (gid "bunix"); JobId = (gid "a3"); Name = "Agent-Unix"; JobType = "EpAgentPolicy"; Platform = "ESolarisPhysical"
        TypeToString = "Unix Agent Policy"; RepositoryId = (gid "r1"); CreationTime = [datetime]"2026-10-26 04:00" }
    # A PostgreSQL log backup of VMware-Dev without any log point: not shown, as in the console
    New-Obj @{ Id = (gid "bpglog"); JobId = (gid "pglogjob"); Name = "VMware-Dev PostgreSQL Log Backup"; JobType = "PostgreSqlLogBackup"
        Platform = "EVmware"; TypeToString = "VMware PostgreSQL Log Backup"; RepositoryId = (gid "r1") } @{ GetAllChildrenStorages = { @(pfile "2026-10-27 23:00" 0) }
        GetDbPostgreSqlOibs = { @() } }
    # A plug-in backup whose job was deleted (no job id): the console's Disk (Orphaned)
    New-Obj @{ Id = (gid "borphan"); JobId = [guid]::Empty; Name = "Old-SQL-Job\sqlnode02 Microsoft SQL backup (Repo01-ReFS)"; JobType = "MSSQLPluginBackup"
        Platform = "ECustomPlatform"; PlatformId = [guid]"0151f286-a73f-4158-9e14-b64716033a46"; TypeToString = "Microsoft SQL Server Backup"
        RepositoryId = (gid "r1"); CreationTime = [datetime]"2026-09-14 22:00" } @{ GetAllChildrenStorages = { @(pfile "2026-09-14 22:00" 2) } }
    New-Obj @{ Id = (gid "bimp"); JobId = [guid]::Empty; Name = "Legacy-VMs"; JobType = "PerVmParentBackup"; Platform = "EVmware"; IsImported = $true
        RepositoryId = (gid "r1"); CreationTime = [datetime]"2026-03-02 22:00" }
    New-Obj @{ Id = (gid "bexp"); JobId = [guid]::Empty; Name = "VMware-Prod-Daily_clone1"; JobType = "PerVmParentBackup"; Platform = "EVmware"
        IsImported = $false; IsExported = $true; RepositoryId = (gid "r1"); CreationTime = [datetime]"2026-10-08 22:10" }
}
function Get-VBRRestorePoint($Backup) {
    if ("$($Backup.JobType)" -eq "VmbApiPolicyTempJob" -or $Backup.Id -eq (gid "bj4c") -or $Backup.Id -eq (gid "bold")) {
        throw "Cannot get restore points from backup $($Backup.Name), because it is encrypted or created by an enterprise application plug-in."
    }
    if ($Backup.Id -eq (gid "bimp")) { return $global:RPs["bimp"] }
    if ($Backup.Id -eq (gid "bexp")) { return $global:RPs["bexp"] }
    $k = @($global:RPs.Keys | Where-Object { (gid $_) -eq $Backup.JobId })[0]
    if ($k) { $global:RPs[$k] }
}
# Mock Enterprise Manager registration info
if (-not ("Veeam.Backup.Core.SBackupOptions" -as [type])) {
    Add-Type -TypeDefinition @"
namespace Veeam.Backup.Core {
  public class EmInfo { public string ServerName; public string URL; public bool IsConnected; public bool SkipLicensePush; }
  public static class SBackupOptions {
    public static EmInfo GetEnterpriseServerInfo() { return new EmInfo { ServerName = "em01.corp.local", URL = "https://em01.corp.local:9443", IsConnected = true }; }
  }
}
"@
}
# Mock vCenter inventory (Hosts and Clusters view)
function Find-VBRViEntity($Server, [switch]$HostsAndClusters) {
    # Two clusters: the report groups the hosts by cluster
    $p = "vcsa01.corp.local\DC01\Prod-Cluster"; $q = "vcsa01.corp.local\DC01\DR-Cluster"
    [pscustomobject]@{ Name = "Prod-Cluster";     Type = "Cluster"; Path = $p }
    [pscustomobject]@{ Name = "DR-Cluster";       Type = "Cluster"; Path = $q }
    [pscustomobject]@{ Name = "esx01.corp.local"; Type = "Host"; Path = "$p\esx01.corp.local" }
    [pscustomobject]@{ Name = "esx02.corp.local"; Type = "Host"; Path = "$q\esx02.corp.local" }
    # Its first label is "vbr01" too: must not place the backup server (exact names win over short names)
    [pscustomobject]@{ Name = "VBR01.WIN.Demo";   Type = "Vm";   Path = "$q\esx02.corp.local\VBR01.WIN.Demo" }
    [pscustomobject]@{ Name = "vbr01";            Type = "Vm";   Path = "$p\esx01.corp.local\vbr01" }
    # Id is "<vCenter id>_<vm-id>"; UsedSize includes the swap file of a running VM
    [pscustomobject]@{ Name = "app-sql01"; Type = "Vm"; Path = "$p\esx01.corp.local\app-sql01"; Id = "vc1_vm-101"
        UsedSize = [long](130 * 1GB); MemoryInMB = 8192; PowerState = "PoweredOn" }
    [pscustomobject]@{ Name = "em01";             Type = "Vm";   Path = "$p\esx01.corp.local\em01" }
    [pscustomobject]@{ Name = "vbrpx01";          Type = "Vm";   Path = "$p\esx01.corp.local\vbrpx01" }
    [pscustomobject]@{ Name = "vbrpx02.corp.local"; Type = "Vm"; Path = "$q\esx02.corp.local\vbrpx02.corp.local" }
    [pscustomobject]@{ Name = "lhr01";            Type = "Vm";   Path = "$q\esx02.corp.local\lhr01" }
    [pscustomobject]@{ Name = "app-sql01";        Type = "Vm";   Path = "$q\esx02.corp.local\app-sql01" }
}
function Find-VBRHvEntity($Server) { }

# Proxmox VE REST API (Get-VBRTopology.ps1 -PveCredential): the same cluster as sample_raw.json "pve". The password
# "bad" is rejected; an API token (user name with "!") is sent as an Authorization header
function Invoke-RestMethod {
    param([string]$Uri, [string]$Method = "Get", $Body, $Headers, $WebSession, [int]$TimeoutSec, [switch]$SkipCertificateCheck)
    if ($Uri -notmatch '^https://([^/:]+):8006/api2/json(/[^?]*)(\?.*)?$') { throw "Mock Invoke-RestMethod: unexpected URI $Uri" }
    $pveHost = $Matches[1]; $path = $Matches[2]; $query = "$($Matches[3])"
    if ($path -eq "/access/ticket") {
        if ($Body.password -eq "bad") { throw "The remote server returned an error: (401) authentication failure." }
        return [pscustomobject]@{ data = [pscustomobject]@{ ticket = "PVE:mock@pve:0000::ticket"; username = $Body.username } }
    }
    $ok = ($Headers -and "$($Headers.Authorization)" -match '^PVEAPIToken=' -and "$($Headers.Authorization)" -notmatch '=bad$') -or
          ($WebSession -and "$($WebSession.Cookies.GetCookieHeader([uri]$Uri))" -match 'PVEAuthCookie=PVE:mock@pve')
    if (-not $ok) { throw "The remote server returned an error: (401) No ticket." }
    # pve11: a second cluster (pveclu02) with a VM of the same name as one in pveclu01
    if ($pveHost -like "pve11*") {
        $data = switch -Regex ($path) {
            '^/version$' { [pscustomobject]@{ version = "9.1.2"; release = "9.1" } }
            '^/nodes/pve11/version$' { [pscustomobject]@{ version = "9.1.2" } }
            '^/cluster/status$' { @([pscustomobject]@{ type = "cluster"; name = "pveclu02"; nodes = 1; quorate = 1 },
                                    [pscustomobject]@{ type = "node"; name = "pve11"; ip = "10.0.0.41"; nodeid = 1; online = 1 }) }
            '^/cluster/resources$' { @([pscustomobject]@{ vmid = 201; name = "pve-vm01"; node = "pve11"; type = "qemu"; status = "running"; maxdisk = 21474836480; template = 0 }) }
            default { throw "The remote server returned an error: (501) Not Implemented." }
        }
        return [pscustomobject]@{ data = $data }
    }
    $data = switch -Regex ($path) {
        '^/nodes/pve01/version$' { [pscustomobject]@{ version = "8.4.1" } }
        '^/nodes/pve02/version$' { [pscustomobject]@{ version = "8.4.0" } }
        '^/version$' { [pscustomobject]@{ version = "8.4.1"; release = "8.4" } }
        '^/cluster/status$' { @([pscustomobject]@{ type = "cluster"; name = "pveclu01"; nodes = 2; quorate = 1 },
                              [pscustomobject]@{ type = "node"; name = "pve01"; ip = "10.0.0.31"; nodeid = 1; online = 1 },
                              [pscustomobject]@{ type = "node"; name = "pve02"; ip = "10.0.0.32"; nodeid = 2; online = 1 }) }
        '^/cluster/resources$' { if ($query -match 'type=vm') {
            @([pscustomobject]@{ vmid = 101; name = "pve-vm01"; node = "pve01"; type = "qemu"; status = "running"; maxdisk = 34359738368; template = 0 },
              [pscustomobject]@{ vmid = 102; name = "pve-worker01"; node = "pve02"; type = "qemu"; status = "stopped"; maxdisk = 107374182400; template = 0 }) } }
        default { throw "The remote server returned an error: (501) Not Implemented." }
    }
    return [pscustomobject]@{ data = $data }
}
