"""Downloads the retrieval models into TS_MODEL_CACHE_DIR (run at image build time).

Baking the models into the image means a server never fetches them at start-up, so a
deploy does not depend on the model hub being reachable and every container uses exactly
the same model files.

    TS_MODEL_CACHE_DIR=/app/models python -m trialsentinel.ops.prefetch_models
"""

from collections.abc import Callable
from typing import Any

from trialsentinel.core.config import Settings, get_settings


def _loaders() -> dict[str, Callable[..., Any]]:
    from fastembed import SparseTextEmbedding, TextEmbedding
    from fastembed.rerank.cross_encoder import TextCrossEncoder

    return {"dense": TextEmbedding, "sparse": SparseTextEmbedding, "rerank": TextCrossEncoder}


def prefetch(settings: Settings, loaders: dict[str, Callable[..., Any]] | None = None) -> list[str]:
    loaders = loaders or _loaders()
    cache_dir = str(settings.model_cache_dir)
    names = {
        "dense": settings.embedding_model,
        "sparse": settings.sparse_model,
        "rerank": settings.rerank_model,
    }
    for kind, name in names.items():
        loaders[kind](name, cache_dir=cache_dir)
        print(f"cached {kind:6} {name} -> {cache_dir}")
    return list(names.values())


def main() -> int:
    prefetch(get_settings())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
