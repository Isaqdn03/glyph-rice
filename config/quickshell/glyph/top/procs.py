#!/usr/bin/env python3
"""Processes for the shell's top window (top/Top.qml): one JSON line per tick on stdout, only while the window is open.

Processes are grouped into apps: a child joins its parent's group when both run the same executable (Firefox's content
processes, Steam's web helpers), except for generic hosts (interpreters, shells, Wine), where the name has to match too.
Memory is private (resident minus shared, as GNOME's monitor counts it), CPU a share of the whole machine.
GPU per process from NVML when there's an NVIDIA card; windows from hyprctl when Hyprland runs."""
import ctypes
import glob
import json
import os
import pwd
import subprocess
import sys
import time

TICK = float(sys.argv[1]) if sys.argv[1:2] and sys.argv[1][0].isdigit() else 1.5
PAGE = os.sysconf("SC_PAGE_SIZE")
NCPU = os.cpu_count() or 1
ME = os.getuid()
GENERIC = {"bash", "sh", "dash", "fish", "zsh", "env", "sudo", "bwrap", "srt-bwrap", "pv-adverb", "reaper", "timeout",
           "nice", "ionice", "flatpak-spawn", "systemd-run", "uv", "gamemoderun", "mangohud"}
HOSTS = ("python", "perl", "ruby", "node", "java", "lua", "wine", "bun", "deno")


def read(path, default=""):
    try:
        with open(path, errors="replace") as f:  # a command line isn't always UTF-8
            return f.read()
    except OSError:
        return default


def generic(exe):
    b = os.path.basename(exe or "")
    return not b or b in GENERIC or b.startswith(HOSTS) or b.endswith("-preloader")


def hwmon(names, labels=()):
    for d in sorted(glob.glob("/sys/class/hwmon/hwmon*")):
        if read(d + "/name").strip() not in names:
            continue
        ins = sorted(glob.glob(d + "/temp*_input"))
        for i in ins:
            if read(i.replace("_input", "_label")).strip() in labels:
                return i
        if ins:
            return ins[0]
    return None


# --- NVML -------------------------------------------------------------------------------------------------------

class Util(ctypes.Structure):
    _fields_ = [("gpu", ctypes.c_uint), ("memory", ctypes.c_uint)]


class Mem(ctypes.Structure):
    _fields_ = [("total", ctypes.c_ulonglong), ("free", ctypes.c_ulonglong), ("used", ctypes.c_ulonglong)]


class Temp(ctypes.Structure):
    _fields_ = [("version", ctypes.c_uint), ("sensorType", ctypes.c_int), ("temperature", ctypes.c_int)]


class Info(ctypes.Structure):  # nvmlProcessInfo_t (v2/v3 layout)
    _fields_ = [("pid", ctypes.c_uint), ("used", ctypes.c_ulonglong), ("gi", ctypes.c_uint), ("ci", ctypes.c_uint)]


class Sample(ctypes.Structure):  # nvmlProcessUtilizationSample_t
    _fields_ = [("pid", ctypes.c_uint), ("ts", ctypes.c_ulonglong), ("sm", ctypes.c_uint), ("mem", ctypes.c_uint),
                ("enc", ctypes.c_uint), ("dec", ctypes.c_uint)]


class Gpu:
    """No NVIDIA card or driver: `h` stays None and the window hides everything GPU."""

    def __init__(self):
        self.h, self.seen = None, 0
        try:
            lib = ctypes.CDLL("libnvidia-ml.so.1")
            h = ctypes.c_void_p()
            if lib.nvmlInit_v2() == 0 and lib.nvmlDeviceGetHandleByIndex_v2(0, ctypes.byref(h)) == 0:
                self.lib, self.h = lib, h
                name = ctypes.create_string_buffer(96)
                self.name = name.value.decode() if lib.nvmlDeviceGetName(h, name, 96) == 0 else "GPU"
        except (OSError, AttributeError):
            pass

    def temp(self):
        if hasattr(self.lib, "nvmlDeviceGetTemperatureV"):
            t = Temp(version=ctypes.sizeof(Temp) | 1 << 24)
            if self.lib.nvmlDeviceGetTemperatureV(self.h, ctypes.byref(t)) == 0:
                return t.temperature
        t = ctypes.c_uint()
        return t.value if self.lib.nvmlDeviceGetTemperature(self.h, 0, ctypes.byref(t)) == 0 else None

    def summary(self):
        u, m, w = Util(), Mem(), ctypes.c_uint()
        ok = self.lib.nvmlDeviceGetUtilizationRates(self.h, ctypes.byref(u)) == 0
        mem = self.lib.nvmlDeviceGetMemoryInfo(self.h, ctypes.byref(m)) == 0
        watts = self.lib.nvmlDeviceGetPowerUsage(self.h, ctypes.byref(w)) == 0
        return {"name": self.name, "load": u.gpu / 100 if ok else 0, "used": m.used if mem else 0,
                "total": m.total if mem else 0, "w": w.value / 1000 if watts else 0, "t": self.temp()}

    def memory(self):
        out = {}
        for fn in ("nvmlDeviceGetGraphicsRunningProcesses_v3", "nvmlDeviceGetComputeRunningProcesses_v3"):
            f = getattr(self.lib, fn, None)
            if not f:
                continue
            n = ctypes.c_uint(0)
            if f(self.h, ctypes.byref(n), None) not in (0, 7) or not n.value:
                continue
            n = ctypes.c_uint(n.value + 16)
            arr = (Info * n.value)()
            if f(self.h, ctypes.byref(n), arr) != 0:
                continue
            for i in range(n.value):
                used = arr[i].used
                out[arr[i].pid] = max(out.get(arr[i].pid, 0), 0 if used >= 2**63 else used)
        return out

    def use(self):
        n, last = ctypes.c_uint(0), ctypes.c_ulonglong(self.seen)
        if self.lib.nvmlDeviceGetProcessUtilization(self.h, None, ctypes.byref(n), last) != 7 or not n.value:
            return {}
        arr = (Sample * n.value)()
        if self.lib.nvmlDeviceGetProcessUtilization(self.h, arr, ctypes.byref(n), last) != 0:
            return {}
        out = {}
        for i in range(n.value):
            out[arr[i].pid] = max(out.get(arr[i].pid, 0), arr[i].sm)
            self.seen = max(self.seen, arr[i].ts)
        return out


# --- sampling ---------------------------------------------------------------------------------------------------

class Top:
    def __init__(self):
        self.gpu = Gpu()
        self.cpu_t = hwmon(("coretemp", "k10temp", "zenpower"), ("Package id 0", "Tctl", "Tdie"))
        self.liquid = hwmon(("z53", "kraken3", "kraken2"), ("Coolant temp",))
        self.freqs = glob.glob("/sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq")
        self.prev_cpu = {}       # "cpu", "cpu0"… → (idle, total)
        self.prev = {}           # (pid, start) → cpu ticks
        self.static = {}         # (pid, start) → (cmdline, exe, uid, comm)
        self.users = {}
        self.boot = time.time() - float(read("/proc/uptime", "0 0").split()[0])
        self.hz = os.sysconf("SC_CLK_TCK")
        self.hypr = bool(os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"))

    def user(self, uid):
        if uid not in self.users:
            try:
                self.users[uid] = pwd.getpwuid(uid).pw_name
            except KeyError:
                self.users[uid] = str(uid)
        return self.users[uid]

    def cpus(self):
        out, cores, dt = 0.0, [], 0
        nxt = {}
        for line in read("/proc/stat").splitlines():
            if not line.startswith("cpu"):
                break
            p = line.split()
            f = [int(x) for x in p[1:9]]
            idle, total = f[3] + f[4], sum(f)
            o = self.prev_cpu.get(p[0], (idle, total))
            u = 1 - (idle - o[0]) / (total - o[1]) if total > o[1] else 0
            nxt[p[0]] = (idle, total)
            if p[0] == "cpu":
                out, dt = u, total - o[1]
            else:
                cores.append(round(u, 3))
        self.prev_cpu = nxt
        return out, cores, dt

    def about(self, pid, comm):
        """What stays put between ticks: command line, executable and real uid (the /proc dir belongs to root when a
        process isn't dumpable). Read again when the name changes, as it does on an exec."""
        cmd = read(f"/proc/{pid}/cmdline").replace("\0", " ").strip()
        try:
            exe = os.readlink(f"/proc/{pid}/exe").removesuffix(" (deleted)")
        except OSError:
            exe = ""
        uid = next((int(x.split()[1]) for x in read(f"/proc/{pid}/status").splitlines() if x.startswith("Uid:")), -1)
        return cmd, exe, uid, comm

    def windows(self):
        if not self.hypr:
            return {}
        try:
            r = subprocess.run(["hyprctl", "clients", "-j"], capture_output=True, timeout=2)
            out = {}
            for c in json.loads(r.stdout or b"[]"):
                out.setdefault(c.get("pid"), []).append({"address": c.get("address", ""), "cls": c.get("class", ""),
                                                         "title": c.get("title", ""),
                                                         "ws": (c.get("workspace") or {}).get("name", "")})
            return out
        except (OSError, ValueError, subprocess.SubprocessError):
            return {}

    def procs(self, dt):
        rows, seen = {}, set()
        for d in os.listdir("/proc"):
            if not d.isdigit():
                continue
            pid = int(d)
            try:
                with open(f"/proc/{pid}/stat", "rb") as f:
                    s = f.read()
                with open(f"/proc/{pid}/statm") as f:
                    sm = f.read().split()
            except OSError:
                continue
            r = s.rindex(b")")
            comm = s[s.index(b"(") + 1:r].decode(errors="replace")
            fl = s[r + 2:].split()
            start = int(fl[19])
            key = (pid, start)
            seen.add(key)
            ticks = int(fl[11]) + int(fl[12])
            last = self.prev.get(key)
            self.prev[key] = ticks
            info = self.static.get(key)
            if info is None or info[3] != comm:
                info = self.static[key] = self.about(pid, comm)
            cmd, exe, uid, _ = info
            ppid = int(fl[1])
            rows[pid] = {
                "pid": pid, "ppid": ppid, "comm": comm, "state": fl[0].decode(),
                # dt counts every core's ticks, so this is already a share of the whole machine
                "cpu": 100 * (ticks - last) / dt if last is not None and dt > 0 else 0.0,
                "mem": max(0, int(sm[1]) - int(sm[2])) * PAGE,
                "threads": int(fl[17]), "nice": int(fl[16]),
                "start": round(self.boot + start / self.hz),
                "uid": uid, "cmd": cmd, "exe": exe,
                "kernel": pid == 2 or ppid == 2,
            }
        for k in [k for k in self.prev if k not in seen]:
            del self.prev[k]
            self.static.pop(k, None)
        return rows

    def name(self, p):
        if p["kernel"]:
            return "kernel"
        c = p["comm"]
        if c.lower().endswith(".exe"):
            return c[:-4]
        b = os.path.basename(p["exe"])
        if b.startswith(("python", "node", "perl", "ruby", "bun", "deno")):
            args = p["cmd"].split()
            if args and not os.path.basename(args[0]).startswith(b[:4]):
                return os.path.basename(args[0])  # retitled itself (puma, sidekiq)
            script = next((a for a in args[1:] if not a.startswith("-")), "")
            return os.path.basename(script) or c
        return c

    def group(self, rows, wins, gmem, guse):
        root = {}

        def top(pid):
            if pid in root:
                return root[pid]
            p, path = rows[pid], [pid]
            while True:
                q = rows.get(p["ppid"])
                if p["kernel"]:
                    r = -2  # every kernel thread in one row
                    break
                if not q or q["kernel"] or not p["exe"] or q["exe"] != p["exe"] or \
                        (generic(p["exe"]) and q["comm"] != p["comm"]):
                    r = p["pid"]
                    break
                if q["pid"] in root:
                    r = root[q["pid"]]
                    break
                path.append(q["pid"])
                p = q
            for x in path:
                root[x] = r
            return r

        groups = {}
        for pid in rows:
            g = top(pid)
            groups.setdefault(g, []).append(pid)
        out = []
        for g, pids in groups.items():
            head = rows[g] if g in rows else rows[pids[0]]
            win = next((w for p in pids for w in wins.get(p, [])), None)
            members = sorted(({**{k: rows[p][k] for k in ("pid", "comm", "state", "threads", "mem", "uid")},
                               "cpu": round(rows[p]["cpu"], 2),
                               "cmd": rows[p]["cmd"][:240], "gpu": gmem.get(p, 0), "gpuUse": guse.get(p, 0)}
                              for p in pids), key=lambda m: -m["cpu"])
            out.append({
                "id": g, "pid": head["pid"], "name": self.name(head), "comm": head["comm"], "exe": head["exe"],
                "cmd": head["cmd"][:2000], "uid": head["uid"], "user": self.user(head["uid"]), "mine": head["uid"] == ME,
                "kernel": g == -2, "start": head["start"], "state": head["state"],
                "paused": all(rows[p]["state"] in "Tt" for p in pids),
                "cpu": round(sum(rows[p]["cpu"] for p in pids), 2),
                "mem": sum(rows[p]["mem"] for p in pids),
                "gpu": sum(gmem.get(p, 0) for p in pids), "gpuUse": min(100, sum(guse.get(p, 0) for p in pids)),
                "threads": sum(rows[p]["threads"] for p in pids), "n": len(pids),
                "win": win, "members": members if len(pids) > 1 else [],
            })
        return out

    def tick(self):
        cpu, cores, dt = self.cpus()
        rows = self.procs(dt)
        m = {}
        for line in read("/proc/meminfo").splitlines():
            k, v = line.split(":", 1)
            m[k] = int(v.split()[0]) * 1024
        ghz = [int(read(p, "0") or 0) for p in self.freqs]
        gpu = self.gpu.summary() if self.gpu.h else None
        gmem, guse = (self.gpu.memory(), self.gpu.use()) if self.gpu.h else ({}, {})
        temps = []
        if self.cpu_t:
            temps.append(["cpu", round(int(read(self.cpu_t, "0") or 0) / 1000)])
        if gpu and gpu["t"] is not None:
            temps.append(["gpu", gpu["t"]])
        if self.liquid:
            temps.append(["liquid", round(int(read(self.liquid, "0") or 0) / 1000)])
        return {
            "at": time.time(), "ncpu": NCPU, "cpu": round(cpu, 3), "cores": cores,
            "ghz": round(sum(ghz) / len(ghz) / 1e6, 2) if ghz else 0,
            "mem": m["MemTotal"] - m["MemAvailable"], "memTotal": m["MemTotal"],
            "swap": m.get("SwapTotal", 0) - m.get("SwapFree", 0), "swapTotal": m.get("SwapTotal", 0),
            "gpu": gpu, "temps": temps, "uptime": float(read("/proc/uptime", "0").split()[0]),
            "load": read("/proc/loadavg").split()[:3], "procs": len(rows),
            "threads": sum(r["threads"] for r in rows.values()), "me": self.user(ME), "uid": ME,
            "groups": self.group(rows, self.windows(), gmem, guse),
        }


def main():
    t = Top()
    t.cpus()
    t.procs(0)
    time.sleep(0.4)  # a first reading that already has CPU deltas
    while True:
        line = json.dumps(t.tick(), separators=(",", ":"))
        try:
            sys.stdout.write(line + "\n")
            sys.stdout.flush()
        except BrokenPipeError:
            return
        time.sleep(TICK)


if __name__ == "__main__":
    if sys.argv[1:2] == ["once"]:
        t = Top()
        t.cpus()
        t.procs(0)
        time.sleep(1)
        print(json.dumps(t.tick(), indent=1))
    else:
        main()
