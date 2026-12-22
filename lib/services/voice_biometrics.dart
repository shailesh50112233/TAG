import 'dart:math' as math;
import 'dart:typed_data';

/// On-device speaker verification.
///
/// Each recording of the pass-phrase is converted to a voiceprint: the mean
/// and standard deviation of 13 MFCCs (cepstral coefficients 1–12 plus
/// deltas) over voiced frames, then L2-normalised. Enrollment averages 3
/// samples; verification is cosine similarity against that template with a
/// threshold calibrated from how consistent the enrollment samples were.
///
/// Nothing leaves the device — only the numeric template is stored, in the
/// Android Keystore-backed secure storage.
class VoiceBiometrics {
  static const sampleRate = 16000;
  static const _frame = 400; // 25 ms
  static const _hop = 160; // 10 ms
  static const _fft = 512;
  static const _mels = 26;
  static const _ceps = 13;

  late final List<List<double>> _melBank = _buildMelBank();
  late final List<double> _window =
      List.generate(_frame, (i) => 0.54 - 0.46 * math.cos(2 * math.pi * i / (_frame - 1)));

  /// PCM16 little-endian mono bytes → samples in [-1, 1].
  static Float64List pcm16ToFloat(Uint8List bytes) {
    final n = bytes.length ~/ 2;
    final bd = ByteData.sublistView(bytes);
    final out = Float64List(n);
    for (var i = 0; i < n; i++) {
      out[i] = bd.getInt16(i * 2, Endian.little) / 32768.0;
    }
    return out;
  }

  /// Returns null if the clip is too short/quiet to be a usable sample.
  List<double>? voiceprint(Float64List samples) {
    if (samples.length < sampleRate * 0.8) return null;

    // Pre-emphasis.
    final x = Float64List(samples.length);
    x[0] = samples[0];
    for (var i = 1; i < samples.length; i++) {
      x[i] = samples[i] - 0.97 * samples[i - 1];
    }

    final frames = <List<double>>[];
    final energies = <double>[];
    for (var start = 0; start + _frame <= x.length; start += _hop) {
      final re = Float64List(_fft);
      final im = Float64List(_fft);
      var e = 0.0;
      for (var i = 0; i < _frame; i++) {
        final v = x[start + i] * _window[i];
        re[i] = v;
        e += v * v;
      }
      energies.add(e);
      _fftInPlace(re, im);
      final power = List<double>.generate(_fft ~/ 2 + 1, (k) => (re[k] * re[k] + im[k] * im[k]) / _fft);
      final logMel = List<double>.generate(_mels, (m) {
        var sum = 0.0;
        final w = _melBank[m];
        for (var k = 0; k < power.length; k++) {
          sum += w[k] * power[k];
        }
        return math.log(sum + 1e-10);
      });
      frames.add(_dct(logMel));
    }
    if (frames.length < 30) return null;

    // Keep voiced frames: energy above 35% of the 95th percentile.
    final sorted = [...energies]..sort();
    final ref = sorted[(sorted.length * 0.95).floor().clamp(0, sorted.length - 1)];
    if (ref < 1e-6) return null; // silence
    final voiced = <List<double>>[];
    for (var i = 0; i < frames.length; i++) {
      if (energies[i] > ref * 0.35) voiced.add(frames[i]);
    }
    if (voiced.length < 20) return null;

    // Cepstral mean (coefficients 1..12), std, and mean |delta|.
    const d = _ceps - 1;
    final mean = List<double>.filled(d, 0);
    for (final f in voiced) {
      for (var j = 0; j < d; j++) {
        mean[j] += f[j + 1];
      }
    }
    for (var j = 0; j < d; j++) {
      mean[j] /= voiced.length;
    }
    final std = List<double>.filled(d, 0);
    final delta = List<double>.filled(d, 0);
    for (var i = 0; i < voiced.length; i++) {
      for (var j = 0; j < d; j++) {
        final diff = voiced[i][j + 1] - mean[j];
        std[j] += diff * diff;
        if (i > 0) delta[j] += (voiced[i][j + 1] - voiced[i - 1][j + 1]).abs();
      }
    }
    final vec = <double>[
      ...mean,
      for (var j = 0; j < d; j++) math.sqrt(std[j] / voiced.length),
      for (var j = 0; j < d; j++) delta[j] / (voiced.length - 1),
    ];
    return _normalise(vec);
  }

  /// Average enrollment prints and derive a per-user acceptance threshold.
  Enrollment enroll(List<List<double>> prints) {
    assert(prints.length >= 2);
    final dim = prints.first.length;
    final avg = List<double>.filled(dim, 0);
    for (final p in prints) {
      for (var i = 0; i < dim; i++) {
        avg[i] += p[i] / prints.length;
      }
    }
    final template = _normalise(avg);
    final sims = prints.map((p) => cosine(p, template)).toList()..sort();
    // Accept anything as close to the template as the weakest genuine sample,
    // minus a small margin; never looser than 0.80.
    final threshold = (sims.first - 0.04).clamp(0.80, 0.97);
    return Enrollment(template, threshold.toDouble());
  }

  static double cosine(List<double> a, List<double> b) {
    var dot = 0.0, na = 0.0, nb = 0.0;
    for (var i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    return dot / (math.sqrt(na * nb) + 1e-12);
  }

  // ------------------------------------------------------------ DSP helpers

  List<double> _normalise(List<double> v) {
    final n = math.sqrt(v.fold<double>(0, (s, e) => s + e * e)) + 1e-12;
    return v.map((e) => e / n).toList();
  }

  List<double> _dct(List<double> x) => List<double>.generate(_ceps, (k) {
        var s = 0.0;
        for (var n = 0; n < x.length; n++) {
          s += x[n] * math.cos(math.pi * k * (n + 0.5) / x.length);
        }
        return s;
      });

  List<List<double>> _buildMelBank() {
    double hz2mel(double h) => 2595 * math.log(1 + h / 700) / math.ln10;
    double mel2hz(double m) => 700 * (math.pow(10, m / 2595) - 1);
    final lo = hz2mel(80), hi = hz2mel(sampleRate / 2);
    final pts = List<double>.generate(_mels + 2, (i) => mel2hz(lo + (hi - lo) * i / (_mels + 1)));
    final bins = pts.map((h) => ((_fft + 1) * h / sampleRate).floor()).toList();
    return List.generate(_mels, (m) {
      final w = List<double>.filled(_fft ~/ 2 + 1, 0);
      for (var k = bins[m]; k < bins[m + 1]; k++) {
        w[k] = (k - bins[m]) / math.max(1, bins[m + 1] - bins[m]);
      }
      for (var k = bins[m + 1]; k < bins[m + 2] && k < w.length; k++) {
        w[k] = (bins[m + 2] - k) / math.max(1, bins[m + 2] - bins[m + 1]);
      }
      return w;
    });
  }

  /// Iterative radix-2 Cooley–Tukey FFT.
  static void _fftInPlace(Float64List re, Float64List im) {
    final n = re.length;
    for (var i = 1, j = 0; i < n; i++) {
      var bit = n >> 1;
      for (; (j & bit) != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        final tr = re[i];
        re[i] = re[j];
        re[j] = tr;
        final ti = im[i];
        im[i] = im[j];
        im[j] = ti;
      }
    }
    for (var len = 2; len <= n; len <<= 1) {
      final ang = -2 * math.pi / len;
      final wr = math.cos(ang), wi = math.sin(ang);
      for (var i = 0; i < n; i += len) {
        var cr = 1.0, ci = 0.0;
        for (var j = 0; j < len ~/ 2; j++) {
          final a = i + j, b = i + j + len ~/ 2;
          final xr = re[b] * cr - im[b] * ci;
          final xi = re[b] * ci + im[b] * cr;
          re[b] = re[a] - xr;
          im[b] = im[a] - xi;
          re[a] += xr;
          im[a] += xi;
          final nr = cr * wr - ci * wi;
          ci = cr * wi + ci * wr;
          cr = nr;
        }
      }
    }
  }
}

class Enrollment {
  final List<double> template;
  final double threshold;
  const Enrollment(this.template, this.threshold);
}
