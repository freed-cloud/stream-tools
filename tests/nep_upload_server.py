"""Nep-server voor de uploadtests: doet YouTube (hervatbaar uploaden), Instagram en TikTok na, met storingen.

Gebruik: python nep_upload_server.py <bestand waar de poort in komt>
Het eerste deel van het pad is het scenario, bijvoorbeeld /weg/upload/youtube/v3/videos.
GET /<scenario>/aan: het internet doet het weer (voor de later-scenario's).
GET /<scenario>/stand geeft wat er gebeurd is: aantal nieuwe uploads, video's en Reels die online kwamen.
"""
import datetime
import json
import os
import socket
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

S = {}


def stand(n):
    return S.setdefault(n, {'begonnen': 0, 'online': 0, 'puts': 0, 'vragen': 0, 'binnen': '', 'publiceer': 0, 'status': 0, 'bijschrift': '', 'aan': 0, 'delen': []})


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
            s['containers'] = s.get('containers', 0) + 1
            v = parse_qs(body.decode())
            s['bijschrift'] = v['caption'][0]
            s['proef'] = v.get('trial_params', [''])[0]
            s['feed'] = v.get('share_to_feed', [''])[0]
            if n == 'ig-geenproef' and s['proef']:
                return self.fout(400, 'Invalid parameter')
            return self.antwoord(200, {'id': '55', 'uri': 'http://%s/%s/rupload' % (self.headers['Host'], n)})
        if self.path.endswith('/rupload'):
            s['ruploads'] = s.get('ruploads', 0) + 1
            # Zoals Instagram: een clip die te zwaar is om te verwerken geeft 400, en de container blijft op IN_PROGRESS.
            if n == 'ig-nooit' or (n in ('ig-zwaar', 'ig-zonder') and s['ruploads'] <= 2) or (n == 'ig-even' and s['ruploads'] == 1):
                return self.antwoord(400, {'debug_info': {'retriable': False, 'type': 'ProcessingFailedError', 'message': 'Request processing failed'}})
            if n == 'ig-kapot':
                return self.antwoord(400, {'debug_info': {'retriable': False, 'type': 'NotAuthorizedError', 'message': 'unauthorized user request'}})
            if n == 'ig-zwaar':
                with open(os.path.join(os.path.dirname(sys.argv[1]), 'ontvangen.mp4'), 'wb') as f:
                    f.write(body)
            return self.antwoord(200, {'success': True})
        if self.path.endswith('/media_publish'):
            s['publiceer'] += 1
            if n == 'ig-nee' or (n == 'igl-niet' and not s['aan']):
                return self.weg()
            s['online'] += 1
            s['geplaatst'] = datetime.datetime.now(datetime.timezone.utc)
            if n in ('ig-toch', 'ig-toch-zonder') or n.startswith('igl-'):
                return self.weg()
            return self.antwoord(200, {'id': '1799'})
        if self.path.endswith('/video/init/'):
            s['begonnen'] += 1
            s['totaal'] = json.loads(body)['source_info']['video_size']
            return self.antwoord(200, {'data': {'publish_id': 'p-' + n, 'upload_url': 'http://%s/%s/ttput' % (self.headers['Host'], n)}, 'error': {'code': 'ok'}})
        if self.path.endswith('/status/fetch/'):
            s['status'] += 1
            if n == 'tt-dood':
                return self.weg()
            if n == 'tt-mislukt':
                return self.antwoord(200, {'data': {'status': 'FAILED', 'fail_reason': 'spam_risk'}, 'error': {'code': 'ok'}})
            klaar = s['online'] > 0
            return self.antwoord(200, {'data': {'status': 'PUBLISH_COMPLETE' if klaar else 'PROCESSING_UPLOAD', 'uploaded_bytes': sum(s['delen'])}, 'error': {'code': 'ok'}})
        self.antwoord(404, {})

    def tiktok_put(self, n, s, lengte, cr):
        s['puts'] += 1
        van = int(cr.split(' ')[1].split('-')[0])
        if n == 'tt-nee':
            self.lees()
            return self.fout(400, 'BadRequest')
        if n == 'tt-deel' and s['puts'] == 2:        # tweede deel komt niet aan
            self.lees(lengte // 2)
            return self.weg()
        if n in ('tt-dood', 'tt-mislukt'):
            self.lees()
            return self.weg()
        self.lees()
        if van != sum(s['delen']):
            return self.fout(416, 'RangeNotSatisfiable')
        s['delen'].append(lengte)
        if sum(s['delen']) >= s['totaal']:
            s['online'] += 1
            if n == 'tt-weg':                        # alles is binnen, maar het antwoord komt nooit aan
                return self.weg()
            return self.antwoord(201)
        self.antwoord(206)

    def do_PUT(self):
        n = self.path.split('/')[1]
        s = stand(n)
        lengte = int(self.headers.get('Content-Length') or 0)
        cr = self.headers.get('Content-Range') or ''
        if self.path.endswith('/ttput'):
            return self.tiktok_put(n, s, lengte, cr)

        def klaar():
            self.antwoord(200, {'id': 'vid-' + n, 'status': {'privacyStatus': 'public'}, 'snippet': {'channelId': 'UC1', 'channelTitle': 'Kanaal'}})

        if cr.startswith('bytes */'):
            s['vragen'] += 1
            totaal = int(cr.split('/')[1])
            if n == 'dood' or (n.startswith('later') and not s['aan']):
                return self.weg()
            if n == 'later-kwijt':
                return self.fout(404, 'notFound')
            if n == 'vergeten':
                return self.fout(404, 'notFound')
            if len(s['binnen']) >= totaal:
                return klaar()
            k = {'Range': 'bytes=0-%d' % (len(s['binnen']) - 1)} if s['binnen'] else {}
            return self.antwoord(308, None, k)
        s['puts'] += 1
        if n in ('deel', 'later-deel', 'later-titel') and s['puts'] == 1:          # halverwege valt het internet weg
            s['binnen'] = self.lees(lengte // 2).decode()
            return self.weg()
        if n == 'niets' and s['puts'] == 1:         # storing, er is niets bewaard
            self.lees()
            return self.fout(503, 'backendError')
        if n == 'afgekeurd':
            self.lees()
            return self.fout(400, 'invalidVideo')
        if n in ('dood', 'vergeten') or (n == 'later-kwijt' and s['puts'] == 1):
            self.lees()
            return self.weg()
        van = int(cr.split(' ')[1].split('-')[0]) if cr else 0
        s['binnen'] = s['binnen'][:van] + self.lees().decode()
        s['online'] += 1
        if n in ('weg', 'later-alles', 'later-auto') and s['puts'] == 1:           # alles is binnen, maar het antwoord komt nooit aan
            return self.weg()
        klaar()

    def do_GET(self):
        pad = self.path.split('?')[0]
        n = pad.split('/')[1]
        s = stand(n)
        if pad.endswith('/aan'):
            s['aan'] = 1
            return self.antwoord(200, {'aan': 1})
        if pad.endswith('/stand'):
            return self.antwoord(200, {k: v for k, v in s.items() if k != 'geplaatst'})
        if n.startswith('igl-') and s['publiceer'] and not s['aan']:   # de pc valt uit: na het plaatsen is er niets meer
            return self.weg()
        if pad.endswith('/55'):
            s['status'] += 1
            if n in ('igl-onbekend', 'igl-weg') and s['aan'] and s['containers'] == 1:
                return self.fout(400, 'Unsupported get request')
            if n == 'ig-hapering' and s['status'] == 1:
                return self.weg()
            if n == 'ig-status' and s['ruploads'] <= 2:   # de upload lukt, het verwerken daarna niet
                return self.antwoord(200, {'status_code': 'ERROR', 'status': 'Error: Media upload has failed with error code 2207082'})
            return self.antwoord(200, {'status_code': 'PUBLISHED' if s['online'] and s['publiceer'] >= s['containers'] else 'FINISHED', 'status': ''})
        if pad.endswith('/media'):
            tijd = s.get('geplaatst') or datetime.datetime.now(datetime.timezone.utc)

            def reel(nr, tekst, minuten):
                return {'id': nr, 'caption': tekst, 'timestamp': (tijd + datetime.timedelta(minutes=minuten)).strftime('%Y-%m-%dT%H:%M:%S+0000')}
            d = [reel('1', 'iets anders', 0), reel('1700', s['bijschrift'], 600), reel('1701', s['bijschrift'], 3)]   # andere clips, zelfde tekst
            if n not in ('ig-toch-zonder', 'igl-weg'):
                d.append(reel('1801', s['bijschrift'], 0))
            if n in ('ig-toch-zonder', 'igl-weg'):
                d = d[:2]
            return self.antwoord(200, {'data': d})
        if pad.endswith('/1799') or pad.endswith('/1801'):
            return self.antwoord(200, {'permalink': 'https://www.instagram.com/reel/abc/'})
        self.antwoord(404, {})


srv = ThreadingHTTPServer(('127.0.0.1', 0), H)
with open(sys.argv[1] + '.tmp', 'w') as f:
    f.write(str(srv.server_address[1]))
os.replace(sys.argv[1] + '.tmp', sys.argv[1])
srv.serve_forever()
