import json
import os
import shlex
import subprocess
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

HELPER = Path(__file__).resolve().parents[1] / "home/dot_local/lib/membrane-credential.cjs"


class GitAdvertisement(BaseHTTPRequestHandler):
    def do_GET(self):
        if not self.headers.get("Authorization"):
            self.send_response(401)
            self.send_header("WWW-Authenticate", 'Basic realm="test"')
            self.end_headers()
            return
        service = self.path.partition("service=")[2]
        if service not in ("git-upload-pack", "git-receive-pack"):
            self.send_error(404)
            return
        packet = f"# service={service}\n".encode()
        refs = subprocess.check_output([service, "--stateless-rpc", "--advertise-refs", "."], cwd=self.server.repo)
        self.send_response(200)
        self.send_header("Content-Type", f"application/x-{service}-advertisement")
        self.end_headers()
        self.wfile.write(b"%04x" % (len(packet) + 4) + packet + b"0000" + refs)

    def log_message(self, *args):
        pass


class MembraneCredentialTest(unittest.TestCase):
    def test_only_origin_fetch_uses_the_named_session(self):
        with tempfile.TemporaryDirectory() as tmp, HTTPServer(("127.0.0.1", 0), GitAdvertisement) as server:
            home = Path(tmp)
            env = dict(
                os.environ, HOME=tmp, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1", GIT_TERMINAL_PROMPT="0", NO_PROXY="127.0.0.1"
            )

            def git(*args):
                subprocess.run(["git", *args], cwd=home, env=env, check=True, timeout=10)

            git("init", "-q", "--bare", "remote.git")
            server.repo = home / "remote.git"
            git("init", "-q")
            git("-c", "user.name=Test", "-c", "user.email=test@example.org", "commit", "-qm", "root", "--allow-empty")
            for remote in ("origin", "other"):
                git("remote", "add", remote, f"http://127.0.0.1:{server.server_port}/repo.git")
            git("config", "credential.helper", f"!exec node {shlex.quote(str(HELPER))} demo reader")
            plugins = home / ".claude/plugins"
            plugins.mkdir(parents=True)
            operator = home / "current/bin/membrane-operator"
            operator.parent.mkdir(parents=True)
            operator.write_text("""require('node:fs').writeFileSync(process.env.HOME + '/args', JSON.stringify(process.argv.slice(2)))
console.log('username=test\\npassword=fixture')
""")
            entry = {"scope": "user", "installPath": str(home / "current")}
            (plugins / "installed_plugins.json").write_text(json.dumps({"plugins": {"membrane-operator@membrane.private": [entry]}}))
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                for command, extra in [
                    (["fetch", "origin"], ["--session", "reader"]),
                    (["fetch", "other"], []),
                    (["push", "--quiet", "--dry-run", "origin", "HEAD:refs/heads/test"], []),
                ]:
                    with self.subTest(command=command):
                        record = home / "args"
                        record.unlink(missing_ok=True)
                        git(*command)
                        self.assertEqual(json.loads(record.read_text()), ["credential", "--workspace", "demo", *extra, "get"])
            finally:
                server.shutdown()
