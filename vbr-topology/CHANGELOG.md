# Changelog: vbr-topology

## Known limitations

Current as of v1.14.3 (checked on VBR v13.1, REST API 1.3-rev2, and VBR v13.2, REST API 1.3-rev3).

**Testing**

- Tested on VBR v13.1 in two labs (vCenter 8.0.3, ESXi 7.0.3 and 8.0.3, one Hyper-V cluster), on VBR v13.2,
  and against the offline mocks. Results were compared with the VBR console.
- The PowerShell collector was run in the PowerShell 7 that the VBR v13 console opens. It keeps to Windows
  PowerShell 5.1 syntax (Windows PowerShell 5.1 parses it without errors), but on VBR v13 it cannot run in 5.1:
  the VBR v13.2 Veeam module requires PowerShell 7.6.
- CDP policies, Cloud Director replication jobs and storage copy jobs were not in the labs; what
  PowerShell reads for CDP policies and Cloud Director replication jobs has only been tested against the
  mocks.
- The plug-in platform IDs (Nutanix AHV, Proxmox VE, HPE Morpheus VME) were taken from one lab; other
  plug-in versions may use other IDs.
- Job retention and encryption in PowerShell: the property names were checked in the lab for `Get-VBRJob`,
  agent, backup copy, file share, file backup copy and Entra ID jobs. Other job kinds try several names,
  tested against the mocks only; a name that does not match leaves the value empty.

**Both collectors**

- The proxies (workers) of plug-in platforms: PowerShell does not show them, it does not expose them
  (`GetChilds()` / `GetSubHosts()` return nothing). Python shows them from `/proxies/states` (name, host, state;
  types `PVE`, `HpeVme`, `NutanixAHV`), which lists them although `/proxies` does not (VBR v13.1 and v13.2), but
  without data-flow links: no job or backup in the REST API names its worker.
- Storage copy jobs (HPE StoreOnce Catalyst Copy, Dell Data Domain Managed File Replication) are not listed.
- Application plug-in jobs (Microsoft SQL Server, Oracle RMAN, SAP HANA, MongoDB, SAP backint): Python lists them
  only with REST 1.3-rev3 (VBR v13.2), from `/jobs/states`: name, type, state, last run, repository, and as objects
  the servers named in their backups; no retention or encryption. It lists the policies VBR manages and the jobs the
  plug-in manages, not a policy's per-server child jobs, which PowerShell lists too. With older REST versions
  Python shows only their backups.
- Transaction log backups show no restore point count in Python. PowerShell counts them as the console does (one per
  database and log backup); this was checked for SQL Server only, PostgreSQL and Oracle use the methods of the same
  name (`GetDbPostgreSqlOibs()` / `GetDbOracleOibs()`) untested.
- Only application plug-in backups are marked as orphaned (they have no job id once their job is deleted). Other
  orphaned backups (the console's Disk (Orphaned) and Object Storage (Orphaned)) are listed with the others: no
  property tells them apart from other backups without a job. Python also lists imported and exported backups with
  the others (its report shows the Imported and Exported headings as "n/a" with a note), and would mark an imported
  plug-in backup as orphaned. PowerShell marks exported image-level backups (`IsExported`) but not exported file share
  backups, which it does not list.
- Backup copies from an Application Backup Repository report a size on disk of 0.
- Without PowerCLI or `--vcenter-user`, components are matched to hosts by VM name only. Proxies
  registered by IP, and VMs whose name differs from their hostname, show as "Physical / unknown host".
- As in the VBR console, a job shows no last result without a last run time, except a policy-type backup copy job
  (immediate copy) that has not run as itself, such as a disabled one: the console can show its last session's result
  without a time (seen on one VBR; on another the console showed the time). Python follows the job state in
  `/jobs/states`, which matched the console on both. PowerShell shows its last session's time (`FindLastSession()`),
  as the console did on the second VBR: no session property tells the two cases apart. Agent policies the agent manages itself show N/A. REST lists such a
  job's sessions only under its worker jobs (`<job>\<source> (Incremental)`), not its own session.
- The web console of VBR v13 shows some things differently from the Windows console, which both collectors follow: a
  job without a last run time can show a result ("— / Success"); some type and platform names differ (`SAP HANA
  Backup` for `SAP Backup`, `SAP HANA Linux` and `Microsoft SQL` for `HANA Linux` and `Microsoft SQL Server on
  Windows`); an application plug-in backup without backup files is listed (creation time 1/1/01); agent policies show
  "—" instead of N/A; the general-purpose proxy on the backup server is named "Backup Proxy". Last Run is relative in
  both consoles ("7 days ago").
- VMware VM sizes can be 0.1 GB above the console's job wizard (25.1 GB against 25.0 GB for a VM with 25 GB
  of disks). Both collectors start from the used space of all the VM's files minus its swap file (PowerShell:
  `UsedSize`, Python: the REST `size`, which has one decimal); the wizard seems to count the disks alone or to
  round down, and the lab data could not tell which.
- Replicas, CDP policies, SureBackup and tape jobs show no encryption. GFS retention of backup copy and agent
  jobs in PowerShell (`GFSOptions`) was checked in the lab with GFS off only.
- A file backup copy job without its own encryption settings uses the source job's, but both collectors show
  the copy job's own flag.
- Application plug-in backups show one restore point count per backup: its number of backup files, as the backup's
  Properties count them under Files. The per-database or per-instance counts the Properties window lists (for
  example `DemoDB_Full`, `DemoDB_Diff`, `DemoDB_Log`) are in the plug-in's own metadata, which neither PowerShell nor
  REST exposes.

**PowerShell**

- Whether a proxy's Veeam components are out of date is not shown (Components: "Not readable with PowerShell"):
  no `Get-*` cmdlet or property returns it (checked on VBR v13.1). Python reads it from the REST API. Whether
  Hyper-V off-host proxies have `IsDisabled` was not checked in a lab.
- The last backup of a plug-in platform object (Nutanix AHV, Proxmox VE, HPE Morpheus VME) is its newest backup file,
  a few minutes after the console's time (the restore point's): `GetObjectOibsAll()` gives only the first restore
  point of each VM.
- Application plug-in backups: no property holds the server's OS. An Oracle RMAN backup shows `RMAN Windows` when its
  repository folder says so (`VeeamPluginUser_WinRman_...`, by analogy with the `LinRman` seen in the lab), else
  `RMAN Linux`. The other platforms are fixed: Microsoft SQL Server runs on Windows, SAP HANA on Linux.
- Some data comes from .NET methods and internal classes that Veeam does not support (see the
  [PowerShell FAQ](https://forums.veeam.com/viewtopic.php?f=26&t=89480) on the R&D Forums):
  `SBackupOptions.GetEnterpriseServerInfo()` (Enterprise Manager), `GetHost()` (proxy and repository hosts),
  `GetContainer()` (repository capacity and free space), `GetActualGateways()` (gateways),
  `GetTargetRepository()` and `GetProxy()` (job targets and proxies), `GetPhysicalHost()` (plug-in platform
  type), `Info.Info` (vCenter / ESXi versions), `GetStorage()` (size of a restore point's backup file),
  `FindChildBackups()` / `GetAllChildrenStorages()` / `GetObjectOibsAll()` (restore points, corrupted points and
  creation time of plug-in platform backups), `GetJob()` /
  `GetParentJob()` (retention of application plug-in jobs), `[Veeam.Backup.Core.CBackup]::Get()` (repository and state
  of file share, object storage and Entra ID log backups) and
  `FindLastSession()` (a job's last run and result). Each call is wrapped, so a change in a VBR update
  leaves that detail empty instead of stopping the scan.
- A PowerShell window that is already connected to a VBR server keeps that session: `-Server` is ignored.
  Open a new window to scan another server.
- The Backups table has no storage-snapshot backups (`Get-VBRBackup` does not return them). File share, object
  storage and Entra ID log backups come from `Get-VBRUnstructuredBackup` and show no size (neither it nor the core
  backup gives one).
- Cloud Director backups show VM names with a suffix (`DC-01-ZDsW`) and count each VM's restore points
  from the vApp's, so they can differ from the console.
- A backup's creation time is its oldest backup file (for Unix agent backups, which write their files in the agent's
  time zone, and plug-in platform backups the oldest restore point, as the console), as `CreationTime` can be the date of a VBR upgrade; for a copied or imported backup the console shows a
  later date.
- No last run (and so no last result) for Entra ID tenant backups: VBR v13.1 has no Entra ID session cmdlet.
- Entra ID tenant backup jobs have no enabled / disabled state (only `EnableSchedule`), so they always show
  as enabled.
- Repositories without a host of their own (object storage, dedup appliances) are placed on their gateway
  server (often the VBR server).
- The objects of plug-in platform jobs (Nutanix AHV, Proxmox VE, HPE Morpheus VME) show no size:
  `Get-VBRJobObject` gives a size of 0. Python shows their size.
- The VMs of Hyper-V replication jobs show no size: `Get-VBRJobObject` gives 0 and `Find-VBRHvEntity` reports
  `UsedSize` and `ProvisionedSize` of 0, while the console shows their disk size. The VMs of Hyper-V backup
  jobs show the size stored in the job (`ApproxSize`), which is not updated when the VM grows.
- VMware containers in a job (clusters, folders, resource pools) show `ApproxSizeString`, the size when they were
  added to the job, which VBR does not update. Their VMs' sizes are read again from the inventory.
- Without Proxmox VE credentials: Proxmox VE replica jobs list their VMs as `<id>:<VM ID>` (for example
  `a1b2c3d4-...:102`), Proxmox VE nodes are separate cards, not grouped into the clusters the console shows (Managed
  Servers > Proxmox VE > Clusters), and a job whose source is a cluster name gets inferred links from every node of
  the platform. Neither PowerShell nor the VBR REST API gives these; the Proxmox VE API does (see `-PveCredential` /
  `--pve-user`).
- With Proxmox VE credentials: VMs without the QEMU guest agent show no IP; which worker a job uses is still unknown;
  a VM that has moved to another node since its last backup links from its current node. Nutanix AHV and HPE Morpheus
  VME are not read from their own APIs. Python reads only the clusters of the workers' hosts (the VBR REST API lists
  no other Proxmox VE hosts): give the others with `--pve`.
- Plug-in platform jobs (Nutanix AHV, Proxmox VE, HPE Morpheus VME): PowerShell reads their retention and GFS
  from `Get-VBRJob`. The Windows console opens these jobs' settings in the VBR web UI (Properties goes there); the
  values have not been compared with it yet. Their objects and last result were checked there (Proxmox VE, VBR v13.2).
- A plug-in host whose platform ID the report does not know shows as "Plug-in platform". `Get-VBRServer` can
  return such hosts although the console lists them under no platform (for example after a plug-in was
  removed).

**Python (REST API)**

- Not in the REST API, so not in the report: tape servers, libraries and jobs; SureBackup virtual labs and
  SureBackup jobs with a virtual lab (only content scans); Cloud Connect service providers; Cloud Director
  replication jobs; CDP proxies and policies; the backups inside an Application Backup Repository and Unix agent
  backups (Backups table). Up to REST 1.3-rev2 also Hyper-V replication and Unix (Solaris, AIX) agent jobs.
- REST 1.3-rev3 (VBR v13.2) lists Hyper-V replication jobs in `/jobs/states` only, with type `Unknown`, and `/jobs`
  fails on them (HTTP 500 "Type 0 doesn't exist"): Python shows their name, state, last run and repository, with the
  type and settings as "n/a". `/replicas` lists their replicas, which the report does not show yet.
- No plug-in platform hosts and no ESXi versions (the vCenter REST API has none either).
- Plug-in platform jobs (Nutanix AHV, Proxmox VE, HPE Morpheus VME) are not in `/jobs` (HTTP 400 "Specify job of
  supported platform type" with REST 1.3-rev3). Python finds them in `/backups` with their repository, VMs, restore
  points and last run, but without sources, retention, encryption or data-flow links; their state comes from
  `/jobs/states` with REST 1.3-rev3 (Proxmox VE and HPE Morpheus VME there, not Nutanix AHV in the lab). Their objects are the VMs backed up within a day of the job's
  newest backup, so a VM that has failed in every run for more than a day is missing.
- On VBR v13 the inventory does not return VMs per host: without `--vcenter-user`, components are usually
  not placed on ESXi hosts. A vCenter whose login is rejected shows no ESXi hosts (`managedServers` lists
  only the vCenter, even with `includeNestedHosts`).
- Enterprise Manager is shown only when given with `--em` (or installed on the VBR host): the REST API does
  not expose the EM registration.
- Application Backup Repositories: REST 1.3-rev3 gives their name and host
  (`/backupInfrastructure/applicationBackupRepositories`), older versions only their server's role (shown by the
  server's name). Neither gives a path or retention. A backup copy from an ABR names its virtual repository
  (`AbrVirtual`, another ID); with one ABR in the report Python links the copy to it. With several ABRs the copy has
  no source link. On the VBR v13.2 lab the ABR copy job returned no source at all.
- Entra ID tenant backups show no restore point count (REST returns none).
- A failover cluster agent job may not be readable: on one VBR (v13.1, and v13.2 with REST 1.3-rev2 and rev3),
  `/jobs` returned HTTP 500 for it ("not part of 'Clusters' hierarchy"). Python then reads the jobs one at a time,
  shows that one from `/jobs/states` (settings "n/a") with a warning, and marks no proxy or repository as not used.
- MongoDB plug-in backups are not in `/backups`, so they are missing from the Backups table.
- Application plug-in backups: no field holds the server's OS, so Oracle RMAN backups always show `RMAN Linux`.
- Application plug-in backups show the newest backup file as their creation time; the console shows the last metadata
  update, which can be later (by a few minutes to hours for a backup that keeps running).
- The objects of plug-in platform jobs show no location: `/api/v1/backupObjects` has no host.
- Repositories without a host of their own (object storage, dedup appliances) show as "Unknown / physical".
- REST 1.3-rev3 (VBR 13.2) also adds Red Hat OpenStack, Virtuozzo and other platforms, storage copy jobs and
  snapshots, and replica restore point counts and sizes, which this version does not use yet. It still has no
  imported or exported flag for backups, no `immutableUntil` for backup files (the field is documented but was not returned in the
  lab), and no Enterprise Manager registration.
- The last backup of an HPE Morpheus VME (plug-in platform) object can be hours off in an imported backup: REST
  gives some restore points a time that differs from the console's by 9 hours (seen on one imported backup).
- Corrupted restore points are left out of the counts with REST 1.3-rev3 (`isCorrupted`), as the console does.
  Older versions cannot tell them apart and count them. For a plug-in platform backup, REST and PowerShell can name
  a different point of a VM as the corrupted one (on the lab, the second and the first); the count is the same.

**Differences between the collectors**

- The backup server is named after the host used to connect, or its DNS name when that is a short name
  or an IP. When the scanning machine's DNS (or hosts file) only knows an alias, PowerShell shows the alias;
  Python shows the full name from `serverInfo` when there is one. Placement still finds the VM by address.
- Azure Blob containers are managed servers in PowerShell only; Veeam Data Cloud Vault archive repositories
  (`VeeamDataCloudVaultArchive`) are in Python only.
- Job object locations: PowerShell shows the full inventory path, Python only the host name (vCenter /
  Hyper-V host). PowerShell shows the location VBR keeps (`Get-VBRJobObject` `Location`), which for some VMs is
  only the VM name. Object type names differ slightly (`Vapp` / `vApp`, `Virtual machine` / `Virtual Machine`
  for Hyper-V, `Computer` / `Linux Computer` for a computer added to an agent job on its own).
- The built-in "Manually Added" protection group shows as "Individual computers" in PowerShell
  (`Container.Type`) and "Manually added" in Python (REST `type`). The console shows no type for it.

## Unreleased

### Added

- Both: proxy state. The hover details of VMware, Hyper-V off-host, general-purpose (and, PowerShell only, CDP)
  proxies show Status (Available, Disabled, or Offline when VBR cannot reach the proxy's server) and Components
  (whether its Veeam components are out of date: such a proxy takes no tasks until they are updated). A disabled
  proxy's card is grey; an offline one, or one with out-of-date components, has a red frame and a warning. Python
  reads `/api/v1/backupInfrastructure/proxies/states`; PowerShell reads `IsDisabled` (`IsEnabled` for
  general-purpose and CDP proxies) and the server's `IsUnavailable`, and shows Components as "Not readable with
  PowerShell". PowerShell's `Disabled` detail of VMware and CDP proxies is now part of Status.
- Python: plug-in platform workers (Proxmox VE, HPE Morpheus VME, Nutanix AHV), from `/proxies/states`, which
  lists them although `/proxies` does not: a card in Backup proxies with their host and state, without data-flow
  links (the REST API does not say which jobs use them) and never marked as not used. Its warning about
  plug-in platform proxies says so instead of "cannot be read through PowerShell or the REST API".
- Both: optional Proxmox VE API reads (PowerShell `-PveCredential` / `-PveCredentialMap`, Python `--pve-user`,
  `--pve-password` or `PVE_PASSWORD`, `--pve HOST`). Without them Proxmox VE is not read and nothing is asked. With
  them, each Proxmox VE node is read on port 8006 (`POST /access/ticket`, or an API token, then `GET /version`,
  `/cluster/status`, `/cluster/resources?type=vm`; a PVEAuditor account is enough): nodes are grouped into their
  cluster, as vSphere clusters are (frame, collapsed card); node cards show the PVE version, IP and online state; the
  objects of Proxmox VE jobs show the node they run on and their disk size; Proxmox VE replica objects show the VM name
  instead of `<id>:<VM ID>`; and plug-in jobs link the nodes their VMs run on (automatic) instead of every node of the
  platform (inferred). Each node shows its own version (`GET /nodes/<node>/version`). VMs of the same name in two
  clusters are told apart by the VM ID at the end of VBR's object ID (`v2:...:<VM ID>`), else (PowerShell) by the
  cluster the job names as its source; when neither settles it, the VM is not matched. Python, which gets no
  plug-in hosts from the VBR REST API on older versions, draws the nodes from the Proxmox VE API, named as VBR names
  the worker's host when the short names match, or by their IP when VBR knows a node of that cluster by its IP; it also places a Proxmox VE worker on the node its VM runs on
  ("Proxmox VE: <node>") instead of where its host runs. A node that cannot be read adds a warning; the scan goes on.

- Both: Scale Computing HyperCore hosts (platform ID `39ab72e7-...`) are named as such instead of "Plug-in platform".

### Changed

- The release zip holds the files at its top level, without a folder: File Explorer's Extract All already makes
  a folder named after the zip, so the files are no longer two folders deep. (The v1.14.3 asset was rebuilt this
  way.)
- README: what to do when Windows blocks the downloaded script ("not digitally signed": `Set-ExecutionPolicy
  -Scope Process Bypass` or `Unblock-File`), and that VBR v13 needs PowerShell 7.

### Fixed

- PowerShell: when the Veeam module cannot be loaded, the error shows the real reason instead of "Veeam
  PowerShell module not found". In Windows PowerShell 5.1 on VBR v13 the module refuses to load (it requires
  PowerShell 7.6); the message now says so and points to the PowerShell the VBR console opens.
- Both: dedup appliances and NAS shares whose Host is a connection mode (`Gateway (auto)`, `Gateway`) no longer
  show "Runs on: Unknown / physical": the collectors looked up the mode as a host name. They are not placed,
  and no DNS lookup is made for them.
- Report: a Host that is a connection mode (`Gateway (auto)`, `Gateway`, `Direct`) shows as "Connection mode" in
  the hover details and the inventory table, instead of "Hostname", once per component.
- Both: a SOBR whose performance extent is object storage shows "Extents: Object storage" instead of "Unknown"
  (object storage is not a server and has no ESXi host). "Unknown" is left for servers not found in the
  vSphere / Hyper-V inventory.

## v1.14.3 (2026-12-10)

### Changed

- Releases include `vbr-topology-vX.Y.Z.zip` in their Assets: only the files needed to run (both collectors,
  `template.html`, `README.md`, `CHANGELOG.md`), instead of the whole repository. The demo data
  `sample_raw.json` stays in the repository only.
- `placement_sample.csv` is removed; the README shows the manual placement CSV example instead. The README's
  images and example report link to GitHub, so they also work from the zip.

### Tests

- `test/check_report.py` ignores dates and times inside warnings when it compares a result with an older one, so a
  warning that only happened at another time is no longer listed as added and gone.

## v1.14.2 (2026-12-09)

### Changed

- The VMware vSphere column shows the vCenter > cluster > ESXi host hierarchy: each vCenter is followed by its
  clusters, indented and joined to it by a line, instead of all vCenters first and then all clusters by name. The
  cluster title no longer needs the vCenter's name. Clusters whose vCenter is not in the report stay at the end, as
  before. Data flow lines are unchanged: the indented cards are narrower by the indent and keep their right edge.
- PowerShell: the per-server jobs of an application plug-in policy (`<policy>\<server> ...`) show retention and
  encryption as "n/a" with a note that they are set in the policy, instead of empty cells.

### Fixed

- The diagram's legend was cut off on the right when the report had few columns (seen on a VBR with four): the
  diagram is now at least as wide as the legend.
- PowerShell: general-purpose proxies had no Host detail, so their hover details showed no Hostname (Python had it).

### Tests

- New `test/check_report.py`: compares the two collectors' `topology.json` of a result (nodes, jobs, backups, links,
  warnings, and against an older result), then opens both `topology.html` files in headless Chrome in English and
  Chinese and fails when the legend or a card is outside the diagram, a link is not drawn, an n/a cell has no note,
  or the page has a JavaScript error.

## v1.14.1 (2026-12-09)

### Added

- PowerShell: file share, object storage and Entra ID log backups in the Backups table (`Get-VBRUnstructuredBackup`,
  `Get-VBRUnstructuredBackupRestorePoint`), as Python lists them: one object per share, bucket or tenant with its
  restore points and last backup, the oldest restore point as creation time, and their repository and imported /
  exported state from the core backup of the same Id (`[Veeam.Backup.Core.CBackup]::Get`, else the job's repository).

### Changed

- PowerShell: a policy-type backup copy job (immediate copy) shows its last session's time again. v1.14.0 left it
  empty when `LatestRunLocal` was empty, which matched the console on one VBR but not on another, where the console
  showed the time; no session property tells the two apart. Python follows `/jobs/states`, which matched both.
- Hover details tell the three names of a component apart: "Hostname" (shown for the `Host` detail: the name the
  server was added to VBR with, FQDN, short name or IP), "VM name" (the VM in vCenter or Hyper-V, a new detail) and
  "Runs on" (now only the ESXi or Hyper-V host; it was "esx01 (VM: vbrpx01)"). "Host" read like the ESXi host.

### Fixed

- PowerShell: the creation time of a Unix agent backup was hours late on a server in another time zone: the agent
  writes its backup files in its own time zone. For Unix agent backups it is now the oldest restore point, as the
  console and Python show (other backups keep the oldest file: a backup copy's restore points keep their source's
  times, days before the copy).

- Python: repositories whose capacity REST gives as -1 (Veeam Data Cloud Vault and other cloud repositories) showed
  "-1 GB" and an empty usage bar. Their capacity and free space are left out now, as the console shows N/A.

## v1.14.0 (2026-12-03)

### Added

- Both collectors: exported backups (the console's Disk (Exported) / Object Storage (Exported)) get their own heading,
  and the headings follow the console's order: Orphaned, Imported, Exported (Imported came first). PowerShell
  marks them from `IsExported` (image-level backups); Python shows the heading as "n/a" with the note `restExported`,
  as REST has no exported flag. Model: `backups[].state = "exported"`, `vbr.backupsUnavailable.exported`.
- Python: REST API 1.3-rev3 (VBR v13.2) is used when the server offers it (older versions as before). The Jobs table
  then also lists the jobs that only `/jobs/states` gives: application plug-in jobs (policies VBR manages and jobs the
  plug-in manages, under the "Veeam Plug-ins" card), HPE Morpheus VME jobs without backups, Hyper-V replication jobs
  and jobs `/jobs` fails on; their missing settings show "n/a" with the note `restStateOnly`. Plug-in platform jobs
  get their state (enabled / disabled) from there.
- Python: Application Backup Repositories from their own REST 1.3-rev3 endpoint (name and host).
- Python: corrupted restore points are not counted (REST 1.3-rev3 `isCorrupted`), as in PowerShell and the console.
- `test/mock_vbr_rest.py`: `MOCK_REV3=1` serves REST 1.3-rev3 as seen on the VBR v13.2 lab.

### Changed

- Python: when `/jobs` is read one at a time, jobs REST does not describe there (HTTP 400 for plug-in jobs, HTTP 500
  for jobs `/jobs/states` gives as `Unknown`) no longer count as unreadable, so the report still marks proxies and
  repositories no job uses. The warning names the jobs that could not be read.
- Python: application plug-in backups keep their grouping with REST 1.3-rev3, which names their platform
  (`MicrosoftSql`, `SapHana`, `OracleRman`) instead of `CustomPlatform`.

### Fixed

- Python: the objects of backups without backup files (file shares, object storage, Entra ID) showed no last backup.
  It is now their newest restore point (`/restorePoints`, matched by name; a file share's points are named
  `<share> Id: <n>`).
- Both collectors: a policy-type backup copy job (immediate copy) that has not run as itself, such as a disabled one,
  shows no last run but its last result, as the console does (ABR copy: blank, Success). PowerShell showed the time of
  its last session; Python showed no result.
- Python: a Hyper-V VM in a cluster is drawn from its host (the cluster member in its `urn`) when the report has that
  host, as in PowerShell, and its location shows `cluster\host`. It was drawn from the cluster.
- PowerShell: corrupted restore points of plug-in platform backups (Nutanix AHV, Proxmox VE, HPE Morpheus VME) were
  counted. They are left out now (`GetObjectOibsAll()` `IsCorrupted`), as in the console and Python.
- PowerShell: the creation time of a plug-in platform backup is its oldest restore point, as in the console and
  Python. It was the oldest backup file, which VBR can keep hours later.

## v1.13.0 (2026-12-02)

### Changed

- Both collectors: application plug-in backups (Microsoft SQL Server, Oracle RMAN, SAP HANA) show as the console's
  Backups view does: under their application, named `<job> - <server>` (the server alone for a job the plug-in
  manages), on the console's platform (`Microsoft SQL Server on Windows`, `RMAN Linux`, `HANA Linux`), with the
  console's creation time, and without objects. Restore points are the number of backup files, as the backup's
  Properties count them under Files (the console's Backups view shows none there). A click on the application folds
  its backups. Model: `backups[].group`.
  The console's creation time is the time of the backup's last metadata update, which follows every backup: PowerShell
  reads it (the oib's `CreationTime`, in UTC), Python shows the newest backup file.
- Both collectors: application plug-in backups whose job was deleted (no job id) are under their own heading after
  Imported, as the console's Disk (Orphaned) node. Model: `backups[].state = "orphaned"`. Python leaves out plug-in
  backups without backup files, as PowerShell and the console do.
- Both collectors: a repository's usage bar is orange from 80 % used and red from 90 % (it was red above 85 %), and
  a repository 90 % full or more adds a warning (`Repository <name> is 92% full (60 GB free of 800 GB)`).
- Python: the Backups table shows the Imported heading as "n/a" with a note, since REST backups carry no imported
  flag (model: `vbr.backupsUnavailable`).

### Fixed

- PowerShell: a computer in an agent job of type `FailoverCluster` shows as a cluster, whatever its `BiosUuid` holds
  (the BIOS UUID check stays as a fallback).
- PowerShell: a job its plug-in manages (`Get-VBRPluginJob`, such as Oracle RMAN) that runs at scan time shows
  Running, not a blank row (while it runs, `LastRun` is empty and `LastResult` is the previous run's).

## v1.12.6 (2026-12-01)

### Added

- PowerShell: application plug-in jobs are listed (Microsoft SQL Server, Oracle RMAN, SAP HANA, MongoDB, ...): the
  ones VBR manages (`Get-VBRApplicationBackupJob`, last run from `Get-VBRApplicationBackupJobSession`; an Idle
  newest session shows no last result, as the console) and the ones the plug-in manages (`Get-VBRPluginJob`; one
  that never ran shows no result instead of its "Success"). Their data comes from a "Veeam Plug-ins" card.
- PowerShell: application plug-in backups are in the Backups table, with restore points, last backup and size from
  their backup files (`GetAllChildrenStorages()`; `Get-VBRRestorePoint` refuses them), under their job.
- PowerShell: transaction log backups (SQL Server, PostgreSQL) are an object of the backup they belong to, with
  their size and newest log file.
- PowerShell: imported backups (`IsImported`) come last in the Backups table under their own heading, as the
  console's Disk (Imported) node. The model's backups gain an optional `state` (`imported`).
- PowerShell: when `Connect-VBRServer` fails because the backup server's certificate is not trusted, the script
  says to connect once with the VBR Console on that machine and accept it.

### Fixed

- Python: when `/jobs` fails with a server error (VBR v13.1 returns HTTP 500 for the whole list when it cannot
  serialize one job), the jobs are read one at a time and only the failing ones are left out; the warning names
  their positions and the server's message. HTTP errors now carry the start of the response body.
- Both: when the jobs could not all be read, no proxy or repository is marked as not used (model:
  `vbr.jobsUnavailable`).
- Python: application plug-in backups no longer show "0001-01-01 00:00" as their creation time, nor an object
  without a name.
- PowerShell: backup platforms "MongoDB" (was "MongoDb") and "Unix" for imported Solaris agent backups (was
  "Plug-in"); MongoDB protection groups show "MongoDB" as their type.
- PowerShell: agent backups show the computer's host name (`DisplayName`), as the console, not the IP address it
  was added as. A computer added to an agent job on its own shows as `Computer`, under its protection group, with
  the host name from its restore points (matched by BIOS UUID; the IP address when it has none); its protection
  group is the job's source (was "Veeam Agents"). A failover cluster added on its own shows as `Cluster` (told
  apart by a `BiosUuid` that holds its name instead of a UUID, seen on one cluster in the lab).
- PowerShell: application plug-in jobs show their retention and encryption, read as the Veeam Health Check does:
  from their backups to the core job (`GetJob()`, then `GetParentJob()` for a job VBR manages) and its
  `BackupStorageOptions` (days, or restore points for jobs the plug-in manages).
- PowerShell: transaction log objects show their restore point count, as the console: one per database and log
  backup (`GetDbSqlOibs()` and the PostgreSQL / Oracle methods of the same name), corrupted ones not counted. The
  backup's own count stays its VMs'. Their last backup is the newest log point (a log file takes a whole day of log
  backups, so its creation time was too early), and a log backup without any log point is not shown, as in the
  console.
- PowerShell: corrupted restore points (`IsCorrupted`) are not counted, as in the console; their time and backup
  file still count for the last backup and the size on disk.
- Python: a computer added to an agent job on its own shows its protection group as location, not the raw path
  (`ProtectionGroup:<name>;LinuxComputer:<host>`).
- Report: the Enterprise Manager's "port 9398 not reachable" and "timed out" errors are translated on the Chinese
  page.

## v1.12.5 (2026-11-27)

### Added

- Report: proxies, repositories, SOBRs and object storage that no job uses and that hold no backups get a
  gray "0" badge and a dashed card, and are listed above the diagram (worked out in `template.html` from the
  links, jobs and backups, so both collectors show it).
- Both: file share and object storage backup jobs link their repository to their archive repository
  (PowerShell `LongTermBackupRepository`, REST `archiveRepository.archiveRepositoryId`), so the archive object
  storage shows in the job's data flow.
- Both: each console status line shows the seconds since the previous one, and the last line the total scan
  time.

### Changed

- PowerShell: when `Connect-VBRServer` fails because the VBR Console (Veeam PowerShell module) is not the
  same version as the backup server, the script explains this and suggests running on the VBR server,
  installing the matching Console, or using the Python collector. README notes the version requirement.
- Python: faster scans of large vSphere inventories. The vCenters, and the per-host VM queries within one,
  are read in parallel (about 8 requests at a time), and the flat VM list and the inventory browser
  together. Each `Inventory` line shows that vCenter's own time.
- Python: an Enterprise Manager whose REST port (9398) does not answer within 3 s is reported as "port 9398
  not reachable" instead of waiting for the login timeout (now 10 s, was 20 s).

### Known limitations
- New entries: application plug-in jobs and their backups are not listed; imported and orphaned backups are
  listed with the others (found on a VBR with Microsoft SQL, Oracle RMAN, SAP HANA and MongoDB plug-ins).

## v1.12.4 (2026-11-17)

### Fixed

- PowerShell: tape jobs and the configuration backup show their last run and result, from their newest
  session (`Get-VBRSession -Job`). A tape job that never ran stays blank, as in the console; its
  `LastResult` (Success even without a run) is not used. "n/a" is shown only when the sessions cannot be read.
- Both: VMware VM sizes in a job's objects match the console's job wizard. The used space of a running VM
  includes its swap file (as large as its memory), which the wizard leaves out. PowerShell no longer shows
  `ApproxSizeString` for VMs, the size when the VM was added to the job (a VM that grew from 100 GB to 113 GB
  still showed 100 GB): it reads `UsedSize`, `MemoryInMB` and `PowerState` from the Veeam inventory it already
  reads (`Find-VBRViEntity`), matched by the job object's vCenter and VM ID. Python subtracts `ramSize` from the
  REST `size` of running VMs. A VM with a memory reservation has a smaller swap file, so its size shows a little
  low.
- Both: sizes have three significant digits, as in the console (`25.0 GB`, `113 GB`, `1.25 TB`).

### Known limitations
- New entries: VMware VM sizes can be 0.1 GB above the console's job wizard (25.1 GB against 25.0 GB);
  PowerShell shows no size for the VMs of Hyper-V replication jobs and the stored `ApproxSize` for Hyper-V
  backup jobs; PowerShell shows `ApproxSizeString` for VMware containers (clusters, folders, resource pools).
- Removed: PowerShell's missing last run of tape jobs and the configuration backup.

## v1.12.3 (2026-11-16)

### Added
- Both: the Jobs table shows GFS (long-term) retention under the short-term one, for example "GFS: 4 weeks,
  12 months, 3 years". PowerShell reads `Options.GfsPolicy` (Get-VBRJob, file backup copy jobs) and `GFSOptions`
  (backup copy and agent jobs), Python `gfsPolicy` (`storage`, `target` or the job itself). The model gains an
  optional `gfs` per job.

### Known limitations
- New entry: plug-in platform jobs' retention and GFS come from `Get-VBRJob` and could not be checked against
  the console, which may fail to open these jobs' settings.

## v1.12.2 (2026-11-12)

### Added
- Both: the report header and the console show the tool's version and, when the collector runs from a git
  clone, its commit (`vbr-topology v1.12.2 (abc1234)`). The model gains `vbr.toolVersion` and `vbr.toolCommit`.

### Known limitations
- New entries: Proxmox VE nodes are not grouped into the clusters the console shows, and a plug-in host of
  an unknown platform shows as "Plug-in platform".

## v1.12.1 (2026-11-11)

### Added
- Both: a job object's Size or Location that the collector cannot read shows "n/a" with a note under the Jobs
  table that gives the reason: no size estimate from `Get-VBRJobObject` (plug-in platform VMs, some replicas) or
  from the REST API (`0 B`), no host for plug-in platform VMs in the REST API, and no size for file shares and
  object storage buckets in the job settings. Cells that do not apply (a job, a mask, a tenant) show "—". The
  model gains an optional `unavailable` map per object.

### Fixed
- Python: the objects of plug-in platform jobs (Nutanix AHV, Proxmox VE, HPE Morpheus VME) show the VM's
  size from `/api/v1/backupObjects` (the largest of the platform's objects of that name: the objects of a
  snapshot-only backup report 0).
- Python: path masks of file share jobs (`{"type": "Path", "path": "\\.snapshot"}`) show the path, not
  the raw JSON.
- PowerShell: the objects of plug-in platform jobs (Nutanix AHV, Proxmox VE, HPE Morpheus VME) show their host
  as location (`Object.Host.Name`), as `Get-VBRJobObject` gives them no `Location`.
- Python: a job object size of `0 B` (no estimate, as for some Hyper-V VMs) is left empty, as in PowerShell.
- PowerShell: file share and object storage objects of file backup, object storage backup and file to tape
  jobs show their managed server as location (the share root or the object storage account), as in Python.
- PowerShell: a Proxmox VE replica job no longer draws its source as a VMware host "(not in managed servers)"
  linked to the VMware proxies. The source links to the target host, from the matching Proxmox VE host or,
  when the source names no registered host, inferred from the platform's hosts.
- Both: protection groups show their type as the console names it (for example "Individual computers",
  "Microsoft Active Directory objects"), on their diagram card and as the location of an agent job's object,
  instead of the type code (and `ProtectionGroup:<name>` in Python's job objects).
- Python: an Enterprise Manager that cannot be verified (login rejected, timeout) is also listed under the
  report's warnings, not only in the console output.
- Python: host names are looked up in DNS all at once, and names that cannot be host names (such as
  `Azure Blob` or a share path) are not looked up. One by one, every name DNS did not know waited for its
  timeout, so the scan seemed to hang after "Querying vCenter" for minutes. The console now shows the step.

## v1.12.0 (2026-11-10)

### Added
- Both: gateway server links (purple dotted, link kind `gateway`) from a gateway server's proxy card to the
  repositories whose data goes through it: object storage in Gateway mode, and dedup appliances and NAS
  shares with selected gateways. Gateway servers without a proxy card, Direct mode and automatic gateway
  selection get no link.

### Changed
- Both: a repository's Host detail follows the console's Host column: `Direct` or `Gateway` for object
  storage, `Gateway (auto)` for dedup appliances and NAS shares that let VBR pick the gateway, `Gateway`
  for those with selected gateways (their cards show it too, with the first gateway). Gateway servers are
  listed only when the data goes through them: not in Direct mode (the API and `GetActualGateways()` still
  return the configured servers) and not for automatic selection (`GetActualGateways()` returns every
  server that could be one). PowerShell reads `GatewayAutoDetect` of `Get-VBRBackupRepository`; Python
  reads `gatewayServer` of dedup appliances, and names the connection mode `Gateway` instead of
  `SelectedGateway`.

### Fixed
- Python: Dell Data Domain and HPE StoreOnce repositories (REST types `DellDataDomain`, `HPEStoreOnce`)
  show as dedup appliances, as in PowerShell, instead of plain repositories.
- Python: plug-in platform jobs (Nutanix AHV, Proxmox VE, HPE Morpheus VME) no longer list VMs the job no
  longer protects. Their objects are now the VMs backed up within a day of the job's newest backup, so the
  count matches the console's Jobs view. The Backups table still lists every VM with restore points.

## v1.11.0 (2026-11-09)

### Added
- Both: the Jobs table shows each job's retention (for example `7 days`, `14 restore points`) and whether
  it encrypts its backups. PowerShell reads `Options.BackupStorageOptions` of `Get-VBRJob` jobs and the
  retention and storage options of the agent, backup copy, file share, Entra ID and configuration backup
  cmdlets (file backup copy jobs: `Options.NasBackupRetentionPolicy`, which holds the source job's
  retention unless the copy has its own); Python reads `retentionPolicy` and `encryption` from
  `/api/v1/jobs` (replicas: `restorePointsToKeep`) and `/api/v1/configBackup`.
- Both: Jobs table cells that the collector cannot read show "n/a" with a numbered note under the table that
  gives the reason (PowerShell: last run of tape jobs, the configuration backup and Entra ID tenant backups,
  tape retention and encryption; Python: state, sources, retention and encryption of plug-in platform jobs).
  The model gains an optional `unavailable` map per job.

### Changed
- Both: policies that the agent manages itself show "N/A" as their last result, as the VBR console does.
- Both: a job that is running at scan time shows "Running" as its last result, instead of none (Python:
  `status` in `/jobs/states`; PowerShell: the `State` of the job's newest session).
- Both: the Jobs table's Repository column is now Target, as the VBR console's: replicas show their target
  host, with the repository that holds the replica metadata under it, and SureBackup jobs (PowerShell) their
  virtual lab; PowerShell CDP policies show their target host too. The model gains an optional `target`.
- Both: job types use the names of the VBR console's Jobs view (for example `Linux Agent Backup`,
  `Unix Agent Policy`, `Backup Copy`, `Entra ID Log Backup`, `Proxmox VE Replica`, `File to Tape Backup`).
  What the console's name leaves out shows on a second line: the copy mode of a backup copy, `File share`
  for a file backup copy, `Content scan` for a SureBackup job without a virtual lab. The model gains an
  optional `typeDetail`.
- Both: object storage backup jobs are labeled `Object Storage Backup` (PowerShell: when all of the job's
  objects are object storage), no longer `File backup`.

### Fixed
- PowerShell: repositories missing from three kinds of jobs. File backup copy jobs only carry
  `TargetRepositoryId`; agent policies that the agent manages keep their repository in
  `DestinationOptions.BackupRepository`; Veeam Vault archive repositories are returned by neither
  `Get-VBRObjectStorageRepository` nor `Get-VBRArchiveObjectStorageRepository`, so a job's repository that is
  not in the report yet is added from the job itself (as object storage when it is an archive repository).
- PowerShell: file backup copy jobs show their source job and the copy link: `Get-VBRNASBackupCopyJob`
  gives the source job's ID only, in `LinkedJobIds`.
- PowerShell: a tape job whose `Enabled` flag is off no longer shows as disabled. `Get-VBRTapeJob` uses
  the same flag for a disabled job and for one without a schedule (the console shows `<Disabled>` or
  `<Not scheduled>`), so its state shows "n/a" with a note.
- Both: Entra ID tenant and audit log backup jobs show their tenant as source and object (PowerShell:
  `Tenant` / `BackupObject.Tenant`; Python: `tenant.tenantId` / `storage.tenantId` with `/entraIdTenants`).
- Both: the object count next to a SureBackup job no longer counts its virtual lab, as the VBR console's
  Objects column.

## v1.10.0 (2026-11-05)

### Added
- PowerShell: CDP proxies (`Get-VBRCDPProxy`), drawn with the backup proxies, with their cache path and size.
- PowerShell: CDP policies (`Get-VBRCDPPolicy`), drawn as source host → CDP proxies → target host, and Cloud
  Director replication jobs that `Get-VBRJob` does not return (`Get-VBRvCDReplicaJob`, listed only).
- Both: the configuration backup (`Get-VBRConfigurationBackupJob`, REST `/api/v1/configBackup`) is listed in
  the Jobs table; its target repository and encryption show on the backup server card.
- Both: file backup copy jobs are linked from their source job's repository to their target.
- Both: the Jobs table shows each job's last run and last result (Success / Warning / Failed), as the VBR
  console's Jobs view. PowerShell reads them with `FindLastSession()` on `Get-VBRJob` jobs and the session
  cmdlets of agent, file share, SureBackup and Entra ID jobs (tape jobs and the configuration backup: their
  `LastResult`); Python from `/api/v1/jobs/states`, and `/api/v1/sessions` for plug-in platform jobs and the
  configuration backup.
- Both: a Backups table, as the VBR console's Backups view: one row per backup (storage snapshots and
  backups whose job no longer exists included; backups without restore points left out by PowerShell) with
  its job, repository, platform, creation time, restore points, last backup (the newest restore point; Python
  reads `/api/v1/restorePoints` for it) and size on disk, and the same per object when expanded (a VM backed
  up as two objects, for example after it was registered again, has two rows). PowerShell reads them with
  `Get-VBRBackup` and `Get-VBRRestorePoint` (plug-in platform backups, which `Get-VBRRestorePoint` refuses,
  with `FindChildBackups()` and `GetAllChildrenStorages()`), Python from `/api/v1/backups/{id}/backupFiles`
  (one request per backup) and `/api/v1/backupObjects`. Checked against the console on VBR v13.1.
- Python: the jobs of plug-in platforms (Nutanix AHV, Proxmox VE, HPE Morpheus VME), which `/jobs` does not
  return, are found by job type or platform ID in `/backups` and list the VMs in their backups (from
  `/api/v1/backupObjects`).

### Changed
- PowerShell: Entra ID audit log backups and file backup copies, which `Get-VBRUnstructuredBackupJob` also
  returns, are no longer labeled `File backup`. They are told apart with `Get-VBREntraIDLogsBackupJob` and
  `Get-VBRNASBackupCopyJob`, and labeled `Entra ID audit log backup` and `File backup copy`, as in Python.
- Python: the `EntraIDAuditLogBackup` and `FileBackupCopy` job types get the same labels.
- PowerShell: a job object size of `0 B` (no estimate, as for plug-in platform VMs) is left empty.
- Python: proxies of type `NutanixAHV` and `PVE` are shown as "Nutanix AHV worker" and "Proxmox VE worker".
  REST 1.3-rev2 lists these types, but VBR v13.1 does not return the workers yet.

## v1.9.0 (2026-11-05)

### Added

- Both: Application Backup Repositories (VBR v13) are drawn with the repositories, on their own card
  even when the same server is also a hardened repository. PowerShell reads them with
  `Get-VBRApplicationBackupRepository` (name, host, ZFS pool / mount path, retention); Python finds their
  server through its `ApplicationBackupRepository` role in `managedServers`.
- Both: backup copies from an Application Backup Repository are linked to it. The job names the ABR's
  virtual repository (another ID), so PowerShell matches it by name, and Python links it when the report
  has one ABR.
- Both: the sources of a backup copy job also list its source repositories (for example, a copy from an
  Application Backup Repository).

### Thanks

- Thanks to **Chris Childerhose** for testing the tool, reporting that an Application Backup Repository
  on a hardened repository server showed up only as the hardened repository, and pointing to
  `Get-VBRApplicationBackupRepository`.

## v1.8.0 (2026-11-04)

### Added

- Python: asks for REST API 1.3-rev2 first (VBR v13.1), then falls back to older versions.
- Python: Hyper-V cluster member hosts (`managedServers?includeNestedHosts=true`), with their cluster in
  the details, as in PowerShell.
- Python: file shares, object storage accounts (`/inventory/unstructuredDataServers`) and Entra ID
  tenants (`/inventory/entraId/tenants`) under "Other servers", as PowerShell lists them. File share
  objects of a job now show the share as their location.
- Python: Proxmox VE and Nutanix AHV jobs, which `/jobs` does not return, are listed from their backups
  (`/backups`: name, type and repository). Their state is not known and shows as "—".
- Python: Proxmox VE / Nutanix AHV hosts, if `managedServers` returns them (the 1.3-rev2 schema defines
  `ProxmoxNode`, `ProxmoxCluster`, `NutanixCluster` and `PrismCentral`, but VBR v13.1 does not return them).

### Fixed

- Python: jobs and backup copies to a Data Domain or HPE StoreOnce repository now show it (REST
  1.3-rev2 returns deduplicating storage appliances).
- Python: Object First on VBR v13 (`S3Integrated`), Veeam Data Cloud Vault archive and the other object
  storage types of REST 1.3-rev2 were drawn as plain repositories; they are object storage now, as in
  PowerShell.

## v1.7.0 (2026-11-03)

### Added

- Both: ESXi hosts are grouped by vSphere cluster in the diagram (new `cluster` field: name and
  vCenter). Click a cluster title to collapse it into one card; with more than 12 clustered hosts, all
  clusters start collapsed.
- Both: click a SOBR card to show its tiers under it: performance extents, capacity tier and archive
  tier (new SOBR fields `capacity` and `archive`, object storage node ids).
- Both: object storage cards show their connection mode: "Direct connection", or the first gateway server
  and how many more (`Gateway: gw01 +8`); the details list all gateways and the connection mode.
  PowerShell reads them from `Get-VBRObjectStorageRepository` (`ConnectionType`, `GatewayServer`), which
  also covers Veeam Vault; Python from `account.connectionSettings`.
- Python: the SOBR capacity tier is linked to its object storage ("Capacity tier offload"), and the
  SOBR details name it, as in PowerShell.

### Fixed

- Python: VBR's own temporary repository (`/tmp/VeeamTempRepo<id>` on the appliance), which the console
  and PowerShell do not list, was drawn as a Linux repository.
- Python: when DNS (or a hosts file) only knows a short alias of the backup server (for example `vbr`),
  the full name from `serverInfo` (for example `vbr-03.corp.local`) is shown instead. The appliance's
  internal name (`vbr-1a2b3c4d`) is still not used.
- Python: an Enterprise Manager that lists this VBR by its IP address (or by `serverInfo`'s name) showed
  "Registered to this EM: No".
- Python: when the EM account sees no backup server at all (usually no EM role), "Registered to this EM"
  is left unknown instead of "No", and the details say that no backup server is visible to the account.
- Both: Hyper-V replication jobs were drawn through the VMware proxies. They now go from the source
  host to the target host (on-host proxies), or through the off-host proxies the job selects.
- Both: file share paths no longer end with a separator, and object storage paths read
  `<bucket>/<folder>` in both collectors (PowerShell left out the bucket, Python added a trailing `/`).

## v1.6.0 (2026-11-02)

### Fixed

- PowerShell: a tape server whose host could not be read was also listed as a managed server without
  a role. Its managed server of the same name is now taken as its host.
- PowerShell: object storage repositories that `Get-VBRBackupRepository` also returns (Amazon S3,
  Veeam Vault, ...) were drawn as plain repositories; they are object storage now, as in Python.
- Both: Object First (`SmartObjectS3`) is drawn as object storage.
- Python: a general-purpose proxy is named after its server, as in PowerShell, instead of the REST
  name `Backup Proxy`.

### Added

- PowerShell: SureBackup virtual labs (`Get-VBRVirtualLab`), shown with the other servers and placed
  on the ESXi / Hyper-V host they run on. SureBackup jobs list their application group (with its VMs)
  and virtual lab.
- PowerShell: tape libraries (`Get-VBRTapeLibrary`) with their tape server, drives and slots, and
  tape jobs (`Get-VBRTapeJob`, Backup to tape / File to tape) in the Jobs table, with the media pool
  as the target.
- PowerShell: Cloud Connect service providers (`Get-VBRCloudProvider`), drawn with the repositories.
  Not tested on a real provider yet (the lab has none).

### Changed

- Report: the diagram's horizontal scrollbar is always shown (Chrome, Edge, Safari), and a shade on
  the left / right edge shows that the diagram continues that way. Overlay scrollbars (macOS,
  Windows 11) used to stay hidden until you scrolled, so it was not clear that the diagram is wider.

## v1.5.0 (2026-11-02)

### Fixed

- PowerShell: run from a remote console that was already connected to VBR (for example the Veeam
  PowerShell Toolkit window), the report named the console machine as the backup server and placed
  it on that machine's host. The backup server is now the host of the active connection; this
  machine's name is only used when VBR is local.
- Both: a backup server connected by a short name (for example `vbr`) could be placed on the wrong VM,
  because a VM named `VBR.WIN.Demo` has the same first label. Components are now matched by full name
  first, then by IP address, and only then by short name. A short name or IP of the backup server is
  replaced by its DNS name when DNS has one; the name used to connect shows as "Connected as".
- PowerShell: repositories that are SOBR extents were missing (`Get-VBRBackupRepository` does not
  return them), so the SOBR showed no extent hosts and the extent's server was listed as an unused
  managed server.
- PowerShell: replica jobs listed VMs VBR expanded itself (`ExtendedChild` job objects) as included
  objects. Only the objects set in the job are listed now.
- Python: the backup server showed VBR's internal name (`serverInfo.name`, for example
  `vbr-1a2b3c4d` on the appliance) instead of the host connected to.
- Python: a "Veeam Agents" node was drawn for backups that have no job (imported or orphaned). The
  `/backups` list is now only used when `/jobs` has no agent jobs (older API versions).
- Python: replica jobs had no repository; the metadata repository is shown, as in PowerShell.

### Changed

- Python: job types read as in PowerShell (`VMware Backup`, `Hyper-V Backup`, `VMware Replication`,
  `Backup copy (Immediate)`, `Agent backup (Windows, ManagedByBackupServer)`, ...) instead of the REST
  names (`VSphereBackup`, ...).
- Python: agent, backup copy, Entra ID and SureBackup jobs show "—" as their proxies, as in
  PowerShell. Agent jobs list their protection groups as sources, backup copy and SureBackup jobs
  their source jobs.

### Added

- Python: backup copy links from the repositories of the source jobs (`sourceObjects.includes.jobs`)
  and of the listed source repositories, and replica links (source host → proxies → target ESXi
  host, or its vCenter when the host is not known), as PowerShell draws them.
- PowerShell: Entra ID tenant backup and SureBackup jobs are listed in the Jobs table (no links: they
  have no repository or proxy of their own), as Python already did. A SureBackup job without a
  virtual lab shows as `SureBackup (content scan)`; a job's application group is listed as its object.

## v1.4.0 (2026-10-30)

### Added

- Report: hovering a component shows its IP address, from the VM's guest IPs when PowerCLI or the
  vCenter REST API matched it, otherwise from DNS (both collectors). IPv4 is preferred; loopback and
  link-local addresses are skipped.

## v1.3.1 (2026-10-30)

### Added

- `docs/example.html`: the full report built from the mock data, to try without a VBR server. The
  README links an online preview of it, and its example images are rebuilt from the same data.

### Changed

- Report: the job objects column "Mode" is now "Include / Exclude" (包含 / 排除). File share masks
  show as `File mask` rows, as VBR names them, and include masks are listed too (only exclude masks
  were). Object storage jobs also list their tag masks (`Tag mask`).
- Report: the object count next to a job name leaves out File / Tag masks, which are filters, not
  protected objects.

## v1.3.0 (2026-10-30)

### Added

- Report: click a job in the Jobs table to list its protected objects (type, name, location, size,
  included / excluded) and highlight its data flow in the diagram. Both collectors fill the new
  `jobs[].objects`: PowerShell from `Get-VBRJobObject` and the `BackupObject` of agent and file
  share jobs, Python from the job details (VMs, computers, file shares, buckets, backup copy
  sources). Exclusion masks of file share jobs show as excluded rows.

### Changed

- Report: the title is now "Backup infrastructure topology" (備份基礎架構拓撲), since the report covers
  more than data movers. It follows the language switch, and the browser tab also shows the VBR
  name. Downloads are named `vbr-topology.svg` / `vbr-topology.png`.
- Report: the Jobs table now comes right after Component hosts, before the infrastructure
  inventory.

## v1.2.0 (2026-10-30)

### Added

- PowerShell: plug-in platforms (Proxmox VE, Nutanix AHV, HPE Morpheus VME) as source hosts, from
  managed servers of type `ExternalInfrastructureServer`. They get their own column and node kind
  (`ext_host`) in the report. An unknown platform ID shows as "Plug-in platform".
- PowerShell: data flow for plug-in platform jobs (Proxmox VE, Nutanix AHV, HPE Morpheus VME), from the
  source host straight to the repository. A source that is not a registered plug-in host, such as a
  Proxmox cluster name, gets inferred (dashed) links from every host of that platform.
- PowerShell: vCenter and ESXi product, version and build (from `Get-VBRServer`, no PowerCLI needed),
  plus a warning when the ESXi hosts run different versions.
- Python: vCenter product, version and build with `--vcenter-user` (`/api/appliance/system/version`).

### Fixed

- PowerShell: Nutanix AHV jobs were treated as Hyper-V jobs ("AHV" matched "Hv"); a source that was
  not a managed server then showed up as a made-up Hyper-V host.
- PowerShell: a relative `-OutDir` or `-Template` failed with "Could not find a part of the path",
  because .NET file calls resolve it against the Veeam Console folder, not the current location.

## v1.1.0 (2026-10-30)

### Added

- PowerShell: `-VCenterCredentialMap` to give each vCenter its own credentials.
- PowerShell and Python: when a vCenter rejects the login, ask once more for that vCenter's
  credentials, since vCenters often use different accounts. No prompt when the credentials come
  from `-VCenterCredentialMap`, or when Python runs without a terminal.

### Changed

- PowerShell: clearer Hyper-V warnings. A WMI failure now says to check that the host is online and
  that its credentials in VBR are valid; a cluster failure says to check the cluster service or
  remove the stale cluster from VBR. Both have Traditional Chinese translations in the report.

### Fixed

- PowerShell: `-UsePowerCLI` crashed with "You cannot call a method on a null-valued expression"
  when vCenter returned VMs without a host (disconnected host, orphaned VM). Such VMs are now
  skipped, and the console shows how many.

## v1.0.0 (2026-10-28)

First release.

### Added

- PowerShell collector `Get-VBRTopology.ps1` (Veeam PowerShell module, VBR v12+)
  - Enterprise Manager and Veeam ONE detection; `-EnterpriseManager` as a manual fallback
  - ESXi placement through VMware PowerCLI (`-UsePowerCLI`; asks for the vCenter login) or the
    Veeam inventory
  - Tape servers, replica jobs, SOBR capacity-tier offload
- Python collector `vbr_topology.py` (VBR REST API, standard library only)
  - Enterprise Manager with `--em`, verified against the EM REST API
  - ESXi hosts and placement through the vCenter REST API (`--vcenter-user`), falling back to the
    VBR inventory
  - `--from-raw` to re-render a saved scan offline
- Shared report `template.html`
  - Architecture diagram: data movers, job data flow, the ESXi host of each component, repository
    capacity and free space
  - Tables: component hosts, infrastructure inventory, jobs
  - Traditional Chinese / English switch; export to SVG, PNG and JSON
- Manual component → host map (`-PlacementCsv` / `--placement-csv`)
- One output folder per run (`out/<vbr>_<time>/`)
- Offline mocks in `test/`
