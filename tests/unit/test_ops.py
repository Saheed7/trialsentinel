from pathlib import Path
from typing import Any

from trialsentinel.core.config import Settings
from trialsentinel.ops.prefetch_models import prefetch


def test_prefetch_loads_every_retrieval_model_into_the_cache_dir(tmp_path: Path) -> None:
    calls: list[tuple[str, str, str]] = []

    def loader(kind: str) -> Any:
        return lambda name, cache_dir: calls.append((kind, name, cache_dir))

    s = Settings(model_cache_dir=tmp_path, _env_file=None)  # type: ignore[call-arg]
    names = prefetch(s, {k: loader(k) for k in ("dense", "sparse", "rerank")})
    assert names == [s.embedding_model, s.sparse_model, s.rerank_model]
    assert {c[2] for c in calls} == {str(tmp_path)}
    assert [c[0] for c in calls] == ["dense", "sparse", "rerank"]


def test_production_files_keep_secrets_out() -> None:
    root = Path(__file__).resolve().parents[2]
    ignore = (root / ".dockerignore").read_text(encoding="utf-8").splitlines()
    assert ".env" in ignore and ".env.*" in ignore and "data" in ignore
    compose = (root / "compose.prod.yml").read_text(encoding="utf-8")
    assert '"5432:5432"' not in compose and '"6333:6333"' not in compose
    assert "${TS_API_BIND:-127.0.0.1}" in compose
