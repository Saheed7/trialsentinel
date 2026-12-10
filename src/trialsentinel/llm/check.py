"""Smoke test for the configured chat model: one structured call, with latency and tokens.

Run this before an audit when trying a new provider or model, e.g. on Bedrock:

    $env:TS_LLM_PROVIDER = "bedrock"; $env:TS_LLM_STRUCTURED_METHOD = "function_calling"
    uv run python -m trialsentinel.llm.check --model us.meta.llama3-1-8b-instruct-v1:0
"""

import argparse
import time
from collections.abc import Sequence

from pydantic import BaseModel, Field

from trialsentinel.core.config import get_settings
from trialsentinel.llm.factory import get_chat_model

PROMPT = (
    "Evidence E1: Registry record NCT01234567: results posted: no; primary completion "
    "2021-05-31. Write two short factual claims about this trial, each citing E1."
)


class _Claim(BaseModel):
    text: str
    evidence_ids: list[str] = Field(min_length=1)


class _Draft(BaseModel):
    claims: list[_Claim] = Field(min_length=1)


def check(model: str | None = None) -> dict[str, object]:
    settings = get_settings()
    if model:
        settings = settings.model_copy(update={"llm_model": model})
    llm = get_chat_model(settings)
    structured = llm.with_structured_output(
        _Draft, method=settings.llm_structured_method, include_raw=True
    )
    started = time.perf_counter()
    out = structured.invoke(PROMPT)
    seconds = round(time.perf_counter() - started, 2)
    raw, parsed = out["raw"], out["parsed"]
    usage = getattr(raw, "usage_metadata", None) or {}
    return {
        "provider": settings.llm_provider,
        "model": settings.llm_model,
        "method": settings.llm_structured_method,
        "ok": parsed is not None and out.get("parsing_error") is None,
        "seconds": seconds,
        "input_tokens": usage.get("input_tokens"),
        "output_tokens": usage.get("output_tokens"),
        "claims": [c.text for c in parsed.claims] if parsed else None,
        "error": repr(out.get("parsing_error")) if out.get("parsing_error") else None,
    }


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="trialsentinel-llm-check")
    parser.add_argument("--model", help="Override TS_LLM_MODEL for this check")
    result = check(parser.parse_args(argv).model)
    for key, value in result.items():
        print(f"{key:14} {value}")
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
