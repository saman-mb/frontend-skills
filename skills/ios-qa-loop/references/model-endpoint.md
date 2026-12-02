# Model endpoint

The local model is an OpenAI-compatible HTTP server. LM Studio is the documented default. Any server that accepts `POST {base}/chat/completions` with a bearer token works the same way.

| Variable | Default | Meaning |
| --- | --- | --- |
| `IOS_QA_BASE_URL` | `http://127.0.0.1:1234/v1` | LM Studio's local server. No trailing path beyond `/v1`. |
| `IOS_QA_MODEL` | `local-model` | Model id the server expects. In LM Studio this is the id shown for the loaded model. |
| `IOS_QA_API_KEY` | `lm-studio` | Bearer token. LM Studio accepts a placeholder. The client sends it and does not print it. |
| `IOS_QA_LLM_TIMEOUT` | `60` | Seconds for one completion. |

```sh
python3 scripts/llm_complete.py --print-config
python3 scripts/llm_complete.py --system "You test iOS apps." --user "List the failing assertion."
```

`--print-config` prints `base_url`, `model`, and `api_key_set`. It does not print the key.

The release gate does not call this endpoint. Scenario commands in the app repo may, if a person wrote that command. The client itself only reads the variables above and posts one chat completion.

Point the same variables at another host when LM Studio is not the server you use:

```sh
export IOS_QA_BASE_URL=http://127.0.0.1:8000/v1
export IOS_QA_MODEL=my-local-model
export IOS_QA_API_KEY=local
```
