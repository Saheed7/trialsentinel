from typing import Any

import pytest

from trialsentinel.core.config import Settings
from trialsentinel.llm import check as llm_check
from trialsentinel.llm.factory import get_chat_model


@pytest.fixture(autouse=True)
def isolated_aws_credentials(monkeypatch: pytest.MonkeyPatch) -> None:
    """Building a Bedrock client resolves credentials, so tests must not depend on the
    machine's AWS profiles (or a profile left set by a deploy script). Dummy keys only:
    nothing here calls AWS."""
    for name in ("AWS_PROFILE", "AWS_DEFAULT_PROFILE", "AWS_SESSION_TOKEN"):
        monkeypatch.delenv(name, raising=False)
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    monkeypatch.setenv("AWS_DEFAULT_REGION", "us-east-1")


def test_bedrock_provider_builds_a_converse_client_without_secrets() -> None:
    from langchain_aws import ChatBedrockConverse

    s = Settings(
        llm_provider="bedrock",
        llm_model="us.meta.llama3-1-8b-instruct-v1:0",
        aws_region="us-east-1",
        llm_timeout_s=90,
        _env_file=None,  # type: ignore[call-arg]
    )
    llm = get_chat_model(s)
    assert isinstance(llm, ChatBedrockConverse)
    assert llm.model_id == "us.meta.llama3-1-8b-instruct-v1:0"
    assert llm.region_name == "us-east-1"
    assert llm.temperature == 0.0 and llm.max_tokens == 2048


def test_bedrock_region_can_differ_from_the_aws_region() -> None:
    s = Settings(
        llm_provider="bedrock",
        llm_model="m",
        aws_region="us-east-1",
        bedrock_region="us-west-2",
        _env_file=None,  # type: ignore[call-arg]
    )
    assert get_chat_model(s).region_name == "us-west-2"  # type: ignore[attr-defined]


def test_unknown_provider_is_rejected() -> None:
    s = Settings(_env_file=None)  # type: ignore[call-arg]
    s = s.model_copy(update={"llm_provider": "nope"})
    with pytest.raises(ValueError, match="unsupported"):
        get_chat_model(s)


def test_check_reports_structured_output_and_tokens(monkeypatch: pytest.MonkeyPatch) -> None:
    class Raw:
        usage_metadata = {"input_tokens": 120, "output_tokens": 40}

    class FakeLLM:
        def with_structured_output(self, schema: Any, **kwargs: Any) -> Any:
            assert kwargs["include_raw"] is True
            parsed = schema(claims=[{"text": "No results posted.", "evidence_ids": ["E1"]}])
            return type("R", (), {"invoke": lambda self, _: {"raw": Raw(), "parsed": parsed}})()

    monkeypatch.setattr(llm_check, "get_chat_model", lambda settings: FakeLLM())
    result = llm_check.check("some-model")
    assert result["ok"] is True and result["model"] == "some-model"
    assert (result["input_tokens"], result["output_tokens"]) == (120, 40)
    assert result["claims"] == ["No results posted."]
