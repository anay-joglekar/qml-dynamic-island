#!/usr/bin/env python3
"""Prints the accent colour of an album art as #rrggbb, or nothing if it has none (grey art).

Used by the media player panel (bar/MediaState.qml) to colour its visualiser. The argument is the art's
URL or file path as an MPRIS player reports it, which is untrusted (any program can publish a player),
so it is read defensively:
  * http(s) art is fetched here, not by ffmpeg: only public addresses (loopback, private, link-local and
    reserved ones are refused, also after a redirect), at most 8 MB, 5 seconds. The address is checked on
    the connected socket itself, before anything is sent (and before the TLS handshake), so a DNS answer
    that changes between a check and the connection (rebinding) cannot get through;
  * a file must be a regular file under /tmp or ~/.cache (where browsers and KDE Connect put art), at
    most 8 MB;
  * ffmpeg only ever gets the bytes on a pipe and is pinned to the image demuxer (-f image2pipe), so a
    playlist or other container cannot make it open anything else.
ffmpeg shrinks the image to 24x24; the dominant vivid hue is found and lifted to a vivid but readable tone, since
it is drawn on the notch's black. Output is one colour or nothing."""
import colorsys, http.client, ipaddress, os, socket, ssl, subprocess, sys, urllib.error, urllib.parse, urllib.request

MAX_BYTES = 8 * 1024 * 1024


NAT64 = ipaddress.ip_network("64:ff9b::/96")
REFUSED6 = (ipaddress.ip_network("::/8"),                  # unspecified, loopback, IPv4-compatible (::a.b.c.d) and the rest of ::/8
            ipaddress.ip_network("64:ff9b:1::/48"))        # local-use NAT64


def is_public(ip):
    """Only globally routable unicast addresses, and only ever narrower than the old deny-list: every
    check below must pass. `is_global` alone is an allow-list (carrier-grade NAT, documentation and
    benchmark ranges fail it) but not enough, so the deny-list checks stay on top of it. IPv6 addresses that
    carry an IPv4 one (mapped, NAT64, 6to4) are judged by the IPv4 address inside; IPv4-compatible
    (::a.b.c.d), local-use NAT64 and Teredo are refused."""
    if isinstance(ip, ipaddress.IPv6Address):
        if ip.ipv4_mapped is not None:
            return is_public(ip.ipv4_mapped)
        if ip in NAT64:
            return is_public(ipaddress.IPv4Address(int(ip) & 0xFFFFFFFF))
        if ip.sixtofour is not None:
            return is_public(ip.sixtofour)
        if ip.teredo is not None or any(ip in n for n in REFUSED6):
            return False
    return (ip.is_global and not ip.is_multicast and not ip.is_private and not ip.is_loopback
            and not ip.is_link_local and not ip.is_reserved and not ip.is_unspecified)


def public_host(host):
    """Early, cheap refusal: True if every address the host resolves to is a public one. The real check is
    check_peer, on the connection."""
    try:
        infos = socket.getaddrinfo(host, None)
    except OSError:
        return False
    return bool(infos) and all(is_public(ipaddress.ip_address(i[4][0].split("%")[0])) for i in infos)


def check_peer(sock):
    """The address actually connected to must be public; checked before any byte is sent."""
    ip = ipaddress.ip_address(sock.getpeername()[0].split("%")[0])
    if not is_public(ip):
        sock.close()
        raise OSError("refused: non-public address")


class SafeHTTP(http.client.HTTPConnection):
    def connect(self):
        super().connect()
        check_peer(self.sock)


class SafeHTTPS(http.client.HTTPSConnection):
    def connect(self):
        http.client.HTTPConnection.connect(self)          # the TCP connection only
        check_peer(self.sock)                             # before the TLS handshake and the request
        ctx = getattr(self, "_context", None) or ssl.create_default_context()
        self.sock = ctx.wrap_socket(self.sock, server_hostname=self.host)


class HTTPOpen(urllib.request.HTTPHandler):
    def http_open(self, req):
        return self.do_open(SafeHTTP, req)


class HTTPSOpen(urllib.request.HTTPSHandler):
    def https_open(self, req):
        return self.do_open(SafeHTTPS, req, context=self._context)


class Guard(urllib.request.HTTPRedirectHandler):
    """Re-check every redirect target: http(s) only, public hosts only."""
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        u = urllib.parse.urlparse(newurl)
        if u.scheme not in ("http", "https") or not u.hostname or not public_host(u.hostname):
            raise urllib.error.URLError("redirect refused")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def read_art(src):
    if src.startswith(("http://", "https://")):
        u = urllib.parse.urlparse(src)
        if not u.hostname or not public_host(u.hostname):
            return None
        opener = urllib.request.build_opener(Guard, HTTPOpen, HTTPSOpen)     # every redirect hop goes through the same checks
        with opener.open(urllib.request.Request(src, headers={"User-Agent": "hyprshell-art"}), timeout=5) as r:
            data = r.read(MAX_BYTES + 1)
        return data if len(data) <= MAX_BYTES else None
    path = src[7:] if src.startswith("file://") else src
    if not path.startswith("/"):
        return None
    real = os.path.realpath(path)
    allowed = ("/tmp/", os.path.expanduser("~/.cache/"))
    if not real.startswith(allowed) or not os.path.isfile(real) or os.path.getsize(real) > MAX_BYTES:
        return None
    with open(real, "rb") as f:
        return f.read()


def main():
    try:
        data = read_art(sys.argv[1] if len(sys.argv) > 1 else "")
        if not data:
            sys.exit(0)
        raw = subprocess.run(
            ["ffmpeg", "-v", "error", "-f", "image2pipe", "-i", "pipe:0", "-frames:v", "1",
             "-vf", "scale=24:24", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
            input=data, capture_output=True, timeout=8).stdout
    except Exception:
        sys.exit(0)
    if len(raw) < 24 * 24 * 3:
        sys.exit(0)

    # The dominant vivid hue, not an average of everything (averaging a red and a blue cover gives mud, and a mostly grey cover with one
    # strong colour gives grey): vivid pixels vote for a hue in 15 degree bins, the winning bin and its neighbours are averaged. A cover
    # with almost no vivid pixels has no accent and prints nothing.
    px = []
    for i in range(0, 24 * 24 * 3, 3):
        pr, pg, pb = raw[i], raw[i + 1], raw[i + 2]
        h, sv, vv = colorsys.rgb_to_hsv(pr / 255, pg / 255, pb / 255)
        if sv >= 0.3 and vv >= 0.3:
            px.append((h, sv * vv, pr, pg, pb))
    if len(px) < 12:
        sys.exit(0)
    bins = [0.0] * 24
    for h, wt, _, _, _ in px:
        bins[int(h * 24) % 24] += wt
    best = max(range(24), key=lambda k: bins[k - 1] + bins[k] * 2 + bins[(k + 1) % 24])
    r = g = b = w = 0.0
    for h, wt, pr, pg, pb in px:
        d = abs(int(h * 24) % 24 - best)
        if min(d, 24 - d) <= 1:
            r += pr * wt; g += pg * wt; b += pb * wt; w += wt
    h, l, s = colorsys.rgb_to_hls(r / w / 255, g / w / 255, b / w / 255)
    s = max(0.55, s)
    l = max(0.58, min(0.72, l))
    rr, gg, bb = colorsys.hls_to_rgb(h, l, s)
    print("#%02x%02x%02x" % (round(rr * 255), round(gg * 255), round(bb * 255)))


if __name__ == "__main__":
    main()
