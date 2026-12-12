if [ -z "${ANTHROPIC_API_KEY:-}" ] && [ -s /run/secrets/apiKeys/anthropic ]; then
  ANTHROPIC_API_KEY=$(cat /run/secrets/apiKeys/anthropic)
  export ANTHROPIC_API_KEY
fi
if [ -z "${OPENAI_API_KEY:-}" ] && [ -s /run/secrets/apiKeys/openai ]; then
  OPENAI_API_KEY=$(cat /run/secrets/apiKeys/openai)
  export OPENAI_API_KEY
fi
if [ -z "${OPENROUTER_API_KEY:-}" ] && [ -s /run/secrets/apiKeys/openrouter ]; then
  OPENROUTER_API_KEY=$(cat /run/secrets/apiKeys/openrouter)
  export OPENROUTER_API_KEY
fi
