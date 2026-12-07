#!/usr/bin/env python3
"""PERSON B - small web app: shows which site served you, the database role and the products.
   /health  -> 200 only if the local database answers (used by HAProxy)
   /add?name=thing -> writes to whichever database is the primary
"""
import html
import os
import socket
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

import psycopg2

SITE = os.environ.get("SITE", "?").upper()
PEER = os.environ.get("PEER_IP", "")
HOST = socket.gethostname()
PASSWORD = "LabApp2026"


def connect(host):
    return psycopg2.connect(host=host, dbname="shop", user="appuser",
                            password=PASSWORD, connect_timeout=3)


def in_recovery(conn):
    cur = conn.cursor()
    cur.execute("select pg_is_in_recovery()")
    return cur.fetchone()[0]


def read_products():
    conn = connect("127.0.0.1")
    try:
        role = "REPLICA" if in_recovery(conn) else "PRIMARY"
        cur = conn.cursor()
        cur.execute("select id, name from products order by id")
        return role, cur.fetchall()
    finally:
        conn.close()


def add_product(name):
    for host in ("127.0.0.1", PEER):
        try:
            conn = connect(host)
        except Exception:
            continue
        try:
            if in_recovery(conn):
                continue
            cur = conn.cursor()
            cur.execute("insert into products(name) values (%s)", (name,))
            conn.commit()
            return host
        finally:
            conn.close()
    raise RuntimeError("no writable database found")


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, code, body):
        data = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        url = urlparse(self.path)
        if url.path == "/health":
            try:
                read_products()
                self.reply(200, "ok")
            except Exception:
                self.reply(503, "database down")
            return

        message = ""
        if url.path == "/add":
            name = parse_qs(url.query).get("name", [""])[0].strip()[:50]
            if not name:
                message = "usage: /add?name=thing"
            else:
                try:
                    where = add_product(name)
                    message = "Added '%s' (written on %s)" % (html.escape(name), where)
                except Exception as exc:
                    message = "write failed: " + html.escape(str(exc))

        try:
            role, rows = read_products()
            db = "<b>%s</b>" % role
            items = "".join("<li>%d - %s</li>" % (i, html.escape(n)) for i, n in rows)
        except Exception:
            db, items = "<b>unreachable</b>", ""

        page = ("<html><body style='font-family:sans-serif'>"
                "<h1>Served by SITE %s</h1>"
                "<p>Server: %s | Local database role: %s</p>"
                "<p>%s</p><h3>Products</h3><ul>%s</ul>"
                "<p>Try: /add?name=tablet</p></body></html>") % (SITE, HOST, db, message, items)
        self.reply(200, page)


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 80), Handler).serve_forever()
