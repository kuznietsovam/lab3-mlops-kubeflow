"""MLOps pipeline for Kubeflow Pipelines (KFP SDK v2): diagnostic classification of breast tumours.

Domain: medical diagnostics. Data: scikit-learn built-in "Breast Cancer Wisconsin" data set
(569 samples, 30 numeric features, classes: malignant / benign) - no external download needed.

Steps (every step is a separate container in the cluster):
    load-data  ->  train-model  ->  evaluate-model  ->  [quality gate]  ->  predict-sample
The quality gate (dsl.If) lets the "prediction" step run only if accuracy >= min_accuracy.

Compile:  python breast_cancer_pipeline.py            (writes breast_cancer_pipeline.yaml)
"""
from kfp import compiler, dsl
from kfp.dsl import ClassificationMetrics, Dataset, Input, Metrics, Model, Output

BASE_IMAGE = "python:3.12-slim"
PACKAGES = ["scikit-learn==1.7.2", "pandas==2.3.3", "joblib==1.5.2"]


@dsl.component(base_image=BASE_IMAGE, packages_to_install=PACKAGES)
def load_data(test_size: float, seed: int, train_data: Output[Dataset], test_data: Output[Dataset]) -> int:
    """Load the data set and split it into train / test CSV files."""
    import pandas as pd
    from sklearn.datasets import load_breast_cancer
    from sklearn.model_selection import train_test_split

    bunch = load_breast_cancer(as_frame=True)
    df = bunch.frame  # 30 features + 'target' (0 = malignant, 1 = benign)
    train, test = train_test_split(df, test_size=test_size, random_state=seed, stratify=df["target"])
    train.to_csv(train_data.path, index=False)
    test.to_csv(test_data.path, index=False)
    train_data.metadata.update({"rows": len(train), "features": df.shape[1] - 1})
    test_data.metadata.update({"rows": len(test)})
    print(f"data set: {df.shape[0]} rows, {df.shape[1] - 1} features; train={len(train)} test={len(test)}")
    return len(df)


@dsl.component(base_image=BASE_IMAGE, packages_to_install=PACKAGES)
def train_model(train_data: Input[Dataset], n_estimators: int, seed: int,
                model: Output[Model], train_metrics: Output[Metrics]):
    """Train a RandomForest classifier and save it as a model artifact."""
    import joblib
    import pandas as pd
    from sklearn.ensemble import RandomForestClassifier

    df = pd.read_csv(train_data.path)
    X, y = df.drop(columns="target"), df["target"]
    clf = RandomForestClassifier(n_estimators=n_estimators, random_state=seed, n_jobs=-1).fit(X, y)
    joblib.dump({"model": clf, "features": list(X.columns)}, model.path)
    model.metadata.update({"framework": "scikit-learn", "algorithm": "RandomForest", "n_estimators": n_estimators})
    train_metrics.log_metric("train_accuracy", float(clf.score(X, y)))
    print(f"trained RandomForest(n_estimators={n_estimators}); train accuracy={clf.score(X, y):.4f}")


@dsl.component(base_image=BASE_IMAGE, packages_to_install=PACKAGES)
def evaluate_model(test_data: Input[Dataset], model: Input[Model],
                   metrics: Output[Metrics], cls_metrics: Output[ClassificationMetrics]) -> float:
    """Evaluate on the hold-out set; publish metrics + confusion matrix to the KFP UI."""
    import joblib
    import pandas as pd
    from sklearn.metrics import accuracy_score, confusion_matrix, f1_score, precision_score, recall_score, roc_auc_score

    bundle = joblib.load(model.path)
    clf, features = bundle["model"], bundle["features"]
    df = pd.read_csv(test_data.path)
    X, y = df[features], df["target"]
    pred, proba = clf.predict(X), clf.predict_proba(X)[:, 1]
    acc = float(accuracy_score(y, pred))
    metrics.log_metric("accuracy", acc)
    metrics.log_metric("precision", float(precision_score(y, pred)))
    metrics.log_metric("recall", float(recall_score(y, pred)))
    metrics.log_metric("f1", float(f1_score(y, pred)))
    metrics.log_metric("roc_auc", float(roc_auc_score(y, proba)))
    cm = confusion_matrix(y, pred)
    cls_metrics.log_confusion_matrix(["malignant", "benign"], cm.tolist())
    print(f"accuracy={acc:.4f} f1={f1_score(y, pred):.4f} roc_auc={roc_auc_score(y, proba):.4f}")
    print("confusion matrix [[TN FP] [FN TP]] =", cm.tolist())
    return acc


@dsl.component(base_image=BASE_IMAGE, packages_to_install=PACKAGES)
def predict_sample(test_data: Input[Dataset], model: Input[Model], row: int) -> str:
    """The actual 'prediction': classify one patient (row of the test set) with the trained model."""
    import joblib
    import pandas as pd

    bundle = joblib.load(model.path)
    clf, features = bundle["model"], bundle["features"]
    df = pd.read_csv(test_data.path)
    sample = df.iloc[[row % len(df)]]
    label = {0: "malignant", 1: "benign"}
    p = clf.predict_proba(sample[features])[0]
    pred = int(clf.predict(sample[features])[0])
    actual = int(sample["target"].iloc[0])
    msg = (f"patient #{row}: predicted={label[pred]} (P(malignant)={p[0]:.3f}, P(benign)={p[1]:.3f}); "
           f"actual={label[actual]}; {'CORRECT' if pred == actual else 'WRONG'}")
    print(msg)
    return msg


@dsl.pipeline(name="breast-cancer-mlops",
              description="load -> train -> evaluate -> quality gate -> predict (Lab 3, KFP v2)")
def breast_cancer_pipeline(test_size: float = 0.25, n_estimators: int = 100, seed: int = 42,
                           min_accuracy: float = 0.90, sample_row: int = 7):
    data = load_data(test_size=test_size, seed=seed)
    trained = train_model(train_data=data.outputs["train_data"], n_estimators=n_estimators, seed=seed)
    evaluated = evaluate_model(test_data=data.outputs["test_data"], model=trained.outputs["model"])
    with dsl.If(evaluated.outputs["Output"] >= min_accuracy, name="quality-gate"):
        predict_sample(test_data=data.outputs["test_data"], model=trained.outputs["model"], row=sample_row)


if __name__ == "__main__":
    import sys
    # usage: python breast_cancer_pipeline.py [output.yaml]
    out = sys.argv[1] if len(sys.argv) > 1 else __file__.rsplit(".", 1)[0] + ".yaml"
    compiler.Compiler().compile(breast_cancer_pipeline, out)
    print("compiled ->", out)
