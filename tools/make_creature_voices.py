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
from scipy import ndimage, signal

ROOT = Path(__file__).resolve().parents[1]
MODELS = Path(sys.argv[1])
SYNTH = Kokoro(str(MODELS / "kokoro-v1.0.int8.onnx"), str(MODELS / "voices-v1.0.bin"))
SR = 48000
RNG = np.random.default_rng(9218)
BANK = {"CACKLES": [], "TAUNTS": [], "LEAPS": [], "SWIPES": [],
        "SCREECHES": [], "DEATH_CRIES": [], "CHATTER": []}
TAU = 2 * np.pi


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
    guide = articulation(text, speaker, min(1.53, tempo*1.19))
    # Rush into the middle of each word and strain against the last vowel.
    samples = np.arange(len(guide))
    grid = np.linspace(0, len(guide)-1, 6)
    guide = np.interp(np.interp(samples, grid, grid * [1, .85, 1.10, 1.12, 1.035, 1]), samples, guide)
    t = np.arange(len(guide))/SR
    u = t/t[-1]
    pitch = pm.Sound(guide, SR).to_pitch(.004, 65, 480)
    voiced = pitch.selected_array["frequency"] > 0
    activity = np.interp(t, pitch.xs(), voiced.astype(float), left=0, right=0)
    # A whispered vowel may have no periodicity. Always replace the low
    # bands, and preserve the consonant edges above the voice resonances.
    f0 = np.interp(u, np.linspace(0, 1, len(notes)), notes)
    f0 *= 1.17 + .049*irregular(t, 46) + .027*irregular(t, 120)
    flutter = np.cumsum(29 + 7*irregular(t, 22) + .06*f0) / SR
    phase = np.cumsum(f0 * (1+.063*np.sin(2*np.pi*flutter))) / SR
    lower = np.cumsum(f0 * (.492 + .027*irregular(t, 17))) / SR
    choke = (.5 + .5*np.cos(2*np.pi*flutter))**3
    pressure = (1 - .54*choke) * (1+.25*irregular(t, 92))
    # Narrow glottal closures alternate irregularly with open, raspy ones.
    closure = np.sin(np.pi*phase)**18 * (1+.29*np.sin(np.pi*phase+.8))
    rattle = np.sin(np.pi*lower)**24
    split = np.sin(np.pi*(phase*1.67 + .2*irregular(t, 25)))**14
    turbulence = RNG.standard_normal(len(t)) * (.029 + .15*choke + .041*rattle)
    source = (closure + .64*rattle + .22*split - .26 + turbulence) * pressure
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
    warp = squeeze + .052 + .065*np.interp(times, t, 1-openness) + .015*irregular(times, 21)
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
    x = norm(x) * (.98 - .21*choke) + .19*low*openness*pressure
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
    parts = [first, .22*catch(gap*.78, growl), 1.08*last, .31*catch(tail*.61,growl)]
    bake("TAUNTS", name, np.concatenate(parts))


def bake(group, name, x):
    # All reflections belong to the station. Bake direct sound with a gentle
    # peak knee, leaving space for the simultaneous shutter and impacts.
    x = band(norm(x), 78, 15700)
    y = 3.1*np.tanh(x/3.1)
    target = {"SCREECHES": .109, "DEATH_CRIES": .109, "CHATTER": .124}.get(group, .178)
    y *= min(.81/np.max(abs(y)), target/rms(y))
    path = ROOT / "art/creatures" / (name+".ogg")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(SR),
                    "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "8", str(path)],
                   input=y.astype("<f4").tobytes(), check=True)
    jaw = level(band(y, 130, 3800), 32)[::SR//25]
    values = np.rint(9 * jaw / np.percentile(jaw, 94)).clip(0, 9)
    keys = "".join(str(int(v)) for v in values) + "0"
    BANK[group].append((name, keys))
    print(group, name, round(len(y)/SR, 2), "s")



def call(duration, notes, pressure, vowel, tremor=14, grit=.55):
    """A single voiced gesture. Two folds lock, split and collapse back into fry.

    The small nasal tract opens into a wide /a/ at peak pressure. Keep the
    sharp inhalation and the trailing spit separate from the pitched voice.
    """
    t = np.arange(round(duration * SR)) / SR
    u = t / duration

    def contour(values):
        return np.interp(u, np.linspace(0, 1, len(values)), values)

    air = contour(pressure)
    pulse = np.sin(TAU*np.cumsum(tremor + 2*irregular(t, 16))/SR)
    fry = np.sin(TAU*np.cumsum(41 + 10*irregular(t, 32))/SR)
    stress = np.clip(air + .085*pulse + .055*irregular(t, 41), 0, 1)
    f0 = contour(notes) * (1 + .046*pulse + .021*irregular(t, 73) + .018*fry)
    phase = np.cumsum(f0)/SR
    second = np.cumsum(f0*(.497 + .018*irregular(t, 21) + .065*(1-stress)))/SR
    air_noise = RNG.standard_normal(len(t))
    glottis = (np.sin(np.pi*phase)**14 - .209) * (1+.44*np.sin(TAU*second))
    rattle = np.sin(np.pi*second)**24 - .161
    glottis += (.54 + .48*(1-stress))*rattle + grit*air_noise*(.079+.052*fry)
    glottis *= 1+.2*fry+.13*irregular(t, 135)
    window = dict(fs=SR, nperseg=1024, noverlap=896)
    freq, times, spec = signal.stft(glottis, **window)
    opening = np.interp(times, t, stress * (.37 + .63*vowel))
    # Small, mobile mouth with a narrow nasal ridge behind the teeth.
    filt = .036 + .19*np.exp(-((freq[:, None]-285)/230)**2)
    for start, end, width, gain in [(375, 1010, 210, 1.15), (2450, 1420, 264, .78),
                                     (3050, 2790, 380, .52), (4670, 3680, 540, .21)]:
        center = start + (end-start)*opening + 47*irregular(times, 30)
        filt = filt + gain*np.exp(-((freq[:, None]-center)/width)**2)
    resonant = signal.istft(spec*filt, **window)[1][:len(t)]
    rasp = throat(t, np.clip(f0*.46, 89, 264), stress, .94)
    voice = norm(resonant) + (.17 + .44*grit*(1-stress))*rasp
    voice += .18*norm(band(np.tanh(1.26*voice), 1350, 6200))
    breath = norm(band(air_noise, 680, 8270))
    attack = np.exp(-((t-.017)/.024)**2)
    exhale = np.exp(-((u-.83)/.17)**2)
    voice = voice*air*(.91 + .14*pulse) + breath*(.18*attack + .16*exhale*grit)
    return voice*np.clip(t/.006, 0, 1)*np.clip((duration-t)/.027, 0, 1)


def cackle(name, peaks, intervals, opening):
    """One connected run of fast, increasingly breathless open vowels."""
    boundaries = np.cumsum([0] + intervals) * .001
    t = np.arange(round(boundaries[-1]*SR))/SR
    cycle = np.interp(t, boundaries, np.arange(len(boundaries)))
    phase = cycle % 1
    u = t / boundaries[-1]
    lungs = np.clip((1-u)*2.25, .24, 1)
    # Slightly late second peak in each cackle. Vowels do not stop between
    # pulses. The folds and the air keep moving as the jaw snaps shut.
    jaw = np.interp(phase,[0,.12,.31,.58,.78,1], [.12,.48,1,.79,.33,.12])
    f0 = np.interp(cycle, np.arange(len(peaks))+.34, peaks)
    f0 *= (.91+.12*jaw)*(1+.028*irregular(t,91)+.071*irregular(t,28))
    cycles = np.cumsum(f0)/SR
    waves = np.sin(TAU*cycles + .23*np.sin(TAU*cycles*.5))
    waves += .55*np.sin(TAU*(cycles*.495+.032*irregular(t,31)))
    teeth = np.tanh(waves*1.96 + .28*RNG.standard_normal(len(t)))
    voice = .36*norm(band(teeth,410,2050)) + .83*norm(band(teeth,1020,1610))
    voice += .41*norm(band(teeth,1890,3860))
    snarl = throat(t, f0*.53, jaw, .68)
    hiss = norm(band(RNG.standard_normal(len(t)),650,4830))
    tongue = np.interp(phase, [0,.16,.25,.65,.78,1], [0,.08,.73,.64,.14,0])
    breath = norm(band(hiss,960,2030))
    accent = np.clip(1 + .22*irregular(t,9) + .16*irregular(t,49), .37, 1.56)
    body = (voice+.32*snarl)*tongue*accent*(1-.39*u)
    body *= np.interp(u, [0,.24,.37,.55,1], [.91,1,.56,1.14,.68])
    body += (.39*breath+.27*hiss)*(.22+.85*jaw+.21*u) + .23*snarl*jaw
    body *= lungs*np.clip(t/.013,0,1)*np.clip((t[-1]-t)/.12,0,1)
    first = call(.126, [421,opening*.87,opening,opening*.98], [.05,1,.91,.33], .92, 18)
    bake("CACKLES", name, np.concatenate([first*.74,body]))


def attack(name, leap, notes, vowel):
    # The jaw opens at launch. The intake and attack occupy the same track
    # so pausing and spatial filtering cannot pull the two apart.
    length = .412 if leap else .304
    intake = catch(length, notes[0]*.8, True)
    t = np.arange(len(intake))/SR
    air = np.clip(t/length,0,1)
    intake = .35*intake + .51*throat(t, notes[0]*.47*(.66+air), .42*air, 1.03)*air**2
    intake *= np.clip((length-t)/.038,0,1)
    bite = call(.45 if leap else .345, np.array(notes)*1.19, [.11, 1, .92, .69, .76, .23, 0], vowel, 19 if leap else 12, 1.2)
    t = np.arange(len(bite))/SR
    pressure = np.interp(t/t[-1], [0,.09,.28,.61,.88,1],[0,1,.87,.46,.18,0])
    chest = throat(t, 126+112*pressure, pressure, 1.14)
    bite += (.32 if leap else .49) * chest * pressure
    bite += .18*norm(band(np.tanh(2*bite), 910, 3900))*pressure
    bake("LEAPS" if leap else "SWIPES", name, np.concatenate([.37*intake, bite]))


taunt("little_light", "bm_george",
      ("Click, click!", 1.22, [249, 476, 352, 212], 1.20),
      ("Lights out!", 1.13, [318, 427, 325, 196, 352, 180, 119], 1.16), .102, 187, .207)
taunt("in_the_dark", "am_fenrir",
      ("Dark!", 1.23, [186, 312, 251, 155], 1.15),
      ("Nice and dark!", 1.22, [269, 448, 317, 245, 182, 136], 1.21), .143, 195, .223)
taunt("too_slow", "am_michael",
      ("Missed!", 1.21, [239, 412, 331, 164], 1.20),
      ("Missed again!", 1.22, [336, 488, 255, 346, 243, 142], 1.18), .081, 228, .176)
taunt("closer", "bm_george",
      ("Hey!", 1.17, [191, 304, 236, 169], 1.15),
      ("Over here!", 1.23, [191, 367, 226, 295, 463, 322, 191], 1.20), .131, 155, .161)
taunt("teeth", "am_fenrir",
      ("Bite!", 1.19, [312, 431, 199, 127], 1.19),
      ("Bite it!", 1.15, [276, 366, 251, 175, 129], 1.15), .095, 199, .168)
taunt("smell_fear", "am_michael",
      ("Sniff, sniff!", 1.29, [202, 314, 192, 398, 263], 1.21),
      ("Found you!", 1.15, [216, 388, 320, 244, 363, 171, 123], 1.17), .155, 177, .208)

cackle("gutter_laugh", [623, 690, 679, 730, 681, 634, 584, 604, 561, 477, 416, 362],
       [171, 106, 132, 103, 115, 91, 118, 116, 126, 137, 146, 184], 596)
cackle("feral_chuckle", [453, 495, 549, 659, 711, 623, 589, 641, 732, 661, 477],
       [163, 142, 131, 101, 97, 113, 237, 116, 102, 119, 188], 489)
cackle("snorting_fit", [670, 584, 540, 498, 510, 567, 613, 595, 503, 464, 395, 330],
       [103, 122, 99, 95, 124, 206, 166, 120, 103, 138, 179, 232], 629)
attack("leap_howl", True, [211, 387, 569, 516, 546, 465, 292, 137], .86)
attack("leap_roar", True, [189, 251, 289, 224, 194, 147, 105], 1)
attack("swipe_bark", False, [268, 493, 494, 472, 377, 271, 126], .64)
attack("swipe_snarl", False, [185, 217, 399, 334, 237, 171], .84)


def whistle(t, frequency, flutter):
    """Noisy edges and a second harmonic on a narrow, sliding shriek."""
    cycles = np.cumsum(frequency*(1 + .021*irregular(t, 74) + .013*irregular(t, 199))) / SR
    phase = TAU*cycles + .27*np.sin(TAU*flutter) + .24*irregular(t, 1400)
    edge = np.sin(phase) + .48*np.sin(2*phase + .46*np.sin(phase)) + .23*np.sin(phase*.5)
    return edge*(.86 + .22*irregular(t, 135) + .16*np.sin(TAU*flutter))


def cry(name, duration, notes, energy, vowel, tremor, fatal=False):
    # A reflex hiss, a scraped open-mouth squeal, then a second, thinner
    # register breaking in the other direction as the throat constricts.
    t = np.arange(round(duration*SR))/SR
    u = t/duration
    pressure = np.interp(u, np.linspace(0,1,len(energy)), energy)
    f = np.interp(u, np.linspace(0,1,len(notes)), notes)
    flutter = np.cumsum(tremor + 6*irregular(t, 13))/SR
    wobble = np.sin(TAU*flutter)
    f *= 1 + .029*wobble + .043*irregular(t, 29)
    shriek = whistle(t, f, flutter)
    delay = round(.079*SR)
    slip = np.roll(f, delay)*(.82 + .057*wobble + .17*np.cos(TAU*u))
    broken = whistle(t, slip, flutter*.74) * np.clip((t-.08)*17,0,1)
    grit = norm(band(RNG.standard_normal(len(t)), 1800, 8400))
    teeth = norm(band(grit, 3300, 5550))
    # Short, breathy initial consonant. Do not bake in the shutter itself.
    burst = np.exp(-((t-.063)/.062)**2)
    hiss = (.49*grit + .32*teeth)*(.32+burst+.22*wobble)
    hiss += norm(band(grit*shriek, 2300, 6250))*(.18+.13*wobble)
    vowels = call(duration, np.clip(np.array(notes)*.408, 247, 937), energy, vowel, tremor*.68, .91)
    lift = np.clip((t-.025)*11, 0, 1)
    # Let the shrill upper whistle tear away through a moving band of air.
    # The lower cry opens first, and is still audible under the split note.
    center = f*(1.64 + .43*np.cos(TAU*u+.2)) + 852
    window = dict(fs=SR, nperseg=1024, noverlap=896)
    freq, times, spec = signal.stft(grit, **window)
    sweep = np.interp(times,t,center)
    narrow = np.exp(-((freq[:,None]-sweep)/356)**2)
    spray = signal.istft(spec*narrow, **window)[1][:len(t)]
    hiss = .72*hiss + norm(spray)*(.28+.25*lift)*(.81+.2*irregular(t,31))
    sound = (.54*shriek + .34*broken)*lift*pressure + .33*vowels
    sound += hiss*(.31+.65*pressure)
    sound += .15*norm(band(np.tanh(2.2*sound), 2790, 7100))*pressure
    sound *= np.clip(t/.009,0,1)*np.clip((duration-t)/.069,0,1)
    if fatal:
        tail = call(.47, [567, 483, 233, 185, 113], [0, .64, .46, .32, .13, 0], .63, 32, 1.31)
        sound = np.pad(sound, (0, round(.283*SR)))
        sound[-len(tail):] += .82*tail
    bake("DEATH_CRIES" if fatal else "SCREECHES", name, sound)


cry("flash_yelp", .59, [899, 1576, 2200, 2340, 1743, 1390, 1080, 843],
    [.61, .95, 1, .93, .86, .43, .24, 0], .72, 19)
cry("flash_split", .81, [764, 1672, 1996, 1630, 1124, 1218, 2170, 2540, 2150, 1761, 1100],
    [.56, .9, 1, .76, .19, .42, .94, .84, .71, .32, 0], .45, 24)
cry("flash_rip", .755, [751, 956, 1650, 1895, 1670, 1530, 2260, 2573, 2165, 1690, 1065],
    [.47, .86, .94, .76, .42, .61, .82, 1, .88, .48, 0], .98, 28)
cry("flash_choke", .517, [830, 1301, 1660, 1550, 1055, 1409, 1312, 811, 569],
    [.78, 1, .92, .66, .28, .76, .57, .25, 0], .84, 23)
cry("flash_shrill", .922, [961, 1207, 1580, 1630, 1660, 1494, 1306, 1850, 2190, 2580, 2640, 2150, 2112, 1473],
    [.48, .81, .9, .77, .52, .74, .94, 1, .93, .81, .75, .54, .37, 0], .28, 16)
cry("flash_hiss", .673, [839, 1940, 2107, 2380, 2490, 2164, 1897, 1668, 1212],
    [.74, 1, .85, .56, .76, .49, .32, .13, 0], .53, 34)
cry("burn_wail", 1.14, [671, 1390, 1713, 1923, 1784, 1511, 1436, 1909, 2312, 2390, 2100, 1770, 1315, 995, 578],
    [.51, .96, 1, .87, .97, .84, .76, .69, .62, .52, .38, .18, 0], .95, 15, True)
cry("burn_break", .986, [881, 1594, 1761, 1187, 725, 821, 1903, 1827, 1532, 1761, 2319, 1673, 789],
    [.73, 1, .84, .51, .06, .57, .85, .7, .64, .71, .44, .24, 0], .54, 26, True)
cry("burn_rattle", .948, [523, 1675, 1747, 1687, 1594, 1316, 1451, 1395, 1267, 1034, 1369, 936, 581],
    [.65, 1, .9, .85, .7, .52, .74, .41, .24, .34, .24, 0], .86, 30, True)

# Tiny, wordless interjections for the instant a head clears the grille.
# They have their own stream of random numbers so retiming a line above
# cannot change the vent cues.
RNG = np.random.default_rng(492)
bake("CHATTER", "duct_yak", np.concatenate([
    call(.131, [269, 594, 561, 314], [0, 1, .97, .08], .95, 22),
    .26*catch(.057, 279),
    .88*call(.193, [337, 535, 472, 238], [.19, .85, 1, .54, 0], .83, 11)]))
bake("CHATTER", "duct_chirp", np.concatenate([
    .38*catch(.092, 255, True),
    call(.266, [261, 434, 723, 844, 738, 842, 393], [.07, .93, 1, .84, .61, 0], .32, 26),
    .37*catch(.09, 378)]))
bake("CHATTER", "duct_grunt", np.concatenate([
    .54*catch(.143, 172, True),
    call(.259, [137, 238, 367, 297, 191, 121], [.06, 1, .85, .69, .37, 0], .87, 34, 1.24)]))

lines = ["# Generated by tools/make_creature_voices.py", "extends RefCounted", ""]
tracks = ["const KEYS := {"]
for group, clips in BANK.items():
    lines.append(f"const {group} := [")
    for i, (filename, keys) in enumerate(clips):
        lines.append(f'\tpreload("res://art/creatures/{filename}.ogg"),')
        tracks.append(f'\t{group}[{i}]: "{keys}",')
    lines.append("]")
(ROOT / "game/voice_envelopes.gd").write_text("\n".join(lines + [""] + tracks + ["}", ""]))
