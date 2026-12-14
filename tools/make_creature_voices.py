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


# Give the reaction bank its own random stream, independent of speech timing.
RNG = np.random.default_rng(71913)


def screech(name, length, pitch_knots, loudness, wobble, fatal=False):
    """Three independently breaking registers and a ragged breath release."""
    t = np.arange(round(length*SR))/SR
    u = t/length

    def curve(knots):
        return np.interp(u, np.linspace(0, 1, len(knots)), knots)

    body = curve(loudness)
    gate = np.minimum(t/.0075, 1)*np.minimum((length-t)/.061, 1)
    flutter = np.sin(tau*np.cumsum(wobble + 3*irregular(t, 19) - 4*u)/SR)
    f0 = curve(pitch_knots)*(1 + .035*flutter + .029*irregular(t, 62))
    jaw = np.clip(body*.82 + .17*flutter, 0, 1)
    rasp = throat(t, f0, jaw, .43)
    # An uneven subharmonic falls away from the top note into a chest rattle.
    low = np.clip(.245*f0 + 42 + 24*irregular(t, 11), 88, 236)
    growl = throat(t, low, 1-.72*jaw, .79)
    # The narrow upper voice comes and goes with pressure. A bent partial
    # peels away midway through the cry, then shudders back into register.
    slip = .28*np.exp(-((u-.48)/.19)**2)
    frequency = f0*(1.57+slip+.06*flutter) + 39*irregular(t,22)
    phase = tau*np.cumsum(frequency)/SR
    beating = tau*np.cumsum(frequency*(1.018 + .044*irregular(t,13)))/SR
    split = np.sin(phase+.52*np.sin(2*phase))+.56*np.sin(beating)
    split = norm(band(split,420,3900)) * (.57+.43*np.sin(np.pi*u))
    rattle = np.sin(tau*np.cumsum(24+14*body+irregular(t,31)*5)/SR)
    air = norm(band(RNG.standard_normal(len(t)), 1260, 9400))
    hiss = .12*np.exp(-t*32)+.075*body+.19*np.exp(-((u-.79)/.185)**2)
    voice = .72*rasp + (.72 if fatal else .43)*growl*(1.22-.51*body)
    voice += .47*split*(.7+.3*flutter)
    # Let the lower throat and escaping air continue briefly after a pitch break.
    voice *= body*(.84+.23*flutter+.14*rattle)
    voice += air*hiss*(.72+.28*rattle) + .14*growl*np.sin(np.pi*u)**2
    if fatal:
        voice += .28*growl*(.6+.4*rattle)*np.exp(-((u-.67)/.24)**2)
    voice = band(voice,94,12200)
    # Dynamic soft knee for the initial shriek, leaving space for the shutter.
    voice /= np.maximum(1., (level(voice,19)/.52)**.55)
    bake("DEATH_CRIES" if fatal else "SCREECHES", name, voice*gate)


tau = 2*np.pi
screech("flash_yelp", .405, [304,827,764,640,389,226], [.94,1,.87,.62,.18,0], 17)
screech("flash_split", .57, [463,711,483,218,851,794,537,284], [.82,1,.63,.055,1,.82,.41,0], 24)
screech("flash_rip", .462, [224,463,687,898,783,430,158], [.68,.91,1,.85,.81,.48,0], 31)
screech("flash_choke", .43, [783,708,313,163,524,236,127], [.92,1,.64,.22,.79,.49,0], 13)
screech("flash_shrill", .61, [438,658,816,762,885,807,620,385,206], [.67,.98,.76,.82,1,.53,.45,.21,0], 21)
screech("flash_hiss", .505, [647,805,616,361,235,173], [.82,.97,.56,.19,.07,0], 29)
screech("burn_wail", 1.25, [276,653,792,686,823,718,511,460,315,207,130],
        [.86,1,.79,.81,.95,.72,.47,.56,.21,.14,0], 12, True)
screech("burn_break", 1.06, [385,797,663,462,213,629,709,370,225,121],
        [.96,1,.91,.49,.14,.85,.71,.43,.24,0], 19, True)
screech("burn_rattle", 1.13, [209,438,694,728,462,317,238,297,182,95],
        [.72,.93,1,.91,.75,.58,.26,.44,.24,0], 27, True)

lines = ["# Generated by tools/make_creature_voices.py", "extends RefCounted", ""]
tracks = ["const KEYS := {"]
for group, clips in BANK.items():
    lines.append(f"const {group} := [")
    for i, (filename, keys) in enumerate(clips):
        lines.append(f'\tpreload("res://art/creatures/{filename}.ogg"),')
        tracks.append(f'\t{group}[{i}]: "{keys}",')
    lines.append("]")
(ROOT / "game/voice_envelopes.gd").write_text("\n".join(lines + [""] + tracks + ["}", ""]))
