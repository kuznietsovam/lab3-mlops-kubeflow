"""Login helper for deployKF (oauth2-proxy + Dex) - own implementation of the documented cookie flow.

deployKF is reachable only under the hostname deploykf.example.com. Instead of editing the Windows `hosts` file the
hostname is mapped to 127.0.0.1 *inside this process* (socket.getaddrinfo override), controlled by DKF_HOST_IP.
"""
import os, re, socket
from urllib.parse import urlparse, urlencode
import requests, urllib3, kfp

urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)  # the lab gateway uses a self-signed certificate

HOSTNAME = os.environ.get("DKF_HOSTNAME", "deploykf.example.com")
HOST_IP = os.environ.get("DKF_HOST_IP", "127.0.0.1")
_orig = socket.getaddrinfo
def _patched(host, *a, **kw):
    return _orig(HOST_IP if host == HOSTNAME else host, *a, **kw)
socket.getaddrinfo = _patched


def session_cookies(api_url: str, user: str, password: str, auth_type: str = "local") -> str:
    s = requests.Session(); s.verify = False
    resp = s.get(api_url, allow_redirects=True)
    if resp.status_code == 403:  # oauth2-proxy sign-in page -> start the flow
        u = urlparse(resp.url)._replace(path="/oauth2/start", query=urlencode({"rd": urlparse(resp.url).path}))
        resp = s.get(u.geturl(), allow_redirects=True)
    if not resp.history:
        return ""  # endpoint is not protected
    u = urlparse(resp.url)
    if re.search(r"/auth$", u.path):
        u = u._replace(path=re.sub(r"/auth$", f"/auth/{auth_type}", u.path))
    if re.search(r"/auth/.*/login$", u.path):
        login_url = u.geturl()
    else:
        login_url = s.get(u.geturl(), allow_redirects=True).url
    resp = s.post(login_url, data={"login": user, "password": password}, allow_redirects=True)
    if not resp.history:
        raise RuntimeError("Dex login failed (wrong credentials?)")
    if "approval" in urlparse(resp.url).path:  # 'Grant Access' page
        resp = s.post(resp.url, data={"approval": "approve"}, allow_redirects=True)
    return "; ".join(f"{c.name}={c.value}" for c in s.cookies)


def make_client(host: str, user: str, password: str) -> kfp.Client:
    cookies = session_cookies(host, user, password)
    return kfp.Client(host=host, cookies=cookies, verify_ssl=False)
