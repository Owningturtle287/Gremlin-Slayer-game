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
SR = 48000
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
    f, times, spec = signal.stft(source, SR, nperseg=1536, noverlap=1344)
    aperture = np.interp(times, t, jaw).clip(0, 1)
    response = .055 + .33*np.exp(-((f[:, None]-175)/170)**2)
    for low, high, width, gain in [(350, 790, 164, 1.10), (1720, 1190, 235, .91),
                                   (2650, 2210, 290, .56), (3850, 3440, 340, .31)]:
        center = low + (high-low)*aperture
        response = response + gain * np.exp(-((f[:, None]-center)/width)**2)
    tract = signal.istft(spec * response, SR, nperseg=1536, noverlap=1344)[1][:len(t)]
    return norm(band(tract, 69, 7500))


def articulation(text, speaker, tempo):
    """Use a pronunciation guide for timing and moving mouth resonances."""
    raw, rate = SYNTH.create(text, voice=speaker, speed=tempo,
                             lang="en-gb" if speaker.startswith("bm") else "en-us")
    active = np.flatnonzero(np.abs(raw) > .006)
    raw = raw[max(0, active[0]-600):active[-1]+870]
    return norm(signal.resample_poly(raw.astype(float), SR, rate))


def snarl(text, speaker, tempo, notes, squeeze):
    """Replace voiced excitation throughout, including the first and last vowels.

    A turbulent second fold, skipped pulses and a pinched, changing cavity
    produce the voice. Only the unvoiced consonants keep the guide's phase.
    """
    guide = articulation(text, speaker, tempo)
    t = np.arange(len(guide))/SR
    u = t/t[-1]
    pitch = pm.Sound(guide, SR).to_pitch(.004, 65, 480)
    voiced = pitch.selected_array["frequency"] > 0
    activity = np.interp(t, pitch.xs(), voiced.astype(float), left=0, right=0)
    # A whispered vowel may have no periodicity. Always replace the low
    # bands, and preserve the consonant edges above the voice resonances.
    f0 = np.interp(u, np.linspace(0, 1, len(notes)), notes)
    f0 *= 1 + .043*irregular(t, 46) + .023*irregular(t, 120)
    flutter = np.cumsum(29 + 7*irregular(t, 22) + .06*f0) / SR
    phase = np.cumsum(f0 * (1+.063*np.sin(2*np.pi*flutter))) / SR
    lower = np.cumsum(f0 * (.536 + .068*irregular(t, 17))) / SR
    choke = (.5 + .5*np.cos(2*np.pi*flutter))**3
    pressure = (1 - .54*choke) * (1+.18*irregular(t, 92))
    # Narrow glottal closures alternate irregularly with open, raspy ones.
    closure = np.sin(np.pi*phase)**18 * (1+.29*np.sin(np.pi*phase+.8))
    rattle = np.sin(np.pi*lower)**24
    split = np.sin(np.pi*(phase*1.67 + .2*irregular(t, 25)))**14
    turbulence = RNG.standard_normal(len(t)) * (.038 + .125*choke + .068*rattle)
    source = (closure + .51*rattle + .39*split - .26 + turbulence) * pressure
    window = dict(fs=SR, nperseg=1536, noverlap=1344)
    f, times, speech = signal.stft(guide, **window)
    carrier = signal.stft(source, **window)[2]
    # Remove pitch from the guide spectrum. Shift the formants independently
    # of the pulse rate to put a small, changing mouth over a coarse throat.
    def envelope(spec):
        power = ndimage.gaussian_filter1d(abs(spec)**2, 3.25, axis=0)
        return np.sqrt(power + 1e-12)
    resonances = envelope(speech)
    openness = np.clip(level(band(guide, 160, 1850), 23) * .82, 0, 1)
    warp = squeeze + .065*np.interp(times, t, 1-openness) + .015*irregular(times, 21)
    shift = 1 + (warp-1) * np.clip(f[:, None]/550, 0, 1)
    freqs = np.arange(len(f))[:, None] / shift
    mouth = ndimage.map_coordinates(resonances, [freqs, np.broadcast_to(
        np.arange(len(times)), freqs.shape)], order=1, mode="nearest")
    air = np.interp(times, t, 1-activity)
    consonants = np.clip((f[:, None]-1450)/2100, 0, 1) * (.14 + .86*air)
    consonants = np.maximum(consonants, np.clip((f[:, None]-4500)/1700, 0, 1))
    body = carrier / envelope(carrier) * mouth
    spectrum = body*np.sqrt(1-consonants) + speech*np.sqrt(consonants)
    x = signal.istft(spectrum, **window)[1][:len(t)]
    # A coarser throat opens in sympathy with the stressed syllables.
    low = throat(t, np.clip(f0*.58, 68, 157), openness, .77)
    x = norm(x) * (.98 - .21*choke) + .39*low*openness*pressure
    # Give the front of the mouth a short, changing resonant peak. This
    # keeps the vowel transitions clear above the station's low machinery.
    bite = band(np.tanh(1.7*x), 1000, 5200)
    presence = band(x, 1050, 3700)
    x += .32*norm(bite) + (.27+.19*openness)*norm(presence) + .13*band(x, 4400, 10500)
    gate = np.minimum(1, t/.008)*np.minimum(1, (t[-1]-t)/.012)
    return norm(x * gate)


def catch(duration, pitch, inhale=False):
    """Short inhaled rasp or a chittering release, with no speech guide."""
    t = np.arange(round(duration*SR))/SR
    u = t/duration
    f0 = pitch * np.interp(u, [0,.27,.4,.84,1], [.77,1.18,.87,.71,.52])
    jaw = np.sin(np.pi*u)**1.1
    breath = norm(band(RNG.standard_normal(len(t)), 850, 7350))
    sputter = .63 + .37*np.sin(2*np.pi*(14*t+13*t*t))
    x = throat(t, f0, jaw*.65, 1.13)*sputter + .38*breath
    return (x[::-1] if inhale else x) * jaw


def taunt(name, speaker, lead, bite, gap, growl, tail):
    first = snarl(lead[0], speaker, *lead[1:])
    last = snarl(bite[0], speaker, *bite[1:])
    parts = [.48*catch(.144, growl, True), first, .72*catch(gap, growl),
             1.16*last, .60*catch(tail, growl*1.38)]
    bake("TAUNTS", name, np.concatenate(parts))


def bake(group, name, x):
    # All reflections belong to the station. Bake direct sound with a gentle
    # peak knee, leaving space for the simultaneous shutter and impacts.
    x = band(norm(x), 78, 15700)
    y = 3.1*np.tanh(x/3.1)
    target = .124 if group in ("SCREECHES", "DEATH_CRIES") else .178
    y *= min(.81/np.max(abs(y)), target/rms(y))
    path = ROOT / "art/creatures" / (name+".ogg")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(SR),
                    "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "8", str(path)],
                   input=y.astype("<f4").tobytes(), check=True)
    jaw = level(band(y, 130, 1900), 32)[::SR//25]
    values = np.rint(9 * jaw / np.percentile(jaw, 94)).clip(0, 9)
    keys = "".join(str(int(v)) for v in values) + "0"
    BANK[group].append((name, keys))
    print(group, name, round(len(y)/SR, 2), "s")


def cackle(name, speaker, pattern):
    # Separate utterances allow a swallowed second syllable, a longer drawn-out
    # laugh and a sudden last bark instead of evenly timed spoken "ha"s.
    chunks = []
    for syllable, median, duration, gain, gap in pattern:
        v = snarl(syllable, speaker, 1.06, np.array([1.05, 1.62, 1.36, .91])*median, 1.08)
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


# Write the two halves of each line as separate gestures. The second half
# can break register, accelerate or drag through the last consonant.
taunt("little_light", "bm_george",
      ("Out goes", 1.15, [154, 245, 183, 122, 161], 1.087),
      ("the little light!", 1.12, [136, 167, 232, 176, 265, 197, 103], 1.115), .128, 138, .196)
taunt("in_the_dark", "am_fenrir",
      ("Better", 1.19, [114, 228, 164, 116], 1.115),
      ("in the dark!", .97, [142, 195, 173, 126, 91, 152], 1.086), .153, 119, .258)
taunt("too_slow", "am_michael",
      ("Too slow!", 1.24, [175, 273, 221, 157, 175], 1.105),
      ("Too slow!", 1.10, [233, 181, 212, 160, 97], 1.128), .108, 179, .214)
taunt("closer", "bm_george",
      ("Come closer.", 1.21, [172, 130, 191, 232, 153, 125], 1.087),
      ("Closer!", 1.08, [154, 282, 217, 179, 91], 1.13), .205, 105, .237)
taunt("teeth", "am_fenrir",
      ("Show me your", 1.22, [128, 197, 239, 168, 129, 116], 1.108),
      ("Teeth!", .93, [161, 274, 253, 193, 119, 103, 155], 1.154), .161, 133, .189)
taunt("smell_fear", "am_michael",
      ("I can smell", 1.14, [135, 211, 162, 141, 230, 181], 1.11),
      ("your fear!", 1.0, [188, 139, 243, 179, 142, 95], 1.118), .208, 109, .206)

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
