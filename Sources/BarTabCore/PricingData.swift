// Official API list prices, in US dollars per million tokens, standard tier.
//
// Every price here is copied from the provider's own pricing page (see `sources`).
// To update: change the numbers, bump `version`, set `checked`, open a pull request.
// A price change on a known date gets a new entry with `from`; older usage keeps the old price.
// A model that is not listed has no public price: its cost is left out, never guessed.

let pricingJSON = #"""
{
  "version": "2026-12-24.1",
  "checked": "2026-12-24",
  "sources": {
    "anthropic": "https://platform.claude.com/docs/en/about-claude/pricing",
    "openai": "https://developers.openai.com/api/docs/pricing",
    "google": "https://ai.google.dev/gemini-api/docs/pricing"
  },
  "models": [
    { "id": "claude-fable-5-2", "name": "Claude Fable 5.2", "provider": "anthropic",
      "prices": [{ "input": 8, "cacheWrite5m": 10, "cacheWrite1h": 16, "cacheRead": 0.20, "output": 40 }] },
    { "id": "claude-fable-5-1", "name": "Claude Fable 5.1", "provider": "anthropic",
      "prices": [{ "input": 10, "cacheWrite5m": 12.50, "cacheWrite1h": 20, "cacheRead": 0.25, "output": 50 }] },
    { "id": "claude-fable-5", "name": "Claude Fable 5", "provider": "anthropic",
      "prices": [{ "input": 10, "cacheWrite5m": 12.50, "cacheWrite1h": 20, "cacheRead": 1, "output": 50 }] },
    { "id": "claude-opus-5-6", "name": "Claude Opus 5.6", "provider": "anthropic",
      "prices": [{ "input": 4, "cacheWrite5m": 5, "cacheWrite1h": 8, "cacheRead": 0.20, "output": 20 }] },
    { "id": "claude-opus-5-5", "name": "Claude Opus 5.5", "provider": "anthropic",
      "prices": [{ "input": 4, "cacheWrite5m": 5, "cacheWrite1h": 8, "cacheRead": 0.20, "output": 20 }] },
    { "id": "claude-opus-5", "name": "Claude Opus 5", "provider": "anthropic",
      "prices": [{ "input": 5, "cacheWrite5m": 6.25, "cacheWrite1h": 10, "cacheRead": 0.50, "output": 25 }] },
    { "id": "claude-opus-4-8", "name": "Claude Opus 4.8", "provider": "anthropic",
      "prices": [{ "input": 5, "cacheWrite5m": 6.25, "cacheWrite1h": 10, "cacheRead": 0.50, "output": 25 }] },
    { "id": "claude-opus-4-7", "name": "Claude Opus 4.7", "provider": "anthropic",
      "prices": [{ "input": 5, "cacheWrite5m": 6.25, "cacheWrite1h": 10, "cacheRead": 0.50, "output": 25 }] },
    { "id": "claude-opus-4-6", "name": "Claude Opus 4.6", "provider": "anthropic",
      "prices": [{ "input": 5, "cacheWrite5m": 6.25, "cacheWrite1h": 10, "cacheRead": 0.50, "output": 25 }] },
    { "id": "claude-sonnet-5-6", "name": "Claude Sonnet 5.6", "provider": "anthropic",
      "prices": [{ "input": 2, "cacheWrite5m": 2.50, "cacheWrite1h": 4, "cacheRead": 0.10, "output": 10 }] },
    { "id": "claude-sonnet-5-5", "name": "Claude Sonnet 5.5", "provider": "anthropic",
      "prices": [{ "input": 2, "cacheWrite5m": 2.50, "cacheWrite1h": 4, "cacheRead": 0.10, "output": 10 }] },
    { "id": "claude-sonnet-5", "name": "Claude Sonnet 5", "provider": "anthropic",
      "prices": [{ "input": 2, "cacheWrite5m": 2.50, "cacheWrite1h": 4, "cacheRead": 0.20, "output": 10 }] },
    { "id": "claude-sonnet-4-6", "name": "Claude Sonnet 4.6", "provider": "anthropic",
      "prices": [{ "input": 3, "cacheWrite5m": 3.75, "cacheWrite1h": 6, "cacheRead": 0.30, "output": 15 }] },
    { "id": "claude-haiku-5-5", "name": "Claude Haiku 5.5", "provider": "anthropic",
      "prices": [{ "input": 0.10, "cacheWrite5m": 0.125, "cacheWrite1h": 0.20, "cacheRead": 0.01, "output": 0.50,
                   "longContext": { "overPromptTokens": 100000,
                                    "input": 0.50, "cacheWrite5m": 0.625, "cacheWrite1h": 1, "cacheRead": 0.05, "output": 2.50 } }] },
    { "id": "claude-haiku-4-5", "name": "Claude Haiku 4.5", "provider": "anthropic",
      "prices": [{ "input": 1, "cacheWrite5m": 1.25, "cacheWrite1h": 2, "cacheRead": 0.10, "output": 5 }] },

    { "id": "gpt-6-3-astra", "name": "GPT-6.3 Astra", "provider": "openai",
      "prices": [{ "input": 8, "cacheRead": 0.40, "output": 40,
                   "longContext": { "overPromptTokens": 272000, "input": 16, "cacheRead": 0.80, "output": 60 } }] },
    { "id": "gpt-6-2-astra", "name": "GPT-6.2 Astra", "provider": "openai",
      "prices": [{ "input": 8, "cacheRead": 0.40, "output": 40,
                   "longContext": { "overPromptTokens": 272000, "input": 16, "cacheRead": 0.80, "output": 60 } }] },
    { "id": "gpt-6-astra", "name": "GPT-6 Astra", "provider": "openai",
      "prices": [{ "input": 10, "cacheRead": 1, "output": 50,
                   "longContext": { "overPromptTokens": 272000, "input": 20, "cacheRead": 2, "output": 75 } }] },
    { "id": "gpt-6-2-sol", "name": "GPT-6.2 Sol", "provider": "openai",
      "prices": [{ "input": 2, "cacheRead": 0.10, "output": 10,
                   "longContext": { "overPromptTokens": 272000, "input": 4, "cacheRead": 0.20, "output": 15 } }] },
    { "id": "gpt-6-1-terra", "name": "GPT-6.1 Terra", "provider": "openai",
      "prices": [{ "input": 1, "cacheRead": 0.05, "output": 5,
                   "longContext": { "overPromptTokens": 272000, "input": 2, "cacheRead": 0.10, "output": 7.50 } }] },
    { "id": "gpt-6-luna", "name": "GPT-6 Luna", "provider": "openai",
      "prices": [{ "input": 0.10, "cacheRead": 0.01, "output": 0.50,
                   "longContext": { "overPromptTokens": 272000, "input": 0.20, "cacheRead": 0.02, "output": 0.75 } }] },
    { "id": "gpt-5-3-codex", "name": "GPT-5.3 Codex", "provider": "openai",
      "prices": [{ "input": 1.75, "cacheRead": 0.175, "output": 14 }] },

    { "id": "gemini-4-carbon", "name": "Gemini 4 Carbon", "provider": "google",
      "prices": [{ "input": 4, "cacheRead": 0.20, "output": 20 }] },
    { "id": "gemini-4-neon", "name": "Gemini 4 Neon", "provider": "google",
      "prices": [{ "input": 3, "cacheRead": 0.15, "output": 15 }] },
    { "id": "gemini-4-hydrogen", "name": "Gemini 4 Hydrogen", "provider": "google",
      "prices": [{ "input": 1.50, "cacheRead": 0.075, "output": 7.50 }] },
    { "id": "gemini-helium", "name": "Gemini Helium", "provider": "google",
      "prices": [{ "input": 1.50, "cacheRead": 0.075, "output": 7.50 }] },
    { "id": "gemini-4-argon", "name": "Gemini 4 Argon", "provider": "google",
      "prices": [{ "input": 4, "cacheRead": 0.20, "output": 20 }] },
    { "id": "gemini-3-8-flash", "name": "Gemini 3.8 Flash", "provider": "google",
      "prices": [{ "until": "2026-12-31", "input": 0.75, "cacheRead": 0.075, "output": 3.75 },
                 { "from": "2027-01-01", "input": 1.50, "cacheRead": 0.15, "output": 7.50 }] },
    { "id": "gemini-3-6-flash", "name": "Gemini 3.6 Flash", "provider": "google",
      "prices": [{ "until": "2026-12-31", "input": 0.75, "cacheRead": 0.075, "output": 3.75 },
                 { "from": "2027-01-01", "input": 1.50, "cacheRead": 0.15, "output": 7.50 }] },
    { "id": "gemini-3-5-flash-lite", "name": "Gemini 3.5 Flash-Lite", "provider": "google",
      "prices": [{ "input": 0.30, "cacheRead": 0.03, "output": 2.50 }] }
  ]
}
"""#
