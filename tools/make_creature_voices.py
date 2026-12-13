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
BANK = {"CACKLES": [], "TAUNTS": [], "LEAPS": [], "SWIPES": [],
        "SCREECHES": [], "DEATH_CRIES": []}
REGISTER = 2**(2/12)  # Two semitones, without accelerating syllables.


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
    median *= REGISTER
    tuned = call([sound, pitch], "Change gender", tract * 1.056, median, 1.16, 1.0)
    voice = norm(band(tuned.values[0], 85, 9200))
    t = np.arange(len(voice))/SR
    # Short irregular catches at the glottis. Modulate the path length, not
    # the whole recording speed, so the breaks resolve back into the syllable.
    delay = .00035*np.sin(2*np.pi*np.cumsum(22+6*irregular(t, 28))/SR)
    voice = np.interp(t + delay, t, voice)
    envelope = level(band(voice, 110, 2200), 22)
    jaw = (.10 + .50*envelope).clip(0, 1)
    pitch_track = pitch.selected_array["frequency"]
    voiced = pitch_track > 0
    contour = np.interp(t, pitch.xs()[voiced], pitch_track[voiced])
    contour *= median / np.median(contour)
    # Keep a rough lower octave under each vowel, with breath in the gaps.
    under = throat(t, np.clip(contour * .62, 59, 124), jaw, .89)
    whisper = norm(band(RNG.standard_normal(len(t)), 1300, 6100)) * level(voice)
    tremor = np.sin(2*np.pi*np.cumsum(31 + 5*irregular(t, 15))/SR)
    # A pinched second resonance follows the voiced vowels. Restrict the
    # distortion to a mid band to keep the consonants and low end distinct.
    reed = throat(t, np.clip(contour*1.89, 155, 340), 1-jaw*.56, .38)
    rasp = norm(band(np.tanh(2.2*voice + .58*under*envelope), 780, 3600))
    breaks = (.5 + .5*np.sin(2*np.pi*np.cumsum(14+4*irregular(t, 9))/SR))**3
    dry = voice*(1 + .30*tremor) + rough * envelope * (.83*under + .48*reed)
    dry += (.25 + .19*breaks) * rasp + .13*whisper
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
    # Keep the piercing distress calls below the speech bus level.
    target = .115 if group in ("SCREECHES", "DEATH_CRIES") else .165
    y *= min(.82/np.max(abs(y)), target/rms(y))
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
    body = throat(t, f0*REGISTER, post + .23 * pre, 1.24 + .13*variant)
    body += .29*norm(band(np.tanh(body*1.6), 760, 3600))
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

def screech(name, length, pitch_knots, loudness, wobble, fatal=False):
    """Pitch breaks, two beating folds and a breathy, tearing release."""
    t = np.arange(round(length*SR))/SR
    u = t/length
    def curve(knots):
        return np.interp(u, np.linspace(0, 1, len(knots)), knots)
    body = curve(loudness)
    gate = np.minimum(t/.013, 1) * np.minimum((length-t)/.034, 1)
    flutter = np.sin(2*np.pi*np.cumsum(wobble + 2.8*irregular(t, 15))/SR)
    f0 = curve(pitch_knots) * (1 + .048*flutter + .024*irregular(t, 53))
    jaw = np.clip(body*.88 + .15*flutter, 0, 1)
    shriek = throat(t, f0, jaw, .36)
    snarl = throat(t, f0 * (.41+.04*irregular(t, 9)), 1-.63*jaw, .91)
    # The upper fold slips in and out of sync as air pressure falls.
    phase = np.cumsum(f0*(1.48+.06*flutter))/SR
    whistle = np.sin(2*np.pi*phase + .54*np.sin(4*np.pi*phase))
    air = norm(band(RNG.standard_normal(len(t)), 1150, 6500))
    voice = (.72*shriek + (.55 if fatal else .36)*snarl + .29*whistle)
    voice *= body * (1+.14*flutter)
    voice += air*(.08*body + .16*np.exp(-t*39) + .10*np.sin(np.pi*u)**2)
    bake("DEATH_CRIES" if fatal else "SCREECHES", name, voice*gate)


# Each outline has a distinct onset, register, rhythm and release.
screech("flash_yelp", .265, [250, 560, 477, 290, 186], [1, .93, .65, .33, 0], 19)
screech("flash_split", .39, [316, 487, 237, 603, 437, 202], [.82, .96, .13, 1, .54, 0], 24)
screech("flash_rip", .345, [189, 372, 630, 569, 359], [.62, .77, 1, .7, 0], 32)
screech("flash_choke", .31, [513, 468, 212, 338, 137], [1, .95, .5, .77, 0], 15)
screech("flash_shrill", .42, [247, 504, 441, 636, 373, 240], [.61, 1, .76, .95, .52, 0], 20)
screech("flash_hiss", .29, [350, 483, 370, 203, 154], [.9, 1, .54, .21, 0], 34)
screech("burn_wail", .85, [271, 556, 514, 591, 347, 308, 154], [.96, 1, .67, .94, .7, .29, 0], 14, True)
screech("burn_break", .71, [359, 612, 404, 247, 533, 313, 132], [1, .84, .5, .18, .96, .53, 0], 21, True)
screech("burn_rattle", .78, [212, 415, 525, 403, 254, 178, 106], [.68, .9, 1, .81, .6, .39, 0], 26, True)

lines = ["# Generated by tools/make_creature_voices.py", "extends RefCounted", ""]
tracks = ["const KEYS := {"]
for group, clips in BANK.items():
    lines.append(f"const {group} := [")
    for i, (filename, keys) in enumerate(clips):
        lines.append(f'\tpreload("res://art/creatures/{filename}.ogg"),')
        tracks.append(f'\t{group}[{i}]: "{keys}",')
    lines.append("]")
(ROOT / "game/voice_envelopes.gd").write_text("\n".join(lines + [""] + tracks + ["}", ""]))
