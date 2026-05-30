from pydantic_settings import BaseSettings, SettingsConfigDict
from functools import lru_cache


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    firebase_project_id: str = "opendur-app"
    firebase_service_account_key: str = "./serviceAccountKey.json"

    openai_api_key: str = ""
    anthropic_api_key: str = ""
    gemini_api_key: str = ""
    elevenlabs_api_key: str = ""
    ollama_base_url: str = "http://localhost:11434"
    ollama_model: str = "qwen2.5:7b"
    ollama_api_key: str = ""
    ollama_vision_model: str = "meta-llama/llama-4-scout-17b-16e-instruct"
    ai_model: str = "gpt-4o"

    # ── Tier-2 personality (Mistral Medium) ────────────────────────────────
    # Set MISTRAL_API_KEY in .env to enable opinionated argument layer.
    mistral_api_key: str = "VVS50VJfM4jH5RAW0YdlKFmcttnwJ8Op"
    # Model used for Tier-2 opinion generation.
    mistral_model: str = "mistral-medium-latest"
    # Master toggle — set ENABLE_OPINION_LAYER=false in .env for pure offline mode.
    enable_opinion_layer: bool = True

    secret_key: str = "dev-secret-key"
    environment: str = "development"
    allowed_origins: str = "http://localhost:3000"

    @property
    def origins_list(self) -> list[str]:
        return [o.strip() for o in self.allowed_origins.split(",")]

    @property
    def use_openai(self) -> bool:
        return self.ai_model.startswith("gpt") or self.ai_model.startswith("o")

    @property
    def is_dev(self) -> bool:
        return self.environment == "development"


@lru_cache
def get_settings() -> Settings:
    return Settings()
