#!/usr/bin/env python3
"""Pre-generates the AI voice of every fixed text and bundles it in the app.

The Gemini TTS free tier allows only 10 requests per day for the whole
Firebase project (all users together). Fixed texts (level-test listening
clips, the voice sample, "Dinle" in repeat exercises) are therefore generated
once here, saved under assets/audio/tts/, and played from the app bundle with
no AI request. Run again after the daily quota resets; existing files are
skipped, and the script stops at the first quota error.

    python3 tool/generate_speech.py            # generate missing clips
    python3 tool/generate_speech.py --list     # show what is missing

The file name must match bundledSpeechAsset() in lib/core/audio/tts_service.dart:
fnv1a64('v2|<voice>|<text>').m4a
"""

import base64
import json
import os
import re
import subprocess
import sys
import time
import tempfile
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'assets', 'audio', 'tts')
MODEL = 'gemini-3.8-flash-tts'
VOICES = {'kadin': 'Kore', 'erkek': 'Charon'}
# Only the text goes in the request: a style sentence in front of it was
# read aloud by the model.


def fnv1a64(text):
    h = 0xcbf29ce484222325
    for b in text.encode('utf-8'):
        h ^= b
        h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF
    return format(h, '016x')


def dart_strings(source, field):
    """Values of `field: 'a' 'b'` (adjacent Dart string literals)."""
    out = []
    for m in re.finditer(field + r":\s*((?:'(?:[^'\\]|\\.)*'\s*)+)[,)]", source):
        parts = re.findall(r"'((?:[^'\\]|\\.)*)'", m.group(1))
        out.append(''.join(parts).replace("\\'", "'"))
    return out


def wanted():
    """(voice, text) pairs, most important first."""
    quiz = open(os.path.join(ROOT, 'lib/features/onboarding/level_quiz.dart'),
                encoding='utf-8').read()
    profile = open(os.path.join(ROOT, 'lib/features/auth/profile_avatar_button.dart'),
                   encoding='utf-8').read()
    curriculum = json.load(open(os.path.join(ROOT, 'assets/content/curriculum.json'),
                                encoding='utf-8'))
    repeat = [e['text'].strip()
              for m in curriculum['modules'] for l in m['lessons']
              for e in l['exercises'] if e['type'] == 'repeat' and e.get('text')]
    sample = re.findall(r"_sample =\s*\n?\s*'((?:[^'\\]|\\.)*)'", profile)

    items = [('erkek', t) for t in dart_strings(quiz, 'audioText')]  # listening
    items += [(v, s) for s in sample for v in ('kadin', 'erkek')]
    items += [('kadin', t) for t in repeat]  # default voice first
    items += [('erkek', t) for t in repeat]
    return items


def path_for(voice, text):
    return os.path.join(OUT, fnv1a64(f'v2|{voice}|{text.strip()}') + '.m4a')


def api_key():
    key = os.environ.get('FIREBASE_API_KEY')
    if key:
        return key
    gs = json.load(open(os.path.join(ROOT, 'android/app/google-services.json')))
    return gs['client'][0]['api_key'][0]['current_key']


def synthesize(key, voice, text):
    url = ('https://firebasevertexai.googleapis.com/v1beta/projects/'
           f'diksiyon-kocu/models/{MODEL}:generateContent')
    body = {
        'contents': [{'role': 'user', 'parts': [{'text': text}]}],
        'generationConfig': {
            'responseModalities': ['AUDIO'],
            'speechConfig': {
                'voiceConfig': {'prebuiltVoiceConfig': {'voiceName': VOICES[voice]}},
                'languageCode': 'tr-TR',
            },
        },
    }
    req = urllib.request.Request(url, data=json.dumps(body).encode(), headers={
        'x-goog-api-key': key, 'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=120) as r:
        data = json.load(r)
    for part in data['candidates'][0]['content']['parts']:
        inline = part.get('inlineData')
        if inline and inline['mimeType'].startswith('audio/'):
            rate = re.search(r'rate=(\d+)', inline['mimeType'])
            return base64.b64decode(inline['data']), int(rate.group(1)) if rate else 24000
    raise RuntimeError('no audio in response')


def encode(pcm, rate, dest):
    """PCM16 → AAC .m4a with 0.45 s lead and 0.25 s tail silence."""
    with tempfile.NamedTemporaryFile(suffix='.raw', delete=False) as f:
        f.write(b'\0' * (int(rate * 0.45) * 2) + pcm + b'\0' * (int(rate * 0.25) * 2))
        raw = f.name
    try:
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-f', 's16le',
                        '-ar', str(rate), '-ac', '1', '-i', raw, '-c:a', 'aac',
                        '-b:a', '64k', '-movflags', '+faststart', dest], check=True)
    finally:
        os.unlink(raw)


def main():
    os.makedirs(OUT, exist_ok=True)
    missing = [(v, t) for v, t in wanted() if not os.path.exists(path_for(v, t))]
    if '--list' in sys.argv:
        for v, t in missing:
            print(v, os.path.basename(path_for(v, t)), t[:60])
        print(len(missing), 'missing')
        return
    key = api_key()
    done = 0
    for i, (voice, text) in enumerate(missing):
        if i:
            time.sleep(21)  # free tier: 3 requests per minute
        try:
            pcm, rate = synthesize(key, voice, text)
        except urllib.error.HTTPError as e:
            detail = e.read().decode(errors='replace')
            if e.code == 429:
                print(detail[:400])
                print(f'Daily quota reached after {done} clip(s); '
                      f'{len(missing) - done} left. Run again tomorrow.')
                return
            raise SystemExit(f'HTTP {e.code}: {detail[:500]}')
        encode(pcm, rate, path_for(voice, text))
        done += 1
        print('ok', voice, os.path.basename(path_for(voice, text)), text[:50])
    print(f'{done} generated, nothing missing.' if done == len(missing) else '')


if __name__ == '__main__':
    main()
