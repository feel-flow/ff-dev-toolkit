#!/usr/bin/env python3
"""127.0.0.1 だけで待ち受け、応答を止められる git サーバーと、期限付きの実行（Issue `#3333`）。

serve <dir>
    <dir>/repos の下の bare リポジトリを `git http-backend` で配る。待ち受けたポート番号を
    <dir>/port へ書く。要求ごとに <dir>/mode を読み、その値で応答を止める。
      normal     止めない
      push-done  削除の push（git-receive-pack の POST）を実行してから、応答を返さない
      push-lost  削除の push を実行せずに、応答を返さない
      dark       push-lost と同じ。mode を書き換えるまで、以後のどの要求にも応答を返さない
      all        どの要求にも応答を返さない
    起動した親が居なくなったら自分で終わる（親が SIGKILL された回も残らない）。

run <秒> <コマンド...>
    コマンドを専用のプロセスグループで動かし、期限を過ぎたらグループごと止めて 124 を返す。
    止まり続ける変異を、suite の停止ではなく赤にするため。出力（標準エラーを含む）はファイルで受け、終わってから
    流す。グループごと止められない環境（Windows）では孫が残り、呼び出し側のパイプを握り続けるため。
"""
import http.server
import os
import select
import signal
import subprocess
import sys
import tempfile
import threading


def serve(root):
    parent = os.getppid()
    dark = threading.Event()

    def read_mode():
        with open(os.path.join(root, "mode"), encoding="ascii") as f:
            return f.read().strip()

    class Handler(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, *args):
            pass

        def hold(self):
            # 応答を返さず、相手が接続を切るまで持ち続ける
            self.close_connection = True
            while os.getppid() == parent:
                if select.select([self.connection], [], [], 1)[0] and not self.connection.recv(65536):
                    return

        def handle_git(self):
            path, _, query = self.path.partition("?")
            body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
            is_push = self.command == "POST" and path.endswith("/git-receive-pack")
            mode = read_mode()
            if mode != "dark":
                dark.clear()
            elif is_push:
                dark.set()
            if mode == "all" or dark.is_set() or (mode == "push-lost" and is_push):
                self.hold()
                return
            env = dict(os.environ, GIT_PROJECT_ROOT=os.path.join(root, "repos"), GIT_HTTP_EXPORT_ALL="1",
                       REQUEST_METHOD=self.command, PATH_INFO=path, QUERY_STRING=query,
                       CONTENT_TYPE=self.headers.get("Content-Type", ""), CONTENT_LENGTH=str(len(body)),
                       HTTP_CONTENT_ENCODING=self.headers.get("Content-Encoding", ""),
                       GIT_PROTOCOL=self.headers.get("Git-Protocol", ""), REMOTE_ADDR="127.0.0.1")
            out = subprocess.run(["git", "http-backend"], input=body, env=env, stdout=subprocess.PIPE).stdout
            if mode == "push-done" and is_push:
                self.hold()
                return
            head, _, payload = out.partition(b"\r\n\r\n")
            headers = [h.split(": ", 1) for h in head.decode("latin-1").split("\r\n") if ": " in h]
            status = next((v for k, v in headers if k == "Status"), "200 OK")
            self.send_response(int(status.split()[0]))
            for k, v in headers:
                if k not in ("Status", "Content-Length"):
                    self.send_header(k, v)
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)

        do_GET = do_POST = handle_git

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    server.daemon_threads = True
    threading.Thread(target=server.serve_forever, daemon=True).start()
    port_file = os.path.join(root, "port")
    with open(port_file + ".tmp", "w", encoding="ascii") as f:
        f.write(str(server.server_address[1]))
    os.replace(port_file + ".tmp", port_file)
    never = threading.Event()
    while os.getppid() == parent:
        never.wait(1)


def run(seconds, argv):
    with tempfile.TemporaryFile() as log:
        child = subprocess.Popen(argv, start_new_session=True, stdout=log, stderr=subprocess.STDOUT)
        try:
            rc = child.wait(timeout=seconds)
        except subprocess.TimeoutExpired:
            if hasattr(os, "killpg"):
                os.killpg(child.pid, signal.SIGKILL)
            else:
                child.kill()
            child.wait()
            rc = 124
        log.seek(0)
        sys.stdout.buffer.write(log.read())
        sys.stdout.buffer.flush()
        return rc


if sys.argv[1] == "serve":
    serve(sys.argv[2])
elif sys.argv[1] == "run":
    sys.exit(run(float(sys.argv[2]), sys.argv[3:]))
else:
    sys.exit("unknown command: " + sys.argv[1])
