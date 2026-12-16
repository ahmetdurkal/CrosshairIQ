import numpy as np
import pytest

from crosshairiq.analyzer import (
    VideoError,
    analyze_engagement,
    analyze_video,
    detect_onsets,
    group_bursts,
    own_shots,
    phase_shift,
)
from tests.synth import RATE, W, Scenario, render, smooth

# Video px -> 1920 referans px.
K = 1920 / W


def _aim(t: float) -> tuple[float, float]:
    # 1) 1.20 s: 115 px sağa flick (15 px overflick), 1.42 s'de 100'e geri çekme.
    x = 115 * smooth(t, 1.20, 1.32) - 15 * smooth(t, 1.32, 1.42)
    y = 12 * smooth(t, 1.20, 1.32)
    # 3) 3.50 s: sola flick ama 20 px kısa kalıyor, 3.72 s'de mikro düzeltme.
    x -= 80 * smooth(t, 3.50, 3.65) + 20 * smooth(t, 3.72, 3.80)
    return x, y


SCENARIO = Scenario(
    duration=4.6,
    aim=_aim,
    shots=[0.40, 1.55, 1.65, 1.75, 3.00, 3.95],
    # Başka oyuncuların atışları: rapora girmemeli.
    other_shots=[2.40, 2.50, 4.30],
    kill_from=1.90,
    black=[(0.0, 0.8)],
)


@pytest.fixture(scope="module")
def result(tmp_path_factory):
    path = tmp_path_factory.mktemp("v") / "clip.mp4"
    render(SCENARIO, str(path))
    return analyze_video(str(path))


def test_phase_shift_direction():
    rng = np.random.default_rng(0)
    a = rng.random((64, 96)).astype(np.float32)
    b = np.roll(a, shift=(3, 5), axis=(0, 1))  # içerik 5 sağa, 3 aşağı
    fa, fb = np.fft.rfft2(a), np.fft.rfft2(b)
    dx, dy, peak = phase_shift(fa, fb, a.shape)
    assert dx == pytest.approx(5, abs=0.2)
    assert dy == pytest.approx(3, abs=0.2)
    assert peak > 0.5


def _shot_audio(own, others, rate=16_000, seconds=2):
    rng = np.random.default_rng(3)
    x = rng.standard_normal(rate * seconds).astype(np.float32) * 0.003
    for s, amp in [(s, 0.8) for s in own] + [(s, 0.2) for s in others]:
        i = int(s * rate)
        n = int(0.08 * rate)
        x[i : i + n] += rng.standard_normal(n) * np.exp(-np.arange(n) / (0.012 * rate)) * amp
    return x


def test_detect_onsets_finds_all_gunshots():
    t, peaks = detect_onsets(_shot_audio([0.5, 0.6, 1.4], [1.0]), 16_000)
    assert t == pytest.approx([0.5, 0.6, 1.0, 1.4], abs=0.012)
    assert peaks[2] < peaks[0] - 9  # başkasının atışı belirgin şekilde sessiz
    assert [b.size for b in group_bursts(t[[0, 1, 3]])] == [2, 1]


def test_own_shots_needs_loudness_and_muzzle_flash():
    t, peaks = detect_onsets(_shot_audio([0.5, 0.6, 1.4], [1.0]), 16_000)
    ft = np.arange(0, 2, 1 / 60)
    flash = np.zeros_like(ft)
    flash[(ft >= 0.5) & (ft < 0.54)] = 0.05  # yalnızca ilk serinin parlaması var
    bursts = own_shots(t, peaks, ft, flash)
    # 1.0 s sessiz (başkası), 1.4 s yüksek sesli ama parlama yok (ör. el bombası).
    assert len(bursts) == 1
    assert bursts[0] == pytest.approx([0.5, 0.6], abs=0.012)


def test_engagement_without_motion_is_preaim():
    times = np.arange(0, 2, 1 / 60)
    aim = np.zeros((times.size, 2))
    m = analyze_engagement(times, aim, 1.5)
    assert m["flick"] is False
    assert m["offset_x"] == 0 and m["time_to_target_ms"] == 0


def test_video_metadata(result):
    assert result.has_audio
    assert result.width == 640 and result.height == 360
    assert result.fps == pytest.approx(60, abs=0.5)


def test_black_logo_screen_is_skipped(result):
    # 0.40 s'deki atış siyah logo ekranında: ölçülemez, atlanmalı.
    assert all(e.shot_ms > 1000 for e in result.engagements)


def test_detects_three_engagements_with_bursts(result):
    es = result.engagements
    assert [e.shots for e in es] == [3, 1, 1]
    assert [e.shot_ms for e in es] == pytest.approx([1550, 3000, 3950], abs=15)


def test_overflick_engagement(result):
    e = result.engagements[0]
    assert e.flick and e.overflick
    # Başlangıçta nişan hedefin 100 px solunda ve 12 px altındaydı.
    assert e.offset_x == pytest.approx(-100 * K, rel=0.08)
    assert e.offset_y == pytest.approx(-12 * K, abs=8)
    assert e.correction_px == pytest.approx(15 * K, abs=10)
    assert 60 <= e.time_to_target_ms <= 200
    assert e.start_ms == pytest.approx(1200, abs=40)
    assert not e.moving_at_shot
    assert e.kill
    assert e.reliable


def test_preaimed_engagement_has_no_flick_and_no_new_kill(result):
    e = result.engagements[1]
    assert not e.flick
    assert e.offset_x == 0 and e.correction_px == 0
    assert not e.kill  # kill feed'deki satır önceki çatışmadan kalma


def test_undershoot_engagement(result):
    e = result.engagements[2]
    assert e.flick and not e.overflick
    assert e.offset_x == pytest.approx(100 * K, rel=0.1)
    assert e.correction_px == pytest.approx(20 * K, rel=0.25)
    assert e.time_to_target_ms >= 250  # mikro düzeltme bitene kadar varılmadı


def test_silent_video_warns(tmp_path):
    sc = Scenario(duration=1.0, aim=lambda t: (0.0, 0.0), shots=[], with_audio=False)
    path = tmp_path / "silent.mp4"
    render(sc, str(path))
    r = analyze_video(str(path))
    assert not r.has_audio and r.engagements == []
    assert any("ses yok" in w.lower() for w in r.warnings)


def test_not_a_video(tmp_path):
    p = tmp_path / "x.mp4"
    p.write_bytes(b"not a video")
    with pytest.raises(VideoError):
        analyze_video(str(p))


def test_strafe_behind_near_wall_is_not_aim_movement(tmp_path):
    # 1.0-1.3 s: oyuncu yakın duvarın arkasından yana çıkıyor (duvar 150 px
    # kayıyor) ama nişanı çevirmiyor; 1.5 s'de ateş ediyor.
    sc = Scenario(
        duration=2.2,
        aim=lambda t: (0.0, 0.0),
        shots=[1.5],
        strafe=lambda t: 150 * smooth(t, 1.0, 1.3),
    )
    path = tmp_path / "strafe.mp4"
    render(sc, str(path))
    r = analyze_video(str(path))
    assert len(r.engagements) == 1
    e = r.engagements[0]
    assert abs(e.offset_x) < 15 and abs(e.offset_y) < 15
