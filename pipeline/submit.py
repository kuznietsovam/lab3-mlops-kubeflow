"""Submit the compiled pipeline to a Kubeflow Pipelines API, wait for completion and print every task status.

  python submit.py --host http://127.0.0.1:8081                       (medium level: KFP, no auth)
  python submit.py --host https://deploykf.example.com:8443/pipeline --dex user1@example.com:user1 --namespace team-1
"""
import argparse, json, sys, time
import kfp

ap = argparse.ArgumentParser()
ap.add_argument("--host", required=True)
ap.add_argument("--package", default="breast_cancer_pipeline.yaml")
ap.add_argument("--experiment", default="breast-cancer-lab3")
ap.add_argument("--namespace", default=None)
ap.add_argument("--dex", default=None, help="user:password for deployKF (Dex static user)")
ap.add_argument("--args", default="{}", help="JSON with pipeline arguments")
ap.add_argument("--timeout", type=int, default=1200)
a = ap.parse_args()

if a.dex:
    from dex_auth import make_client
    user, pwd = a.dex.split(":", 1)
    client = make_client(a.host, user, pwd)
else:
    client = kfp.Client(host=a.host)

kw = {"namespace": a.namespace} if a.namespace else {}
res = client.create_run_from_pipeline_package(a.package, arguments=json.loads(a.args), experiment_name=a.experiment,
                                              run_name=f"breast-cancer-{time.strftime('%H%M%S')}", **kw)
print("run id:", res.run_id)
t0 = time.time()
while True:
    run = client.get_run(res.run_id)
    state = run.state
    print(f"[{int(time.time()-t0):4d}s] state={state}", flush=True)
    if state in ("SUCCEEDED", "FAILED", "SKIPPED", "CANCELED"):
        break
    if time.time() - t0 > a.timeout:
        print("timeout"); sys.exit(2)
    time.sleep(10)
print("\ntasks:")
details = getattr(run, "run_details", None)
for t in ((details.task_details if details else None) or []):
    print(f"  {str(t.display_name or t.task_id):22s} {t.state}")
if getattr(run, "error", None):
    print("error:", run.error)
sys.exit(0 if state == "SUCCEEDED" else 1)
