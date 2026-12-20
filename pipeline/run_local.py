"""Run the SAME pipeline locally with the KFP local runner (no cluster) - equivalent of the 'Playground' tutorial.
   python run_local.py [--docker]
"""
import sys
from kfp import local
from breast_cancer_pipeline import breast_cancer_pipeline

runner = local.DockerRunner() if "--docker" in sys.argv else local.SubprocessRunner(use_venv=True)
local.init(runner=runner, pipeline_root="./local_outputs")
print("runner:", type(runner).__name__)
res = breast_cancer_pipeline(test_size=0.25, n_estimators=100, seed=42, min_accuracy=0.90, sample_row=7)
print("pipeline finished")
