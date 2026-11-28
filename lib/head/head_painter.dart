import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'head_controller.dart';
import 'head_model.dart';

/// Element colours (by [Chem] index), tuned to the app palette.
const _chemColors = <int>[
  0xFF4FD3C2, // C
  0xFF9B8CFF, // N
  0xFFFF8FA3, // O
  0xFFE8EBF2, // H
  0xFFF2D27A, // S
  0xFFF0A86E, // P
];

/// Batched renderer for the molecular head.
///
/// Atoms are drawn with one pre-shaded sphere sprite through [Canvas.drawRawAtlas]
/// and bonds as cylinder-shaded triangle meshes through [Canvas.drawVertices],
/// in four depth layers: about ten draw calls per frame. All buffers are
/// allocated once.
class HeadRenderer {
  HeadRenderer(this.model)
      : _molAtoms = model.molecules.fold(0, (n, m) => n + m.count),
        _molBonds = model.molecules.fold(0, (n, m) => n + m.orders.length) {
    _total = model.count + _molAtoms;
    _sx = Float32List(_total);
    _sy = Float32List(_total);
    _sz = Float32List(_total);
    _sf = Float32List(_total);
    _sr = Float32List(_total);
    _col = Int32List(_total);
    _vis = Uint8List(_total);
    _order = List<int>.filled(_total, 0);
    _rects = Float32List(_total * 4);
    for (var i = 0; i < _total; i++) {
      _rects[i * 4 + 2] = _spriteSize;
      _rects[i * 4 + 3] = _spriteSize;
    }
    final cyl = (model.bondCount + _molBonds) * 2;
    for (var b = 0; b < _bins; b++) {
      _xf.add(Float32List(_total * 4));
      _ac.add(Int32List(_total));
      _bp.add(Float32List(cyl * 12));
      _bc.add(Int32List(cyl * 6));
      _bi.add(Uint16List(cyl * 12));
    }
    _molBondPairs = Int32List(_molBonds * 2);
    _molBondOrder = Uint8List(_molBonds);
    var off = 0, boff = 0;
    for (final m in model.molecules) {
      for (var k = 0; k < m.orders.length; k++) {
        _molBondPairs[(boff + k) * 2] = model.count + off + m.bonds[k * 2];
        _molBondPairs[(boff + k) * 2 + 1] = model.count + off + m.bonds[k * 2 + 1];
        _molBondOrder[boff + k] = m.orders[k];
      }
      off += m.count;
      boff += m.orders.length;
    }
    // Neural network: which bonds touch each head atom.
    _adj = List.generate(model.count, (_) => <int>[]);
    for (var k = 0; k < model.bondCount; k++) {
      _adj[model.bonds[k * 2]].add(k);
      _adj[model.bonds[k * 2 + 1]].add(k);
    }
    _flash = Float32List(model.count);
    _bondGlow = Float32List(model.bondCount);
    _gxf = Float32List((_maxSpikes * 3 + model.count) * 4);
    _gcol = Int32List(_maxSpikes * 3 + model.count);
    for (final m in model.molecules) {
      _labels.add(TextPainter(
        text: TextSpan(
          text: m.name,
          style: const TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 10.5,
            letterSpacing: 1.0,
            color: Color(0x80E8EBF2),
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout());
    }
  }

  final HeadModel model;
  final int _molAtoms, _molBonds;
  late final int _total;

  static const _bins = 4;
  static const _spriteSize = 64.0;
  static const _cam = 3.6;

  late final Float32List _sx, _sy, _sz, _sf, _sr, _rects;
  late final Int32List _col;
  late final Uint8List _vis;
  late final List<int> _order;
  late final Int32List _molBondPairs;
  late final Uint8List _molBondOrder;
  final _xf = <Float32List>[], _bp = <Float32List>[];
  final _ac = <Int32List>[], _bc = <Int32List>[];
  final _bi = <Uint16List>[];
  final _an = List<int>.filled(_bins, 0);
  final _bv = List<int>.filled(_bins, 0); // vertices per bin
  final _bix = List<int>.filled(_bins, 0); // indices per bin
  final _labels = <TextPainter>[];
  final _mz = <double>[0, 0, 0];

  // ---- neurons firing: spikes travel along bonds, atoms flash and relay ----
  static const _maxSpikes = 320;
  static const _neuron = 0xFFC9B8FF; // electric violet-white, stands out from teal carbon
  late final List<List<int>> _adj;
  late final Float32List _flash, _bondGlow, _gxf;
  late final Int32List _gcol;
  final _spBond = Int32List(_maxSpikes);
  final _spFrom = Int32List(_maxSpikes); // atom the spike left
  final _spT = Float32List(_maxSpikes); // 0..1 along the bond
  final _spI = Float32List(_maxSpikes); // intensity
  final _spDepth = Uint8List(_maxSpikes); // relay generation
  int _spN = 0;
  double _spawnAcc = 0, _lastT = -1;
  int _lastWords = 0;
  final _rng = math.Random(3);

  /// Total atom firings so far (for tests).
  int fired = 0;

  void _spawn(int atom, int skipBond, double intensity, int depth) {
    final bonds = _adj[atom];
    if (bonds.isEmpty || _spN >= _maxSpikes) return;
    var k = bonds[_rng.nextInt(bonds.length)];
    if (k == skipBond && bonds.length > 1) k = bonds[(bonds.indexOf(k) + 1) % bonds.length];
    if (k == skipBond) return;
    _spBond[_spN] = k;
    _spFrom[_spN] = atom;
    _spT[_spN] = 0;
    _spI[_spN] = intensity;
    _spDepth[_spN] = depth;
    _spN++;
  }

  /// Advances the spike network by [dt] seconds.
  void _simulate(double dt, HeadController ctrl) {
    final think = ctrl.thinkAmt, speak = ctrl.speakAmt;
    // spontaneous firing: a calm trickle idle, a storm while thinking
    _spawnAcc += dt * (1.5 + 16 * think + 5 * speak);
    while (_spawnAcc >= 1) {
      _spawnAcc -= 1;
      _spawn(_rng.nextInt(model.count), -1, 1, 0);
    }
    // every spoken word fires a burst
    if (ctrl.words != _lastWords) {
      _lastWords = ctrl.words;
      for (var i = 0; i < 4; i++) {
        _spawn(_rng.nextInt(model.count), -1, 1, 0);
      }
    }

    final speed = 5.5 + 5 * think; // bonds per second
    final maxDepth = 3 + (5 * think).round() + (2 * speak).round();
    var i = 0;
    while (i < _spN) {
      _spT[i] += dt * speed;
      final k = _spBond[i];
      _bondGlow[k] = math.max(_bondGlow[k], _spI[i]);
      if (_spT[i] < 1) {
        i++;
        continue;
      }
      // arrived: the target atom fires and relays the signal
      final a = model.bonds[k * 2], b = model.bonds[k * 2 + 1];
      final to = _spFrom[i] == a ? b : a;
      final inten = _spI[i], depth = _spDepth[i];
      _flash[to] = math.max(_flash[to], inten);
      fired++;
      // remove spike i (swap with last)
      _spN--;
      _spBond[i] = _spBond[_spN];
      _spFrom[i] = _spFrom[_spN];
      _spT[i] = _spT[_spN];
      _spI[i] = _spI[_spN];
      _spDepth[i] = _spDepth[_spN];
      if (depth < maxDepth && inten > 0.2) {
        _spawn(to, k, inten * 0.86, depth + 1);
        if (_rng.nextDouble() < 0.3 + 0.25 * think) _spawn(to, k, inten * 0.7, depth + 1);
      }
    }
    final fd = math.exp(-dt * 4.5), gd = math.exp(-dt * 3.5);
    for (var j = 0; j < _flash.length; j++) {
      _flash[j] *= fd;
    }
    for (var j = 0; j < _bondGlow.length; j++) {
      _bondGlow[j] *= gd;
    }
  }

  late final ui.Image _sprite = _makeSprite();
  late final ui.Image _glow = _makeGlow();
  final _glowAtlasPaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..blendMode = BlendMode.plus;

  static ui.Image _makeGlow() {
    const s = _spriteSize;
    final rec = ui.PictureRecorder();
    Canvas(rec).drawCircle(
      const Offset(s / 2, s / 2),
      s / 2,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(s / 2, s / 2),
          s / 2,
          const [Color(0xFFFFFFFF), Color(0xB0FFFFFF), Color(0x30FFFFFF), Color(0x00FFFFFF)],
          const [0.0, 0.12, 0.4, 1.0],
        ),
    );
    return rec.endRecording().toImageSync(s.toInt(), s.toInt());
  }
  final _atlasPaint = Paint()..filterQuality = FilterQuality.medium;
  final _vertPaint = Paint()..color = Colors.white;
  double? _born;

  static ui.Image _makeSprite() {
    const s = _spriteSize;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawCircle(
      const Offset(s / 2, s / 2),
      s / 2 - 1,
      Paint()
        ..isAntiAlias = true
        ..shader = ui.Gradient.radial(
          const Offset(s * 0.38, s * 0.34),
          s * 0.66,
          const [Color(0xFFFFFFFF), Color(0xFFEDEDED), Color(0xFFA2A2A2), Color(0xFF505050)],
          const [0.0, 0.16, 0.62, 1.0],
        ),
    );
    return rec.endRecording().toImageSync(s.toInt(), s.toInt());
  }

  static int _scale(int c, double k) {
    int ch(int v) => (v * k).round().clamp(0, 255);
    return 0xFF000000 | (ch((c >> 16) & 0xFF) << 16) | (ch((c >> 8) & 0xFF) << 8) | ch(c & 0xFF);
  }

  static int _add(int c, int d, double k) {
    int ch(int a, int b) => (a + b * k).round().clamp(0, 255);
    return 0xFF000000 |
        (ch((c >> 16) & 0xFF, (d >> 16) & 0xFF) << 16) |
        (ch((c >> 8) & 0xFF, (d >> 8) & 0xFF) << 8) |
        ch(c & 0xFF, d & 0xFF);
  }

  static double _smooth(double e0, double e1, double v) {
    final t = ((v - e0) / (e1 - e0)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  void paint(Canvas canvas, Size size, HeadController ctrl, {bool compact = false, bool labels = true}) {
    final t = ctrl.time;
    _born ??= t;
    final age = t - _born!;
    _simulate(_lastT < 0 ? 0 : (t - _lastT).clamp(0.0, 0.05), ctrl);
    _lastT = t;
    final w = size.width, h = size.height;
    final scale = compact ? math.min(w * 0.40, h * 0.40) : math.min(w * 0.36, h * 0.36);
    final cx = w / 2, cy = h * (compact ? 0.52 : 0.5);

    canvas.clipRect(Offset.zero & size);
    _paintAura(canvas, Offset(cx, cy), scale, t, ctrl);

    // ---- pose ------------------------------------------------------------------
    final cyw = math.cos(ctrl.yaw), syw = math.sin(ctrl.yaw);
    final cp = math.cos(ctrl.pitch), sp = math.sin(ctrl.pitch);
    final cr = math.cos(ctrl.roll), sr = math.sin(ctrl.roll);
    final m00 = cyw * cr, m01 = -cyw * sr, m02 = syw;
    final m10 = cp * sr + sp * syw * cr, m11 = cp * cr - sp * syw * sr, m12 = -sp * cyw;
    final m20 = sp * sr - cp * syw * cr, m21 = sp * cr + cp * syw * sr, m22 = cp * cyw;

    final mouth = ctrl.mouth, blink = ctrl.blink, think = ctrl.thinkAmt, speak = ctrl.speakAmt;
    final jawAngle = mouth * 0.21;
    final breathe = 1 + 0.006 * math.sin(t * 1.6);
    const hy = -0.12, hz = -0.05; // jaw hinge
    const lx = -0.45, ly = 0.55, lz = 0.70; // light (camera space)
    const ll = 1.0 / 1.0; // already ~unit
    final pos = model.pos, nrm = model.nrm, role = model.role;

    // ---- head atoms ----------------------------------------------------------------
    for (var i = 0; i < model.count; i++) {
      var x = pos[i * 3], y = pos[i * 3 + 1], z = pos[i * 3 + 2];
      final nx = nrm[i * 3], ny = nrm[i * 3 + 1], nz = nrm[i * 3 + 2];
      final r = role[i];
      final jw = model.jaw[i];

      if (r == 6) {
        y += mouth * 0.012 * model.param[i]; // upper lip lifts slightly
      } else if (r == 7) {
        y -= mouth * 0.022 * model.param[i];
      } else if (r == 2 || r == 3) {
        final pupil = r == 3 ? 1.0 : 0.55;
        x += ctrl.gazeX * 0.024 * pupil;
        y += ctrl.gazeY * 0.016 * pupil;
        y = HeadModel.eyeY + (y - HeadModel.eyeY) * (1 - 0.85 * blink);
      } else if (r == 4) {
        y -= blink * (y - HeadModel.eyeY) * 0.92 * (0.4 + 0.6 * model.param[i]);
        y += ctrl.gazeY * 0.006;
      } else if (r == 5) {
        final inner = model.param[i];
        y += ctrl.browRaise * 0.024 - ctrl.browFurrow * 0.026 * inner;
        x -= model.side[i] * ctrl.browFurrow * 0.012 * inner;
      }
      if (jw > 0) {
        final a = jawAngle * jw;
        final ca = math.cos(a), sa = math.sin(a);
        final dy = y - hy, dz = z - hz;
        y = hy + dy * ca - dz * sa;
        z = hz + dy * sa + dz * ca;
      }
      if (think > 0.01) {
        final k = think * 0.018 * math.sin(t * 5.0 - y * 9.0 + model.phase[i] * 0.4);
        x += nx * k;
        y += ny * k;
        z += nz * k;
      }
      x *= breathe;
      y *= breathe;
      z *= breathe;

      final rx = m00 * x + m01 * y + m02 * z;
      final ry = m10 * x + m11 * y + m12 * z;
      final rz = m20 * x + m21 * y + m22 * z;
      final rnx = m00 * nx + m01 * ny + m02 * nz;
      final rny = m10 * nx + m11 * ny + m12 * nz;
      final rnz = m20 * nx + m21 * ny + m22 * nz;

      // cull the far side of the shell (features always drawn)
      final feature = r >= 2;
      if (!feature && rnz < -0.22) {
        _vis[i] = 0;
        continue;
      }
      _vis[i] = 1;

      final f = _cam / (_cam - rz);
      _sx[i] = cx + rx * scale * f;
      _sy[i] = cy - (ry + 0.12) * scale * f;
      _sz[i] = rz;
      _sf[i] = f;

      // assemble-in animation on first show
      final grow = _smooth(0, 1, (age - model.phase[i] / (math.pi * 2) * 0.9) / 0.5);
      _sr[i] = model.radius[i] * scale * f * grow;

      // lighting
      final diff = math.max(0.0, (rnx * lx + rny * ly + rnz * lz) * ll);
      final rim = math.pow(1 - rnz.clamp(0.0, 1.0), 3).toDouble();
      final fog = 0.35 + 0.65 * _smooth(-0.55, 0.45, rz);
      final bright = (0.30 + 0.86 * diff) * fog;
      var c = _scale(_chemColors[model.element[i]], bright);
      c = _add(c, 0xFF3FD8C4, rim * 0.28 + speak * 0.10 * (0.5 + 0.5 * math.sin(t * 9 - y * 12)));
      if (_flash[i] > 0.02) c = _add(c, _neuron, _flash[i] * 0.95);
      if (r == 3) c = 0xFFF4F1FF; // pupils glow white
      _col[i] = c;
    }

    // ---- orbiting molecules (not affected by head pose) ---------------------------
    var base = model.count;
    for (var k = 0; k < model.molecules.length; k++) {
      final m = model.molecules[k];
      final ang = t * 0.2 + k * math.pi * 2 / model.molecules.length;
      final ox = math.cos(ang) * 1.32, oz = math.sin(ang) * 1.32;
      final oy = 0.38 * math.sin(ang + k) + 0.25 * math.sin(k * 1.7 + 0.4) - 0.05;
      final spin = t * (0.45 + 0.18 * k);
      final cs = math.cos(spin), ss = math.sin(spin);
      final ct = math.cos(spin * 0.6 + k), st = math.sin(spin * 0.6 + k);
      var mz = 0.0;
      for (var j = 0; j < m.count; j++) {
        final i = base + j;
        final x1 = m.x[j] * cs - m.y[j] * ss;
        final y1 = m.x[j] * ss + m.y[j] * cs;
        final x = ox + x1 * ct * 0.07, y = oy + y1 * 0.07, z = oz - x1 * st * 0.07;
        final f = _cam / (_cam - z);
        _sx[i] = cx + x * scale * f;
        _sy[i] = cy - (y + 0.12) * scale * f;
        _sz[i] = z;
        _sf[i] = f;
        _sr[i] = (m.element[j] == Chem.c.index ? 0.017 : 0.021) * scale * f;
        _vis[i] = 1;
        final fog = 0.3 + 0.7 * _smooth(-1.2, 0.8, z);
        _col[i] = _scale(_chemColors[m.element[j]], 0.95 * fog);
        mz += z;
      }
      _mz[k] = mz / m.count;
      base += m.count;
    }

    // ---- depth sort & bin atoms --------------------------------------------------------
    var n = 0;
    for (var i = 0; i < _total; i++) {
      if (_vis[i] == 1) _order[n++] = i;
    }
    final sorted = _order.sublist(0, n)..sort((a, b) => _sz[a].compareTo(_sz[b]));
    for (var b = 0; b < _bins; b++) {
      _an[b] = 0;
      _bv[b] = 0;
      _bix[b] = 0;
    }
    int binOf(double z) => z < -0.3 ? 0 : z < 0.2 ? 1 : z < 0.55 ? 2 : 3;
    for (final i in sorted) {
      final b = binOf(_sz[i]);
      final k = _an[b]++;
      final s = _sr[i] * 2 / _spriteSize;
      final xf = _xf[b];
      xf[k * 4] = s;
      xf[k * 4 + 1] = 0;
      xf[k * 4 + 2] = _sx[i] - s * _spriteSize / 2;
      xf[k * 4 + 3] = _sy[i] - s * _spriteSize / 2;
      _ac[b][k] = _col[i];
    }

    // ---- bonds into bins ------------------------------------------------------------------
    final bonds = model.bonds;
    for (var k = 0; k < model.bondCount; k++) {
      _emitBond(bonds[k * 2], bonds[k * 2 + 1], model.bondOrder[k], scale, binOf, 0.0085, _bondGlow[k]);
    }
    for (var k = 0; k < _molBonds; k++) {
      _emitBond(_molBondPairs[k * 2], _molBondPairs[k * 2 + 1], _molBondOrder[k], scale, binOf, 0.0065, 0);
    }

    // ---- draw, back to front ------------------------------------------------------------------
    for (var b = 0; b < _bins; b++) {
      if (b == _bins - 1 && mouth > 0.03) _paintMouth(canvas, mouth);
      if (_bix[b] > 0) {
        canvas.drawVertices(
          ui.Vertices.raw(
            VertexMode.triangles,
            Float32List.sublistView(_bp[b], 0, _bv[b] * 2),
            colors: Int32List.sublistView(_bc[b], 0, _bv[b]),
            indices: Uint16List.sublistView(_bi[b], 0, _bix[b]),
          ),
          BlendMode.dst,
          _vertPaint,
        );
      }
      if (_an[b] > 0) {
        canvas.drawRawAtlas(
          _sprite,
          Float32List.sublistView(_xf[b], 0, _an[b] * 4),
          Float32List.sublistView(_rects, 0, _an[b] * 4),
          Int32List.sublistView(_ac[b], 0, _an[b]),
          BlendMode.modulate,
          null,
          _atlasPaint,
        );
      }
    }

    _paintPupilGlow(canvas, scale, think, speak);
    _paintSpikes(canvas, scale);

    if (labels) {
      var off = model.count;
      for (var k = 0; k < model.molecules.length; k++) {
        final m = model.molecules[k];
        if (_mz[k] > -0.2) {
          var sx = 0.0, sy = 0.0;
          for (var j = 0; j < m.count; j++) {
            sx += _sx[off + j];
            sy += _sy[off + j];
          }
          final tp = _labels[k];
          tp.paint(canvas, Offset(sx / m.count - tp.width / 2, sy / m.count + scale * 0.17));
        }
        off += m.count;
      }
    }
  }

  void _emitBond(int a, int b, int order, double scale, int Function(double) binOf, double widthUnits,
      double glow) {
    if (_vis[a] == 0 || _vis[b] == 0) return;
    final bin = binOf((_sz[a] + _sz[b]) * 0.5);
    final x1 = _sx[a], y1 = _sy[a], x2 = _sx[b], y2 = _sy[b];
    final dx = x2 - x1, dy = y2 - y1;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 0.5) return;
    final px = -dy / len, py = dx / len;
    final wpx = widthUnits * scale * (_sf[a] + _sf[b]) * 0.5;
    var ca = _col[a], cb = _col[b];
    if (glow > 0.02) {
      // a signal recently ran along this axon-like bond
      ca = _add(ca, _neuron, glow * 0.85);
      cb = _add(cb, _neuron, glow * 0.85);
    }
    if (order == 2) {
      _cylinder(bin, x1 + px * wpx * 0.95, y1 + py * wpx * 0.95, x2 + px * wpx * 0.95, y2 + py * wpx * 0.95,
          px, py, wpx * 0.6, ca, cb);
      _cylinder(bin, x1 - px * wpx * 0.95, y1 - py * wpx * 0.95, x2 - px * wpx * 0.95, y2 - py * wpx * 0.95,
          px, py, wpx * 0.6, ca, cb);
    } else {
      _cylinder(bin, x1, y1, x2, y2, px, py, wpx, ca, cb);
    }
  }

  /// Six vertices (edge, centre, edge at each end) shaded like a cylinder;
  /// each half takes its atom's colour.
  void _cylinder(int bin, double x1, double y1, double x2, double y2, double px, double py, double w,
      int ca, int cb) {
    final v = _bv[bin];
    final pts = _bp[bin], cols = _bc[bin], idx = _bi[bin];
    final o = v * 2;
    pts[o] = x1 + px * w;
    pts[o + 1] = y1 + py * w;
    pts[o + 2] = x1;
    pts[o + 3] = y1;
    pts[o + 4] = x1 - px * w;
    pts[o + 5] = y1 - py * w;
    pts[o + 6] = x2 + px * w;
    pts[o + 7] = y2 + py * w;
    pts[o + 8] = x2;
    pts[o + 9] = y2;
    pts[o + 10] = x2 - px * w;
    pts[o + 11] = y2 - py * w;
    final ea = _scale(ca, 0.42), eb = _scale(cb, 0.42);
    final ma = _scale(ca, 0.95), mb = _scale(cb, 0.95);
    cols[v] = ea;
    cols[v + 1] = ma;
    cols[v + 2] = ea;
    cols[v + 3] = eb;
    cols[v + 4] = mb;
    cols[v + 5] = eb;
    final i = _bix[bin];
    // (L1,C1,L2) (C1,C2,L2) (C1,R1,C2) (R1,R2,C2)
    idx[i] = v;
    idx[i + 1] = v + 1;
    idx[i + 2] = v + 3;
    idx[i + 3] = v + 1;
    idx[i + 4] = v + 4;
    idx[i + 5] = v + 3;
    idx[i + 6] = v + 1;
    idx[i + 7] = v + 2;
    idx[i + 8] = v + 4;
    idx[i + 9] = v + 2;
    idx[i + 10] = v + 5;
    idx[i + 11] = v + 4;
    _bv[bin] = v + 6;
    _bix[bin] = i + 12;
  }

  final _mouthPath = Path();
  final _mouthPaint = Paint();

  void _paintMouth(Canvas canvas, double mouth) {
    final up = model.upperLip, lo = model.lowerLip;
    _mouthPath.reset();
    _mouthPath.moveTo(_sx[up[0]], _sy[up[0]]);
    for (var k = 1; k < up.length; k++) {
      _mouthPath.lineTo(_sx[up[k]], _sy[up[k]]);
    }
    for (var k = lo.length - 2; k >= 1; k--) {
      _mouthPath.lineTo(_sx[lo[k]], _sy[lo[k]]);
    }
    _mouthPath.close();
    final b = _mouthPath.getBounds();
    _mouthPaint.shader = ui.Gradient.radial(
      b.center,
      math.max(1, b.width * 0.5),
      [
        const Color(0xFF3A2D7A).withValues(alpha: (mouth * 2).clamp(0.0, 1.0)),
        const Color(0xFF05060B).withValues(alpha: (mouth * 3).clamp(0.0, 1.0)),
      ],
    );
    canvas.drawPath(_mouthPath, _mouthPaint);
  }

  /// Additive glow: travelling spikes plus halos on atoms that just fired.
  /// One batched draw call.
  void _paintSpikes(Canvas canvas, double scale) {
    var n = 0;
    void halo(double x, double y, double radius, double alpha) {
      final s = radius * 2 / _spriteSize;
      _gxf[n * 4] = s;
      _gxf[n * 4 + 1] = 0;
      _gxf[n * 4 + 2] = x - s * _spriteSize / 2;
      _gxf[n * 4 + 3] = y - s * _spriteSize / 2;
      _gcol[n] = ((alpha.clamp(0.0, 1.0) * 255).round() << 24) | (_neuron & 0xFFFFFF);
      n++;
    }

    for (var i = 0; i < _spN; i++) {
      final k = _spBond[i];
      final a = model.bonds[k * 2], b = model.bonds[k * 2 + 1];
      if (_vis[a] == 0 || _vis[b] == 0) continue;
      final from = _spFrom[i], to = from == a ? b : a;
      final z = _sz[from] + (_sz[to] - _sz[from]) * _spT[i];
      final depth = 0.35 + 0.65 * _smooth(-0.5, 0.5, z);
      // comet: bright head plus a fading tail behind it
      for (var tail = 0; tail < 3; tail++) {
        final u = (_spT[i] - tail * 0.16).clamp(0.0, 1.0);
        final x = _sx[from] + (_sx[to] - _sx[from]) * u;
        final y = _sy[from] + (_sy[to] - _sy[from]) * u;
        final f = _sf[from] + (_sf[to] - _sf[from]) * u;
        halo(x, y, scale * (0.05 - tail * 0.012) * f, _spI[i] * depth * (1 - tail * 0.3));
      }
    }
    for (var i = 0; i < model.count; i++) {
      final fl = _flash[i];
      if (fl < 0.06 || _vis[i] == 0) continue;
      halo(_sx[i], _sy[i], scale * 0.11 * _sf[i] * (0.5 + 0.5 * fl), fl * 0.85);
    }
    if (n == 0) return;
    canvas.drawRawAtlas(
      _glow,
      Float32List.sublistView(_gxf, 0, n * 4),
      Float32List.sublistView(_rects, 0, n * 4),
      Int32List.sublistView(_gcol, 0, n),
      BlendMode.modulate,
      null,
      _glowAtlasPaint,
    );
  }

  final _glowPaint = Paint();

  void _paintPupilGlow(Canvas canvas, double scale, double think, double speak) {
    for (var i = 0; i < model.count; i++) {
      if (model.role[i] != AtomRole.pupil.index || _vis[i] == 0) continue;
      final r = scale * (0.075 + 0.02 * think + 0.025 * speak) * _sf[i];
      final c = Offset(_sx[i], _sy[i]);
      _glowPaint.shader = ui.Gradient.radial(c, r, const [
        Color(0x889B8CFF),
        Color(0x339B8CFF),
        Color(0x009B8CFF),
      ], const [
        0.0,
        0.4,
        1.0
      ]);
      canvas.drawCircle(c, r, _glowPaint);
    }
  }

  final _auraPaint = Paint();

  void _paintAura(Canvas canvas, Offset c, double scale, double t, HeadController ctrl) {
    final pulse = 0.5 + 0.5 * math.sin(t * 1.3);
    final r = scale * (1.6 + 0.06 * pulse + 0.12 * ctrl.speakAmt);
    _auraPaint.shader = ui.Gradient.radial(
      c,
      r,
      [
        Color.lerp(const Color(0xFF241F55), const Color(0xFF0E4F4A), ctrl.thinkAmt)!
            .withValues(alpha: 0.42 + 0.18 * ctrl.speakAmt),
        const Color(0xFF101626).withValues(alpha: 0.18),
        const Color(0x00000000),
      ],
      const [0.0, 0.55, 1.0],
    );
    canvas.drawCircle(c, r, _auraPaint);
  }
}

/// Paints the head through a shared [HeadRenderer]; repaints when the
/// controller ticks.
class HeadPainter extends CustomPainter {
  HeadPainter(this.ctrl, this.renderer, {this.labels = true, this.compact = false})
      : super(repaint: ctrl);

  final HeadController ctrl;
  final HeadRenderer? renderer;
  final bool labels;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    renderer?.paint(canvas, size, ctrl, compact: compact, labels: labels);
  }

  @override
  bool shouldRepaint(covariant HeadPainter old) =>
      old.renderer != renderer || old.compact != compact || old.labels != labels;
}
