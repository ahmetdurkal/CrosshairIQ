"""Testler için bilinen nişan hareketi, atış sesleri ve kill feed içeren
sentetik "oyun" videosu üretir.

Sahne, büyük bir dokulu panoramadan kesilen bir penceredir; nişanı sağa
çevirmek pencereyi panoramada sağa kaydırmak demektir (gerçek oyundaki gibi
içerik sola kayar).
"""

from __future__ import annotations

from dataclasses import dataclass, field
from fractions import Fraction

import av
import numpy as np

W, H = 640, 360
FPS = 60
RATE = 48_000


@dataclass
class Scenario:
    duration: float
    # t (s) -> nişan konumu (video px, + sağ, + yukarı)
    aim: callable
    shots: list[float]
    kill_from: float | None = None
    # Bu aralıklarda dokusuz siyah "logo" ekranı gösterilir.
    black: list[tuple[float, float]] = field(default_factory=list)
    with_audio: bool = True
    # Başka oyuncuların atışları: ≈12 dB daha sessiz, namlu parlaması yok.
    other_shots: list[float] = field(default_factory=list)
    # t (s) -> yakın duvarın kayması (video px). Verilirse ekranın sol yarısını
    # kaplayan yakın bir duvar, oyuncu yana yürüdükçe kayar (paralaks); uzak
    # sahne yerinde kalır. Nişan dönmediği için ölçülen hareket ≈ 0 olmalı.
    strafe: callable = None


def _panorama(seed: int = 7) -> np.ndarray:
    rng = np.random.default_rng(seed)
    ph, pw = 1400, 3200
    # Farklı ölçeklerde gürültü: gerçek dokuya benzer, faz korelasyonu için
    # bol ayrıntı.
    img = np.zeros((ph, pw), np.float32)
    for cell, amp in ((64, 1.0), (16, 0.6), (4, 0.35)):
        small = rng.random((ph // cell + 2, pw // cell + 2)).astype(np.float32)
        big = np.kron(small, np.ones((cell, cell), np.float32))[:ph, :pw]
        img += amp * big
    img = (img - img.min()) / (img.max() - img.min())
    rgb = np.stack([img * 200 + 30, img * 170 + 40, img * 120 + 50], axis=-1)
    return rgb.clip(0, 255).astype(np.uint8)


def _gunshot(rng: np.random.Generator, amp: float = 0.8) -> np.ndarray:
    n = int(0.09 * RATE)
    env = np.exp(-np.arange(n) / (0.012 * RATE))
    return (rng.standard_normal(n) * env * amp).astype(np.float32)


def render(sc: Scenario, path: str) -> None:
    pano = _panorama()
    wall = _panorama(seed=99)[:, ::-1]
    ph, pw, _ = pano.shape
    cx0, cy0 = pw // 2 - W // 2, ph // 2 - H // 2
    rng = np.random.default_rng(1)

    out = av.open(path, "w")
    vs = out.add_stream("mpeg4", rate=FPS)
    vs.codec_context.width = W
    vs.codec_context.height = H
    vs.codec_context.pix_fmt = "yuv420p"
    vs.codec_context.bit_rate = 12_000_000
    as_ = None
    if sc.with_audio:
        as_ = out.add_stream("aac", rate=RATE, layout="mono")

    n_frames = int(sc.duration * FPS)
    for i in range(n_frames):
        t = i / FPS
        ax, ay = sc.aim(t)
        x = int(round(cx0 + ax))
        y = int(round(cy0 - ay))
        frame = pano[y : y + H, x : x + W].copy()
        if sc.strafe is not None:
            sx = int(round(sc.strafe(t)))
            frame[:, : W // 2] = wall[y : y + H, 400 + sx : 400 + sx + W // 2]
        if any(0 <= t - s < 2 / FPS for s in sc.shots):
            # Namlu parlaması: silah ucunda parlak sarı leke.
            frame[int(H * 0.62) : int(H * 0.72), int(W * 0.60) : int(W * 0.68)] = (255, 225, 90)
        if any(a <= t < b for a, b in sc.black):
            frame[:] = 8
            frame[H // 2 - 10 : H // 2 + 10, W // 2 - 60 : W // 2 + 60] = 230
        # Sabit HUD öğeleri (ölçüm bölgesinin dışında)
        frame[H - 30 :, :] = 20
        if sc.kill_from is not None and t >= sc.kill_from:
            x0, y0, x1, y1 = int(W * 0.74), int(H * 0.06), int(W * 0.97), int(H * 0.13)
            frame[y0:y1, x0:x1] = 25
            frame[y0 : y0 + 3, x0:x1] = (230, 20, 20)
            frame[y1 - 3 : y1, x0:x1] = (230, 20, 20)
            frame[y0:y1, x0 : x0 + 3] = (230, 20, 20)
            frame[y0:y1, x1 - 3 : x1] = (230, 20, 20)
        vf = av.VideoFrame.from_ndarray(frame, format="rgb24")
        vf.pts = i
        vf.time_base = Fraction(1, FPS)
        for p in vs.encode(vf):
            out.mux(p)
    for p in vs.encode():
        out.mux(p)

    if as_ is not None:
        audio = (rng.standard_normal(int(sc.duration * RATE)) * 0.004).astype(np.float32)
        for s, amp in [(s, 0.8) for s in sc.shots] + [(s, 0.2) for s in sc.other_shots]:
            g = _gunshot(rng, amp)
            i = int(s * RATE)
            j = min(audio.size, i + g.size)
            audio[i:j] += g[: j - i]
        audio = np.clip(audio, -1, 1)
        chunk = 1024
        for k in range(0, audio.size, chunk):
            part = audio[k : k + chunk]
            if part.size < chunk:
                part = np.pad(part, (0, chunk - part.size))
            af = av.AudioFrame.from_ndarray(part.reshape(1, -1), format="flt", layout="mono")
            af.sample_rate = RATE
            af.pts = k
            af.time_base = Fraction(1, RATE)
            for p in as_.encode(af):
                out.mux(p)
        for p in as_.encode():
            out.mux(p)
    out.close()


def smooth(t: float, t0: float, t1: float) -> float:
    """t0..t1 arasında 0'dan 1'e yumuşak geçiş (smoothstep)."""
    if t <= t0:
        return 0.0
    if t >= t1:
        return 1.0
    u = (t - t0) / (t1 - t0)
    return u * u * (3 - 2 * u)
