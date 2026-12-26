"""Nep-server voor de uploadtests: doet YouTube (hervatbaar uploaden) en Instagram na, met storingen.

Gebruik: python nep_upload_server.py <bestand waar de poort in komt>
Het eerste deel van het pad is het scenario, bijvoorbeeld /weg/upload/youtube/v3/videos.
GET /<scenario>/stand geeft wat er gebeurd is: aantal nieuwe uploads, video's en Reels die online kwamen.
"""
import json
import os
import socket
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

S = {}


def stand(n):
    return S.setdefault(n, {'begonnen': 0, 'online': 0, 'puts': 0, 'vragen': 0, 'binnen': '', 'publiceer': 0, 'status': 0, 'bijschrift': ''})


class H(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def log_message(self, *a):
        pass

    def antwoord(self, code, obj=None, koppen=None):
        b = b'' if obj is None else json.dumps(obj).encode()
        self.send_response(code)
        for k, v in (koppen or {}).items():
            self.send_header(k, v)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def weg(self):
        """Verbinding verbreken zonder antwoord."""
        self.close_connection = True
        try:
            self.connection.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass

    def lees(self, n=None):
        n = int(self.headers.get('Content-Length') or 0) if n is None else n
        return self.rfile.read(n) if n else b''

    def fout(self, code, reden):
        self.antwoord(code, {'error': {'code': code, 'message': reden, 'errors': [{'reason': reden}]}})

    def do_POST(self):
        n = self.path.split('/')[1]
        s = stand(n)
        body = self.lees()
        if '/upload/youtube/' in self.path:
            if n == 'init503':
                return self.fout(503, 'backendError')
            if n == 'init400':
                return self.fout(400, 'invalidTitle')
            if n == 'init403':
                return self.fout(403, 'forbidden')
            s['begonnen'] += 1
            return self.antwoord(200, None, {'Location': 'http://%s/%s/sessie' % (self.headers['Host'], n)})
        if self.path.endswith('/media'):
            from urllib.parse import parse_qs
            s['bijschrift'] = parse_qs(body.decode())['caption'][0]
            return self.antwoord(200, {'id': '55', 'uri': 'http://%s/%s/rupload' % (self.headers['Host'], n)})
        if self.path.endswith('/rupload'):
            return self.antwoord(200, {'success': True})
        if self.path.endswith('/media_publish'):
            s['publiceer'] += 1
            if n == 'ig-nee':
                return self.weg()
            s['online'] += 1
            if n in ('ig-toch', 'ig-toch-zonder'):
                return self.weg()
            return self.antwoord(200, {'id': '1799'})
        self.antwoord(404, {})

    def do_PUT(self):
        n = self.path.split('/')[1]
        s = stand(n)
        lengte = int(self.headers.get('Content-Length') or 0)
        cr = self.headers.get('Content-Range') or ''

        def klaar():
            self.antwoord(200, {'id': 'vid-' + n, 'status': {'privacyStatus': 'public'}, 'snippet': {'channelId': 'UC1', 'channelTitle': 'Kanaal'}})

        if cr.startswith('bytes */'):
            s['vragen'] += 1
            totaal = int(cr.split('/')[1])
            if n == 'dood':
                return self.weg()
            if n == 'vergeten':
                return self.fout(404, 'notFound')
            if len(s['binnen']) >= totaal:
                return klaar()
            k = {'Range': 'bytes=0-%d' % (len(s['binnen']) - 1)} if s['binnen'] else {}
            return self.antwoord(308, None, k)
        s['puts'] += 1
        if n == 'deel' and s['puts'] == 1:          # halverwege valt het internet weg
            s['binnen'] = self.lees(lengte // 2).decode()
            return self.weg()
        if n == 'niets' and s['puts'] == 1:         # storing, er is niets bewaard
            self.lees()
            return self.fout(503, 'backendError')
        if n == 'afgekeurd':
            self.lees()
            return self.fout(400, 'invalidVideo')
        if n in ('dood', 'vergeten'):
            self.lees()
            return self.weg()
        van = int(cr.split(' ')[1].split('-')[0]) if cr else 0
        s['binnen'] = s['binnen'][:van] + self.lees().decode()
        s['online'] += 1
        if n == 'weg' and s['puts'] == 1:           # alles is binnen, maar het antwoord komt nooit aan
            return self.weg()
        klaar()

    def do_GET(self):
        pad = self.path.split('?')[0]
        n = pad.split('/')[1]
        s = stand(n)
        if pad.endswith('/stand'):
            return self.antwoord(200, s)
        if pad.endswith('/55'):
            s['status'] += 1
            if n == 'ig-hapering' and s['status'] == 1:
                return self.weg()
            return self.antwoord(200, {'status_code': 'PUBLISHED' if s['online'] else 'FINISHED', 'status': ''})
        if pad.endswith('/media'):
            d = [{'id': '1', 'caption': 'iets anders'}]
            if n != 'ig-toch-zonder':
                d.append({'id': '1801', 'caption': s['bijschrift']})
            return self.antwoord(200, {'data': d})
        if pad.endswith('/1799') or pad.endswith('/1801'):
            return self.antwoord(200, {'permalink': 'https://www.instagram.com/reel/abc/'})
        self.antwoord(404, {})


srv = ThreadingHTTPServer(('127.0.0.1', 0), H)
with open(sys.argv[1] + '.tmp', 'w') as f:
    f.write(str(srv.server_address[1]))
os.replace(sys.argv[1] + '.tmp', sys.argv[1])
srv.serve_forever()
