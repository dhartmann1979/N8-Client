// GSM 06.10 Full-Rate-Sprachcodec in reinem Dart – bit-genaue Portierung von libgsm
// (Jutta Degener und Carsten Bormann, TU Berlin, 1992; freie Lizenz, siehe THIRD_PARTY_NOTICES.md)
// mit dem Microsoft-/WAV49-Rahmenformat, wie es FreeRadioNetwork (FRN) verwendet.
//
// Ein FRN-Sprachpaket = 325 Byte = 5 × 65-Byte-Doppelrahmen = 10 GSM-Rahmen à 20 ms
// = 1600 Samples (200 ms) bei 8 kHz, 16 Bit mono.
//
// Kein FFI, keine native Bibliothek: läuft unverändert auf Windows, macOS, Linux, Android und iOS.

import 'dart:typed_data';

const int gsmFrameSamples = 160;
const int gsmPairBytes = 65; // zwei Rahmen im WAV49-Format
const int gsmPairSamples = 320;
const int frnPacketBytes = 325;
const int frnPacketSamples = 1600;

const int _minWord = -32768;
const int _maxWord = 32767;
const int _minLong = -2147483648;
const int _maxLong = 2147483647;

int _w(int x) => x.toSigned(16);
int _sat(int x) => x < _minWord ? _minWord : (x > _maxWord ? _maxWord : x);
int _add(int a, int b) => _sat(a + b);
int _sub(int a, int b) => _sat(a - b);
int _abs(int a) => a < 0 ? (a == _minWord ? _maxWord : -a) : a;
int _multR(int a, int b) => (a * b + 16384) >> 15; // GSM_MULT_R (nicht abgeschnitten)
int _mult(int a, int b) => (a * b) >> 15; // GSM_MULT
int _lAdd(int a, int b) {
  final s = a + b;
  return s < _minLong ? _minLong : (s > _maxLong ? _maxLong : s);
}

int _gsmMult(int a, int b) => (a == _minWord && b == _minWord) ? _maxWord : _w((a * b) >> 15);

int _gsmAsl(int a, int n) {
  if (n >= 16) return 0;
  if (n <= -16) return a < 0 ? -1 : 0;
  if (n < 0) return _gsmAsr(a, -n);
  return _w(a << n);
}

int _gsmAsr(int a, int n) {
  if (n >= 16) return a < 0 ? -1 : 0;
  if (n <= -16) return 0;
  if (n < 0) return _w(a << -n);
  return a >> n;
}

final Uint8List _bitoff = () {
  final t = Uint8List(256);
  for (var i = 0; i < 256; i++) {
    var n = 8;
    var v = i;
    while (v != 0) {
      v >>= 1;
      n--;
    }
    t[i] = n;
  }
  return t;
}();

int _norm(int a) {
  a = a.toSigned(32);
  if (a < 0) {
    if (a <= -1073741824) return 0;
    a = ~a;
  }
  a &= 0xffffffff;
  if (a & 0xffff0000 != 0) {
    return a & 0xff000000 != 0 ? -1 + _bitoff[0xff & (a >> 24)] : 7 + _bitoff[0xff & (a >> 16)];
  }
  return a & 0xff00 != 0 ? 15 + _bitoff[0xff & (a >> 8)] : 23 + _bitoff[0xff & a];
}

int _div(int num, int denum) {
  if (num == 0) return 0;
  var lNum = num;
  var div = 0;
  for (var k = 15; k > 0; k--) {
    div = _w(div << 1);
    lNum <<= 1;
    if (lNum >= denum) {
      lNum -= denum;
      div++;
    }
  }
  return div;
}

const List<int> _dlb = [6554, 16384, 26214, 32767];
const List<int> _qlb = [3277, 11469, 21299, 32767];
const List<int> _nrfac = [29128, 26215, 23832, 21846, 20165, 18725, 17476, 16384];
const List<int> _fac = [18431, 20479, 22527, 24575, 26623, 28671, 30719, 32767];
const List<int> _larBits = [6, 6, 5, 5, 4, 4, 3, 3];

/// Zustand eines Kodierers bzw. Dekodierers (entspricht struct gsm_state).
class _State {
  final Int32List dp0 = Int32List(280);
  final Int32List e = Int32List(50);
  int z1 = 0;
  int lz2 = 0;
  int mp = 0;
  final Int32List u = Int32List(8);
  final List<Int32List> larpp = [Int32List(8), Int32List(8)];
  int j = 0;
  int nrp = 40;
  final Int32List v = Int32List(9);
  int msr = 0;
}

class _Params {
  final Int32List larc = Int32List(8);
  final Int32List nc = Int32List(4);
  final Int32List bc = Int32List(4);
  final Int32List mc = Int32List(4);
  final Int32List xmaxc = Int32List(4);
  final Int32List xmc = Int32List(52);
}

// ------------------------------------------------------------------ Kurzzeit-Filter (beide Richtungen)

void _decodeLar(Int32List larc, Int32List larpp) {
  const b = [0, 0, 2048, -2560, 94, -1792, -341, -1144];
  const mic = [-32, -32, -16, -16, -8, -8, -4, -4];
  const inva = [13107, 13107, 13107, 13107, 19223, 17476, 31454, 29708];
  for (var i = 0; i < 8; i++) {
    var t = _w(_add(larc[i], mic[i]) << 10);
    t = _sub(t, b[i] << 1);
    t = _w(_multR(inva[i], t));
    larpp[i] = _add(t, t);
  }
}

void _coeff0_12(Int32List j1, Int32List j, Int32List p) {
  for (var i = 0; i < 8; i++) {
    p[i] = _add(j1[i] >> 2, j[i] >> 2);
    p[i] = _add(p[i], j1[i] >> 1);
  }
}

void _coeff13_26(Int32List j1, Int32List j, Int32List p) {
  for (var i = 0; i < 8; i++) {
    p[i] = _add(j1[i] >> 1, j[i] >> 1);
  }
}

void _coeff27_39(Int32List j1, Int32List j, Int32List p) {
  for (var i = 0; i < 8; i++) {
    p[i] = _add(j1[i] >> 2, j[i] >> 2);
    p[i] = _add(p[i], j[i] >> 1);
  }
}

void _coeff40_159(Int32List j, Int32List p) {
  for (var i = 0; i < 8; i++) {
    p[i] = j[i];
  }
}

void _larpToRp(Int32List p) {
  for (var i = 0; i < 8; i++) {
    if (p[i] < 0) {
      final t = p[i] == _minWord ? _maxWord : -p[i];
      p[i] = _w(-((t < 11059) ? t << 1 : ((t < 20070) ? t + 11059 : _add(t >> 2, 26112))));
    } else {
      final t = p[i];
      p[i] = _w((t < 11059) ? t << 1 : ((t < 20070) ? t + 11059 : _add(t >> 2, 26112)));
    }
  }
}

void _stAnalysisFiltering(_State st, Int32List rp, int kn, Int32List s, int off) {
  final u = st.u;
  for (var n = 0; n < kn; n++) {
    var di = s[off + n];
    var sav = di;
    for (var i = 0; i < 8; i++) {
      final ui = u[i];
      final rpi = rp[i];
      u[i] = sav;
      var zzz = _w(_multR(rpi, di));
      sav = _add(ui, zzz);
      zzz = _w(_multR(rpi, ui));
      di = _add(di, zzz);
    }
    s[off + n] = di;
  }
}

void _stSynthesisFiltering(_State st, Int32List rrp, int k, Int32List wt, int off, Int32List sr) {
  final v = st.v;
  for (var n = 0; n < k; n++) {
    var sri = wt[off + n];
    for (var i = 7; i >= 0; i--) {
      var tmp1 = rrp[i];
      var tmp2 = v[i];
      tmp2 = (tmp1 == _minWord && tmp2 == _minWord) ? _maxWord : _w(0xffff & ((tmp1 * tmp2 + 16384) >> 15));
      sri = _sub(sri, tmp2);
      tmp1 = (tmp1 == _minWord && sri == _minWord) ? _maxWord : _w(0xffff & ((tmp1 * sri + 16384) >> 15));
      v[i + 1] = _add(v[i], tmp1);
    }
    sr[off + n] = sri;
    v[0] = sri;
  }
}

void _stAnalysisFilter(_State st, Int32List larc, Int32List s) {
  final jOld = st.j;
  st.j ^= 1;
  final larppJ = st.larpp[jOld];
  final larppJ1 = st.larpp[st.j];
  final larp = Int32List(8);
  _decodeLar(larc, larppJ);
  _coeff0_12(larppJ1, larppJ, larp);
  _larpToRp(larp);
  _stAnalysisFiltering(st, larp, 13, s, 0);
  _coeff13_26(larppJ1, larppJ, larp);
  _larpToRp(larp);
  _stAnalysisFiltering(st, larp, 14, s, 13);
  _coeff27_39(larppJ1, larppJ, larp);
  _larpToRp(larp);
  _stAnalysisFiltering(st, larp, 13, s, 27);
  _coeff40_159(larppJ, larp);
  _larpToRp(larp);
  _stAnalysisFiltering(st, larp, 120, s, 40);
}

void _stSynthesisFilter(_State st, Int32List larcr, Int32List wt, Int32List s) {
  final jOld = st.j;
  st.j ^= 1;
  final larppJ = st.larpp[jOld];
  final larppJ1 = st.larpp[st.j];
  final larp = Int32List(8);
  _decodeLar(larcr, larppJ);
  _coeff0_12(larppJ1, larppJ, larp);
  _larpToRp(larp);
  _stSynthesisFiltering(st, larp, 13, wt, 0, s);
  _coeff13_26(larppJ1, larppJ, larp);
  _larpToRp(larp);
  _stSynthesisFiltering(st, larp, 14, wt, 13, s);
  _coeff27_39(larppJ1, larppJ, larp);
  _larpToRp(larp);
  _stSynthesisFiltering(st, larp, 13, wt, 27, s);
  _coeff40_159(larppJ, larp);
  _larpToRp(larp);
  _stSynthesisFiltering(st, larp, 120, wt, 40, s);
}

// ------------------------------------------------------------------ Kodierer

void _preprocess(_State st, Int16List s, int sOff, Int32List so) {
  var z1 = st.z1;
  var lz2 = st.lz2;
  var mp = st.mp;
  for (var k = 0; k < 160; k++) {
    final so0 = _w((s[sOff + k] >> 3) << 2);
    final s1 = _w(so0 - z1);
    z1 = so0;
    var ls2 = s1 << 15;
    var msp = _w(lz2 >> 15);
    final lsp = _w(lz2 - (msp << 15));
    ls2 += _multR(lsp, 32735);
    var lTemp = msp * 32735;
    lz2 = _lAdd(lTemp, ls2);
    lTemp = _lAdd(lz2, 16384);
    msp = _w(_multR(mp, -28180));
    mp = _w(lTemp >> 15);
    so[k] = _add(mp, msp);
  }
  st.z1 = z1;
  st.lz2 = lz2;
  st.mp = mp;
}

void _autocorrelation(Int32List s, List<int> lacf) {
  var smax = 0;
  for (var k = 0; k < 160; k++) {
    final t = _abs(s[k]);
    if (t > smax) smax = t;
  }
  var scalauto = 0;
  if (smax != 0) scalauto = 4 - _norm(smax << 16);
  if (scalauto > 0) {
    final f = 16384 >> (scalauto - 1);
    for (var k = 0; k < 160; k++) {
      s[k] = _w(_multR(s[k], f));
    }
  }
  for (var k = 0; k < 9; k++) {
    lacf[k] = 0;
  }
  for (var i = 0; i < 160; i++) {
    final sl = s[i];
    final kmax = i < 8 ? i : 8;
    for (var k = 0; k <= kmax; k++) {
      lacf[k] += sl * s[i - k];
    }
  }
  for (var k = 0; k < 9; k++) {
    lacf[k] <<= 1;
  }
  if (scalauto > 0) {
    for (var k = 0; k < 160; k++) {
      s[k] = _w(s[k] << scalauto);
    }
  }
}

void _reflectionCoefficients(List<int> lacf, Int32List r) {
  if (lacf[0] == 0) {
    for (var i = 0; i < 8; i++) {
      r[i] = 0;
    }
    return;
  }
  final temp0 = _norm(lacf[0]);
  final acf = Int32List(9), p = Int32List(9), kk = Int32List(9);
  for (var i = 0; i <= 8; i++) {
    acf[i] = _w((lacf[i] << temp0) >> 16);
  }
  for (var i = 1; i <= 7; i++) {
    kk[i] = acf[i];
  }
  for (var i = 0; i <= 8; i++) {
    p[i] = acf[i];
  }
  var ri = 0;
  for (var n = 1; n <= 8; n++, ri++) {
    var temp = _abs(p[1]);
    if (p[0] < temp) {
      for (var i = n; i <= 8; i++) {
        r[ri++] = 0;
      }
      return;
    }
    r[ri] = _div(temp, p[0]);
    if (p[1] > 0) r[ri] = -r[ri];
    if (n == 8) return;
    temp = _w(_multR(p[1], r[ri]));
    p[0] = _add(p[0], temp);
    for (var m = 1; m <= 8 - n; m++) {
      temp = _w(_multR(kk[m], r[ri]));
      p[m] = _add(p[m + 1], temp);
      temp = _w(_multR(p[m + 1], r[ri]));
      kk[m] = _add(kk[m], temp);
    }
  }
}

void _toLar(Int32List r) {
  for (var i = 0; i < 8; i++) {
    var t = _abs(r[i]);
    if (t < 22118) {
      t >>= 1;
    } else if (t < 31130) {
      t -= 11059;
    } else {
      t -= 26112;
      t = _w(t << 2);
    }
    r[i] = r[i] < 0 ? -t : t;
  }
}

void _quantLar(Int32List lar) {
  const a = [20480, 20480, 20480, 20480, 13964, 15360, 8534, 9036];
  const b = [0, 0, 2048, -2560, 94, -1792, -341, -1144];
  const mac = [31, 31, 15, 15, 7, 7, 3, 3];
  const mic = [-32, -32, -16, -16, -8, -8, -4, -4];
  for (var i = 0; i < 8; i++) {
    var t = _w(_mult(a[i], lar[i]));
    t = _add(t, b[i]);
    t = _add(t, 256);
    t = t >> 9;
    lar[i] = t > mac[i] ? mac[i] - mic[i] : (t < mic[i] ? 0 : t - mic[i]);
  }
}

void _lpcAnalysis(Int32List s, Int32List larc) {
  final lacf = List<int>.filled(9, 0);
  _autocorrelation(s, lacf);
  _reflectionCoefficients(lacf, larc);
  _toLar(larc);
  _quantLar(larc);
}

/// Langzeit-Prädiktor. d = so ab dOff, dp = dp0 ab dpOff (negative Indizes erlaubt), e = st.e ab 5, dpp = dp0 ab dppOff.
void _ltPredictor(_State st, Int32List d, int dOff, int dpOff, int dppOff, _Params p, int j) {
  final dp = st.dp0;
  // Calculation_of_the_LTP_parameters
  var dmax = 0;
  for (var k = 0; k < 40; k++) {
    final t = _abs(d[dOff + k]);
    if (t > dmax) dmax = t;
  }
  var temp = 0;
  if (dmax != 0) temp = _norm(dmax << 16);
  final scal = temp > 6 ? 0 : 6 - temp;
  final wt = Int32List(40);
  for (var k = 0; k < 40; k++) {
    wt[k] = d[dOff + k] >> scal;
  }
  var lMax = 0;
  var nc = 40;
  for (var lambda = 40; lambda <= 120; lambda++) {
    var lr = 0;
    final base = dpOff - lambda;
    for (var k = 0; k < 40; k++) {
      lr += wt[k] * dp[base + k];
    }
    if (lr > lMax) {
      nc = lambda;
      lMax = lr;
    }
  }
  p.nc[j] = nc;
  lMax <<= 1;
  lMax = lMax >> (6 - scal);
  var lPower = 0;
  for (var k = 0; k < 40; k++) {
    final lt = dp[dpOff + k - nc] >> 3;
    lPower += lt * lt;
  }
  lPower <<= 1;
  int bc;
  if (lMax <= 0) {
    bc = 0;
  } else if (lMax >= lPower) {
    bc = 3;
  } else {
    temp = _norm(lPower);
    final r = _w((lMax << temp) >> 16);
    final s = _w((lPower << temp) >> 16);
    for (bc = 0; bc <= 2; bc++) {
      if (r <= _gsmMult(s, _dlb[bc])) break;
    }
  }
  p.bc[j] = bc;
  // Long_term_analysis_filtering
  final bp = _qlb[bc];
  for (var k = 0; k < 40; k++) {
    final v = _w(_multR(bp, dp[dpOff + k - nc]));
    dp[dppOff + k] = v;
    st.e[5 + k] = _sub(d[dOff + k], v);
  }
}

void _xmaxcToExpMant(int xmaxc, List<int> out) {
  var exp = 0;
  if (xmaxc > 15) exp = (xmaxc >> 3) - 1;
  var mant = xmaxc - (exp << 3);
  if (mant == 0) {
    exp = -4;
    mant = 7;
  } else {
    while (mant <= 7) {
      mant = mant << 1 | 1;
      exp--;
    }
    mant -= 8;
  }
  out[0] = exp;
  out[1] = mant;
}

void _apcmInverse(Int32List xmc, int off, int mant, int exp, Int32List xmp) {
  final temp1 = _fac[mant];
  final temp2 = _sub(6, exp);
  final temp3 = _gsmAsl(1, _sub(temp2, 1));
  for (var i = 0; i < 13; i++) {
    var t = (xmc[off + i] << 1) - 7;
    t = _w(t << 12);
    t = _w(_multR(temp1, t));
    t = _add(t, temp3);
    xmp[i] = _gsmAsr(t, temp2);
  }
}

void _gridPositioning(int mc, Int32List xmp, Int32List ep, int off) {
  for (var k = 0; k < 40; k++) {
    ep[off + k] = 0;
  }
  for (var i = 0; i < 13; i++) {
    ep[off + mc + 3 * i] = xmp[i];
  }
}

void _rpeEncoding(_State st, _Params p, int j) {
  final e = st.e; // Signal beginnt bei e[5], Filter liest e[0..49]
  final x = Int32List(40);
  const h = [-134, -374, 0, 2054, 5741, 8192, 5741, 2054, 0, -374, -134];
  for (var k = 0; k < 40; k++) {
    var lr = 4096;
    for (var i = 0; i < 11; i++) {
      lr += e[k + i] * h[i];
    }
    lr = lr >> 13;
    x[k] = lr < _minWord ? _minWord : (lr > _maxWord ? _maxWord : lr);
  }
  // RPE_grid_selection
  int sq(int m, int i) {
    final t = x[m + 3 * i] >> 2;
    return t * t;
  }

  var lr = 0;
  for (var i = 1; i <= 12; i++) {
    lr += sq(0, i);
  }
  final common = lr;
  lr += sq(0, 0);
  var em = lr << 1;
  var mc = 0;
  for (var m = 1; m <= 2; m++) {
    lr = 0;
    for (var i = 0; i <= 12; i++) {
      lr += sq(m, i);
    }
    lr <<= 1;
    if (lr > em) {
      mc = m;
      em = lr;
    }
  }
  lr = common + sq(3, 12);
  lr <<= 1;
  if (lr > em) {
    mc = 3;
    em = lr;
  }
  final xm = Int32List(13);
  for (var i = 0; i <= 12; i++) {
    xm[i] = x[mc + 3 * i];
  }
  p.mc[j] = mc;
  // APCM_quantization
  var xmax = 0;
  for (var i = 0; i <= 12; i++) {
    final t = _abs(xm[i]);
    if (t > xmax) xmax = t;
  }
  var exp = 0;
  var temp = xmax >> 9;
  var itest = 0;
  for (var i = 0; i <= 5; i++) {
    if (temp <= 0) itest |= 1;
    temp = temp >> 1;
    if (itest == 0) exp++;
  }
  temp = exp + 5;
  final xmaxc = _add(xmax >> temp, exp << 3);
  final em2 = [0, 0];
  _xmaxcToExpMant(xmaxc, em2);
  exp = em2[0];
  final mant = em2[1];
  final temp1 = 6 - exp;
  final temp2 = _nrfac[mant];
  final off = j * 13;
  for (var i = 0; i <= 12; i++) {
    var t = _w(xm[i] << temp1);
    t = _w(_mult(t, temp2));
    t = t >> 12;
    p.xmc[off + i] = t + 4;
  }
  p.xmaxc[j] = xmaxc;
  final xmp = Int32List(13);
  _apcmInverse(p.xmc, off, mant, exp, xmp);
  _gridPositioning(mc, xmp, e, 5);
}

void _coder(_State st, Int16List s, int sOff, _Params p) {
  final so = Int32List(160);
  _preprocess(st, s, sOff, so);
  _lpcAnalysis(so, p.larc);
  _stAnalysisFilter(st, p.larc, so);
  var dp = 120;
  for (var k = 0; k <= 3; k++) {
    _ltPredictor(st, so, k * 40, dp, dp, p, k);
    _rpeEncoding(st, p, k);
    for (var i = 0; i <= 39; i++) {
      st.dp0[dp + i] = _add(st.e[5 + i], st.dp0[dp + i]);
    }
    dp += 40;
  }
  for (var i = 0; i < 120; i++) {
    st.dp0[i] = st.dp0[160 + i];
  }
}

// ------------------------------------------------------------------ Dekodierer

void _decoder(_State st, _Params p, Int16List out, int outOff) {
  final erp = Int32List(40);
  final wt = Int32List(160);
  final xmp = Int32List(13);
  final em = [0, 0];
  final drp = 120;
  final dp = st.dp0;
  for (var j = 0; j <= 3; j++) {
    _xmaxcToExpMant(p.xmaxc[j], em);
    _apcmInverse(p.xmc, j * 13, em[1], em[0], xmp);
    _gridPositioning(p.mc[j], xmp, erp, 0);
    // Long_Term_Synthesis_Filtering
    final ncr = p.nc[j];
    final nr = (ncr < 40 || ncr > 120) ? st.nrp : ncr;
    st.nrp = nr;
    final brp = _qlb[p.bc[j]];
    for (var k = 0; k <= 39; k++) {
      final drpp = _w(_multR(brp, dp[drp + k - nr]));
      dp[drp + k] = _add(erp[k], drpp);
    }
    for (var k = 0; k <= 119; k++) {
      dp[drp - 120 + k] = dp[drp - 80 + k];
    }
    for (var k = 0; k <= 39; k++) {
      wt[j * 40 + k] = dp[drp + k];
    }
  }
  final s = Int32List(160);
  _stSynthesisFilter(st, p.larc, wt, s);
  // Postprocessing
  var msr = st.msr;
  for (var k = 0; k < 160; k++) {
    final tmp = _w(_multR(msr, 28180));
    msr = _add(s[k], tmp);
    out[outOff + k] = _w(_add(msr, msr) & 0xfff8);
  }
  st.msr = msr;
}

// ------------------------------------------------------------------ WAV49-Bitstrom (LSB zuerst)

class _BitWriter {
  final Uint8List buf;
  int pos;
  _BitWriter(this.buf, int byteOff) : pos = byteOff * 8;
  void put(int v, int bits) {
    for (var i = 0; i < bits; i++) {
      if ((v >> i) & 1 == 1) buf[pos >> 3] |= 1 << (pos & 7);
      pos++;
    }
  }
}

class _BitReader {
  final Uint8List buf;
  int pos;
  _BitReader(this.buf, int byteOff) : pos = byteOff * 8;
  int get(int bits) {
    var v = 0;
    for (var i = 0; i < bits; i++) {
      if ((buf[pos >> 3] >> (pos & 7)) & 1 == 1) v |= 1 << i;
      pos++;
    }
    return v;
  }
}

void _pack(_Params p, _BitWriter w) {
  for (var i = 0; i < 8; i++) {
    w.put(p.larc[i], _larBits[i]);
  }
  for (var j = 0; j < 4; j++) {
    w.put(p.nc[j], 7);
    w.put(p.bc[j], 2);
    w.put(p.mc[j], 2);
    w.put(p.xmaxc[j], 6);
    for (var i = 0; i < 13; i++) {
      w.put(p.xmc[j * 13 + i], 3);
    }
  }
}

void _unpack(_Params p, _BitReader r) {
  for (var i = 0; i < 8; i++) {
    p.larc[i] = r.get(_larBits[i]);
  }
  for (var j = 0; j < 4; j++) {
    p.nc[j] = r.get(7);
    p.bc[j] = r.get(2);
    p.mc[j] = r.get(2);
    p.xmaxc[j] = r.get(6);
    for (var i = 0; i < 13; i++) {
      p.xmc[j * 13 + i] = r.get(3);
    }
  }
}

/// GSM-Kodierer (WAV49). Ein Objekt pro Sendedurchgang verwenden.
class GsmEncoder {
  final _State _st = _State();
  final _Params _p = _Params();

  /// 320 Samples -> 65 Byte (zwei Rahmen).
  void encodePair(Int16List pcm, int pcmOff, Uint8List out, int outOff) {
    out.fillRange(outOff, outOff + gsmPairBytes, 0);
    final w = _BitWriter(out, outOff);
    _coder(_st, pcm, pcmOff, _p);
    _pack(_p, w);
    _coder(_st, pcm, pcmOff + 160, _p);
    _pack(_p, w);
  }

  /// 1600 Samples (200 ms) -> 325 Byte FRN-Paket.
  Uint8List encodePacket(Int16List pcm) {
    if (pcm.length != frnPacketSamples) {
      throw ArgumentError('FRN-Paket braucht $frnPacketSamples Samples, nicht ${pcm.length}');
    }
    final out = Uint8List(frnPacketBytes);
    for (var n = 0; n < 5; n++) {
      encodePair(pcm, n * gsmPairSamples, out, n * gsmPairBytes);
    }
    return out;
  }
}

/// GSM-Dekodierer (WAV49). Ein Objekt pro Sprecher bzw. Durchgang verwenden.
class GsmDecoder {
  final _State _st = _State();
  final _Params _p = _Params();

  void decodePair(Uint8List data, int off, Int16List out, int outOff) {
    final r = _BitReader(data, off);
    _unpack(_p, r);
    _decoder(_st, _p, out, outOff);
    _unpack(_p, r);
    _decoder(_st, _p, out, outOff + 160);
  }

  /// 325 Byte FRN-Paket -> 1600 Samples.
  Int16List decodePacket(Uint8List data) {
    if (data.length != frnPacketBytes) {
      throw ArgumentError('FRN-Paket hat $frnPacketBytes Byte, nicht ${data.length}');
    }
    final out = Int16List(frnPacketSamples);
    for (var n = 0; n < 5; n++) {
      decodePair(data, n * gsmPairBytes, out, n * gsmPairSamples);
    }
    return out;
  }
}
