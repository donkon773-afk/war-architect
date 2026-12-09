"""Generate voiced mission dialogue; fictional text only, no game/account data."""
import asyncio
import json
import math
import random
import subprocess
import sys
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'dist' / 'last-flight-audio-tools'))
import edge_tts
import imageio_ffmpeg

MISSION = ROOT / 'missions' / 'WA_Darwin_LastFlight.australia'
VOICES = {'command': 'en-AU-WilliamNeural', 'marine': 'en-US-GuyNeural',
          'medic': 'en-US-ChristopherNeural', 'pilot': 'en-AU-WilliamNeural',
          'pla': 'zh-CN-YunxiNeural'}

async def main():
    lines = json.loads((MISSION / 'dialogue.json').read_text(encoding='utf-8'))
    if '--sample' in sys.argv:
        lines = [lines[0], next(x for x in lines if x['voice'] == 'pla')]
    out = MISSION / 'audio'
    out.mkdir(parents=True, exist_ok=True)
    cache = ROOT / 'dist' / 'last-flight-audio-cache'
    cache.mkdir(parents=True, exist_ok=True)
    manifest_file = out / 'manifest.json'
    manifest = json.loads(manifest_file.read_text(encoding='utf-8')) if manifest_file.exists() else {}
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    semaphore = asyncio.Semaphore(3)

    async def render(line):
        async with semaphore:
            dest = out / (line['id'] + '.ogg')
            if dest.exists() and line['id'] in manifest:
                return
            source = cache / (line['id'] + '.mp3')
            text = line.get('zh', line['en'])
            await asyncio.wait_for(edge_tts.Communicate(text, VOICES[line['voice']], rate='-4%').save(str(source)), 35)
            wav = cache / (line['id'] + '.wav')
            subprocess.run([ffmpeg, '-v', 'error', '-y', '-i', str(source), '-ac', '1', '-ar', '22050',
                            '-af', 'highpass=f=300,lowpass=f=3400,acompressor=threshold=0.15:ratio=3:makeup=1.5',
                            str(wav)], check=True, timeout=25)
            subprocess.run([ffmpeg, '-v', 'error', '-y', '-i', str(wav), '-c:a', 'libvorbis', '-q:a', '3', str(dest)], check=True, timeout=25)
            with wave.open(str(wav), 'rb') as stream:
                duration = round(stream.getnframes() / stream.getframerate(), 2)
            manifest[line['id']] = {'duration': duration, 'voice': VOICES[line['voice']], 'language': 'zh-CN' if 'zh' in line else 'en'}
            print('voiced', line['id'], duration, flush=True)

    results = await asyncio.gather(*(render(line) for line in lines), return_exceptions=True)
    manifest_file.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding='utf-8')
    # A short original radio click, not copied from any game/mod recording.
    rng = random.Random(41)
    with wave.open(str(out / 'click.wav'), 'wb') as stream:
        stream.setnchannels(1)
        stream.setsampwidth(2)
        stream.setframerate(22050)
        samples = bytearray()
        for i in range(6615):
            t = i / 22050
            amplitude = (math.exp(-t * 45) + 0.2 * math.exp(-((t - 0.17) / 0.025) ** 2))
            value = int(9000 * amplitude * (rng.random() * 2 - 1))
            samples.extend(max(-32768, min(32767, value)).to_bytes(2, 'little', signed=True))
        stream.writeframes(bytes(samples))
    errors = [str(result) for result in results if isinstance(result, Exception)]
    if errors:
        print(json.dumps({'errors': errors}, ensure_ascii=False))
        raise SystemExit(1)

if __name__ == '__main__':
    asyncio.run(main())
