"""CD/CT demo (level 96+): create a Recurring Run (KFP scheduled workflow) that re-trains the model on a cron schedule.

  python recurring.py --host http://127.0.0.1:8081 --cron "0 */3 * * * *" --minutes 8
Cron has SIX fields in KFP (seconds first): "0 */3 * * * *" = every 3 minutes at second 0.
"""
import argparse, datetime, json, time
import kfp

ap = argparse.ArgumentParser()
ap.add_argument("--host", required=True)
ap.add_argument("--package", default="breast_cancer_pipeline.yaml")
ap.add_argument("--experiment", default="breast-cancer-recurring")
ap.add_argument("--namespace", default=None)
ap.add_argument("--dex", default=None)
ap.add_argument("--cron", default="0 */3 * * * *")
ap.add_argument("--minutes", type=int, default=8, help="the schedule stops itself after this many minutes (end_time)")
ap.add_argument("--name", default="retrain-every-3-min")
ap.add_argument("--wait", type=int, default=0, help="seconds to wait and print the runs created by the schedule")
a = ap.parse_args()

if a.dex:
    from dex_auth import make_client
    u, p = a.dex.split(":", 1)
    client = make_client(a.host, u, p)
else:
    client = kfp.Client(host=a.host)

kw = {"namespace": a.namespace} if a.namespace else {}
exp = client.create_experiment(a.experiment, **kw)
end = (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(minutes=a.minutes)).strftime("%Y-%m-%dT%H:%M:%SZ")
job = client.create_recurring_run(experiment_id=exp.experiment_id, job_name=a.name, cron_expression=a.cron,
                                  pipeline_package_path=a.package, max_concurrency=1, end_time=end,
                                  no_catchup=True, enable_caching=False)
print("recurring run id:", job.recurring_run_id, "status:", job.status, "cron:", a.cron)
t0 = time.time()
while time.time() - t0 < a.wait:
    runs = client.list_runs(experiment_id=exp.experiment_id, **kw).runs or []
    print(f"[{int(time.time()-t0):4d}s] runs created by schedule: {len(runs)}  " +
          ", ".join(f"{r.display_name}={r.state}" for r in runs), flush=True)
    time.sleep(20)
