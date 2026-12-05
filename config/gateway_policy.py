"""Gateway policy hook for terraform-google-ai-gateway.

Loaded by the stock LiteLLM image as a custom guardrail (it sits next to
config.yaml). It is integration glue, not a detection engine: it rejects
request shapes whose guardrail coverage has not been verified for this release.

Currently enforced:
  * stream=true is refused, because streamed output inspection is unverified.
"""

from fastapi import HTTPException

from litellm.integrations.custom_guardrail import CustomGuardrail


class GatewayPolicy(CustomGuardrail):
    async def async_pre_call_hook(self, user_api_key_dict, cache, data, call_type):
        if isinstance(data, dict) and data.get("stream"):
            raise HTTPException(
                status_code=400,
                detail={
                    "error": "streaming_not_supported",
                    "message": "This gateway rejects stream=true: output inspection "
                    "for streamed responses is not enabled. Retry without streaming.",
                },
            )
        return data
