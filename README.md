# VGG16-Based Kidney Tumor Detection System

> An end-to-end deep learning system that classifies kidney CT scans into **Cyst, Normal, Stone, or Tumor** — built as a production-grade MLOps pipeline: config-driven training, experiment tracking, containerized serving, and fully automated CI/CD deployment to AWS.

<p align="left">
  <img src="https://img.shields.io/badge/Python-3.10-blue" alt="Python 3.10">
  <img src="https://img.shields.io/badge/TensorFlow-2.13-orange" alt="TensorFlow 2.13">
  <img src="https://img.shields.io/badge/Validation%20Accuracy-97.95%25-brightgreen" alt="97.95% validation accuracy">
  <img src="https://img.shields.io/badge/FastAPI-Serving-009688" alt="FastAPI">
  <img src="https://img.shields.io/badge/MLflow-DagsHub-0194E2" alt="MLflow">
  <img src="https://img.shields.io/badge/Docker-Containerized-2496ED" alt="Docker">
  <img src="https://img.shields.io/badge/CI%2FCD-GitHub%20Actions-2088FF" alt="GitHub Actions">
  <img src="https://img.shields.io/badge/Deploy-AWS%20ECR%20%2B%20EC2-FF9900" alt="AWS">
  <img src="https://img.shields.io/badge/License-MIT-green" alt="MIT License">
</p>

---

## Overview

This project detects kidney conditions from CT scans using **VGG16 transfer learning**, wrapped in an engineering pipeline that mirrors how ML is shipped in production. It is deliberately built as more than a model: data ingestion, training, evaluation, serving, containerization, and automated cloud deployment are each modular, reproducible, and config-driven.

- **Problem:** Multi-class classification of kidney CT scans (Cyst / Normal / Stone / Tumor).
- **Approach:** Frozen VGG16 (ImageNet) convolutional base + a custom 4-class softmax head — ~100K trainable parameters on top of 14.7M frozen.
- **Data:** ~12,400 CT images across 4 imbalanced classes.
- **Result:** **97.95% validation accuracy** (97.18% macro F1) after 25 epochs of GPU training.
- **Engineering focus:** reproducibility, experiment tracking, and a one-push path from code to a live cloud deployment.

## Demo & tracking

| | |
|---|---|
| Live app (Gradio UI) | `http://<EC2_PUBLIC_IP>:8080` |
| REST API docs (Swagger) | `http://<EC2_PUBLIC_IP>:8080/docs` |
| Experiment tracking | [MLflow on DagsHub](https://dagshub.com/Saheed7/VGG16-Based-Kidney-Tumor-Detection-System.mlflow) |
| Container image | Docker Hub / AWS ECR |

### Screenshots

**Gradio UI — interactive classification**

![Gradio UI](images/gradio_ui.png)

**FastAPI Swagger — auto-generated REST API docs**

![Swagger UI](images/swagger_ui.png)

**MLflow on DagsHub — experiment tracking**

![MLflow tracking](images/mlflow_ui.png)

**GitHub Actions — automated CI/CD pipeline**

![GitHub Actions CI/CD](images/github_actions.png)

**Docker — containerized deployment**

![Docker](images/docker.png)

## Architecture

```
                        ┌──────────────────────────────────────────────┐
                        │            GitHub Actions (CI/CD)            │
   git push  ──────────▶│  lint  ─▶  build image ─▶ push to AWS ECR    │
                        │                                │             │
                        └────────────────────────────────┼─────────────┘
                                                          ▼
                                          ┌───────────────────────────┐
                                          │  Self-hosted runner (EC2) │
                                          │  docker pull + run :8080  │
                                          └───────────────┬───────────┘
                                                          ▼
   ┌─────────────┐   VGG16 TL    ┌──────────────┐   serves   ┌──────────────────────────┐
   │ CT dataset  │ ────────────▶ │  model.h5    │ ─────────▶ │ FastAPI (/predict, /docs)│
   │ (Google Dr) │  train + eval │  + MLflow    │            │ + Gradio UI (/)          │
   └─────────────┘               └──────────────┘            └──────────────────────────┘
```

**Model:** `Input (224×224×3) → VGG16 convolutional base (frozen, ImageNet) → Flatten → Dense(4, softmax)`

| | Parameters |
|---|---|
| Total | 14,815,044 |
| Trainable (classifier head) | 100,356 |
| Frozen (VGG16 base) | 14,714,688 |

## Results

### Smoke test vs. full training

The pipeline was first validated end-to-end with a deliberate **1-epoch smoke test** on CPU (to prove the plumbing before spending compute), then trained properly for **25 epochs on a GPU**. The contrast shows exactly what the training budget bought:

| | Smoke test (1 epoch, CPU) | Full training (25 epochs, GPU) |
|---|---|---|
| Epochs | 1 | 25 |
| Hardware | Local CPU | NVIDIA T4 |
| Training accuracy | 64.46% | ~99.3% |
| **Validation accuracy** | **59.31%** | **97.95%** |
| Validation loss | 1.0471 | **0.0729** |
| Macro-average recall | 45.4% | **96.24%** |
| Macro-average F1 | 44.8% | **97.18%** |

### Per-class performance: why overall accuracy wasn't enough

The dataset is **imbalanced** (Normal ≈ 5,077 images vs. Stone ≈ 1,377). After one epoch the model had learned to lean on the majority class — 92.2% recall on Normal but only **12.7% on Stone** and **22.6% on Tumor**. Overall accuracy of 59% hid a model that was nearly useless on the two classes that matter most clinically. This is why the evaluation stage logs per-class metrics and a confusion matrix rather than accuracy alone.

**After 1 epoch (smoke test):**

| Class | Val images | Precision | Recall | F1-score |
|---|---|---|---|---|
| Cyst | 741 | 57.0% | 54.1% | 55.5% |
| Normal | 1,015 | 68.8% | 92.2% | 78.8% |
| Stone | 275 | 18.8% | **12.7%** | 15.2% |
| Tumor | 456 | 43.5% | **22.6%** | 29.7% |
| **Macro avg** | 2,487 | 47.0% | 45.4% | 44.8% |

**After 25 epochs (full training):**

| Class | Val images | Precision | Recall | F1-score |
|---|---|---|---|---|
| Cyst | 737 | 0.9683 | 0.9959 | 0.9819 |
| Normal | 1,001 | 0.9813 | 0.9970 | 0.9891 |
| Stone | 280 | **1.0000** | 0.8821 | 0.9374 |
| Tumor | 471 | 0.9829 | 0.9745 | 0.9787 |
| **Macro avg** | 2,489 | 0.9831 | 0.9624 | 0.9718 |
| **Weighted avg** | 2,489 | 0.9799 | 0.9795 | 0.9792 |

Recall on the two hardest classes moved from **12.7% → 88.2%** (Stone) and **22.6% → 97.5%** (Tumor).

**Where the model still errs.** Stone remains the weakest class — and instructively so: precision is a perfect **1.0000** (every Stone prediction is correct) while recall is 0.8821, meaning the model misses 33 of 280 stones rather than over-calling them. Stone is also the smallest class (~1,377 images), so this is the residual signature of the class imbalance. Tumor recall of 0.9745 corresponds to 12 missed tumors out of 471 — the metric that would matter most clinically, and the one to target first with class weighting or focused augmentation.

_Regenerate with `python evaluate_local.py` (reproduces the split with `seed=123`)._

### Training curves

Train and validation accuracy converge together with no divergence, and validation loss falls smoothly — indicating the frozen-base transfer-learning setup generalized well without overfitting.

![Training curves](images/training_curves.png)

### Confusion matrix

![Confusion matrix](images/confusion_matrix.png)

| Actual \ Predicted | Cyst | Normal | Stone | Tumor |
|---|---|---|---|---|
| **Cyst** | 734 | 0 | 0 | 3 |
| **Normal** | 0 | 998 | 0 | 3 |
| **Stone** | 17 | 14 | 247 | 2 |
| **Tumor** | 7 | 5 | 0 | 459 |

### Evaluation methodology

Metrics are computed on the 20% validation split held out during training (`seed=123`, identical split reproduced by `evaluate_local.py`). Because this split also drove early stopping and checkpoint selection, it is reported as *validation* rather than test performance; a fully independent test split is the natural next step for an unbiased estimate.

## Tech stack

| Layer | Tools |
|---|---|
| Modeling | TensorFlow / Keras — VGG16 transfer learning |
| Serving | FastAPI (REST API) + Gradio (interactive UI), one app |
| Experiment tracking | MLflow, hosted on DagsHub |
| Evaluation | scikit-learn — per-class precision/recall/F1 + confusion matrix |
| Packaging | Docker (layered build, health check) |
| CI/CD | GitHub Actions (lint → build → push → deploy) |
| Registry & compute | AWS ECR + EC2 (self-hosted runner) |
| Config | YAML-driven config + typed dataclass entities |

## MLOps pipeline

Modular, independently runnable stages, each following the same **config → component → pipeline stage → runner** pattern:

1. **Data ingestion** — downloads the dataset from cloud storage and normalizes a deeply-nested source tree into a clean `class/` layout (idempotent).
2. **Base model** — loads VGG16 (ImageNet), freezes the convolutional base, attaches a fresh 4-class head.
3. **Training** — 80/20 split with on-the-fly augmentation; TensorBoard, checkpointing, and early-stopping callbacks.
4. **Evaluation** — overall loss/accuracy plus per-class metrics and a confusion matrix; logs params, metrics, and artifacts to MLflow.
5. **Serving** — single-image prediction wrapped in a FastAPI + Gradio app, with the model cached in memory.

```bash
python main.py     # runs stages 1–4 end to end
python app.py      # serves the app on :8080
```

## Design decisions

- **Transfer learning over training from scratch** — freezing the VGG16 base reaches 97% on ~12K images without millions of samples, training only 100K parameters instead of 14.8M.
- **Config/params separation** — structural paths in `config.yaml`, tunable hyperparameters in `params.yaml`, so experiments are reproducible and MLflow-trackable without code changes.
- **Per-class evaluation, not just accuracy** — the 1-epoch vs. 25-epoch comparison above shows precisely why: overall accuracy masked severe minority-class failure.
- **One FastAPI app, two front doors** — the same server exposes a JSON `/predict` API and a Gradio UI, sharing one loaded model.
- **Reproducible builds** — pinned dependencies and a `.dockerignore` that keeps the 1.6 GB dataset and secrets out of the image while baking in the trained model.

## API

| Method | Route | Description |
|---|---|---|
| `GET` | `/health` | Liveness probe + class list |
| `POST` | `/predict` | Upload a CT image → predicted class + per-class probabilities |
| `GET` | `/` | Interactive Gradio UI |
| `GET` | `/docs` | Auto-generated Swagger API docs |

Example response:

```json
{
  "prediction": "Tumor",
  "confidence": 0.94,
  "probabilities": { "Cyst": 0.02, "Normal": 0.02, "Stone": 0.02, "Tumor": 0.94 }
}
```

## Quickstart

```bash
# 1. Environment (Python 3.10)
python -m venv venv && source venv/bin/activate     # Windows: venv\Scripts\activate
pip install -r requirements.txt

# 2. Run the full pipeline (ingest -> base model -> train -> evaluate)
python main.py

# 3. Serve locally (UI: http://localhost:8080 | API docs: /docs)
python app.py
```

### Docker

```bash
docker build -t kidney-tumor-detection:latest .
docker run --rm -p 8080:8080 kidney-tumor-detection:latest
```

## CI/CD

On every push to `main`, GitHub Actions:

1. **Lints** the codebase for syntax and undefined-name errors.
2. **Builds** the Docker image and **pushes** it to AWS ECR.
3. **Deploys** on EC2 via a self-hosted runner (pull latest image, restart container).

Credentials are managed as encrypted GitHub Actions secrets; the trained model is distributed as a GitHub Release asset so it never bloats the repository.

## Dataset

CT Kidney Dataset (Normal, Cyst, Stone, Tumor) — ~12,400 CT images across 4 classes:

| Class | Images |
|---|---|
| Normal | ~5,077 |
| Cyst | ~3,709 |
| Tumor | ~2,283 |
| Stone | ~1,377 |

Class distribution is imbalanced, which the evaluation stage explicitly accounts for via per-class metrics.

## Engineering challenges solved

- **Cross-version model portability** — a model trained on Keras 3 (Colab GPU) could not be deserialized by the Keras 2 serving stack (`batch_shape` error). Solved by transferring weights as version-agnostic NumPy arrays into a freshly-built matching architecture.
- **Non-reproducible container builds** — an unpinned transitive dependency resolved differently inside Docker than locally, producing an image that built successfully but crashed at import. Fixed by pinning the compatible dependency pair.
- **Silent deployment of a stale artifact** — CI validated that the build succeeded but not that the model was loadable, allowing a green pipeline to ship a broken model. Fixed by adding an artifact smoke test to the pipeline.
- **Dataset path normalization** — the raw archive extracted into a deeply-nested, space-containing directory tree; an idempotent normalization step flattens it into a portable `class/` layout.
- **A silently invalid validation split** — an evaluation script built the split with `shuffle=False`, which slices a contiguous tail of the sorted file list instead of sampling: two of four classes vanished from the validation set and the reported accuracy was measured largely on seen data. Caught by asserting that every class is represented before trusting any metric.

## Future work

- Hold out an independent test split for an unbiased performance estimate.
- Address the residual Stone-class imbalance with class weighting or targeted augmentation.
- Add data-drift and prediction-distribution monitoring in production.
- Move to ECS/Fargate or Kubernetes for horizontal scaling and zero-downtime rollouts.
- Register model versions in the MLflow Model Registry rather than baking artifacts into images.

## Project structure

```
├── app.py                      # FastAPI + Gradio serving app
├── main.py                     # Runs pipeline stages in order
├── evaluate_local.py           # Local per-class evaluation + confusion matrix
├── Dockerfile / .dockerignore
├── config/config.yaml          # Structural config (paths, data source)
├── params.yaml                 # Hyperparameters
├── .github/workflows/ci.yml    # CI/CD pipeline
├── images/                     # Screenshots, curves, confusion matrix
├── research/                   # GPU training notebook
├── src/kidney_classifier/
│   ├── components/             # data_ingestion, prepare_base_model, prepare_callbacks, training, evaluation
│   ├── config/                 # ConfigurationManager
│   ├── entity/                 # typed config dataclasses
│   ├── pipeline/               # stage_01..04 + predict
│   └── utils/                  # shared helpers + logger
└── requirements.txt
```

## Author

**Saheed Yakub Kayode** — [GitHub](https://github.com/Saheed7) · [MLflow experiments](https://dagshub.com/Saheed7/VGG16-Based-Kidney-Tumor-Detection-System.mlflow)

## License

MIT — see [LICENSE](LICENSE).
