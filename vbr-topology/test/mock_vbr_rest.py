"""
Minimal HTTPS mock of the VBR REST API (and the EM REST API) for offline tests.

  python3 test/mock_vbr_rest.py <cert.pem> <key.pem> <vbr_port> <em_port> [<vcenter_port> [<pve_port>]]

Env: MOCK_IP_PROXY=1 registers one proxy by IP; MOCK_VC_OLD=1 makes vCenter serve only /rest;
MOCK_JOBS_500=1 makes /jobs fail with HTTP 500 for any page that holds the third job (as VBR does for a job it
cannot serialize).
MOCK_REV3=1 serves REST 1.3-rev3 (VBR 13.2) as the lab did: application plug-in platform names, application plug-in /
HPE Morpheus VME / Hyper-V replication jobs in /jobs/states, /jobs failing on the jobs it does not describe (HTTP 400
for plug-in jobs, 500 for the Hyper-V replication job, whose type is Unknown), corrupted restore points, the
Application Backup Repository endpoint, a file share backup without backup files, a disabled job whose state has
a result but no lastRun, and a Hyper-V VM in a cluster (the member host only in its urn).
The vCenter mock rejects the password "bad". The Proxmox VE mock (sample_raw.json "pve") rejects it too, and accepts
an API token (Authorization: PVEAPIToken=...) or the ticket cookie.

Serves the objects from sample_raw.json plus a legacy vSphere inventory.
"""
import base64
import fnmatch
import json
import os
import re
import ssl
import sys
import threading
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = json.load(open(os.path.join(HERE, "..", "sample_raw.json"), encoding="utf-8"))
if os.environ.get("MOCK_IP_PROXY"):
    RAW["proxies"][0]["name"] = "10.0.0.11"
    next(m for m in RAW["managedServers"] if m["id"] == "ms-px1")["name"] = "10.0.0.11"
# REST 1.3-rev3: what /jobs fails on (job id -> HTTP code, message); these jobs are listed in /jobs at their position
JOBS_FAIL = {}
API_VERSION = "1.2-rev1"
if os.environ.get("MOCK_REV3"):
    API_VERSION = "1.3-rev3"
    for b in RAW["backups"]:
        if b.get("platformName") == "CustomPlatform":
            b.update(platformName="MicrosoftSql", jobType="MSSQLPluginBackup")
    for p in RAW["restorePoints"]:
        p["isCorrupted"] = False
    # A corrupted point of web01, which is in two backups (so counted from the files): AHV-Daily shows 2, not 3
    RAW["restorePoints"].append({"id": "b-ahv-o0-p0", "isCorrupted": True})
    # A file share backup: no backup files; its newest restore point ("<share> Id: <n>") gives its last backup
    RAW["backups"].append({"id": "b-nas", "name": "NAS-Shares", "jobId": "j7", "platformName": "UnstructuredData",
                           "jobType": "FileBackup", "repositoryId": "r-1", "creationTime": "2026-09-01T19:00:00-07:00"})
    RAW["backupObjects"].append({"id": "o-share", "name": "\\\\fs01\\projects", "backupId": "b-nas", "type": "Directory",
                                 "platformName": "UnstructuredData", "restorePointsCount": 2})
    RAW["restorePoints"] += [{"id": f"b-nas-p{i}", "backupId": "b-nas", "name": f"\\\\fs01\\projects Id: {i}",
                              "creationTime": t, "isCorrupted": False}
                             for i, t in ((1, "2026-10-26T19:00:00-07:00"), (2, "2026-10-27T19:00:00-07:00"))]
    RAW["applicationBackupRepositories"] = [{"id": "abr-1", "name": "Application Backup Repository",
                                             "description": "Created by Veeam Backup", "hostId": "ms-abr1"}]
    RAW["jobStates"] += [
        {"id": "app1", "name": "SQL-AG-Plugin", "type": "MsSqlBackupPolicy", "status": "Enabled", "repositoryId": "r-1",
         "repositoryName": "Repo01-ReFS", "lastRun": "2026-10-27T21:00:00-07:00", "lastResult": "Success", "objectsCount": 1},
        {"id": "plug1", "name": "sap01 SAP backint backup (Repo01-ReFS)", "type": "SapHanaBackintBackup", "status": "Enabled",
         "repositoryId": "r-1", "lastRun": "2026-10-27T20:15:00-07:00", "lastResult": "Success"},
        {"id": "j13", "name": "Proxmox-Daily", "type": "ProxmoxBackupJob", "status": "Disabled", "repositoryId": "r-1",
         "lastRun": "2026-10-26T23:00:00-07:00", "lastResult": "Success"},
        {"id": "j18", "name": "Morpheus-Daily", "type": "HpeVmeBackupJob", "status": "Enabled", "repositoryId": "r-1",
         "lastRun": "2026-10-27T22:30:00-07:00", "lastResult": "Warning"},
        {"id": "j19", "name": "HyperV - Replication", "type": "Unknown", "status": "Enabled",
         "lastRun": "2026-10-27T23:30:00-07:00", "lastResult": "Success"}]
    JOBS_FAIL = {"j13": (400, "Specify job of supported platform type."), "j18": (400, "Specify job of supported platform type."),
                 "plug1": (400, "Specify job of supported platform type."),
                 "j19": (500, "ServiceUnavailable Specified argument was out of the range of valid values. (Parameter 'Type 0 doesn't exist')")}
    # A disabled job: /jobs/states gives its last result and session id but no lastRun (the console shows the result
    # without a time)
    for x in RAW["jobStates"]:
        if x["id"] == "j2":
            x.update({"status": "Disabled", "sessionId": "s-dev", "lastResult": "Success"})
            x.pop("lastRun", None)
    # A Hyper-V VM in a cluster: hostName is the cluster, the member host is only in the urn
    next(j for j in RAW["jobs"] if j["id"] == "j3")["virtualMachines"]["includes"].append(
        {"inventoryObject": {"hostName": "hvclu01.corp.local", "name": "app01", "type": "VirtualMachine",
                             "platform": "HyperV", "urn": "Host:HVNODE01;Vm:app01", "size": "0 B"}})
    jobs = RAW["jobs"]
    RAW["jobs"] = jobs[:3] + [{"id": "j19"}, {"id": "j13"}] + jobs[3:] + [
        {"id": "app1", "name": "SQL-AG-Plugin", "type": "MsSqlBackupPolicy", "isDisabled": False}, {"id": "j18"}, {"id": "plug1"}]
PATHS = {
    "/api/v1/serverInfo": "serverInfo",
    "/api/v1/backupInfrastructure/managedServers": "managedServers",
    "/api/v1/backupInfrastructure/proxies": "proxies",
    "/api/v1/backupInfrastructure/proxies/states": "proxyStates",
    "/api/v1/backupInfrastructure/repositories": "repositories",
    "/api/v1/backupInfrastructure/repositories/states": "repositoryStates",
    "/api/v1/backupInfrastructure/scaleOutRepositories": "scaleOutRepositories",
    "/api/v1/agents/protectionGroups": "protectionGroups",
    "/api/v1/jobs": "jobs",
    "/api/v1/backups": "backups",
    "/api/v1/inventory/unstructuredDataServers": "unstructuredDataServers",
    "/api/v1/inventory/entraId/tenants": "entraIdTenants",
    "/api/v1/configBackup": "configBackup",
    "/api/v1/backupObjects": "backupObjects",
    "/api/v1/restorePoints": "restorePoints",
    "/api/v1/jobs/states": "jobStates",
    "/api/v1/backupInfrastructure/applicationBackupRepositories": "applicationBackupRepositories",
}
# vCenter inventory: host -> VMs
# "VBR01.WIN.Demo" comes first and its first label is "vbr01": the backup server must still match
# VM vbr01 by its exact name
INVENTORY = {"esx02.corp.local": ["VBR01.WIN.Demo", "vbrpx02.corp.local", "lhr01", "app-sql01"],
             "esx01.corp.local": ["vbr01", "em01", "vbrpx01"]}
CLUSTERS = {"esx01.corp.local": "Prod-Cluster", "esx02.corp.local": "DR-Cluster"}   # host -> cluster


class VbrHandler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def send_json(self, obj, code=200, headers=None):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def page(self, items, q):
        skip, limit = int(q.get("skip", ["0"])[0]), int(q.get("limit", ["500"])[0])
        self.send_json({"data": items[skip:skip + limit], "pagination": {"total": len(items), "skip": skip, "count": len(items[skip:skip + limit])}})

    def do_POST(self):
        if self.path == "/api/oauth2/token":
            self.rfile.read(int(self.headers.get("Content-Length", 0)))
            return self.send_json({"access_token": "t"}) if self.headers.get("x-api-version") == API_VERSION else self.send_json({}, 400)
        if self.path == "/api/oauth2/logout":
            return self.send_json({})
        if self.path == "/api/v1/inventory/vcsa01.corp.local" and not os.environ.get("MOCK_NO_BROWSER"):
            # New inventory browser: flat object list with parent references
            spec = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
            cids = {c: f"domain-c{k}" for k, c in enumerate(sorted(set(CLUSTERS.values())))}
            items = [{"inventoryObject": {"type": "Cluster", "name": c, "objectId": i}} for c, i in cids.items()]
            for i, (h, vms) in enumerate(INVENTORY.items()):
                # like v13: the cluster is in the URN, not in a parent reference
                items.append({"inventoryObject": {"type": "Host", "name": h, "objectId": f"host-{i}",
                                                  "urn": f"vc:vcsa01.corp.local;cluster:{cids[CLUSTERS[h]]};esx:host-{i}"}})
                items += [{"inventoryObject": {"type": "VirtualMachine", "name": vm, "objectId": f"vm-{i}-{j}", "parentId": f"host-{i}"}}
                          for j, vm in enumerate(vms)]
            p = spec.get("pagination", {})
            skip, limit = p.get("skip", 0), p.get("limit", 500)
            return self.send_json({"data": items[skip:skip + limit], "pagination": {"total": len(items)}})
        self.send_json({}, 404)

    def do_GET(self):
        if self.headers.get("Authorization") != "Bearer t":
            return self.send_json({}, 401)
        u = urllib.parse.urlparse(self.path)
        q = urllib.parse.parse_qs(u.query)
        if u.path == "/api/v1/jobs" and os.environ.get("MOCK_JOBS_500"):
            skip, limit = int(q.get("skip", ["0"])[0]), int(q.get("limit", ["500"])[0])
            if skip <= 2 < skip + limit:
                return self.send_json({"errorCode": "UnknownError", "message": "Object reference not set to an instance of an object."}, 500)
        if u.path == "/api/v1/jobs" and JOBS_FAIL:
            skip, limit = int(q.get("skip", ["0"])[0]), int(q.get("limit", ["500"])[0])
            fails = [JOBS_FAIL[j["id"]] for j in RAW["jobs"][skip:skip + limit] if j["id"] in JOBS_FAIL]
            if fails:
                code, msg = max(fails)
                return self.send_json({"errorCode": "Error", "message": msg}, code)
        m = re.match(r"^/api/v1/jobs/([^/]+)$", u.path)
        if m and JOBS_FAIL and m.group(1) != "states":
            if m.group(1) in JOBS_FAIL:
                code, msg = JOBS_FAIL[m.group(1)]
                return self.send_json({"errorCode": "Error", "message": msg}, code)
            job = next((j for j in RAW["jobs"] if j["id"] == m.group(1)), None)
            return self.send_json(job) if job else self.send_json({}, 404)
        if u.path in PATHS and PATHS[u.path] in RAW:
            v = RAW[PATHS[u.path]]
            return self.page(v, q) if isinstance(v, list) else self.send_json(v)
        m = re.match(r"^/api/v1/sessions/([^/]+)$", u.path)
        if m:
            sess = next((x for x in RAW.get("sessions", []) if x.get("id") == m.group(1)), None)
            return self.send_json(sess) if sess else self.send_json({}, 404)
        if u.path == "/api/v1/sessions":
            items = [x for x in RAW.get("sessions", [])
                     if ("jobIdFilter" not in q or x.get("jobId") == q["jobIdFilter"][0])
                     and ("typeFilter" not in q or x.get("sessionType") in q["typeFilter"])
                     and ("nameFilter" not in q or ("\\*" not in q["nameFilter"][0]   # VBR: "\\*" matches nothing
                                                    and fnmatch.fnmatchcase(x.get("name") or "", q["nameFilter"][0])))]
            return self.page(sorted(items, key=lambda x: x["creationTime"], reverse=True), q)
        m = re.match(r"^/api/v1/backups/([^/]+)/backupFiles$", u.path)
        if m:
            return self.page(RAW.get("backupFiles", {}).get(m.group(1), []), q)
        if u.path == "/api/v1/inventory/vmware/hosts/vcsa01.corp.local" and not os.environ.get("MOCK_NO_LEGACY"):
            t = q.get("typeFilter", [""])[0]
            if t == "Cluster":
                items = [{"type": "Cluster", "hostName": "vcsa01.corp.local", "name": c} for c in sorted(set(CLUSTERS.values()))]
            elif t == "Host" and "parentContainerNameFilter" in q:
                c = q["parentContainerNameFilter"][0]
                items = [{"type": "Host", "hostName": "vcsa01.corp.local", "name": h} for h in INVENTORY if CLUSTERS.get(h) == c]
            elif t == "Host":
                items = [{"type": "Host", "hostName": "vcsa01.corp.local", "name": h} for h in INVENTORY]
            elif "parentContainerNameFilter" in q and os.environ.get("MOCK_EMPTY_PARENT"):
                items = []   # like v13: VMs are not direct children of hosts
            elif "parentContainerNameFilter" in q:
                parent = q["parentContainerNameFilter"][0]
                items = [{"type": "VirtualMachine", "hostName": "vcsa01.corp.local", "name": vm} for vm in INVENTORY.get(parent, [])]
            else:
                items = [{"type": "VirtualMachine", "hostName": "vcsa01.corp.local", "name": vm} for vms in INVENTORY.values() for vm in vms]
            return self.page(items, q)
        self.send_json({}, 404)


class EmHandler(VbrHandler):
    def do_POST(self):
        if self.path.startswith("/api/sessionMngr/") and self.headers.get("Authorization", "").startswith("Basic "):
            return self.send_json({}, 201, {"X-RestSvcSessionId": "sid"})
        self.send_json({}, 401)

    def do_GET(self):
        if self.headers.get("X-RestSvcSessionId") != "sid":
            return self.send_json({}, 401)
        if self.path.startswith("/api/backupServers"):
            return self.send_json({"BackupServers": [{"Name": "vbr01.corp.local"}, {"Name": "vbr-dr.corp.local"}]})
        self.send_json({}, 404)


# vCenter: VM names differ from guest hostnames on purpose, to test guest matching
VC_HOSTS = {"host-1": "esx01.corp.local", "host-2": "esx02.corp.local", "host-3": "esx03.corp.local"}
VC_VMS = [  # id, name, host id, power, guest hostname, ips
    ("vm-1", "VBR-Server", "host-1", "POWERED_ON", "vbr01.corp.local", ["10.0.0.10"]),
    ("vm-2", "EM-01", "host-1", "POWERED_ON", "em01", ["10.0.0.20"]),
    ("vm-3", "proxy-a", "host-2", "POWERED_ON", None, ["10.0.0.11"]),
    ("vm-4", "vbrpx02.corp.local", "host-2", "POWERED_ON", "vbrpx02.corp.local", ["10.0.0.12"]),
    ("vm-5", "LHR-01", "host-3", "POWERED_ON", "lhr01.corp.local", ["10.0.0.31"]),
    ("vm-6", "old-template", "host-3", "POWERED_OFF", None, []),
]


class VCenterHandler(VbrHandler):
    def wrap(self, obj):
        return {"value": obj} if self.path.startswith("/rest") else obj

    def do_POST(self):
        old = bool(os.environ.get("MOCK_VC_OLD"))
        if self.path == "/api/session" and old:
            return self.send_json({}, 404)
        if self.path in ("/api/session", "/rest/com/vmware/cis/session"):
            auth = self.headers.get("Authorization", "")
            pw = base64.b64decode(auth[6:]).decode().partition(":")[2] if auth.startswith("Basic ") else None
            ok = pw is not None and pw != "bad"
            return self.send_json(self.wrap("vc-sid"), 201) if ok else self.send_json({}, 401)
        self.send_json({}, 404)

    def do_DELETE(self):
        self.send_json({})

    def do_GET(self):
        if self.headers.get("vmware-api-session-id") != "vc-sid":
            return self.send_json({}, 401)
        u = urllib.parse.urlparse(self.path)
        q = urllib.parse.parse_qs(u.query)
        p = u.path.replace("/rest/", "/api/", 1)
        if p == "/api/appliance/system/version":
            return self.send_json(self.wrap({"product": "VMware vCenter Server", "version": "8.0.3.00400",
                                             "build": "24322831", "type": "vCenter Server with an embedded Platform Services Controller"}))
        if p == "/api/vcenter/host":
            return self.send_json(self.wrap([{"host": k, "name": v, "connection_state": "CONNECTED", "power_state": "POWERED_ON"}
                                             for k, v in VC_HOSTS.items()]))
        if p == "/api/vcenter/vm":
            hid = (q.get("hosts") or q.get("filter.hosts") or [""])[0]
            return self.send_json(self.wrap([{"vm": i, "name": n, "power_state": pw} for i, n, h, pw, _, _ in VC_VMS if h == hid]))
        for i, n, h, pw, gh, ips in VC_VMS:
            if p == f"/api/vcenter/vm/{i}/guest/identity":
                if pw != "POWERED_ON":
                    return self.send_json({}, 503)
                return self.send_json(self.wrap({"host_name": gh or "", "ip_address": ips[0] if ips else None}))
            if p == f"/api/vcenter/vm/{i}/guest/networking/interfaces":
                return self.send_json([{"ip": {"ip_addresses": [{"ip_address": a} for a in ips]}}])
        self.send_json({}, 404)


PVE = next(iter((RAW.get("pve") or {}).values()), {})


class PveHandler(VbrHandler):
    def do_POST(self):
        if self.path == "/api2/json/access/ticket":
            form = urllib.parse.parse_qs(self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode())
            if (form.get("password") or [""])[0] in ("", "bad"):
                return self.send_json({"data": None}, 401)
            return self.send_json({"data": {"ticket": "PVE:mock@pve:0000::ticket", "CSRFPreventionToken": "x",
                                            "username": form["username"][0]}})
        self.send_json({"data": None}, 501)

    def do_GET(self):
        auth = self.headers.get("Authorization", "")
        if "PVEAuthCookie=PVE:mock@pve" not in self.headers.get("Cookie", "") and \
                not (auth.startswith("PVEAPIToken=") and not auth.endswith("=bad")):
            return self.send_json({"data": None}, 401)
        u = urllib.parse.urlparse(self.path)
        m = re.match(r"^/api2/json/nodes/([^/]+)/version$", u.path)
        if m:   # each node's own version
            v = (PVE.get("nodeVersions") or {}).get(urllib.parse.unquote(m.group(1)))
            return self.send_json({"data": {"version": v}} if v else {"data": None}, 200 if v else 404)
        data = {"/api2/json/version": PVE.get("version"), "/api2/json/cluster/status": PVE.get("clusterStatus"),
                "/api2/json/cluster/resources": PVE.get("vms") if "type=vm" in u.query else None}.get(u.path)
        if data is None:
            return self.send_json({"data": None}, 501)
        self.send_json({"data": data})


def serve(handler, port, ctx):
    ThreadingHTTPServer.request_queue_size = 64   # the collectors send up to 8 parallel requests
    srv = ThreadingHTTPServer(("127.0.0.1", port), handler)
    srv.socket = ctx.wrap_socket(srv.socket, server_side=True)
    srv.serve_forever()


if __name__ == "__main__":
    cert, key, vbr_port, em_port = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(cert, key)
    if len(sys.argv) > 5:
        threading.Thread(target=serve, args=(VCenterHandler, int(sys.argv[5]), ctx), daemon=True).start()
    if len(sys.argv) > 6:
        threading.Thread(target=serve, args=(PveHandler, int(sys.argv[6]), ctx), daemon=True).start()
    threading.Thread(target=serve, args=(EmHandler, em_port, ctx), daemon=True).start()
    serve(VbrHandler, vbr_port, ctx)
