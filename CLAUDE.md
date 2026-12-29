# veeam-util: notes for Claude

Utilities for Veeam Backup & Replication. Author: Ron Tsai @Veeam Taiwan.
Code, comments, console output and docs are in English.
The maintainer's personal working rules and lab notes are in `CLAUDE.local.md` (git-ignored), when present.

## Rules for every change

- **Never commit real environment data**: host names, IPs, user names, passwords, or scan output
  (`out/`, `vbr_raw.json`). Use `corp.local` style examples. Before committing, grep for anything
  that looks like a real host or IP.
- **Lab credentials live only in local, git-ignored files** (`*.local.md`, `*.local.ps1`,
  `*.local.env`). Never copy them into tracked files, commit messages or reports. If a credential is
  needed, ask the user, or read it from such a file or from an environment variable
  (`VBR_PASSWORD`, `EM_PASSWORD`, `VCENTER_PASSWORD`).
- Record changes under "Unreleased" in the tool's CHANGELOG. Releases are tagged `<tool>-vX.Y.Z`
  (for example `vbr-topology-v1.0.0`) and marked pre-release; only the maintainer publishes them.
  Each vbr-topology release gets an asset `vbr-topology-vX.Y.Z.zip` with only the files needed to run
  at the zip's top level, no folder (File Explorer's Extract All makes the folder; with a folder inside, it would
  nest two). When the file list changes, update it here and in the README's "Files" section:
  ```bash
  git archive --format=zip -o vbr-topology-vX.Y.Z.zip vbr-topology-vX.Y.Z:vbr-topology \
    Get-VBRTopology.ps1 vbr_topology.py template.html README.md CHANGELOG.md
  gh release upload vbr-topology-vX.Y.Z vbr-topology-vX.Y.Z.zip
  ```

## vbr-topology design rules

- **Read-only.** Only `Get-*` / `Find-*` cmdlets, and only REST reads (plus login / logout, and the
  read-only inventory browser POST). Proxmox VE (only with `-PveCredential` / `--pve-user`; without them it is not
  read and nothing is asked): only `POST /access/ticket` and GETs. Never add anything that changes VBR, vCenter or
  Proxmox VE.
- **Keep the two collectors in parity.** Both produce the same model:
  - `nodes[]`: `id, kind, name, sub, badges, details`, optionally `placement, runsOn, usage,
    inSobr, extents, capacity, archive, placeLabel, cluster` (`cluster`: `{name, vcenter}` on ESXi hosts, `{name, platform}` on Proxmox VE nodes;
    `capacity` / `archive`: a SOBR's object storage node ids)
  - `kind` is one of `backup, em, vone, agent, hv_host, vi_host, ext_host, proxy, repo, sobr, object, server`
    (`ext_host`: plug-in platforms such as Proxmox VE; PowerShell only, the REST API does not return them)
  - `links[]`: `source, target, kind (data | auto | copy | inferred | gateway), jobs` (`gateway`: a gateway
    server's proxy card to a repository whose data goes through it, no jobs)
  - `jobs[]`: `name, type, disabled, repository, sources, proxies, objects`, optionally `typeDetail, target, lastRun,
    lastResult, retention, gfs, encrypted, unavailable` (`type`: the VBR console's Jobs view name; `typeDetail`: what
    that name leaves out, such as a backup copy's mode; `target`: a replica's or CDP policy's target host, a
    SureBackup job's virtual lab, shown instead of `repository`; `lastRun`: `yyyy-MM-dd HH:mm`;
    `lastResult`: `Success | Warning | Failed`, `Running` for a job running at scan time, `N/A` for policies the
    agent manages; `retention`: `7 days`, `14 restore points`, `1 year`;
    `gfs`: `{weekly, monthly, yearly}`, the GFS backups kept, only the enabled ones; `encrypted`: bool;
    `unavailable`: `{field: note code}` for cells the collector cannot read, shown as "n/a" with the footnote
    `note_<code>` from `template.html`'s `I18N`)
  - `backups[]`: `name, job, created, repository, platform`, optionally `restorePoints, lastBackup, onDisk, state, group`,
    and `objects[]` (`name`, optionally `restorePoints, lastBackup, onDisk`), as the VBR console's Backups view
    (`created` / `lastBackup`: `yyyy-MM-dd HH:mm`; `onDisk`: bytes; `state`: `imported` for the console's Disk (Imported), `orphaned` for its Disk (Orphaned) (application plug-in backups only), `exported` for its Exported type; `group`: an application plug-in backup's
    application, `Microsoft SQL | Oracle RMAN | SAP HANA`, under which the console lists it)
    (`objects[]`: `name, type, location, size, excluded`, optionally `unavailable` as for jobs (`location`, `size`),
    the job's protected objects)
  - `warnings[]`, `vbr`, `lang` (`vbr`: `name, base, apiVersion, build, collectedAt, toolVersion`, optionally
    `toolCommit`: this tool's version and, in a git clone, its commit, shown in the report header; `jobsUnavailable`:
    true when not all jobs could be read, so no proxy or repository is marked as not used;
    `backupsUnavailable`: `{state: note code}` when the collector cannot tell a backup state, such as `imported` or `exported`,
    shown as an Imported heading with "n/a" and the footnote `note_<code>`)
- **i18n.** Collectors write English only. All on-screen text lives in `template.html`:
  `I18N` for UI strings, `DATA_ZH` / `DATA_ZH_RULES` for collector text. Whenever a collector
  emits new display text, add its Traditional Chinese translation there.
- **Python: standard library only**, Python 3.8+.
- **PowerShell: must run on Windows PowerShell 5.1.** No `??`, no ternary operator, no
  `?.`. Save `.ps1` files as UTF-8 with BOM.
- One cmdlet or endpoint failing must not stop the scan: catch the error, add a warning, carry on.
- Each run writes to `out/<vbr>_<time>/` unless `-NoTimestamp` / `--no-timestamp` is given.

## Testing

PowerShell, with fake Veeam cmdlets (works with `pwsh` on Linux too):

```powershell
cd vbr-topology
. ./test/Mock-VeeamCmdlets.ps1; ./Get-VBRTopology.ps1 -Server vbr01.corp.local -OutDir ./test/out_ps -NoTimestamp

# With fake PowerCLI as well (a VM without a host; the vCenter password "bad" is rejected)
. ./test/Mock-PowerCLI.ps1; ./Get-VBRTopology.ps1 -Server vbr01.corp.local -OutDir ./test/out_ps -NoTimestamp -UsePowerCLI
```

Python, offline and against the HTTPS mocks of the VBR, EM and vCenter REST APIs:

```bash
cd vbr-topology
python3 vbr_topology.py --from-raw sample_raw.json --out /tmp/out --no-timestamp
openssl req -x509 -newkey rsa:2048 -nodes -keyout /tmp/key.pem -out /tmp/cert.pem -days 2 -subj /CN=localhost
python3 test/mock_vbr_rest.py /tmp/cert.pem /tmp/key.pem 19419 19398 19443 &
EM_REST_PORT=19398 VBR_PASSWORD=x VCENTER_PASSWORD=x python3 vbr_topology.py --host localhost --port 19419 \
  --user admin --insecure --em localhost --vcenter-user ro@vsphere.local --vcenter localhost:19443 --out /tmp/out
```

Mock env switches: `MOCK_IP_PROXY`, `MOCK_VC_OLD`, `MOCK_EMPTY_PARENT`, `MOCK_NO_LEGACY`, `MOCK_NO_BROWSER`,
`MOCK_JOBS_500`, `MOCK_REV3` (REST 1.3-rev3, as on VBR v13.2).
Proxmox VE: a 6th port for `mock_vbr_rest.py` (then `--pve-user auditor@pve --pve localhost:<port>`, `PVE_PASSWORD=x`);
in PowerShell, `Mock-VeeamCmdlets.ps1` fakes the API for `-PveCredential` (password "bad" is rejected).
Check the report in both languages (`topology.html?lang=en` / `?lang=zh`) with Playwright.

Check a result (both collectors' models side by side, and both report pages in headless Chrome: legend and cards
inside the diagram, every link drawn, every n/a with its note; exit code 1 on a hard error):

```bash
python3 test/check_report.py <result-dir> [--prev <older-result-dir>] [--commit <sha>] [--shots <dir>]
python3 test/check_report.py --ps test/out_ps/topology.json --py /tmp/out/topology.json
```

### Example report and README images

When a change alters what the report shows (`template.html`, the model, the mocks), rebuild
`vbr-topology/docs/example.html` and `docs/images/*.png` in the same change: see the skill
`.claude/skills/rebuild-example-report`.

The mocks follow the documented API shapes, but real responses can differ. The code is tested on a
real lab (VBR v13.1 and v13.2, vCenter 8.0.3, ESXi 7.0.3 and 8.0.3). When something fails on a real server, ask
for the console output or the relevant part of `vbr_raw.json`, with names masked.

## Open items

See "Known limitations" in `vbr-topology/CHANGELOG.md`.
