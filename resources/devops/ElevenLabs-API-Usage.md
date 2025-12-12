# ElevenLabs API Usage Guide

This quickstart covers how to call ElevenLabs for text-to-speech (TTS) using either cURL or Python. It also includes tips for managing voices and streaming audio.

## Prerequisites
- ElevenLabs account and API key from the [user dashboard](https://elevenlabs.io/app).
- An existing voice ID (the default "Rachel" voice works) or a custom voice you created.
- cURL for quick tests or Python 3.9+ with `requests` and `pydub` for scripting.

## Authentication and headers
Set your API key in an environment variable and re-use it in requests.
```bash
export ELEVENLABS_API_KEY="<your_api_key>"
```
Required headers for most requests:
- `xi-api-key: $ELEVENLABS_API_KEY`
- `Content-Type: application/json`

## Text-to-speech with cURL (quick check)
```bash
curl -X POST \
  -H "xi-api-key: $ELEVENLABS_API_KEY" \
  -H "Content-Type: application/json" \
  -o output.mp3 \
  -d '{
    "text": "Hello from ElevenLabs!",
    "model_id": "eleven_multilingual_v2",
    "voice_settings": {"stability": 0.3, "similarity_boost": 0.7}
  }' \
  https://api.elevenlabs.io/v1/text-to-speech/<VOICE_ID>
```
- Replace `<VOICE_ID>` with a valid ID from your dashboard.
- `output.mp3` is the generated audio file; open it locally to verify playback.

## Python example (save audio)
```python
import os
import requests

api_key = os.environ["ELEVENLABS_API_KEY"]
voice_id = "<VOICE_ID>"
url = f"https://api.elevenlabs.io/v1/text-to-speech/{voice_id}"

payload = {
    "text": "Hello from ElevenLabs using Python!",
    "model_id": "eleven_multilingual_v2",
    "voice_settings": {"stability": 0.3, "similarity_boost": 0.7}
}

resp = requests.post(url, headers={
    "xi-api-key": api_key,
    "Content-Type": "application/json"
}, json=payload)
resp.raise_for_status()

with open("python-output.mp3", "wb") as f:
    f.write(resp.content)
```

## Streaming audio for low latency
For real-time playback, stream the response instead of buffering it all at once.
```python
with requests.post(url, headers=headers, json=payload, stream=True) as resp:
    resp.raise_for_status()
    with open("streamed-output.mp3", "wb") as f:
        for chunk in resp.iter_content(chunk_size=1024):
            if chunk:
                f.write(chunk)
```
- Smaller `chunk_size` reduces latency; larger values improve throughput.

## Managing voices
- List voices: `GET https://api.elevenlabs.io/v1/voices` (requires `xi-api-key`).
- Use the returned `voice_id` directly in TTS requests.
- Create a new voice by uploading samples at `POST /v1/voices/add` with `multipart/form-data`.

## Error handling and limits
- Most errors return an HTTP status code plus a JSON body with `detail` information.
- Exceeding rate limits returns HTTP 429; back off and retry with exponential delays.
- Validate that audio content is non-empty before writing files to avoid silent failures.

## Security tips
- Keep `ELEVENLABS_API_KEY` in environment variables or a secrets manager—never hardcode it.
- Rotate keys periodically and remove unused voices to limit exposure.
