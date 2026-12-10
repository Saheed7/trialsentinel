"""Single entry point for chat models, so the provider is a configuration choice."""

from langchain_core.language_models import BaseChatModel
from langchain_openai import ChatOpenAI

from trialsentinel.core.config import Settings, get_settings


def get_chat_model(settings: Settings | None = None) -> BaseChatModel:
    s = settings or get_settings()
    common = {
        "model": s.llm_model,
        "temperature": s.llm_temperature,
        "timeout": s.llm_timeout_s,
        "max_retries": 2,
    }
    if s.llm_provider == "ollama":
        # Ollama serves an OpenAI-compatible API; the key is required by the client but unused.
        return ChatOpenAI(base_url=s.ollama_base_url, api_key="ollama", **common)
    if s.llm_provider == "openai":
        key = s.openai_api_key.get_secret_value() if s.openai_api_key else ""
        if not key:
            raise RuntimeError("TS_LLM_PROVIDER=openai requires TS_OPENAI_API_KEY")
        return ChatOpenAI(api_key=key, **common)
    if s.llm_provider == "bedrock":
        return _bedrock(s)
    raise ValueError(f"unsupported LLM provider: {s.llm_provider}")


def _bedrock(s: Settings) -> BaseChatModel:
    """Amazon Bedrock through the Converse API (one interface for every Bedrock model).

    Use TS_LLM_STRUCTURED_METHOD=function_calling: tool use is supported by most Bedrock
    chat models, while native JSON-schema output is not."""
    from botocore.config import Config
    from langchain_aws import ChatBedrockConverse

    return ChatBedrockConverse(
        model=s.llm_model,
        region_name=s.bedrock_region or s.aws_region,
        temperature=s.llm_temperature,
        max_tokens=s.llm_max_output_tokens,
        config=Config(
            connect_timeout=10,
            read_timeout=s.llm_timeout_s,
            retries={"max_attempts": 3, "mode": "adaptive"},
        ),
    )
