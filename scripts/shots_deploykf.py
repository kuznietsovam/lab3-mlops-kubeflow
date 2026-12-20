"""Screenshots of the deployKF portal and the Kubeflow Pipelines UI (login through Dex).
The hostname deploykf.example.com is mapped to 127.0.0.1 inside the browser only (no edit of the hosts file)."""
import sys
from playwright.sync_api import sync_playwright
out = sys.argv[1]; run_id = sys.argv[2] if len(sys.argv) > 2 else ""
H = "--host-resolver-rules=MAP deploykf.example.com 127.0.0.1"
with sync_playwright() as p:
    b = p.chromium.launch(args=[H])
    pg = b.new_context(viewport={"width": 1500, "height": 900}, ignore_https_errors=True, device_scale_factor=1.3).new_page()
    pg.goto("https://deploykf.example.com:8443/"); pg.wait_for_timeout(3000)
    pg.screenshot(path=f"{out}/dkf-login.png")
    pg.fill("input[name=login]", "user1@example.com"); pg.fill("input[name=password]", "user1")
    pg.click("button[type=submit]"); pg.wait_for_timeout(6000)
    pg.screenshot(path=f"{out}/dkf-portal.png")
    pg.goto("https://deploykf.example.com:8443/pipeline/?ns=team-1#/runs"); pg.wait_for_timeout(6000)
    pg.screenshot(path=f"{out}/dkf-runs.png")
    if run_id:
        pg.goto(f"https://deploykf.example.com:8443/pipeline/?ns=team-1#/runs/details/{run_id}"); pg.wait_for_timeout(7000)
        pg.screenshot(path=f"{out}/dkf-run-graph.png")
    pg.goto("https://deploykf.example.com:8443/pipeline/?ns=team-1#/recurringruns"); pg.wait_for_timeout(5000)
    pg.screenshot(path=f"{out}/dkf-recurring.png")
    b.close()
