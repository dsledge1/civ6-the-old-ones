#!/usr/bin/env python3
"""Reproducible DSP audio synthesizer for The Old Ones v0.6 (Wwise 2015.1.9 ready).

Generates 8 atmospheric, non-clipping 44.1 kHz 16-bit PCM .wav sound effects
under prototype/OldOnes/Audio/ plus OldOnes_SFX.ini.
Uses only Python stdlib + numpy (deterministic seed).
"""
import math, os, wave
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
AUDIO_DIR = os.path.join(REPO, "prototype", "OldOnes", "Audio")
os.makedirs(AUDIO_DIR, exist_ok=True)

SR = 44100

def fft_bandpass(x: np.ndarray, lo_hz: float, hi_hz: float) -> np.ndarray:
    n = len(x)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    spec = np.fft.rfft(x)
    mask = np.ones_like(freqs)
    if lo_hz > 0:
        mask *= 1.0 / (1.0 + (lo_hz / np.maximum(freqs, 1e-3)) ** 4)
    if hi_hz < SR / 2:
        mask *= 1.0 / (1.0 + (freqs / hi_hz) ** 4)
    return np.fft.irfft(spec * mask, n=n)

def fade_env(n: int, attack_s: float, release_s: float) -> np.ndarray:
    env = np.ones(n, dtype=np.float64)
    a = min(n // 2, max(1, int(attack_s * SR)))
    r = min(n // 2, max(1, int(release_s * SR)))
    env[:a] = 0.5 * (1.0 - np.cos(np.pi * np.linspace(0.0, 1.0, a)))
    env[-r:] = 0.5 * (1.0 + np.cos(np.pi * np.linspace(0.0, 1.0, r)))
    return env

def normalize_and_write(path: str, sig: np.ndarray, target_peak: float = 0.84):
    sig = sig.astype(np.float64)
    sig -= np.mean(sig)
    peak = float(np.max(np.abs(sig)))
    if peak > 1e-9:
        sig = sig * (target_peak / peak)
    pcm = np.clip(np.round(sig * 32767.0), -32767, 32767).astype("<i2")
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    rms_db = 20.0 * math.log10(max(1e-9, float(np.sqrt(np.mean(sig ** 2)))))
    peak_db = 20.0 * math.log10(max(1e-9, float(np.max(np.abs(sig)))))
    print(f"  WAV {os.path.basename(path):30s} {len(sig)/SR:4.2f}s  peak={peak_db:5.1f}dB  rms={rms_db:5.1f}dB")

def synth_all():
    rng = np.random.default_rng(20261225)

    # 1. OldOnes_Omen_T1_Whisper.wav (~2.8s)
    dur = 2.8
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    noise = rng.standard_normal(len(t))
    breath = fft_bandpass(noise, 650, 2600) * (0.65 + 0.35 * np.sin(2 * np.pi * 1.4 * t))
    formant = fft_bandpass(noise, 1200, 1900) * np.sin(np.pi * t / dur)
    sub = 0.45 * np.sin(2 * np.pi * (55.0 - 6.0 * t / dur) * t)
    sig = (0.55 * breath + 0.40 * formant + sub) * fade_env(len(t), 0.45, 0.9)
    normalize_and_write(os.path.join(AUDIO_DIR, "OldOnes_Omen_T1_Whisper.wav"), sig)

    # 2. OldOnes_Omen_T2_Portent.wav (~3.5s)
    dur = 3.5
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    ping = np.exp(-t * 1.8) * (
        np.sin(2 * np.pi * 415.3 * t) + 0.45 * np.sin(2 * np.pi * 835.0 * t) + 0.25 * np.sin(2 * np.pi * 1254.0 * t)
    )
    swell_env = np.sin(np.pi * t / dur) ** 1.4
    dissonance = swell_env * (
        0.55 * np.sin(2 * np.pi * 110.0 * t) +
        0.50 * np.sin(2 * np.pi * 116.54 * t) +
        0.30 * np.sin(2 * np.pi * 220.0 * t)
    )
    water = fft_bandpass(rng.standard_normal(len(t)), 120, 480) * 0.25 * swell_env
    sig = (0.65 * ping + 0.65 * dissonance + water) * fade_env(len(t), 0.04, 0.85)
    normalize_and_write(os.path.join(AUDIO_DIR, "OldOnes_Omen_T2_Portent.wav"), sig)

    # 3. OldOnes_Omen_T3_Rupture.wav (~4.0s)
    dur = 4.0
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    rumble = fft_bandpass(rng.standard_normal(len(t)), 28, 130) * (0.7 + 0.3 * np.sin(2 * np.pi * 2.3 * t))
    groan_f = 68.0 - 18.0 * (t / dur) + 3.0 * np.sin(2 * np.pi * 1.7 * t)
    phase = 2 * np.pi * np.cumsum(groan_f) / SR
    groan = 0.5 * np.sin(phase) + 0.25 * np.sin(2.01 * phase) + 0.15 * np.sin(3.03 * phase)
    crack = fft_bandpass(rng.standard_normal(len(t)), 240, 1100) * np.exp(-((t - 1.1) / 0.22) ** 2) * 0.45
    sig = (0.9 * rumble + 0.55 * groan + crack) * fade_env(len(t), 0.35, 1.1)
    normalize_and_write(os.path.join(AUDIO_DIR, "OldOnes_Omen_T3_Rupture.wav"), sig)

    # 4. OldOnes_Omen_T4_Rising.wav (~5.0s)
    dur = 5.0
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f0 = 58.27 * (1.0 - 0.05 * (t / dur))
    ph = 2 * np.pi * np.cumsum(f0) / SR
    horn = sum((1.0 / k) * np.sin(k * ph + 0.3 * np.sin(2 * np.pi * 0.7 * t)) for k in range(1, 9))
    horn = np.tanh(horn * 0.75)
    chord = 0.35 * np.sin(2 * np.pi * 116.54 * t) + 0.30 * np.sin(2 * np.pi * 123.47 * t) + 0.25 * np.sin(2 * np.pi * 174.61 * t)
    storm = fft_bandpass(rng.standard_normal(len(t)), 140, 1400) * 0.35 * (0.5 + 0.5 * np.sin(np.pi * t / dur))
    sig = (0.75 * horn + 0.40 * chord + storm) * fade_env(len(t), 0.55, 1.4)
    normalize_and_write(os.path.join(AUDIO_DIR, "OldOnes_Omen_T4_Rising.wav"), sig)

    # 5. OldOnes_Awakening_Horn.wav (~6.0s)
    dur = 6.0
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    f_blast = 48.99 * (1.0 - 0.08 * np.clip((t - 0.4) / dur, 0, 1))
    ph = 2 * np.pi * np.cumsum(f_blast) / SR
    brass = sum((1.0 / (k ** 0.85)) * np.sin(k * ph + 0.45 * np.sin(2 * np.pi * 0.5 * t)) for k in range(1, 11))
    brass = np.tanh(brass * 0.95) * np.exp(-np.maximum(0.0, t - 2.2) * 0.45)
    drop_f = 95.0 * np.exp(-t * 1.4) + 32.0
    drop = 0.75 * np.sin(2 * np.pi * np.cumsum(drop_f) / SR) * np.exp(-t * 0.55)
    thunder = fft_bandpass(rng.standard_normal(len(t)), 35, 320) * np.exp(-((t - 0.35) / 1.4) ** 2) * 0.55
    sig = (0.70 * brass + 0.55 * drop + thunder) * fade_env(len(t), 0.08, 1.6)
    normalize_and_write(os.path.join(AUDIO_DIR, "OldOnes_Awakening_Horn.wav"), sig)

    # 6. OldOnes_Action_Infiltrate.wav (~1.6s)
    dur = 1.6
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    chime = np.exp(-t * 3.2) * (np.sin(2 * np.pi * 523.25 * t) + 0.5 * np.sin(2 * np.pi * 622.25 * t) + 0.25 * np.sin(2 * np.pi * 1046.5 * t))
    tail = fft_bandpass(rng.standard_normal(len(t)), 900, 3200) * np.exp(-((t - 0.55) / 0.38) ** 2) * 0.28
    sig = (0.75 * chime + tail) * fade_env(len(t), 0.015, 0.45)
    normalize_and_write(os.path.join(AUDIO_DIR, "OldOnes_Action_Infiltrate.wav"), sig)

    # 7. OldOnes_Action_Rift.wav (~2.2s)
    dur = 2.2
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    tear = fft_bandpass(rng.standard_normal(len(t)), 90, 950) * np.exp(-((t - 0.45) / 0.35) ** 2)
    hum_f = 73.42 - 14.0 * (t / dur)
    hum = 0.65 * np.sin(2 * np.pi * np.cumsum(hum_f) / SR) + 0.30 * np.sin(4 * np.pi * np.cumsum(hum_f) / SR)
    sig = (0.65 * tear + 0.65 * hum) * fade_env(len(t), 0.06, 0.65)
    normalize_and_write(os.path.join(AUDIO_DIR, "OldOnes_Action_Rift.wav"), sig)

    # 8. OldOnes_Action_Ritual.wav (~3.0s)
    dur = 3.0
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    pulse = 0.65 + 0.35 * np.sin(2 * np.pi * 2.5 * t)
    drone = (
        0.55 * np.sin(2 * np.pi * 82.41 * t) +
        0.40 * np.sin(2 * np.pi * 123.47 * t) +
        0.30 * np.sin(2 * np.pi * 164.81 * t) +
        0.22 * np.sin(2 * np.pi * 246.94 * t)
    ) * pulse
    shimmer = fft_bandpass(rng.standard_normal(len(t)), 500, 1800) * 0.14 * pulse
    sig = (drone + shimmer) * fade_env(len(t), 0.35, 0.85)
    normalize_and_write(os.path.join(AUDIO_DIR, "OldOnes_Action_Ritual.wav"), sig)

    # 9. OldOnes_Hastur_Masquerade.wav (~3.6s) - eerie detuned waltz-chime + velvet swell
    dur = 3.6
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    chime = np.zeros_like(t)
    # 3/4 haunted waltz notes (D5, F5, A5, G#5, D5) with slight detuning
    for t0, f0 in ((0.08, 587.33), (0.62, 698.46), (1.16, 880.0), (1.70, 830.61), (2.24, 587.33)):
        mask = t >= t0
        dt = t[mask] - t0
        chime[mask] += (
            0.55 * np.sin(2 * np.pi * f0 * dt) +
            0.35 * np.sin(2 * np.pi * (f0 * 1.008) * dt) +
            0.20 * np.sin(2 * np.pi * (f0 * 2.003) * dt)
        ) * np.exp(-dt * 2.4)
    velvet = (
        0.42 * np.sin(2 * np.pi * 146.83 * t) +
        0.28 * np.sin(2 * np.pi * 220.0 * t) +
        0.18 * np.sin(2 * np.pi * 277.18 * t)
    ) * (0.5 + 0.5 * np.sin(2 * np.pi * 0.45 * t))
    air = fft_bandpass(rng.standard_normal(len(t)), 700, 2400) * 0.12
    sig = (0.65 * chime + 0.50 * velvet + air) * fade_env(len(t), 0.18, 0.95)
    normalize_and_write(os.path.join(AUDIO_DIR, "OldOnes_Hastur_Masquerade.wav"), sig)

    # 10. OldOnes_Crisis_Alert.wav (~2.6s) - dramatic low brass & bronze bell sting
    dur = 2.6
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    brass_f = 65.41 * (1.0 - 0.04 * (t / dur))
    ph = 2 * np.pi * np.cumsum(brass_f) / SR
    brass = (0.75 * np.sin(ph) + 0.45 * np.sin(2 * ph) + 0.25 * np.sin(3 * ph)) * np.exp(-t * 0.9)
    bell = (
        0.50 * np.sin(2 * np.pi * 392.0 * t) +
        0.35 * np.sin(2 * np.pi * 587.33 * t) +
        0.22 * np.sin(2 * np.pi * 830.61 * t)
    ) * np.exp(-t * 1.8)
    rumble = fft_bandpass(rng.standard_normal(len(t)), 50, 260) * np.exp(-t * 1.4) * 0.45
    sig = (0.68 * brass + 0.55 * bell + rumble) * fade_env(len(t), 0.02, 0.65)
    normalize_and_write(os.path.join(AUDIO_DIR, "OldOnes_Crisis_Alert.wav"), sig)

    # 11. OldOnes_Planar_Gate.wav (~2.8s) - Yog-Sothoth crystalline astrolabe & dimensional phase-shift
    dur = 2.8
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    sweep_f = 180.0 + 340.0 * np.sin(np.pi * t / dur) ** 2
    ph = 2 * np.pi * np.cumsum(sweep_f) / SR
    crystal = (0.55 * np.sin(ph) + 0.35 * np.sin(2.005 * ph) + 0.25 * np.sin(3.01 * ph)) * np.exp(-((t - 1.2) / 0.85) ** 2)
    sub = 0.50 * np.sin(2 * np.pi * 55.0 * t) * (0.6 + 0.4 * np.cos(2 * np.pi * 1.5 * t))
    sig = (0.65 * crystal + 0.55 * sub) * fade_env(len(t), 0.12, 0.75)
    normalize_and_write(os.path.join(AUDIO_DIR, "OldOnes_Planar_Gate.wav"), sig)

    # 12. OldOnes_Sanity_Collapse.wav (~4.2s) - Post-Awakening Endgame dread choir & dissonant bell toll
    dur = 4.2
    t = np.linspace(0, dur, int(SR * dur), endpoint=False)
    toll = (0.65 * np.sin(2 * np.pi * 73.42 * t) + 0.45 * np.sin(2 * np.pi * 103.83 * t) + 0.35 * np.sin(2 * np.pi * 155.56 * t)) * np.exp(-t * 0.48)
    choir = fft_bandpass(rng.standard_normal(len(t)), 280, 1400) * (0.35 + 0.25 * np.sin(2 * np.pi * 0.6 * t))
    sig = (0.72 * toll + 0.45 * choir) * fade_env(len(t), 0.10, 1.1)
    normalize_and_write(os.path.join(AUDIO_DIR, "OldOnes_Sanity_Collapse.wav"), sig)

    ini = (
        "; Civ VI Custom Soundbank Loader Template for The Old Ones v0.4\n"
        "; Place compiled OldOnes_SFX.bnk (built in Wwise 2015.1.9 ONLY) alongside this .ini\n"
        "; in prototype/OldOnes/Platforms/Windows/audio/ and register via ModBuddy Audio action.\n"
        "[SoundBanks]\nBank0=OldOnes_SFX.bnk\n"
    )
    with open(os.path.join(AUDIO_DIR, "OldOnes_SFX.ini"), "w", encoding="utf-8") as f:
        f.write(ini)
    print("Wrote OldOnes_SFX.ini")

if __name__ == "__main__":
    synth_all()
