import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

/// Chemical elements used to build the head.
enum Chem { c, n, o, h, s, p }

enum AtomRole { shell, hydrogen, eyeRing, pupil, lid, brow, upperLip, lowerLip }

/// A small molecule that orbits the head (DMT, psilocybin, serotonin).
class OrbitMolecule {
  OrbitMolecule(this.name, this.x, this.y, this.element, this.bonds, this.orders);
  final String name;
  final Float32List x, y; // flat skeletal coordinates, bond length 1
  final Uint8List element;
  final Int32List bonds; // pairs
  final Uint8List orders;
  int get count => x.length;
}

/// A human head sculpted from blended ellipsoids (a signed distance field),
/// covered with evenly spaced atoms bonded like a molecular network
/// (max three bonds per atom, hydrogens pointing outward), plus aromatic-ring
/// eyes, eyelids, brows and carbon-chain lips.
///
/// Everything is flat typed data so it can be built in a background isolate.
class HeadModel {
  HeadModel._({
    required this.pos,
    required this.nrm,
    required this.radius,
    required this.element,
    required this.role,
    required this.jaw,
    required this.param,
    required this.side,
    required this.phase,
    required this.bonds,
    required this.bondOrder,
    required this.upperLip,
    required this.lowerLip,
    required this.molecules,
  });

  final Float32List pos; // xyz per atom
  final Float32List nrm; // outward surface normal per atom
  final Float32List radius;
  final Uint8List element; // Chem index
  final Uint8List role; // AtomRole index
  final Float32List jaw; // 0..1 follows the jaw
  /// Role-specific weight: lips → 1 at centre; brows → 1 at inner end;
  /// lids → arc weight.
  final Float32List param;
  final Int8List side; // -1 / +1 for eye features, 0 otherwise
  final Float32List phase;
  final Int32List bonds; // index pairs
  final Uint8List bondOrder;
  final Int32List upperLip; // left → right
  final Int32List lowerLip; // left → right, shares corners with upperLip
  final List<OrbitMolecule> molecules;

  int get count => radius.length;
  int get bondCount => bondOrder.length;

  static const eyeX = 0.24;
  static const eyeY = 0.11;

  /// Builds the model off the UI thread (inline on web).
  static Future<HeadModel> load() => compute(_buildFor, null);
  static HeadModel _buildFor(Object? _) => build();

  // ---------------------------------------------------------------------------
  // Shape: signed distance field
  // ---------------------------------------------------------------------------

  static double _ell(double x, double y, double z, double cx, double cy, double cz,
      double rx, double ry, double rz) {
    final px = x - cx, py = y - cy, pz = z - cz;
    final k0 = math.sqrt(px * px / (rx * rx) + py * py / (ry * ry) + pz * pz / (rz * rz));
    final k1 = math.sqrt(px * px / (rx * rx * rx * rx) +
        py * py / (ry * ry * ry * ry) +
        pz * pz / (rz * rz * rz * rz));
    if (k1 < 1e-9) return -math.min(rx, math.min(ry, rz));
    return k0 * (k0 - 1) / k1;
  }

  static double _smin(double a, double b, double k) {
    final h = (0.5 + 0.5 * (b - a) / k).clamp(0.0, 1.0);
    return b * (1 - h) + a * h - k * h * (1 - h);
  }

  static double _ssub(double base, double cut, double k) {
    final h = (0.5 - 0.5 * (base + cut) / k).clamp(0.0, 1.0);
    return base * (1 - h) - cut * h + k * h * (1 - h);
  }

  /// Negative inside the head, positive outside.
  static double sdf(double x, double y, double z) {
    var d = _ell(x, y, z, 0, 0.20, -0.10, 0.70, 0.80, 0.84); // cranium
    d = _smin(d, _ell(x, y, z, 0, -0.30, 0.10, 0.54, 0.60, 0.60), 0.28); // face & jaw
    d = _smin(d, _ell(x, y, z, 0, -0.76, 0.42, 0.21, 0.16, 0.17), 0.16); // chin
    d = _smin(d, _ell(x, y, z, 0, 0.25, 0.60, 0.46, 0.10, 0.16), 0.12); // brow ridge
    d = _smin(d, _ell(x, y, z, 0, -0.06, 0.66, 0.075, 0.22, 0.12), 0.07); // nose bridge
    d = _smin(d, _ell(x, y, z, 0, -0.25, 0.76, 0.08, 0.07, 0.08), 0.05); // nose tip
    d = _smin(d, _ell(x, y, z, 0, -0.43, 0.64, 0.18, 0.05, 0.09), 0.05); // upper lip
    d = _smin(d, _ell(x, y, z, 0, -0.53, 0.62, 0.16, 0.055, 0.09), 0.05); // lower lip
    d = _smin(d, _ell(x, y, z, 0, -1.05, -0.12, 0.34, 0.45, 0.34), 0.22); // neck
    for (final s in const [-1.0, 1.0]) {
      d = _smin(d, _ell(x, y, z, s * 0.36, -0.04, 0.44, 0.20, 0.13, 0.20), 0.14); // cheekbone
      d = _smin(d, _ell(x, y, z, s * 0.70, 0.0, -0.06, 0.07, 0.19, 0.13), 0.07); // ear
      d = _smin(d, _ell(x, y, z, s * 0.08, -0.28, 0.68, 0.055, 0.045, 0.055), 0.04); // nostril
      d = _ssub(d, _ell(x, y, z, s * eyeX, eyeY, 0.74, 0.14, 0.09, 0.14), 0.07); // eye socket
    }
    return d;
  }

  static (double, double, double) _normal(double x, double y, double z) {
    const e = 0.004;
    final nx = sdf(x + e, y, z) - sdf(x - e, y, z);
    final ny = sdf(x, y + e, z) - sdf(x, y - e, z);
    final nz = sdf(x, y, z + e) - sdf(x, y, z - e);
    final l = math.sqrt(nx * nx + ny * ny + nz * nz);
    return l < 1e-9 ? (0.0, 0.0, 1.0) : (nx / l, ny / l, nz / l);
  }

  /// Front surface depth at (x, y), searching from in front of the face.
  static double surfaceZ(double x, double y) {
    var lo = 0.0, hi = 1.4; // sdf(lo) < 0 inside, sdf(hi) > 0 outside
    for (var i = 0; i < 24; i++) {
      final mid = (lo + hi) / 2;
      if (sdf(x, y, mid) < 0) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  static double _smooth(double e0, double e1, double v) {
    final t = ((v - e0) / (e1 - e0)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  static HeadModel build() {
    final rnd = math.Random(11);
    final px = <double>[], py = <double>[], pz = <double>[];
    final nx = <double>[], ny = <double>[], nz = <double>[];
    final rad = <double>[], el = <int>[], rl = <int>[], jw = <double>[], prm = <double>[];
    final sd = <int>[], ph = <double>[];

    int add(double x, double y, double z, (double, double, double) n, Chem e, double r, AtomRole role,
        {double jaw = 0, double param = 0, int side = 0}) {
      px.add(x);
      py.add(y);
      pz.add(z);
      nx.add(n.$1);
      ny.add(n.$2);
      nz.add(n.$3);
      el.add(e.index);
      rad.add(r);
      rl.add(role.index);
      jw.add(jaw);
      prm.add(param);
      sd.add(side);
      ph.add(rnd.nextDouble() * math.pi * 2);
      return px.length - 1;
    }

    // --- 1. candidate surface points (rays from an interior centre) --------
    const cx = 0.0, cy = -0.1, cz = 0.05;
    const samples = 4200;
    const golden = 2.399963229728653;
    final cand = <(double, double, double)>[];
    for (var i = 0; i < samples; i++) {
      final dy = 1 - (i + 0.5) / samples * 2;
      final r = math.sqrt(1 - dy * dy);
      final dx = math.cos(golden * i) * r, dz = math.sin(golden * i) * r;
      var lo = 0.0, hi = 2.2;
      for (var k = 0; k < 22; k++) {
        final mid = (lo + hi) / 2;
        if (sdf(cx + dx * mid, cy + dy * mid, cz + dz * mid) < 0) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      final t = (lo + hi) / 2;
      final x = cx + dx * t, y = cy + dy * t, z = cz + dz * t;
      if (y < -1.22) continue; // neck cut
      // leave room for eyes and lips
      final ex = (x.abs() - eyeX) / 0.13, ey = (y - eyeY) / 0.085;
      if (ex * ex + ey * ey < 1 && z > 0.4) continue;
      if (x.abs() < 0.205 && y < -0.385 && y > -0.575 && z > 0.45) continue;
      cand.add((x, y, z));
    }

    // --- 2. Poisson-disk thinning: denser on the face ----------------------
    double spacing(double x, double y, double z) =>
        0.092 - 0.03 * _smooth(0.1, 0.62, z) * _smooth(-0.95, -0.7, y);
    cand.shuffle(rnd);
    const cell = 0.1;
    final grid = <int, List<int>>{};
    int key(int a, int b, int c) => (a + 64) * 16384 + (b + 64) * 128 + (c + 64);
    for (final (x, y, z) in cand) {
      final s = spacing(x, y, z);
      final gx = (x / cell).floor(), gy = (y / cell).floor(), gz = (z / cell).floor();
      var ok = true;
      outer:
      for (var a = -1; a <= 1; a++) {
        for (var b = -1; b <= 1; b++) {
          for (var c = -1; c <= 1; c++) {
            final list = grid[key(gx + a, gy + b, gz + c)];
            if (list == null) continue;
            for (final j in list) {
              final ddx = px[j] - x, ddy = py[j] - y, ddz = pz[j] - z;
              if (ddx * ddx + ddy * ddy + ddz * ddz < s * s) {
                ok = false;
                break outer;
              }
            }
          }
        }
      }
      if (!ok) continue;
      final r = rnd.nextDouble();
      final e = r < 0.81
          ? Chem.c
          : r < 0.90
              ? Chem.n
              : r < 0.98
                  ? Chem.o
                  : Chem.s;
      // lower face follows the jaw (hinge near the ears)
      final jaw = _smooth(-0.40, -0.58, y) * _smooth(-0.15, 0.25, z) * (1 - _smooth(-0.86, -1.0, y));
      final i = add(x, y, z, _normal(x, y, z), e, e == Chem.s ? 0.029 : 0.024, AtomRole.shell, jaw: jaw);
      (grid[key(gx, gy, gz)] ??= []).add(i);
    }
    final shellCount = px.length;

    // --- 3. bonds: greedy shortest-first, max valence 3 --------------------
    final degree = List<int>.filled(shellCount + 400, 0, growable: true);
    final bondA = <int>[], bondB = <int>[], order = <int>[];
    void bond(int a, int b, [int o = 1]) {
      bondA.add(a);
      bondB.add(b);
      order.add(o);
      while (degree.length <= math.max(a, b)) {
        degree.add(0);
      }
      degree[a]++;
      degree[b]++;
    }

    final pairs = <(double, int, int)>[];
    for (var i = 0; i < shellCount; i++) {
      final s = spacing(px[i], py[i], pz[i]) * 1.75;
      final gx = (px[i] / cell).floor(), gy = (py[i] / cell).floor(), gz = (pz[i] / cell).floor();
      for (var a = -2; a <= 2; a++) {
        for (var b = -2; b <= 2; b++) {
          for (var c = -2; c <= 2; c++) {
            for (final j in grid[key(gx + a, gy + b, gz + c)] ?? const <int>[]) {
              if (j <= i) continue;
              final ddx = px[j] - px[i], ddy = py[j] - py[i], ddz = pz[j] - pz[i];
              final d2 = ddx * ddx + ddy * ddy + ddz * ddz;
              if (d2 < s * s) pairs.add((d2, i, j));
            }
          }
        }
      }
    }
    pairs.sort((p, q) => p.$1.compareTo(q.$1));
    for (final (_, i, j) in pairs) {
      if (degree[i] < 3 && degree[j] < 3) bond(i, j, rnd.nextDouble() < 0.16 ? 2 : 1);
    }

    int nearestShell(double x, double y, double z, {double maxD = 0.16}) {
      var best = -1;
      var bd = maxD * maxD;
      for (var j = 0; j < shellCount; j++) {
        final ddx = px[j] - x, ddy = py[j] - y, ddz = pz[j] - z;
        final d2 = ddx * ddx + ddy * ddy + ddz * ddz;
        if (d2 < bd) {
          bd = d2;
          best = j;
        }
      }
      return best;
    }

    // --- 4. hydrogens on unsaturated atoms ---------------------------------
    for (var i = 0; i < shellCount; i++) {
      if (degree[i] >= 3) continue;
      if (degree[i] == 2 && rnd.nextDouble() > 0.6) continue;
      final t1 = rnd.nextDouble() - 0.5, t2 = rnd.nextDouble() - 0.5;
      var hx = nx[i] + t1 * 0.6, hy = ny[i] + t2 * 0.6, hz = nz[i];
      final l = math.sqrt(hx * hx + hy * hy + hz * hz);
      hx /= l;
      hy /= l;
      hz /= l;
      const d = 0.052;
      final h = add(px[i] + hx * d, py[i] + hy * d, pz[i] + hz * d, (hx, hy, hz), Chem.h, 0.0135,
          AtomRole.hydrogen,
          jaw: jw[i]);
      bond(i, h);
    }

    // --- 5. eyes: aromatic ring + nitrogen pupil, eyelids, brows ------------
    for (final s in const [-1, 1]) {
      final ex = s * eyeX;
      final ez = surfaceZ(ex, eyeY) + 0.06;
      final ring = <int>[];
      for (var k = 0; k < 6; k++) {
        final a = k * math.pi / 3 + math.pi / 6;
        ring.add(add(ex + math.cos(a) * 0.058, eyeY + math.sin(a) * 0.047, ez - 0.012 * math.cos(a) * s,
            (0, 0, 1), k == 0 ? Chem.n : Chem.c, 0.021, AtomRole.eyeRing,
            side: s));
      }
      for (var k = 0; k < 6; k++) {
        bond(ring[k], ring[(k + 1) % 6], k.isEven ? 2 : 1);
      }
      add(ex, eyeY, ez + 0.012, (0, 0, 1), Chem.n, 0.03, AtomRole.pupil, side: s);

      // upper eyelid arc
      final lid = <int>[];
      for (var k = 0; k < 5; k++) {
        final u = k / 4 * 2 - 1;
        final x = ex + u * 0.085;
        final y = eyeY + 0.068 - 0.024 * u * u;
        lid.add(add(x, y, surfaceZ(x, y) + 0.018, _normal(x, y, surfaceZ(x, y)), Chem.c, 0.019,
            AtomRole.lid,
            param: 1 - u * u, side: s));
      }
      for (var k = 0; k < 4; k++) {
        bond(lid[k], lid[k + 1]);
      }
      for (final end in [lid.first, lid.last]) {
        final j = nearestShell(px[end], py[end], pz[end]);
        if (j >= 0) bond(end, j);
      }

      // brow: inner end first
      final brow = <int>[];
      for (var k = 0; k < 6; k++) {
        final u = k / 5; // 0 inner → 1 outer
        final x = s * (0.085 + u * 0.25);
        final y = 0.245 + 0.03 * math.sin(u * math.pi) - 0.03 * u;
        final z = surfaceZ(x, y) + 0.022;
        brow.add(add(x, y, z, _normal(x, y, z - 0.022), k.isEven ? Chem.c : Chem.n, 0.022, AtomRole.brow,
            param: 1 - u, side: s));
      }
      for (var k = 0; k < 5; k++) {
        bond(brow[k], brow[k + 1], k == 2 ? 2 : 1);
      }
    }

    // --- 6. lips -----------------------------------------------------------
    final upper = <int>[], lower = <int>[];
    const lipN = 11;
    for (var k = 0; k < lipN; k++) {
      final u = k / (lipN - 1) * 2 - 1;
      final x = u * 0.2;
      final y = -0.448 +
          0.018 * (1 - u * u) +
          0.009 * math.exp(-math.pow((u.abs() - 0.3) / 0.2, 2).toDouble()) -
          0.007 * math.exp(-math.pow(u / 0.12, 2).toDouble());
      final z = surfaceZ(x, y) + 0.016;
      final corner = k == 0 || k == lipN - 1;
      upper.add(add(x, y, z, _normal(x, y, z - 0.016), corner ? Chem.o : Chem.c, 0.024, AtomRole.upperLip,
          param: 1 - u * u, jaw: corner ? 0.4 : 0));
    }
    lower.add(upper.first);
    for (var k = 1; k < lipN - 1; k++) {
      final u = k / (lipN - 1) * 2 - 1;
      final x = u * 0.185;
      final y = -0.478 - 0.028 * (1 - u * u);
      final z = surfaceZ(x, y) + 0.016;
      lower.add(add(x, y, z, _normal(x, y, z - 0.016), Chem.c, 0.025, AtomRole.lowerLip,
          param: 1 - u * u, jaw: 1));
    }
    lower.add(upper.last);
    for (var k = 0; k < upper.length - 1; k++) {
      bond(upper[k], upper[k + 1], k.isEven ? 2 : 1);
    }
    for (var k = 0; k < lower.length - 1; k++) {
      bond(lower[k], lower[k + 1], k.isOdd ? 2 : 1);
    }

    // --- pack ----------------------------------------------------------------
    final n = px.length;
    final pos = Float32List(n * 3), nrm = Float32List(n * 3);
    for (var i = 0; i < n; i++) {
      pos[i * 3] = px[i];
      pos[i * 3 + 1] = py[i];
      pos[i * 3 + 2] = pz[i];
      nrm[i * 3] = nx[i];
      nrm[i * 3 + 1] = ny[i];
      nrm[i * 3 + 2] = nz[i];
    }
    final bonds = Int32List(bondA.length * 2);
    for (var k = 0; k < bondA.length; k++) {
      bonds[k * 2] = bondA[k];
      bonds[k * 2 + 1] = bondB[k];
    }
    return HeadModel._(
      pos: pos,
      nrm: nrm,
      radius: Float32List.fromList(rad),
      element: Uint8List.fromList(el),
      role: Uint8List.fromList(rl),
      jaw: Float32List.fromList(jw),
      param: Float32List.fromList(prm),
      side: Int8List.fromList(sd),
      phase: Float32List.fromList(ph),
      bonds: bonds,
      bondOrder: Uint8List.fromList(order),
      upperLip: Int32List.fromList(upper),
      lowerLip: Int32List.fromList(lower),
      molecules: _molecules(),
    );
  }

  // ---------------------------------------------------------------------------
  // Orbiting tryptamines (skeletal coordinates, bond length 1)
  // ---------------------------------------------------------------------------

  static List<OrbitMolecule> _molecules() {
    const core = <(double, double, Chem)>[
      (0.866, 0.5, Chem.c), (0.0, 1.0, Chem.c), (-0.866, 0.5, Chem.c),
      (-0.866, -0.5, Chem.c), (0.0, -1.0, Chem.c), (0.866, -0.5, Chem.c),
      (1.817, 0.809, Chem.c), (2.405, 0.0, Chem.c), (1.817, -0.809, Chem.n),
      (2.4, 1.72, Chem.c), (3.4, 1.72, Chem.c), (3.9, 2.59, Chem.n),
    ];
    const coreBonds = <(int, int, int)>[
      (0, 1, 2), (1, 2, 1), (2, 3, 2), (3, 4, 1), (4, 5, 2), (5, 0, 1),
      (0, 6, 1), (6, 7, 2), (7, 8, 1), (8, 5, 1), (6, 9, 1), (9, 10, 1), (10, 11, 1),
    ];

    OrbitMolecule make(String name, List<(double, double, Chem)> extra, List<(int, int, int)> extraBonds) {
      final all = [...core, ...extra];
      var mx = 0.0, my = 0.0;
      for (final a in all) {
        mx += a.$1;
        my += a.$2;
      }
      mx /= all.length;
      my /= all.length;
      final b = [...coreBonds, ...extraBonds];
      return OrbitMolecule(
        name,
        Float32List.fromList([for (final a in all) a.$1 - mx]),
        Float32List.fromList([for (final a in all) a.$2 - my]),
        Uint8List.fromList([for (final a in all) a.$3.index]),
        Int32List.fromList([for (final e in b) ...[e.$1, e.$2]]),
        Uint8List.fromList([for (final e in b) e.$3]),
      );
    }

    return [
      make('DMT', const [(4.9, 2.59, Chem.c), (3.4, 3.45, Chem.c)], const [(11, 12, 1), (11, 13, 1)]),
      make('Psilocybin', const [
        (4.9, 2.59, Chem.c), (3.4, 3.45, Chem.c), (0.0, 2.0, Chem.o), (-0.866, 2.5, Chem.p),
        (-0.866, 3.5, Chem.o), (-1.732, 2.0, Chem.o), (-1.6, 3.1, Chem.o),
      ], const [
        (11, 12, 1), (11, 13, 1), (1, 14, 1), (14, 15, 1), (15, 16, 2), (15, 17, 1), (15, 18, 1),
      ]),
      make('Serotonin', const [(-1.732, 1.0, Chem.o)], const [(2, 12, 1)]),
    ];
  }
}
