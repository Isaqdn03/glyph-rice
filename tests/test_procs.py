#!/usr/bin/python3 -I
# local: quickshell/glyph/top/procs.py — grouping on made-up rows, then CPU units, exec and uid on this machine's /proc.
# python3 -I -B tests/test_procs.py
import importlib.util, os, subprocess, sys, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
PROCS = os.environ.get("PROCS_PY") or os.path.join(HERE, "..", "config", "quickshell", "glyph", "top", "procs.py")
spec = importlib.util.spec_from_file_location("procs", PROCS)
procs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(procs)
ME = os.getuid()


def row(pid, ppid, comm, exe, cpu=0.0, uid=ME, cmd=None, kernel=False):
    return {"pid": pid, "ppid": ppid, "comm": comm, "state": "S", "cpu": cpu, "mem": 1 << 20, "threads": 1, "nice": 0,
            "start": 0, "uid": uid, "cmd": cmd if cmd is not None else exe, "exe": exe, "kernel": kernel}


class Group(unittest.TestCase):
    def setUp(self):
        t = procs.Top.__new__(procs.Top)  # no NVML, no hwmon: group() needs only names
        t.users = {}
        rows = [
            row(1, 0, "systemd", "/usr/lib/systemd/systemd", uid=0),
            row(2, 0, "kthreadd", "", uid=0, kernel=True),
            row(3, 2, "kworker/0:1", "", cpu=0.5, uid=0, kernel=True),
            row(100, 1, "firefox", "/usr/lib/firefox/firefox", cpu=4.0),
            row(101, 100, "Isolated Web Co", "/usr/lib/firefox/firefox", cpu=2.0),
            row(102, 101, "Web Content", "/usr/lib/firefox/firefox", cpu=1.5),
            row(200, 1, "kitty", "/usr/bin/kitty"),
            row(201, 200, "fish", "/usr/bin/fish"),
            row(202, 201, "fish", "/usr/bin/fish"),
            row(203, 201, "bash", "/usr/bin/bash"),
            row(204, 201, "python3", "/usr/bin/python3.14", cmd="python3 -I a.py"),
            row(205, 204, "python3", "/usr/bin/python3.14", cmd="python3 -I a.py"),
            row(206, 204, "worker", "/usr/bin/python3.14", cmd="python3 -I b.py"),
        ]
        self.rows = {r["pid"]: r for r in rows}
        wins = {100: [{"address": "0x1", "cls": "firefox", "title": "a page", "ws": "1"}]}
        out = t.group(self.rows, wins, {101: 500}, {102: 7})
        self.g = {g["id"]: g for g in out}

    def test_same_exe_is_one_app(self):
        ff = self.g[100]
        self.assertEqual(ff["n"], 3)
        self.assertEqual(sorted(m["pid"] for m in ff["members"]), [100, 101, 102])
        self.assertEqual(ff["win"]["address"], "0x1")
        self.assertEqual((ff["gpu"], ff["gpuUse"]), (500, 7))

    def test_cpu_is_summed_not_divided(self):
        # rows already hold a share of the machine; dividing by the cores again showed a busy core as ~0.2 %
        self.assertAlmostEqual(self.g[100]["cpu"], 7.5)
        self.assertEqual([m["cpu"] for m in self.g[100]["members"]], [4.0, 2.0, 1.5])

    def test_kernel_threads_share_a_row(self):
        k = self.g[-2]
        self.assertEqual((k["name"], k["n"], k["kernel"], k["mine"]), ("kernel", 2, True, False))

    def test_generic_hosts_need_the_same_name(self):
        self.assertEqual(self.g[201]["n"], 2)        # fish under fish
        self.assertIn(203, self.g)                   # bash under fish: its own app
        self.assertEqual(self.g[204]["n"], 2)        # python3 under python3 with the same comm
        self.assertEqual(self.g[204]["name"], "a.py")
        self.assertIn(206, self.g)                   # another script on the same interpreter

    def test_owner(self):
        self.assertEqual((self.g[1]["mine"], self.g[1]["user"]), (False, "root"))
        self.assertTrue(self.g[100]["mine"])


class Live(unittest.TestCase):
    def test_bad_utf8(self):
        with tempfile.NamedTemporaryFile() as f:
            f.write(b"caf\xe9\x00--x")
            f.flush()
            self.assertIn("caf", procs.read(f.name))  # used to raise and end the helper

    def test_one_busy_core(self):
        busy = subprocess.Popen([sys.executable, "-I", "-c", "import time\nt=time.time()\nwhile time.time()-t<2: pass"])
        try:
            t = procs.Top()
            t.cpus()
            t.procs(0)
            time.sleep(1.2)
            _, _, dt = t.cpus()
            # python3 under this python3: it joins the test's own app, so look among the members
            g = next(g for g in t.group(t.procs(dt), {}, {}, {}) if busy.pid in [m["pid"] for m in g["members"]])
            m = next(m for m in g["members"] if m["pid"] == busy.pid)
            core = 100 / procs.NCPU
            for v in (m["cpu"], g["cpu"]):
                self.assertGreater(v, core * 0.3)  # loose: the machine may be busy
                self.assertLess(v, core * 1.3)
        finally:
            busy.kill()
            busy.wait()

    def test_exec_and_uid(self):
        p = subprocess.Popen(["/bin/sh", "-c", "sleep 0.4; exec sleep 5"])
        try:
            t = procs.Top()
            time.sleep(0.1)
            before = t.procs(1)[p.pid]
            self.assertEqual(before["uid"], ME)
            time.sleep(0.8)
            after = t.procs(1)[p.pid]
            self.assertEqual(after["comm"], "sleep")
            self.assertTrue(after["exe"].endswith("/sleep"), after["exe"])  # not the shell's, cached from before
            self.assertEqual(after["cmd"], "sleep 5")
        finally:
            p.kill()
            p.wait()


if __name__ == "__main__":
    unittest.main(verbosity=2)
