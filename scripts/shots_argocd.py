"""Screenshots of the Argo CD UI.  python shots_argocd.py <out_dir> <prefix> [app_name ...]
Needs: kubectl port-forward -n argocd svc/argocd-server 18081:443 and env ARGO_PASSWORD (the cluster's own initial admin secret)."""
import os, sys
from playwright.sync_api import sync_playwright
out, prefix, apps = sys.argv[1], sys.argv[2], sys.argv[3:]
with sync_playwright() as p:
    b = p.chromium.launch()
    pg = b.new_context(viewport={"width": 1500, "height": 900}, ignore_https_errors=True, device_scale_factor=1.3).new_page()
    pg.goto("https://localhost:18081/login"); pg.wait_for_timeout(2500)
    fields = pg.locator("input.argo-field"); fields.nth(0).fill("admin"); fields.nth(1).fill(os.environ["ARGO_PASSWORD"])
    pg.locator("button.argo-button--full-width, button[type=submit]").first.click(); pg.wait_for_timeout(4000)
    pg.goto("https://localhost:18081/applications?view=tiles"); pg.wait_for_timeout(5000)
    pg.screenshot(path=f"{out}/{prefix}-apps.png")
    for a in apps:
        pg.goto(f"https://localhost:18081/applications/argocd/{a}?view=tree"); pg.wait_for_timeout(6000)
        pg.screenshot(path=f"{out}/{prefix}-{a}.png")
    b.close()
