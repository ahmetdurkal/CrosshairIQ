"""CS2 video kaydından aim analizi (Faz 1, yapay zekâsız).

Yöntem:
- **Atışlar** sesten bulunur: silah sesi, yüksek frekanslı enerjide çok kısa
  sürede (≈10 ms) oluşan sert bir yükselmedir. Başka oyuncuların atışlarını
  elemek için yalnızca kayıttaki en yüksek sesli olaylar alınır ve aynı anda
  silahın ucunda namlu parlaması görülmesi şartı aranır.
- **Nişan hareketi** görüntü kaymasından ölçülür: CS2'de nişangah hep ekranın
  ortasındadır ve fareyi çevirmek bütün sahneyi kaydırır. Ardışık iki karenin
  ortasındaki kayma faz korelasyonu ile bulunur ve toplanarak nişanın yolu
  çıkarılır.
- **Kill** sağ üstteki kill feed'den bulunur: oyuncunun kendi kill'leri kırmızı
  çerçeveyle gösterilir; atıştan sonra bu bölgedeki kırmızı piksel oranı
  belirgin şekilde artarsa kill sayılır.

Birimler: Tüm uzaklıklar **1920x1080 referans ekranda piksel** olarak
döner (video hangi çözünürlükte olursa olsun karşılaştırılabilir olsun diye).
16:9'da CS2'nin yatay görüş açısı 106,26° olduğundan bu ekranda odak uzaklığı
720 px'tir; ekran ortasına yakın 1° ≈ 12,6 px.

Bilinen sınırlar: sessiz videolarda atış bulunamaz; kill cam / tekrar / ağır
çekim içeren montajlar ölçümleri bozabilir; 4:3 stretched çözünürlüklerde
yatay değerler gerçeğinden büyük çıkar.
"""

from __future__ import annotations

import math
from dataclasses import asdict, dataclass, field

import av
import numpy as np

REF_WIDTH = 1920
REF_FOCAL_PX = 720.0

# Görüntü kayması bu genişlikte ölçülür (hız / doğruluk dengesi).
ANALYSIS_WIDTH = 480
# Bundan uzun videoların yalnızca başı analiz edilir.
MAX_DURATION_S = 600.0
AUDIO_RATE = 16_000

# Nişan "hareket ediyor" sayılan hız (referans px/s ≈ 25°/s).
MOVE_SPEED = 320.0
# Bir çatışmanın atıştan geriye doğru incelenen penceresi (s).
LOOKBACK_S = 1.2
# Flick sayılması için hareketin atıştan en fazla bu kadar önce bitmiş
# olması gerekir (s); daha önceki hareketler çatışmayla ilgisiz sayılır.
FLICK_MAX_GAP_S = 0.5
# Bundan küçük hareketler flick değil, ince ayar sayılır (ref px).
MIN_FLICK_PX = 25.0
# Aynı seriye (burst / spray) ait atışlar arasındaki en uzun boşluk (s).
BURST_GAP_S = 0.5
# Faz korelasyonu tepe değeri bunun altındaysa kayma güvenilmez sayılır
# (karanlık / logolu / dokusuz kareler, sahne geçişleri).
MIN_RESPONSE = 0.06
# Ölçüm bölgesinde belirgin kenar içeren piksel oranı bunun altındaysa kare
# "oyun sahnesi" sayılmaz (siyah ekran, logo, düz renkli geçişler).
MIN_TEXTURE = 0.06
# Kendi atışın, kayıttaki en yüksek sesli olaylardan en fazla bu kadar (dB)
# daha sessiz olabilir.
OWN_SHOT_DB = 6.0
# Atıştan hemen sonra silah bölgesindeki parlak sarı piksel oranındaki
# değişimin (namlu parlaması) alt sınırı.
MIN_FLASH = 0.002


@dataclass
class Engagement:
    index: int
    shot_ms: int
    last_shot_ms: int
    shots: int
    # Flick'in başladığı, hedefe varıldığı, düzeltmenin görüldüğü anlar.
    start_ms: int
    entry_ms: int
    correction_ms: int
    flick: bool
    # Atış anındaki nişangaha göre başlangıçtaki nişan konumu: + sağ / + yukarı.
    offset_x: float
    offset_y: float
    time_to_target_ms: int
    correction_px: float
    overflick: bool
    on_target_hold_ms: int
    shot_speed: float
    moving_at_shot: bool
    kill: bool
    # Flick sırasında nişan dönüşü, yürümeden (paralaks) güvenle ayrılabildi mi?
    reliable: bool = True


@dataclass
class VideoAnalysis:
    duration_ms: int
    width: int
    height: int
    fps: float
    has_audio: bool
    engagements: list[Engagement] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)

    def to_json(self) -> dict:
        d = asdict(self)
        d["version"] = 1
        d["units"] = "ref_px_1080p"
        return d


class VideoError(Exception):
    """Video açılamadı / okunamadı."""


# --------------------------------------------------------------- Görüntü --


def _window(h: int, w: int) -> np.ndarray:
    return np.outer(np.hanning(h), np.hanning(w)).astype(np.float32)


def phase_shift(a_fft: np.ndarray, b_fft: np.ndarray, shape: tuple[int, int]) -> tuple[float, float, float]:
    """b'nin a'ya göre içerik kayması (dx, dy; px, + sağ / + aşağı) ve
    korelasyon tepe değeri (0..1, güven)."""
    r = np.conj(a_fft) * b_fft
    r /= np.abs(r) + 1e-9
    corr = np.fft.irfft2(r, s=shape)
    h, w = shape
    iy, ix = np.unravel_index(int(np.argmax(corr)), corr.shape)
    peak = float(corr[iy, ix])

    def sub(c_m: float, c_0: float, c_p: float) -> float:
        den = c_m - 2 * c_0 + c_p
        return 0.0 if abs(den) < 1e-12 else 0.5 * (c_m - c_p) / den

    dx = ix + sub(corr[iy, (ix - 1) % w], corr[iy, ix], corr[iy, (ix + 1) % w])
    dy = iy + sub(corr[(iy - 1) % h, ix], corr[iy, ix], corr[(iy + 1) % h, ix])
    if dx > w / 2:
        dx -= w
    if dy > h / 2:
        dy -= h
    return float(dx), float(dy), peak


def texture_fraction(gray: np.ndarray) -> float:
    """Belirgin yatay/dikey kenar (komşu piksel farkı > 6) içeren piksel oranı."""
    gx = np.abs(np.diff(gray, axis=1))[:-1, :] > 6
    gy = np.abs(np.diff(gray, axis=0))[:, :-1] > 6
    return float((gx | gy).mean())


def muzzle_flash_fraction(rgb: np.ndarray) -> float:
    """Silah modelinin bulunduğu alt yarıdaki parlak sarı (namlu parlaması)
    piksel oranı. Sol ve sağ el görünümü için orta-alt bölge birlikte
    taranır."""
    h, w, _ = rgb.shape
    region = rgb[int(0.45 * h) : int(0.90 * h), int(0.15 * w) : int(0.85 * w)].astype(np.int16)
    r, g, b = region[..., 0], region[..., 1], region[..., 2]
    warm = (r > 220) & (g > 170) & (b < 170) & (r - b > 80)
    return float(warm.mean()) if warm.size else 0.0


def _killfeed_red_fraction(rgb: np.ndarray) -> float:
    """Sağ üst köşedeki (kill feed) doygun kırmızı piksel oranı."""
    h, w, _ = rgb.shape
    region = rgb[int(0.03 * h) : int(0.32 * h), int(0.70 * w) :].astype(np.int16)
    r, g, b = region[..., 0], region[..., 1], region[..., 2]
    red = (r > 150) & (g < 90) & (b < 90) & (r - np.maximum(g, b) > 90)
    return float(red.mean()) if red.size else 0.0


# ------------------------------------------------------------------ Ses --


def detect_onsets(samples: np.ndarray, rate: int) -> tuple[np.ndarray, np.ndarray]:
    """Ani ses yükselmelerinin anları (s) ve tepe seviyeleri (dB).

    Yüksek geçiren (birinci fark) sinyalin 5 ms'lik enerjisinde, önceki
    15 ms'deki en düşük seviyeye göre en az 6 dB'lik ani yükselme aranır.
    Bilerek geniş tutulur: spray'deki mermiler birbirinin yankısına
    karıştığından sert bir eşik onları kaçırır. Kimin ateş ettiği
    [own_shots] içinde ayrılır.
    """
    empty = (np.zeros(0), np.zeros(0))
    if samples.size < rate // 10:
        return empty
    x = np.diff(samples.astype(np.float32), prepend=samples[:1])
    hop = max(1, rate // 200)  # 5 ms
    n = x.size // hop
    if n < 8:
        return empty
    e = np.sqrt(np.mean(x[: n * hop].reshape(n, hop) ** 2, axis=1))
    env = 20 * np.log10(e + 1e-7)

    gate = max(float(np.percentile(env, 99.5)) - 12.0, -50.0)
    times: list[float] = []
    peaks: list[float] = []
    last = -1.0
    min_gap = 0.055  # en hızlı silahlar ≈ 60 ms aralıkla ateş eder
    for i in range(3, n - 4):
        peak = float(env[i : i + 2].max())
        if peak < gate or peak - float(env[i - 3 : i].min()) < 6.0:
            continue
        t = i * hop / rate
        if t - last < min_gap:
            continue
        times.append(t)
        peaks.append(float(env[i : i + 4].max()))
        last = t
    return np.asarray(times), np.asarray(peaks)


def own_shots(
    onsets: np.ndarray,
    peaks: np.ndarray,
    flash_times: np.ndarray,
    flash: np.ndarray,
) -> list[np.ndarray]:
    """Ses olaylarından oyuncunun **kendi** atış serilerini ayırır.

    Kendi silahın, kayıttaki en yüksek sesli olaylardır (başka oyuncuların
    atışları, uzaklık yüzünden belirgin şekilde daha sessizdir). Ayrıca kendi
    atışında silahın ucunda namlu parlaması görünür. Bir seri, yeterince
    yüksek sesliyse ve en az bir atışında parlama görülüyorsa kabul edilir.
    """
    if onsets.size == 0:
        return []
    loud_ref = float(np.percentile(peaks, 95)) if peaks.size >= 5 else float(peaks.max())
    loud = onsets[peaks >= loud_ref - OWN_SHOT_DB]
    out = []
    for burst in group_bursts(loud):
        evidence = 0.0
        for t in burst:
            m_after = (flash_times >= t) & (flash_times <= t + 0.08)
            m_before = (flash_times >= t - 0.1) & (flash_times < t)
            if m_after.any():
                base = float(flash[m_before].mean()) if m_before.any() else 0.0
                evidence = max(evidence, abs(float(flash[m_after].max()) - base))
        if evidence >= MIN_FLASH:
            out.append(burst)
    return out


def group_bursts(shots: np.ndarray, gap: float = BURST_GAP_S) -> list[np.ndarray]:
    bursts: list[list[float]] = []
    for t in shots:
        if bursts and t - bursts[-1][-1] <= gap:
            bursts[-1].append(float(t))
        else:
            bursts.append([float(t)])
    return [np.asarray(b) for b in bursts]


# ------------------------------------------------------------ Paralaks --


def _rotation_shift(
    prev: np.ndarray,
    cur: np.ndarray,
    blocks: list[tuple[int, int]],
    size: tuple[int, int],
    bwin: np.ndarray,
    gx: float,
    gy: float,
) -> tuple[float, float, bool]:
    """Kaba kaymayı (gx, gy) bloklarla inceltip **dönüşten** gelen kaymayı
    tahmin eder.

    Nişanı çevirmek yakın ve uzak her şeyi aynı miktarda kaydırır; yürümek
    (strafe / peek) ise yakın nesneleri çok, uzaktakileri az kaydırır. Bu
    yüzden güvenilir bloklar içinde en az kayanlardan biri (en küçük ikinci)
    seçilir: o blok büyük ihtimalle uzak sahnedir ve yalnızca dönüşü taşır.
    Yeterli güvenilir blok yoksa kaba kayma döner.

    Üçüncü değer ölçümün güvenilir olup olmadığıdır: yeterli blok yoksa ya da
    bloklar birbirinden çok farklı kaydıysa (güçlü paralaks: yakın bir duvar
    ekranı kaplarken yürüme) dönüş, yürümeden ayırt edilemeyebilir.
    """
    h, w = size
    H, W = cur.shape
    ox, oy = int(round(gx)), int(round(gy))
    found: list[tuple[float, float, float]] = []
    for by, bx in blocks:
        cy, cx = by + oy, bx + ox
        if cy < 0 or cx < 0 or cy + h > H or cx + w > W:
            continue
        a = prev[by : by + h, bx : bx + w]
        if texture_fraction(a) < MIN_TEXTURE:
            continue
        c = cur[cy : cy + h, cx : cx + w]
        fa = np.fft.rfft2((a - a.mean()) * bwin)
        fc = np.fft.rfft2((c - c.mean()) * bwin)
        rx, ry, resp = phase_shift(fa, fc, (h, w))
        if resp < MIN_RESPONSE * 2:
            continue
        sx, sy = ox + rx, oy + ry
        found.append((math.hypot(sx, sy), sx, sy))
    if len(found) < 3:
        return gx, gy, math.hypot(gx, gy) < 2.0
    found.sort()
    _, sx, sy = found[1]
    spread = found[-1][0] - found[0][0]
    return sx, sy, spread <= max(3.0, 0.5 * found[1][0])


# ---------------------------------------------------------------- Çözme --


@dataclass
class _Tracks:
    times: np.ndarray  # (N,) s
    aim: np.ndarray  # (N, 2) kümülatif nişan konumu, ref px, + sağ / + yukarı
    confidence: np.ndarray  # (N,) faz korelasyon tepe değeri
    texture: np.ndarray  # (N,) kenar yoğunluğu (bkz. texture_fraction)
    flash: np.ndarray  # (N,) namlu parlaması oranı (bkz. muzzle_flash_fraction)
    reliable: np.ndarray  # (N,) dönüş, yürümeden ayrılabildi mi (bkz. _rotation_shift)
    kf_times: np.ndarray
    kf_red: np.ndarray
    audio: np.ndarray | None
    audio_start: float
    width: int
    height: int
    fps: float
    duration: float


def _decode(path: str) -> _Tracks:
    try:
        container = av.open(path)
    except Exception as e:  # noqa: BLE001 - PyAV farklı hata türleri atar
        raise VideoError(f"video açılamadı: {e}") from e

    with container:
        if not container.streams.video:
            raise VideoError("dosyada video akışı yok")
        vs = container.streams.video[0]
        vs.codec_context.thread_type = "AUTO"
        a_streams = container.streams.audio
        as_ = a_streams[0] if a_streams else None

        v_start = float(vs.start_time * vs.time_base) if vs.start_time is not None else 0.0
        width = vs.codec_context.width
        height = vs.codec_context.height
        if not width or not height:
            raise VideoError("video boyutu okunamadı")
        fps = float(vs.average_rate) if vs.average_rate else 0.0

        aw = ANALYSIS_WIDTH if width > ANALYSIS_WIDTH else width - width % 2
        ah = max(2, int(round(height * aw / width / 2)) * 2)
        # Ölçüm bölgesi: ekranın ortası. Radar (sol üst), kill feed (sağ üst),
        # silah modeli (sağ alt) ve HUD (alt şerit) dışarıda kalır.
        y0, y1 = int(0.15 * ah), int(0.68 * ah)
        x0, x1 = int(0.22 * aw), int(0.78 * aw)
        crop_shape = (y1 - y0, x1 - x0)
        win = _window(*crop_shape)
        scale = REF_WIDTH / aw
        # Paralaks ayrımı için ölçüm bölgesi 3x3 bloğa bölünür.
        bh, bw = crop_shape[0] // 3, crop_shape[1] // 3
        blocks = [(y0 + r * bh, x0 + c * bw) for r in range(3) for c in range(3)]
        bwin = _window(bh, bw)
        luma = np.array([0.299, 0.587, 0.114], dtype=np.float32)

        times: list[float] = []
        aim: list[tuple[float, float]] = []
        conf: list[float] = []
        tex: list[float] = []
        flash: list[float] = []
        reliable: list[bool] = []
        kf_t: list[float] = []
        kf_v: list[float] = []
        last_kf = -1.0

        audio_chunks: list[np.ndarray] = []
        audio_start: float | None = None
        resampler = av.AudioResampler(format="flt", layout="mono", rate=AUDIO_RATE) if as_ else None

        prev_fft = None
        prev_full = None
        pos_x = pos_y = 0.0
        streams = [vs] + ([as_] if as_ else [])
        try:
            for packet in container.demux(*streams):
                for frame in packet.decode():
                    if frame.time is None:
                        continue
                    t = float(frame.time) - v_start
                    if isinstance(frame, av.AudioFrame):
                        if t > MAX_DURATION_S:
                            continue
                        for rf in resampler.resample(frame):
                            if audio_start is None:
                                audio_start = float(rf.time) - v_start if rf.time is not None else t
                            audio_chunks.append(rf.to_ndarray().reshape(-1))
                        continue
                    if t > MAX_DURATION_S or t < -0.5:
                        continue

                    rgb = frame.to_ndarray(width=aw, height=ah, format="rgb24")
                    full = rgb.astype(np.float32) @ luma
                    gray = full[y0:y1, x0:x1]
                    tex.append(texture_fraction(gray))
                    flash.append(muzzle_flash_fraction(rgb))
                    cur_fft = np.fft.rfft2((gray - gray.mean()) * win)
                    reliable.append(True)
                    if prev_fft is None:
                        resp = 1.0
                    else:
                        dx, dy, resp = phase_shift(prev_fft, cur_fft, crop_shape)
                        if resp >= MIN_RESPONSE and tex[-1] >= MIN_TEXTURE:
                            dx, dy, ok = _rotation_shift(prev_full, full, blocks, (bh, bw), bwin, dx, dy)
                            reliable[-1] = ok
                            # İçerik sağa kayarsa nişan sola dönmüştür; içerik
                            # aşağı kayarsa nişan yukarı bakmıştır.
                            pos_x += -dx * scale
                            pos_y += dy * scale
                    prev_fft = cur_fft
                    prev_full = full
                    times.append(t)
                    aim.append((pos_x, pos_y))
                    conf.append(resp)

                    if t - last_kf >= 0.1:
                        # Kill feed çerçevesi ince olduğu için tam çözünürlükte bakılır.
                        kf_t.append(t)
                        kf_v.append(_killfeed_red_fraction(frame.to_ndarray(format="rgb24")))
                        last_kf = t
        except av.error.FFmpegError as e:
            if not times:
                raise VideoError(f"video çözülemedi: {e}") from e

    if len(times) < 2:
        raise VideoError("videodan yeterli kare okunamadı")

    t_arr = np.asarray(times)
    order = np.argsort(t_arr, kind="stable")
    audio = np.concatenate(audio_chunks) if audio_chunks else None
    if not fps:
        fps = (len(times) - 1) / max(1e-6, t_arr[-1] - t_arr[0])
    return _Tracks(
        times=t_arr[order],
        aim=np.asarray(aim)[order],
        confidence=np.asarray(conf)[order],
        texture=np.asarray(tex)[order],
        flash=np.asarray(flash)[order],
        reliable=np.asarray(reliable)[order],
        kf_times=np.asarray(kf_t),
        kf_red=np.asarray(kf_v),
        audio=audio,
        audio_start=audio_start or 0.0,
        width=width,
        height=height,
        fps=fps,
        duration=float(t_arr[order][-1]),
    )


# -------------------------------------------------------------- Çatışma --


def _segments(moving: np.ndarray, max_gap: int = 2) -> list[tuple[int, int]]:
    """Hareketli karelerin [başlangıç, bitiş] indeks aralıkları; kısa
    duraksamalar (≤ max_gap kare) birleştirilir."""
    segs: list[list[int]] = []
    for i, m in enumerate(moving):
        if not m:
            continue
        if segs and i - segs[-1][1] <= max_gap + 1:
            segs[-1][1] = i
        else:
            segs.append([i, i])
    return [(a, b) for a, b in segs]


def analyze_engagement(
    times: np.ndarray,
    aim: np.ndarray,
    shot_t: float,
    not_before: float = -math.inf,
) -> dict | None:
    """Bir atış serisinin ilk atışından geriye bakarak flick metriklerini
    hesaplar. [not_before]: önceki serinin bittiği an; spray tepmesi ve
    kontrolü yeni çatışmanın flick'ine karışmasın diye pencere ondan önceye
    uzanmaz. Atış anı videonun dışındaysa None."""
    if shot_t < times[0] or shot_t > times[-1] + 0.05:
        return None
    i0 = int(np.searchsorted(times, shot_t, side="right")) - 1
    i0 = max(i0, 1)
    lo = int(np.searchsorted(times, max(shot_t - LOOKBACK_S, not_before), side="left"))
    lo = max(lo, 1)

    dt = np.diff(times)
    dt[dt <= 0] = 1e-3
    step = np.linalg.norm(np.diff(aim, axis=0), axis=1)
    speed = np.concatenate([[0.0], step / dt])  # speed[k]: k-1 -> k

    target = aim[i0]
    moving = speed[lo : i0 + 1] > MOVE_SPEED
    segs = [(a + lo, b + lo) for a, b in _segments(moving)]

    # Atışa yol açan hareket zinciri: atıştan en fazla FLICK_MAX_GAP_S önce
    # biten son hareketten geriye doğru, aralarında kısa duraksama (≤ 0,25 s)
    # olan hareketler. Zincirdeki en büyük hareket flick'tir; ondan sonrakiler
    # düzeltme olarak ölçülür. Daha eski hareketler çatışmayla ilgisiz sayılır.
    chain: list[tuple[int, int]] = []
    for a, b in reversed(segs):
        if not chain:
            if shot_t - times[b] > FLICK_MAX_GAP_S:
                break
        elif times[chain[-1][0]] - times[b] > 0.25:
            break
        chain.append((a, b))
    best = None
    best_disp = 0.0
    for a, b in chain:
        disp = float(np.linalg.norm(aim[b] - aim[a - 1]))
        if disp >= MIN_FLICK_PX and disp > best_disp:
            best, best_disp = (a, b), disp

    shot_speed = float(speed[i0])
    base = {
        "shot_speed": round(shot_speed, 1),
        "moving_at_shot": shot_speed > MOVE_SPEED,
    }
    if best is None:
        t_ms = int(round(shot_t * 1000))
        return {
            **base,
            "flick": False,
            "start_ms": t_ms,
            "entry_ms": t_ms,
            "correction_ms": t_ms,
            "offset_x": 0.0,
            "offset_y": 0.0,
            "time_to_target_ms": 0,
            "correction_px": 0.0,
            "overflick": False,
            "on_target_hold_ms": int(round((shot_t - times[lo]) * 1000)),
        }

    a, b = best
    s = a - 1  # hareketten önceki son durgun kare
    start = aim[s]
    d = target - start
    dist = float(np.linalg.norm(d))

    path = aim[s : i0 + 1]
    if dist >= 1e-6:
        u = d / dist
        progress = (path - start) @ u
        overshoot = float(progress.max() - dist)
        k_over = s + int(np.argmax(progress))
    else:  # flick yapıp aynı yere dönmüş
        overshoot = float(np.linalg.norm(path - start, axis=1).max())
        k_over = s + int(np.argmax(np.linalg.norm(path - start, axis=1)))

    residual = float(np.linalg.norm(target - aim[b])) if b < i0 else 0.0
    overflick = overshoot > 8.0 and overshoot >= residual
    correction = max(overshoot, residual, 0.0)

    close = max(12.0, 0.15 * dist)
    near = np.linalg.norm(aim[s : i0 + 1] - target, axis=1) <= close
    k_entry = s + int(np.argmax(near)) if near.any() else i0
    if overflick:
        # Hedefi geçip geri dönmüşse "varış" ilk kez hedef hizasına gelinen an.
        k_entry = min(k_entry, k_over)

    correction_k = k_over if overflick else b
    # Nişangahın hedefe göre başlangıç konumu: hedef - (hedefe kadar gidilen yol).
    offset = start - target
    return {
        **base,
        "flick": True,
        "start_ms": int(round(times[s] * 1000)),
        "entry_ms": int(round(times[k_entry] * 1000)),
        "correction_ms": int(round(times[correction_k] * 1000)),
        "offset_x": round(float(offset[0]), 1),
        "offset_y": round(float(offset[1]), 1),
        "time_to_target_ms": int(round((times[k_entry] - times[s]) * 1000)),
        "correction_px": round(correction, 1),
        "overflick": bool(overflick),
        "on_target_hold_ms": max(0, int(round((shot_t - times[k_entry]) * 1000))),
    }


def _kill_after(tr: _Tracks, first: float, last: float) -> bool:
    if tr.kf_times.size == 0:
        return False
    before = tr.kf_red[(tr.kf_times >= first - 0.6) & (tr.kf_times <= first)]
    after = tr.kf_red[(tr.kf_times > first) & (tr.kf_times <= last + 1.5)]
    if after.size == 0:
        return False
    base = float(np.median(before)) if before.size else 0.0
    return float(after.max()) - base > 0.003


def _reliable(tr: _Tracks, start: float, t0: float) -> bool:
    m = (tr.times >= start) & (tr.times <= t0)
    return bool(tr.reliable[m].mean() >= 0.75) if m.any() else True


def _measurable(tr: _Tracks, t0: float) -> bool:
    """Atıştan önceki pencerede nişan hareketi güvenilir ölçülebiliyor mu?"""
    m = (tr.times >= t0 - LOOKBACK_S) & (tr.times <= t0)
    if not m.any():
        return False
    return (
        float(np.median(tr.confidence[m])) >= MIN_RESPONSE * 1.5
        and float(np.median(tr.texture[m])) >= MIN_TEXTURE
    )


def analyze_video(path: str) -> VideoAnalysis:
    tr = _decode(path)
    result = VideoAnalysis(
        duration_ms=int(round(tr.duration * 1000)),
        width=tr.width,
        height=tr.height,
        fps=round(tr.fps, 2),
        has_audio=tr.audio is not None and tr.audio.size > 0,
    )
    if tr.duration >= MAX_DURATION_S - 0.1:
        result.warnings.append("Video 10 dakikadan uzun; yalnızca ilk 10 dakika analiz edildi.")
    if not result.has_audio:
        result.warnings.append("Videoda ses yok; atışlar sesten tespit edilemedi.")
        return result

    onsets, peaks = detect_onsets(tr.audio, AUDIO_RATE)
    bursts = own_shots(onsets + tr.audio_start, peaks, tr.times, tr.flash)
    skipped = 0
    prev_end = -math.inf
    for burst in bursts:
        t0 = float(burst[0])
        # Logo / siyah ekran / sahne geçişi sırasında nişan ölçülemez.
        if not _measurable(tr, t0):
            skipped += 1
            continue
        m = analyze_engagement(tr.times, tr.aim, t0, not_before=prev_end + 0.15)
        prev_end = float(burst[-1])
        if m is None:
            continue
        result.engagements.append(
            Engagement(
                index=len(result.engagements) + 1,
                shot_ms=int(round(t0 * 1000)),
                last_shot_ms=int(round(float(burst[-1]) * 1000)),
                shots=int(burst.size),
                kill=_kill_after(tr, t0, float(burst[-1])),
                reliable=_reliable(tr, m["start_ms"] / 1000, t0),
                **m,
            )
        )
    if skipped:
        result.warnings.append(
            f"{skipped} atış serisi, görüntü ölçülemediği için (logo, karanlık ekran, sahne geçişi) atlandı."
        )
    if not result.engagements:
        result.warnings.append("Videoda analiz edilebilir atış bulunamadı.")
    return result
