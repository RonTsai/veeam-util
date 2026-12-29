# VBR Topology Scanner

**Author:** Ron Tsai @Veeam Taiwan

> [!IMPORTANT]
> **Both collectors are read-only. They never change anything on VBR.**
>
> - PowerShell: only `Get-*` / `Find-*` cmdlets are called, plus read-only methods of the objects they
>   return (such as `GetProxy()` and `GetPhysicalHost()`). With `-UsePowerCLI`, vCenter is only read
>   (`Get-VM`).
> - Python: only REST `GET` requests, plus login / logout and the inventory browser query
>   (a `POST` that only reads data). With `--vcenter-user`, vCenter is only read (hosts, VMs, guest identity).
> - Proxmox VE (both, only with `-PveCredential` / `--pve-user`): only the login (`POST /access/ticket`) and `GET`
>   requests. A PVEAuditor account or API token is enough.

![VBR topology report: architecture diagram](https://raw.githubusercontent.com/RonTsai/veeam-util/main/vbr-topology/docs/images/report-en.png)

*Diagram of a report generated from mock data (`test/`) with the PowerShell collector and the PowerCLI
mock. All names are made up.*

> [!TIP]
> **Try the report without a VBR server:**
> [**open the example report online**](https://htmlpreview.github.io/?https://raw.githubusercontent.com/RonTsai/veeam-util/main/vbr-topology/docs/example.html),
> or download [`docs/example.html`](https://github.com/RonTsai/veeam-util/blob/main/vbr-topology/docs/example.html) (on GitHub, open it and click **Download raw
> file**) and open it in a browser. It is the full report built from the same mock data: hover the
> cards, click a job, switch between English and 中文, export SVG / PNG.

Scans a Veeam Backup & Replication (VBR) server and writes an interactive HTML report, "Backup
infrastructure topology". Its diagram follows the style of the "Backup architecture: data movers" slide:

- the management network with the backup server, Enterprise Manager and Veeam ONE on top
- sources (Veeam Agents, Hyper-V, VMware vSphere, plug-in platforms such as Proxmox VE, Nutanix AHV and
  HPE Morpheus VME), backup proxies and repositories as columns
- vCenter and ESXi versions (product, version, build)
- data-flow arrows derived from the job settings
- the Veeam Data Mover Service (**M**) and Veeam Agent (**A**) badges
- proxies and repositories that no job uses and that hold no backups: a gray **0** badge and a dashed card,
  also listed above the diagram
- **which ESXi / Hyper-V host each component runs on**
- ESXi hosts grouped by vSphere cluster; click a cluster title to collapse or expand it
- scale-out repositories that open into their tiers: click a SOBR card to show its performance extents,
  capacity tier and archive tier (with the object storage connection mode or gateway)

Below the diagram, the report lists the component hosts, the jobs and the full infrastructure inventory.
**Click a job** to list its protected objects (VMs, containers, protection groups, shares, exclusions)
and highlight its data flow in the diagram. See [Jobs and protected objects](#jobs-and-protected-objects).

There are two collectors that produce the same diagram from one shared `template.html`:

| | PowerShell (`Get-VBRTopology.ps1`) | Python (`vbr_topology.py`) |
|---|---|---|
| Runs on | The VBR server (or a machine with the VBR Console of the same version as the server) | Any machine that can reach VBR on port 9419 |
| Talks to | Veeam PowerShell module | VBR REST API |
| Needs | VBR v13: PowerShell 7, the one the VBR console opens (its Veeam module does not load in Windows PowerShell 5.1). Older VBR: Windows PowerShell 5.1 also works | Python 3.8+, standard library only |
| Enterprise Manager | Auto-detected | `--em <host>` (or auto, when EM is installed on the VBR host) |
| vSphere versions | vCenter and ESXi | vCenter only (with `--vcenter-user`) |
| Plug-in platforms (Proxmox VE, Nutanix AHV, HPE Morpheus VME) | Hosts and jobs | Jobs only (name and repository, from `/backups`; with REST 1.3-rev3 also their state) |
| Application plug-in jobs (Microsoft SQL Server, Oracle RMAN, SAP HANA, MongoDB, SAP backint) | Jobs, last run, and their backups, grouped by application as in the console | With REST 1.3-rev3 (VBR v13.2): jobs, state, last run and repository from `/jobs/states`; before, only their backups. Backups grouped as in the console |
| Job protected objects | All job types, with full inventory paths | All but plug-in jobs; location is the host name |
| Extras | Tape servers, tape libraries and tape jobs, SureBackup virtual labs, Cloud Connect service providers, Hyper-V replica jobs | Hyper-V replica jobs with REST 1.3-rev3 (name, state, last run only) |

## Files

Download **`vbr-topology-vX.Y.Z.zip`** from the **Assets** of the
[latest release](https://github.com/RonTsai/veeam-util/releases) and unzip it (in File Explorer: right-click >
Extract All, which makes a folder named after the zip): it holds everything needed to run. The "Source code" archives of a release contain the whole repository (tests, docs) and are not
needed.

| File | Purpose |
|---|---|
| `Get-VBRTopology.ps1` | PowerShell collector |
| `vbr_topology.py` | Python / REST collector |
| `template.html` | Diagram template used by both. **Keep it in the same folder as the scripts.** |
| `README.md`, `CHANGELOG.md` | This guide; changes and known limitations |

In the repository only (not in the release zip):

| File | Purpose |
|---|---|
| `docs/example.html` | Example report built from the mock data, to try without a VBR server |
| `sample_raw.json` | Demo data for the Python version (`--from-raw sample_raw.json`), also used by the REST mock |
| `test/` | Offline mocks of the Veeam cmdlets and of the VBR / EM REST APIs, and the result check script |

## Output

Each run writes to its own subfolder, so earlier results are kept:

```
out\
  vbr01_20261028-093012\topology.html
  vbr01_20261028-141530\topology.html
```

| File | Contents |
|---|---|
| `topology.html` | Interactive report. Hovering a card shows its details and highlights related links and hosts; clicking a job lists its protected objects. Exports the diagram as SVG / PNG, and the model as JSON. |
| `topology.json` | Normalized nodes, links and jobs, including each job's protected objects |
| `vbr_raw.json` | Python only: raw API responses, for troubleshooting or re-rendering offline |

### Report language

The report can be switched between Traditional Chinese and English with the **中文 / English** button in
its toolbar. The language it opens in is decided in this order:

1. `?lang=en` or `?lang=zh` in the URL
2. the viewer's last choice (remembered by the browser)
3. `-Language` / `--lang` given when the report was generated (default `zh-TW`)

Veeam product terms (backup proxy, repository, SOBR, job types, ...) stay in English in both languages.
Console output is always English. Each status line shows the seconds since the previous one, and the last
line the total scan time, to find slow steps. (Python reads the vCenters' inventories in parallel, so each
`Inventory` line shows that vCenter's own time.)

How it works: the collectors write English into `topology.json`. `template.html` holds all UI strings
(`I18N`) plus a table that translates the collectors' text (`DATA_ZH`, `DATA_ZH_RULES`). To change a
wording, or add a language, edit only `template.html`.

Use `-NoTimestamp` (PowerShell) or `--no-timestamp` (Python) to write straight into the output folder
instead, for example from a scheduled task.

---

## PowerShell version

Run it on the VBR server, or on a machine with the VBR Console. The Console (and its Veeam PowerShell
module) must be the same version as the backup server; otherwise `Connect-VBRServer` fails with "Backup
server has a different version" or "local PowerShell module requires update". If the versions cannot be
matched, run the script on the VBR server or use the [Python version](#python-version).

### Before you start: install VMware PowerCLI (recommended)

Install VMware PowerCLI on the VBR server **before the first run**. With PowerCLI (`-UsePowerCLI`), the
script matches each component to its ESXi host by guest hostname and IP address. That is the most accurate
method, and it is the only one that finds proxies registered by IP or VMs whose name differs from their
hostname. Without PowerCLI, the script still runs, but falls back to matching on VM names.

```powershell
# Run in PowerShell as administrator, on a VBR server with internet access

# Windows PowerShell 5.1 only: enable TLS 1.2 and the NuGet provider for the PowerShell Gallery
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force

# Install PowerCLI (pick one)
Install-Module VCF.PowerCLI -Scope AllUsers -AllowClobber      # PowerCLI 9.x (Broadcom)
Install-Module VMware.PowerCLI -Scope AllUsers -AllowClobber   # PowerCLI 13.x

# Check that it is installed
Get-Module -ListAvailable VMware.VimAutomation.Core
```

If the VBR server has no internet access, download PowerCLI on another machine and copy it over:

```powershell
# On a machine with internet access
Save-Module VCF.PowerCLI -Path D:\pcli

# Copy everything under D:\pcli to the VBR server, into
#   C:\Program Files\WindowsPowerShell\Modules
# then check it on the VBR server:
Get-Module -ListAvailable VMware.VimAutomation.Core
```

If a vCenter rejects the login, the script asks once more for that vCenter's credentials, since
vCenters often use different accounts. For unattended runs, use `-VCenterCredentialMap` instead.

You don't need to configure PowerCLI yourself. For the duration of the run, the script ignores vCenter's
self-signed certificate and turns off the CEIP prompt.

### Run

Windows blocks scripts downloaded from the internet: without the first command below, PowerShell stops with
"Get-VBRTopology.ps1 cannot be loaded. The file ... is not digitally signed." Either run
`Set-ExecutionPolicy -Scope Process Bypass` in each new PowerShell window (as below), or unblock the files once
with `Unblock-File .\*` in their folder.

On VBR v13, use the PowerShell the VBR console opens (PowerShell 7, `pwsh`). In Windows PowerShell 5.1 the
script stops with "Cannot load the Veeam PowerShell module: ... requires a minimum Windows PowerShell version".

```powershell
# Copy Get-VBRTopology.ps1 and template.html to the VBR server, then, as a VBR administrator:
Set-ExecutionPolicy -Scope Process Bypass

# Recommended: find each component's ESXi host through vCenter with PowerCLI (most accurate).
# Prompts for the vCenter login.
.\Get-VBRTopology.ps1 -UsePowerCLI

# Without PowerCLI: component hosts are matched through the Veeam inventory (VM names)
.\Get-VBRTopology.ps1

# Other options
.\Get-VBRTopology.ps1 -UsePowerCLI -VCenterUser readonly@vsphere.local   # asks only for the password
.\Get-VBRTopology.ps1 -OutDir C:\Temp\vbr-topology
.\Get-VBRTopology.ps1 -EnterpriseManager em01.corp.local        # add an EM manually
.\Get-VBRTopology.ps1 -PlacementCsv .\placement.csv
.\Get-VBRTopology.ps1 -Server vbr02.corp.local -Credential (Get-Credential)   # remote VBR
```

| Parameter | Description |
|---|---|
| `-Server` | VBR server to connect to (default `localhost`). Ignored when the window is already connected, as the Veeam PowerShell Toolkit window is: the existing connection is used. |
| `-Credential` | Credentials for `-Server` |
| `-OutDir` | Base output folder (default `.\out`) |
| `-NoTimestamp` | Overwrite `-OutDir` instead of creating a per-run subfolder |
| `-EnterpriseManager` | Enterprise Manager host(s) to add when auto-detection finds nothing |
| `-PlacementCsv` | Manual component → host map (columns `Component,Host[,VM]`) |
| `-UsePowerCLI` | Use VMware PowerCLI to find each component's ESXi host |
| `-VCenterUser` | vCenter user name for `-UsePowerCLI`; the script then asks only for the password |
| `-VCenterCredential` | vCenter credentials as a `PSCredential` (skips the prompt), e.g. for scheduled runs |
| `-VCenterCredentialMap` | Per-vCenter credentials, e.g. `@{ "vc01.corp.local" = $cred1; "vc02.corp.local" = $cred2 }` |
| `-PveCredential` | Proxmox VE login (`PSCredential`; a user name with `!`, such as `auditor@pve!scan`, is an API token and the password its secret). Reads clusters, VMs' nodes and disk sizes from each Proxmox VE node (port 8006). Without it Proxmox VE is not read. |
| `-PveCredentialMap` | Per-node Proxmox VE logins, e.g. `@{ "pve01.corp.local" = $cred1 }` |
| `-Language` | Default report language: `zh-TW` (default) or `en` |
| `-Template` | Path to `template.html` (default: next to the script) |

Cmdlets used (Get-* / Find-* only):
`Get-VBRServer`, `Get-VBRViProxy`, `Get-VBRHvProxy`, `Get-VBRNASProxyServer`, `Get-VBRWANAccelerator`,
`Get-VBRBackupRepository [-ScaleOut]`, `Get-VBRObjectStorageRepository`, `Get-VBRApplicationBackupRepository`,
`Get-VBRTapeServer`,
`Get-VBRProtectionGroup`, `Get-VBRDiscoveredComputer`, `Get-VBRJob`, `Get-VBRJobObject`,
`Get-VBRComputerBackupJob`, `Get-VBRBackupCopyJob`, `Get-VBRUnstructuredBackupJob` (`Get-VBRNASBackupJob` on
older versions), `Get-VBREntraIDTenantBackupJob`, `Get-VBRSureBackupJob`, `Get-VBRVirtualLab`, `Get-VBRTapeLibrary`,
`Get-VBRTapeJob`, `Get-VBRCloudProvider`, `Get-VBRCDPProxy`, `Get-VBRCDPPolicy`, `Get-VBRvCDReplicaJob`,
`Get-VBREntraIDLogsBackupJob`, `Get-VBRNASBackupCopyJob`, `Get-VBRConfigurationBackupJob`, `Get-VBRBackup`,
`Get-VBRRestorePoint`, `Get-VBRComputerBackupJobSession`, `Get-VBRNASBackupJobSession`, `Get-VBRSureBackupSession`,
`Find-VBRViEntity`, `Find-VBRHvEntity`.

A cmdlet that is missing in your version, or whose feature is not licensed, is skipped and listed as a
warning at the top of the report.

### vSphere versions and plug-in platforms

- vCenter and ESXi versions come from `Get-VBRServer` (`Info.Info`, for example
  `VMware ESXi 8.0.3 build-25595708`); PowerCLI is not needed. When the ESXi hosts run different
  versions, the report shows a warning.
- Plug-in platforms (Proxmox VE, Nutanix AHV, HPE Morpheus VME) are managed servers of type
  `ExternalInfrastructureServer`. The platform is read from the platform ID at the end of
  `GetPhysicalHost().Name`; an unknown ID shows as "Plug-in platform".
- The proxies (workers) of plug-in platforms are not exposed through PowerShell or the REST API, so
  they are not shown. Plug-in jobs link the source host straight to the repository; when the job's
  source is not a registered host (for example a Proxmox cluster name), every host of that platform
  gets an inferred (dashed) link.
- With `-PveCredential`, the Proxmox VE API adds what VBR does not give: nodes grouped by cluster, the node
  and disk size of each VM, the names of replicated VMs, and links from the nodes the job's VMs run on.

### Enterprise Manager / Veeam ONE

There is no official cmdlet that returns the Enterprise Manager a VBR is registered to, so the script uses:

1. `[Veeam.Backup.Core.SBackupOptions]::GetEnterpriseServerInfo()`: the EM registration stored on the VBR.
   This is an undocumented internal API and may change between versions.
2. A local service check: EM or Veeam ONE installed on the VBR server itself.
3. `-EnterpriseManager <host>`: manual fallback.

---

## Python version

```bash
# Recommended: find each component's ESXi host by querying vCenter directly (most accurate).
# Prompts for the passwords. --insecure because VBR uses a self-signed certificate by default.
python3 vbr_topology.py --host vbr01.corp.local --user 'CORP\veeam-admin' --insecure --vcenter-user 'readonly@vsphere.local'

# Without vCenter: component hosts are matched through the Veeam inventory; --em adds an Enterprise Manager
python3 vbr_topology.py --host vbr01.corp.local --user 'CORP\veeam-admin' --insecure --em em01.corp.local

# Password from an environment variable
VBR_PASSWORD='***' python3 vbr_topology.py --host 10.0.0.10 --user admin --insecure

# Offline: re-render an earlier scan (or, in a clone of the repository, the demo data sample_raw.json)
python3 vbr_topology.py --from-raw out/vbr01_20261028-093012/vbr_raw.json
```

| Option | Description |
|---|---|
| `--host`, `--port` | VBR server and REST port (default 9419) |
| `--user`, `--password` | VBR credentials (or `VBR_PASSWORD`, or the prompt) |
| `--insecure`, `--ca-bundle` | Skip TLS verification / use a custom CA bundle |
| `--api-version` | `x-api-version`, detected automatically by default (1.3 → 1.0) |
| `--em HOST` | Enterprise Manager host, repeatable. Also works with `--from-raw`. |
| `--em-user`, `--em-password` | EM credentials if different from VBR (or `EM_PASSWORD`) |
| `--vcenter-user` | Query vCenter directly for component hosts. A read-only vCenter account is enough. |
| `--vcenter-password` | vCenter password (or `VCENTER_PASSWORD`, or the prompt) |
| `--vcenter HOST` | vCenter address(es) to query, repeatable; default: the vCenters registered in VBR. If one rejects the login, the script asks for that vCenter's user and password (in a terminal only). |
| `--pve-user` | Read Proxmox VE (clusters, VMs' nodes and disk sizes), e.g. `auditor@pve`, or an API token `auditor@pve!scan`. Without it Proxmox VE is not read. |
| `--pve-password` | Proxmox VE password or token secret (or `PVE_PASSWORD`, or the prompt) |
| `--pve HOST` | Proxmox VE node(s) to query (`host` or `host:port`, default port 8006), repeatable, one per cluster is enough; default: the hosts of the Proxmox VE workers (the REST API lists no other Proxmox VE hosts) |
| `--placement-csv` | Manual component → host map |
| `--from-raw` | Render from a saved `vbr_raw.json` instead of connecting |
| `--lang` | Default report language: `zh-TW` (default) or `en` |
| `--out`, `--no-timestamp` | Output folder / overwrite instead of a per-run subfolder |

REST endpoints used:

| Item | Endpoint |
|---|---|
| Backup server | `GET /api/v1/serverInfo` |
| Managed servers (vCenter, ESXi, Hyper-V clusters and their hosts, Windows, Linux) | `GET /api/v1/backupInfrastructure/managedServers?includeNestedHosts=true` |
| File shares, object storage accounts, Entra ID tenants | `GET /api/v1/inventory/unstructuredDataServers`, `/api/v1/inventory/entraId/tenants` |
| Proxies, WAN accelerators | `GET /api/v1/backupInfrastructure/proxies`, `/wanAccelerators` |
| Repositories, capacity, SOBR | `GET /api/v1/backupInfrastructure/repositories`, `/repositories/states`, `/scaleOutRepositories` |
| Agent protection groups | `GET /api/v1/agents/protectionGroups` |
| Jobs and backups | `GET /api/v1/jobs`, `/api/v1/jobs/{id}`, `/api/v1/jobs/states`, `/api/v1/sessions`, `/api/v1/backups`, `/api/v1/backups/{id}/backupFiles`, `/api/v1/backupObjects`, `/api/v1/restorePoints` |
| Configuration backup | `GET /api/v1/configBackup` |
| vSphere inventory (placement) | `GET /api/v1/inventory/vmware/hosts/{vCenter}` (legacy), falling back to `POST /api/v1/inventory/{vCenter}` |

vCenter REST API, with `--vcenter-user` (vCenter 7.0 U2+ via `/api`; older vCenters via `/rest`):

| Item | Endpoint |
|---|---|
| Login / logout | `POST` / `DELETE /api/session` |
| ESXi hosts | `GET /api/vcenter/host` |
| VMs per host | `GET /api/vcenter/vm?hosts={host}` |
| Guest hostname / IPs (powered-on VMs with VMware Tools) | `GET /api/vcenter/vm/{vm}/guest/identity`, `/guest/networking/interfaces` |
| vCenter version | `GET /api/appliance/system/version` |

The machine running the script must reach vCenter on port 443. The VBR REST API only lists the vCenter
itself, not its ESXi hosts, so **without `--vcenter-user` the Python report shows no ESXi hosts** and can
only match components by VM name, if at all.

The Python version shows the vCenter version (with `--vcenter-user`), but not ESXi versions or plug-in
platform hosts (Proxmox VE, Nutanix AHV, HPE Morpheus VME): the VBR REST API does not return them. Proxmox
VE and Nutanix AHV jobs are listed from their backups (`/backups`: name and repository, without state,
sources or objects). Use the PowerShell version for the rest.

Proxmox VE API, with `--pve-user` (port 8006): `POST /api2/json/access/ticket` (login; not with an API
token), `GET /api2/json/version`, `/cluster/status`, `/cluster/resources?type=vm`. It adds the Proxmox VE nodes,
grouped by cluster, and the node and disk size of each VM in Proxmox VE jobs.

### Enterprise Manager

The VBR REST API does not expose the Enterprise Manager registration, so with Python:

- pass the EM with `--em <host>`. The script then logs in to the EM REST API (port 9398) and checks that this
  VBR is in its list of registered backup servers (`GET /api/backupServers`). If the login fails, the EM is
  still drawn, and the error is shown in its details.
- an EM installed on the VBR server itself is found automatically (port 9398 open on the VBR host).

---

## Which host each component runs on

Every component card (backup server, EM, proxies, repositories, tape and other servers) shows its host, for
example `ESXi: esx01.corp.local`. Anything not found shows as "Physical / unknown host". SOBR
cards summarize where their extents run. Hovering an ESXi host highlights every component on it.
The report also has a table grouped by host.

ESXi hosts are grouped by **vSphere cluster** (from the Veeam inventory: `Find-VBRViEntity` in
PowerShell, the inventory REST API in Python), with vCenter first and standalone hosts last. Click a
cluster title to collapse the cluster into one card, and that card to expand it again. With more than
12 clustered hosts, every cluster starts collapsed; links and hosted components of a collapsed cluster
go to its card.

Hovering a card also shows its **IP address**: the VM's guest IPs when PowerCLI (`-UsePowerCLI`) or the
vCenter REST API (`--vcenter-user`) matched it ("VM guest"), otherwise what DNS returns for its name on
the machine that builds the report ("DNS"). IPv4 addresses are preferred; loopback and link-local
addresses are left out.

Matching methods, highest priority first:

| Method | PowerShell | Python | Notes |
|---|---|---|---|
| Manual CSV | `-PlacementCsv` | `--placement-csv` | Columns `Component,Host,VM` (example below). |
| vCenter, guest hostname / IP | `-UsePowerCLI` | `--vcenter-user` | Matches the guest hostname and IP addresses. **Most accurate.** |
| Veeam inventory (default) | `Find-VBRViEntity` / `Find-VBRHvEntity` | inventory REST API | Matches the VM name. |

With the Veeam inventory, the VM name must match the component's hostname (FQDN or short name). Names that
are IP addresses are first resolved through DNS. Full names are tried first, then IP addresses, then short
names (the first label), so a VM named `VBR.WIN.Demo` does not catch a component named `vbr`. Components that are still not found are usually physical
servers, or VMs whose name differs from their hostname. Add those with the CSV, or use PowerCLI
(PowerShell) / `--vcenter-user` (Python).

A manual CSV lists the component (its name or IP as added to VBR), the ESXi host it runs on and,
optionally, its VM name:

```csv
Component,Host,VM
repo01.corp.local,esx03.corp.local,repo01
10.0.0.11,esx02.corp.local,proxy-a
```

To install PowerCLI, see [Before you start: install VMware PowerCLI](#before-you-start-install-vmware-powercli-recommended).
Without PowerCLI, the script falls back to the Veeam inventory automatically.

---

## How the data flow is worked out

- **VMware job**: source vCenter / ESXi → the job's proxies → target repository. With automatic proxy selection,
  every VMware proxy is linked (light green).
- **Hyper-V job**: on-host mode links the Hyper-V host straight to the repository, because the host runs the
  Data Mover itself. Off-host mode goes through the proxy.
- **Plug-in job** (Proxmox VE, Nutanix AHV, HPE Morpheus VME, PowerShell only): source host → repository,
  since the plug-in proxies cannot be read. When the job's source is not a registered host (for example a
  Proxmox cluster name), every host of that platform gets an inferred (dashed) link. With Proxmox VE
  credentials (both versions), the nodes the job's VMs run on are linked instead (automatic).
- **Agent job**: protection group → repository
- **Application plug-in job** (Microsoft SQL Server, Oracle RMAN, SAP HANA, MongoDB, SAP backint; Python with REST
  1.3-rev3 only):
  a "Veeam Plug-ins" card → repository, since the database servers are not in the diagram
- **File share job**: general-purpose proxies → repository, and repository → archive repository when the job
  keeps an archive (blue dashed line). A file backup copy: source job's repository → target repository
  (blue dashed line)
- **CDP policy** (PowerShell only): source host → CDP proxies → target host
- **Configuration backup**: listed in the Jobs table; its target repository and encryption show on the
  backup server card
- **Backup copy, replica, SOBR offload**: blue dashed line
- **SOBR extents**: merged into their SOBR. Click a SOBR card to show its tiers under it: performance
  extents (with their hosts), capacity tier and archive tier. Object storage cards show their connection
  mode: "Direct connection", or the gateway servers the data goes through (the first one and how many
  more; hover for the full list). Dedup appliances and NAS shares show "Gateway (auto)" when VBR picks
  the gateway, or their selected gateways, as the console's Host column.
- **Gateway servers**: a purple dotted line from the gateway server's proxy card to each repository whose
  data goes through it (object storage in Gateway mode, dedup appliances and NAS shares with selected
  gateways). Gateway servers without a proxy card, and automatic selection, show on the card only.
- **Sources without job information**: get a gray dashed "inferred" link to the proxies. ESXi hosts are skipped
  when a vCenter is present.
- **Managed servers without a role**: listed under "Other servers"
- **Not used**: a proxy, repository, SOBR or object storage that no job uses (as repository, target, proxy or
  data-flow link) and that holds no backups gets a gray **0** badge and a dashed card. A SOBR in use also uses
  its extents and tiers, and a gateway server is in use when its repository is. WAN accelerators and Cloud
  Connect service providers are not checked. Application plug-ins and standalone agents write without a VBR
  job, so a repository they use counts once it holds their backups. When the collector cannot read all jobs,
  nothing is marked.

## Jobs and protected objects

![Jobs table with one job expanded](https://raw.githubusercontent.com/RonTsai/veeam-util/main/vbr-topology/docs/images/report-jobs-en.png)

Each job also shows its target, retention (short-term: days or restore points), whether it encrypts its
backups, and its last run and last result (Success / Warning / Failed, or Running for a job that runs during
the scan), as the VBR console's Jobs view. The target is the repository or media pool; for replicas and CDP
policies it is the target host (with the repository that holds the metadata under it), and for SureBackup
jobs the virtual lab. A cell that the collector cannot read (for example the last run of an Entra ID tenant backup in PowerShell, or the retention of a plug-in
platform job in Python) shows "n/a" with a numbered note under the table that explains why; "—" means the
value does not apply or does not exist yet.

The **Backups** table lists the backups as the VBR console's Backups view does: one row per backup (storage
snapshots and backups whose job no longer exists included) with its job, repository, platform, creation
time, restore points, last backup and size on disk. Click a backup to see the same per object (a VM
backed up as two objects, for example after it was registered again, has two rows, as in the console).
Transaction log backups (SQL Server, PostgreSQL) are one more object of their backup, with their size and newest
log file; PowerShell also counts their restore points as the console does (one per database and log backup).
File share, object storage and Entra ID log backups have one object per share, bucket or tenant (no size in
PowerShell).
Orphaned, imported and exported backups come last, each under its own heading in the console's order: Disk (Orphaned)
(application plug-in backups whose job was deleted), Disk (Imported) (backups imported from another backup server) and
Exported (PowerShell only for the last two: the REST API does not tell them apart).

Click a job in the **Jobs** table to expand its protected objects: type, name, location, size, and
whether the object is included or excluded (excluded rows are struck through). The job's links stay
highlighted in the diagram until you click the job again, even while you hover other cards.

| Job type | PowerShell | Python (REST) |
|---|---|---|
| VMware, Hyper-V, Cloud Director, replica | `Get-VBRJobObject`, `Include` / `Exclude` entries (type from `TypeDisplayName`, full inventory path) | `virtualMachines.includes` / `excludes.vms` (location is the host name) |
| Plug-in (Proxmox VE, Nutanix AHV, HPE Morpheus VME) | `Get-VBRJobObject` (no location) | — (only the job, from `/backups`) |
| Agent | `BackupObject`: protection groups | `computers`: protection groups |
| Application plug-in | `Get-VBRApplicationBackupJob` (`BackupObject`) and `Get-VBRPluginJob` (the server in the job name) | REST 1.3-rev3: the server in the job name, or the servers in the names of the policy's backups |
| File share, object storage | `BackupObject`: shares and buckets, then their include / exclude File masks (and tag masks for buckets) | `objects`: the same |
| Backup copy | Source jobs and repositories | `sourceObjects` |
| SureBackup | Linked jobs, application group (with its VMs) and virtual lab | `linkedJobs` |
| Tape | Source jobs or file shares; the media pool is shown as the repository | — (PowerShell only) |

The **Include / Exclude** column matches the VBR job settings: for VM jobs, an excluded object is on the
job's **Exclusions** list; for file share jobs, the **File masks** (include and exclude) are listed as
`File mask` rows. Disk-level settings (which disks of a VM to process) are not shown as exclusions.

## Offline tests

```powershell
# PowerShell: fake Veeam cmdlets (also runs with pwsh 7 on macOS / Linux)
. .\test\Mock-VeeamCmdlets.ps1; .\Get-VBRTopology.ps1 -Server vbr01.corp.local -OutDir .\test\out_ps -NoTimestamp

# With fake PowerCLI as well (the vCenter password "bad" is rejected)
. .\test\Mock-PowerCLI.ps1; .\Get-VBRTopology.ps1 -Server vbr01.corp.local -OutDir .\test\out_ps -NoTimestamp -UsePowerCLI

# With the fake Proxmox VE API (in Mock-VeeamCmdlets.ps1; the password "bad" is rejected)
$p = New-Object PSCredential("auditor@pve", (ConvertTo-SecureString "x" -AsPlainText -Force))
.\Get-VBRTopology.ps1 -Server vbr01.corp.local -OutDir .\test\out_ps -NoTimestamp -PveCredential $p
```

Use a new PowerShell window afterwards: the fake cmdlets stay loaded and hide the real Veeam ones until
the window is closed.

```bash
# Python: offline, from the demo data
python3 vbr_topology.py --from-raw sample_raw.json --out demo_out --no-timestamp

# Python: HTTPS mock of the VBR, EM and vCenter REST APIs (needs a self-signed cert)
openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem -days 2 -subj /CN=localhost
python3 test/mock_vbr_rest.py cert.pem key.pem 19419 19398 19443 19406 &   # VBR, EM, vCenter and Proxmox VE mocks
EM_REST_PORT=19398 VBR_PASSWORD=x VCENTER_PASSWORD=x PVE_PASSWORD=x python3 vbr_topology.py --host localhost --port 19419 \
  --user admin --insecure --em localhost --vcenter-user ro@vsphere.local --vcenter localhost:19443 \
  --pve-user auditor@pve --pve localhost:19406
```

## Known limitations

See "Known limitations" at the top of [CHANGELOG.md](CHANGELOG.md).
