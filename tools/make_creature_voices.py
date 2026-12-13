"""Bake the original gremlin voice bank and its synchronized jaw tracks.

Use kokoro-onnx, praat-parselmouth, NumPy, SciPy and FFmpeg. Pass the folder
containing kokoro-v1.0.int8.onnx and voices-v1.0.bin. Only Ogg clips and a
short amplitude trace per clip are required by the game.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
import parselmouth as pm
from kokoro_onnx import Kokoro
from parselmouth.praat import call
from scipy import ndimage, signal

ROOT = Path(__file__).resolve().parents[1]
MODELS = Path(sys.argv[1])
SYNTH = Kokoro(str(MODELS / "kokoro-v1.0.int8.onnx"), str(MODELS / "voices-v1.0.bin"))
SR = 24000
RNG = np.random.default_rng(6081)
BANK = {"CACKLES": [], "TAUNTS": [], "LEAPS": [], "SWIPES": []}


def band(x, low, high):
    return signal.sosfilt(signal.butter(2, [low, high], fs=SR, btype="bandpass", output="sos"), x)


def rms(x):
    return max(1e-8, np.mean(x*x)**.5)


def norm(x):
    return x/rms(x)


def level(x, ms=17):
    return np.sqrt(ndimage.uniform_filter1d(x*x, round(ms * .001 * SR)).clip(0))


def irregular(t, hz):
    knots = np.arange(0, t[-1] + 1/hz, 1/hz)
    return np.interp(t, knots, RNG.normal(size=len(knots)))


def throat(t, f0, jaw, grit):
    """Pulse pairs, a slower false fold and turbulent air through a moving vocal tract."""
    phase = np.cumsum(f0 * (1 + .04*irregular(t, 65) + .026*irregular(t, 18))) / SR
    flutter = np.cumsum((34 + 6*irregular(t, 19) + .081*f0) / SR)
    valve = np.sin(np.pi * (phase % 1))**6
    fold = (.57 + .43*np.cos(2*np.pi*flutter + .3*np.sin(phase*2.1)))**2
    air = RNG.standard_normal(len(t))
    source = (valve - .3125) * (1 + .35*np.sin(np.pi*phase))
    source += grit * (.42 * fold + (.08 + .28*fold + .12*valve) * air)
    source *= .48 + fold
    # Move the resonances from a pinched snarl to an open bark. Interpolate
    # gains over short overlapping frames so rapid jaw changes stay continuous.
    f, times, spec = signal.stft(source, SR, nperseg=768, noverlap=672)
    aperture = np.interp(times, t, jaw).clip(0, 1)
    response = .055 + .33*np.exp(-((f[:, None]-175)/170)**2)
    for low, high, width, gain in [(350, 790, 164, 1.10), (1720, 1190, 235, .91),
                                   (2650, 2210, 290, .56), (3850, 3440, 340, .31)]:
        center = low + (high-low)*aperture
        response = response + gain * np.exp(-((f[:, None]-center)/width)**2)
    tract = signal.istft(spec * response, SR, nperseg=768, noverlap=672)[1][:len(t)]
    return norm(band(tract, 69, 7500))


def speak(text, speaker, median, tract, tempo, rough, laugh=False):
    raw, rate = SYNTH.create(text, voice=speaker, speed=tempo,
                             lang="en-gb" if speaker.startswith("bm") else "en-us")
    assert rate == SR
    active = np.flatnonzero(np.abs(raw) > .007)
    raw = raw[max(0, active[0]-950):active[-1]+1100]
    sound = pm.Sound(raw, SR)
    pitch = sound.to_pitch(.005, 60, 395)
    # Alter resonance and voicing independently. Preserve consonants and timing.
    tuned = call([sound, pitch], "Change gender", tract, median, 1.08, 1.0)
    voice = norm(band(tuned.values[0], 85, 9200))
    t = np.arange(len(voice))/SR
    envelope = level(band(voice, 110, 2200), 22)
    jaw = (.10 + .50*envelope).clip(0, 1)
    pitch_track = pitch.selected_array["frequency"]
    voiced = pitch_track > 0
    contour = np.interp(t, pitch.xs()[voiced], pitch_track[voiced])
    contour *= median / np.median(contour)
    # Keep a rough lower octave under each vowel, with breath in the gaps.
    under = throat(t, np.clip(contour * .57, 51, 105), jaw, .69)
    whisper = norm(band(RNG.standard_normal(len(t)), 1300, 6100)) * level(voice)
    tremor = np.sin(2*np.pi*np.cumsum(31 + 5*irregular(t, 15))/SR)
    dry = voice*(1 + .22*tremor) + rough * envelope * under + .092*whisper
    dry += .14*band(voice, 700, 4000)
    if laugh:
        # A lurch into the vowel and a catching breath at the end of the pulse.
        u = t/t[-1]
        dry *= (.72 + .28*np.sin(np.pi*u)) * (1 - .22*irregular(t, 13))
    dry *= np.minimum(1, t/.007) * np.minimum(1, (t[-1]-t)/.021)
    return norm(dry)


def bake(group, name, x):
    x = band(np.tanh(.54 * norm(x)), 71, 9800)
    # Bake short, diffuse tunnel reflections, keeping the direct sound in front.
    t = np.arange(round(SR*.21))/SR
    ir = band(RNG.standard_normal(len(t)), 170, 4350) * np.exp(-t*22)
    ir[:round(.018*SR)] = 0
    ir *= .145 / np.linalg.norm(ir)
    ir[0] = 1
    y = signal.fftconvolve(x, ir)
    y *= min(.82/np.max(abs(y)), .165/rms(y))
    path = ROOT / "art/creatures" / (name+".ogg")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(SR),
                    "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "7", str(path)],
                   input=y.astype("<f4").tobytes(), check=True)
    # Exclude the reflection tail from the 25 Hz mouth envelope.
    jaw = level(band(x, 130, 1900), 32)[::SR//25]
    values = np.rint(9 * jaw / np.percentile(jaw, 94)).clip(0, 9)
    keys = "".join(str(int(v)) for v in values) + "00"
    BANK[group].append((name, keys))
    print(group, name, round(len(y)/SR, 2), "s")


def cackle(name, speaker, pattern):
    # Separate utterances allow a swallowed second syllable, a longer drawn-out
    # laugh and a sudden last bark instead of evenly timed spoken "ha"s.
    chunks = []
    for syllable, median, duration, gain, gap in pattern:
        v = speak(syllable, speaker, median, .86, 1.06, .66, True)
        stretched = call(pm.Sound(v, SR), "Lengthen (overlap-add)", 65, 375,
                         np.clip(duration * SR/len(v), .58, 1.32)).values[0]
        t = np.arange(len(stretched))/SR
        gate = np.minimum(1, t/.012) * np.minimum(1, (t[-1]-t)/.037)
        chunks.append(gain * gate * stretched)
        chunks.append(np.zeros(round(SR*gap)))
    v = np.concatenate(chunks)
    t = np.arange(len(v))/SR
    gasp = norm(band(RNG.standard_normal(len(t)), 520, 5400))
    v += .13 * gasp * (1-np.clip(level(v)*1.1, 0, 1)) * np.sin(np.pi*t/t[-1])
    bake("CACKLES", name, v)


def attack(name, leap, variant):
    # The intake begins with the coil. Place the open-jaw transient at the
    # launch and the ragged exhale during recovery, before spatial playback.
    launch = .446 if leap else .334
    end = launch + (.48 if leap else .35)
    t = np.arange(round(end*SR))/SR
    u = t/launch
    v = (t-launch)/(end-launch)
    pre = np.interp(u, [0, .13, .39, .74, .91, 1], [0, .18, .37, .52, .11, 0])
    post = np.interp(v, [0, .052, .17, .47, .62, .8, 1], [0, 1, .94, .76, .51, .24, 0])
    f0 = np.interp(u, [0, .6, 1], [68, 95, 74]) + variant*6
    f0 += np.interp(v, [0, .11, .31, .62, 1], [0, 87-variant*12, 38, 16, -14])
    body = throat(t, f0, post + .23 * pre, 1.12 + .13*variant)
    air = norm(band(RNG.standard_normal(len(t)), 560+260*variant, 5050))
    rasp = norm(band(RNG.standard_normal(len(t)), 1600, 7100))
    x = body * (pre*.85 + post) + air * (.46*pre + .21*post)
    x += rasp * (.28 * np.exp(-((v-.05)/.095)**2) + .085 * post)
    x *= np.clip(1+.21*irregular(t, 46), .53, 1.44)
    bake("LEAPS" if leap else "SWIPES", name, x)


for key, speaker, phrase, middle, tract, tempo in [
    ("little_light", "bm_lewis", "Out goes the little light.", 98, .87, .94),
    ("in_the_dark", "am_onyx", "Better in the dark.", 86, .89, .90),
    ("too_slow", "am_michael", "Too slow! Too slow!", 121, .85, 1.02),
    ("closer", "bm_george", "Come closer. Closer!", 108, .86, .96),
    ("teeth", "am_adam", "Show me your teeth.", 95, .86, .9),
    ("smell_fear", "am_onyx", "I can smell your fear.", 92, .9, .94),
]:
    bake("TAUNTS", key, speak(phrase, speaker, middle, tract, tempo, .46))

cackle("gutter_laugh", "am_michael", [
    ("Heh!", 105, .22, .72, .061), ("Hah!", 124, .18, 1.06, .012),
    ("Ahahaha!", 137, .57, .91, .084), ("Hah!", 91, .29, .68, .0)])
cackle("feral_chuckle", "bm_lewis", [
    ("Ha!", 117, .20, .95, .022), ("Heh!", 101, .17, .72, .009),
    ("Heh!", 94, .22, .65, .135), ("Hahaha!", 116, .55, .99, .0)])
cackle("snorting_fit", "am_adam", [
    ("Hah!", 94, .31, .9, .094), ("Ha!", 115, .20, 1, .018),
    ("Hahaha!", 130, .48, 1.03, .023), ("Heh!", 87, .245, .56, .0)])

for jumping, pair in [(True, ("leap_howl", "leap_roar")), (False, ("swipe_bark", "swipe_snarl"))]:
    for variation, filename in enumerate(pair):
        attack(filename, jumping, variation)

lines = ["# Generated by tools/make_creature_voices.py", "extends RefCounted", ""]
tracks = ["const KEYS := {"]
for group, clips in BANK.items():
    lines.append(f"const {group} := [")
    for i, (filename, keys) in enumerate(clips):
        lines.append(f'\tpreload("res://art/creatures/{filename}.ogg"),')
        tracks.append(f'\t{group}[{i}]: "{keys}",')
    lines.append("]")
(ROOT / "game/voice_envelopes.gd").write_text("\n".join(lines + [""] + tracks + ["}", ""]))
